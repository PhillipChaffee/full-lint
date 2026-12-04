#!/usr/bin/env bash
# Exercise both browser realms, dead files, coverage and preservation of Rust CI.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -R "$root/tests/fixtures/rust-browser-typescript/." "$work/"
cd "$work"
git init -q
git config user.name Fixture
git config user.email fixture@example.org
mkdir docs
echo '# Composition' >README.md
echo '# Existing design' >docs/design.md
echo 'target/' >.gitignore
sed '/^\[workspace.lints.rust\]/,$d' Cargo.toml >workspace
mv workspace Cargo.toml
git add .
git commit -qm original
original="$(git rev-parse HEAD)"
export FULL_LINT_DIR="$root"
install_profiles() {
	"$root/install.sh" rust --github
	python3 "$root/typescript/init-typescript-repo/browser.py" web browser-glue
}
install_profiles
cargo generate-lockfile --offline
git add .
install_profiles
git diff --exit-code
git diff HEAD --exit-code -- README.md docs
test "$(git rev-parse HEAD)" = "$original"
echo '# Local edit' >>web/.prettierignore
if python3 "$root/typescript/init-typescript-repo/browser.py" web browser-glue >"$work/error" 2>&1; then exit 1; fi
grep -F 'existing file differs' "$work/error"
grep -x '# Local edit' web/.prettierignore
git restore web/.prettierignore
test -x browser-gates.sh
test -f .github/workflows/full-lint.yml
test -f .github/workflows/full-lint-mutation.yml
workflow=.github/workflows/browser-typescript.yml
test "$(grep -c '^concurrency:' "$workflow")" = 1
test "$(grep -c '^    concurrency:' "$workflow")" = 0
for job in test hygiene; do grep -qx "  $job:" "$workflow"; done
"$root/tests/browser-shell.sh" "$work/browser-gates.sh"
cd web
npm ci
cd ..
check_workflow() {
	node "$root/tests/browser-workflow.cjs" "$1" web
}
check_workflow "$workflow"
for gate in 'npm run typecheck' 'jscpd'; do
	sed "/run: $gate$/d" "$workflow" >"$work/incomplete.yml"
	if check_workflow "$work/incomplete.yml" >"$work/error" 2>&1; then exit 1; fi
	grep -F "missing gate" "$work/error" | grep -F "$gate"
done
sed 's/working-directory: web/working-directory: ./' "$workflow" >"$work/misplaced.yml"
if check_workflow "$work/misplaced.yml" >"$work/error" 2>&1; then exit 1; fi
grep -F 'test working directory for npm ci' "$work/error"
cd web
for realm in window worker; do
	for suffix in tsx mts cts; do
		echo 'const invalid: number = "bad";' >"src/$realm/unimported.$suffix"
	done
	if node_modules/.bin/tsc --noEmit -p "src/$realm" >"$work/error" 2>&1; then exit 1; fi
	for suffix in tsx mts cts; do
		grep -F "unimported.$suffix(1," "$work/error" | grep -F TS2322
		rm "src/$realm/unimported.$suffix"
	done
done
for command in format:check typecheck lint test knip lint:lockfile lint:graph; do
	npm run "$command"
done
printf '\ndocument.title = "wrong realm";\n' >>src/worker/index.ts
if npm run typecheck >"$work/result" 2>&1; then exit 1; fi
grep -F "Cannot find name 'document'" "$work/result"
git restore src/worker/index.ts
mkdir -p src/shared
echo 'export const orphan = 42;' >src/shared/orphan.ts
if npm run knip >"$work/result" 2>&1; then exit 1; fi
grep -F 'src/shared/orphan.ts' "$work/result"
rm src/shared/orphan.ts
mv src/window/index.test.ts "$work/removed-test"
if npm test >"$work/result" 2>&1; then exit 1; fi
grep -F 'does not meet global threshold (95%)' "$work/result"
mv "$work/removed-test" src/window/index.test.ts
npm test
