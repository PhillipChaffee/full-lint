#!/usr/bin/env bash
# Require a frozen lock before launching any parallel compiler or test command.
set -euo pipefail
profile=$(cd "$(dirname "$0")/../swift" && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/Local/Sources/Local" "$work/package/Sources/Bridge"
cd "$work/Local"
cat >Package.swift <<'SWIFT'
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "Local", products: [.library(name: "Local", targets: ["Local"])], targets: [.target(name: "Local")])
SWIFT
echo 'public let version = 1' >Sources/Local/Local.swift
git init -q
git add .
git -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm fixture
git tag 1.0.0
git tag 2.0.0
cd "$work/package"
cat >Package.swift <<SWIFT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "Bridge", dependencies: [.package(url: "file://$work/Local", exact: "1.0.0")], targets: [.target(name: "Bridge", dependencies: ["Local"])])
SWIFT
echo 'import Local' >Sources/Bridge/Bridge.swift
swift package resolve
git init -q
cp -R "$profile/init-swift-repo/templates/." .
original=$(git hash-object Package.resolved)
# Before the first commit, only a current lock matching the index is accepted.
rejects_bootstrap_lock() {
	if python3 locked-resolution.py >"$work/bootstrap" 2>&1; then exit 1; fi
	grep -F "$1" "$work/bootstrap"
}
rejects_bootstrap_lock 'must match the staged dependency lock'
git add Package.swift Package.resolved Sources
python3 locked-resolution.py
[[ $(git hash-object Package.resolved) == "$original" ]]
printf '\n' >>Package.resolved
rejects_bootstrap_lock 'must match the staged dependency lock'
git restore --worktree Package.resolved
mv Package.resolved "$work/bootstrap-lock"
rejects_bootstrap_lock 'must match the staged dependency lock'
mv "$work/bootstrap-lock" Package.resolved
python3 - <<'PYTHON'
from pathlib import Path

manifest = Path("Package.swift")
manifest.write_text(manifest.read_text().replace('exact: "1.0.0"', 'exact: "2.0.0"'))
PYTHON
git add Package.swift
rejects_bootstrap_lock 'automatic dependency resolution is disabled'
git -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm stale
if ./run-gates.sh code >"$work/stale" 2>&1; then exit 1; fi
grep -F 'automatic dependency resolution is disabled' "$work/stale"
[[ $(git hash-object Package.resolved) == "$original" ]]
# A stale or missing lock must stop standalone mutation before Muter starts.
mkdir "$work/bin"
cat >"$work/bin/muter" <<'MUTER'
#!/usr/bin/env bash
touch "$MUTER_STARTED"
while [[ $# -gt 0 ]]; do
	if [[ $1 == --configuration ]]; then
		cp "$2" "$MUTER_STARTED.config"
		break
	fi
	shift
done
exit 42
MUTER
chmod +x "$work/bin/muter"
export PATH="$work/bin:$PATH" SWIFT_SCHEME=Bridge IOS_SIMULATOR_ID=fixture MUTER_STARTED="$work/started"
mutation_rejects_lock() {
	if ./mutation-gate.sh >"$work/mutation" 2>&1; then exit 1; fi
	grep -F "$1" "$work/mutation"
	[[ ! -e "$MUTER_STARTED" ]]
}
mutation_rejects_lock 'automatic dependency resolution is disabled'
[[ $(git hash-object Package.resolved) == "$original" ]]
mv Package.resolved "$work/original-lock"
if ./run-gates.sh code >"$work/missing" 2>&1; then exit 1; fi
grep -F 'must match the committed dependency lock' "$work/missing"
[[ ! -e Package.resolved ]]
mutation_rejects_lock 'must match the committed dependency lock'
./run-gates.sh todo-policy
[[ ! -e Package.resolved ]]
# A current, committed lock reaches Muter with the same frozen Xcode switches.
swift package resolve
git add Package.resolved
mutation_rejects_lock 'must match the committed dependency lock'
git -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm current
status=0
./mutation-gate.sh || status=$?
[[ $status == 42 && -e "$MUTER_STARTED" ]]
python3 - "$MUTER_STARTED.config" <<'PYTHON'
import json
import sys

with open(sys.argv[1]) as source:
    arguments = json.load(source)["arguments"]
assert "-disableAutomaticPackageResolution" in arguments
assert "-onlyUsePackageVersionsFromResolvedFile" in arguments
PYTHON
git diff --exit-code HEAD -- Package.resolved
