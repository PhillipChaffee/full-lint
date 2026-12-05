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
python3 - <<'PYTHON'
from pathlib import Path

manifest = Path("Package.swift")
manifest.write_text(manifest.read_text().replace('exact: "1.0.0"', 'exact: "2.0.0"'))
PYTHON
git init -q
git add Package.swift Package.resolved Sources
git -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm stale
cp -R "$profile/init-swift-repo/templates/." .
original=$(git hash-object Package.resolved)
if ./run-gates.sh code >"$work/stale" 2>&1; then exit 1; fi
grep -F 'automatic dependency resolution is disabled' "$work/stale"
[[ $(git hash-object Package.resolved) == "$original" ]]
mv Package.resolved "$work/original-lock"
if ./run-gates.sh code >"$work/missing" 2>&1; then exit 1; fi
grep -F 'must match the committed dependency lock' "$work/missing"
[[ ! -e Package.resolved ]]
