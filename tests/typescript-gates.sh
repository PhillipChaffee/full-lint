#!/usr/bin/env bash
# Self-test for typescript/gates.sh through the real entry point
# (bin/full-lint typescript <gate>), with the real toolchain: it installs
# typescript/package-lock.json into a private cache (network, about half a
# minute cold) and runs the lint, lint-floor and types gates against a
# fixture repo. vitest is a stand-in that prints its arguments.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
repo="$work/repo"
trap 'rm -rf "$work"' EXIT
failures=0

fail() {
	echo "FAIL  $1"
	failures=$((failures + 1))
}

# check <name> <expected exit> <pattern> <absent pattern or ""> <gate>...
check() {
	local name=$1 want=$2 pattern=$3 absent=$4 out rc
	shift 4
	out="$(cd "$repo" && XDG_CACHE_HOME="$work/cache" "$root/bin/full-lint" typescript "$@" --serial 2>&1)"
	rc=$?
	if [[ "$rc" -ne "$want" ]]; then
		fail "$name: exit $rc, want $want"
		printf '%s\n' "$out" | sed 's/^/      /'
	elif ! grep -qE -- "$pattern" <<<"$out"; then
		fail "$name: output lacks /$pattern/"
		printf '%s\n' "$out" | sed 's/^/      /'
	elif [[ -n "$absent" ]] && grep -qE -- "$absent" <<<"$out"; then
		fail "$name: output has /$absent/"
		printf '%s\n' "$out" | sed 's/^/      /'
	else
		echo "PASS  $name"
	fi
}

# The command-line floor repeats the scaffold's strict flags.
while IFS= read -r flag; do
	grep -qE -- "--$flag( |\$)" "$root/typescript/gates.sh" || fail "ts_floor lacks $flag, which scaffold/tsconfig.json sets"
done < <(sed -nE 's/^ *"([A-Za-z]+)": true.*/\1/p' "$root/typescript/scaffold/tsconfig.json" | grep -vx skipLibCheck)

# A CI hygiene job runs neither `npm ci` nor `./gates tools code`.
mkdir "$work/repo"
git -C "$work/repo" init -q
check "a hygiene gate needs no toolchain and no node_modules" 0 'PASS  bidi-hygiene' '' bidi-hygiene
for file in .prettierrc .prettierignore lockfile-lint.config.mjs; do
	: >"$work/repo/$file"
	check "$file is reported" 0 "^override: $file \(read beside full-lint's config\)\$" '' list
	rm "$work/repo/$file"
done
for settings in '"lockfile-lint": {}' '"prettier": { "requirePragma": true }' '"prettier": "prettier-config-acme"'; do
	printf '{\n  %s\n}\n' "$settings" >"$work/repo/package.json"
	check "so is $settings in package.json" 0 '^override: package.json \(holds settings' '' list
done
printf '{\n  "scripts": {\n    "prettier": "./format.sh"\n  },\n  "devDependencies": {\n    "lockfile-lint": "5.0.1",\n    "prettier": "^3.6.0"\n  }\n}\n' >"$work/repo/package.json"
check "a dependency on either tool is not" 0 'lockfile' '^override' list
rm "$work/repo/package.json"
check "a code gate without the toolchain says how to install it" 1 'toolchain is not installed; run ./gates tools' '' types
check "so does fix" 1 'toolchain is not installed; run ./gates tools' 'No such file' fix

if ! XDG_CACHE_HOME="$work/cache" "$root/bin/full-lint" typescript tools code >"$work/tools.log" 2>&1; then
	fail "the toolchain installs"
	sed 's/^/      /' "$work/tools.log"
	echo "$failures typescript gate test(s) failed"
	exit 1
fi
echo "PASS  the toolchain installs"

good='/**
 * Doubles a count for the fixture.
 * @param count - How many items the caller holds.
 * @returns Twice the count, for the pair layout.
 */
export function double(count: number): number {
  return count + count;
}
'
config_with() {
	printf 'import fullLint from "./node_modules/.full-lint/eslint.config.mjs";\n\nexport default [\n  ...fullLint,\n%s\n];\n' "$1" >"$work/repo/eslint.config.mjs"
}

mkdir -p "$work/repo/src" "$work/repo/node_modules/.bin" "$work/repo/generated"
git -C "$work/repo" init -q
printf '{ "name": "fixture", "version": "0.0.0", "type": "module" }\n' >"$work/repo/package.json"
printf 'node_modules/\n' >"$work/repo/.gitignore"
cp "$root/typescript/scaffold/tsconfig.json" "$work/repo/tsconfig.json"
sed -i 's/"include": \["src", "vitest.config.ts"\]/"include": ["src"]/' "$work/repo/tsconfig.json"
printf '%s' "$good" >"$work/repo/src/index.ts"

check "a repo with no eslint config is told how to get one" 1 "full-lint's install command writes eslint.config.mjs" '' lint-floor
check "and cannot pass the lint gate" 1 'FAIL  lint' '' lint

cp "$root/typescript/scaffold/eslint.config.mjs" "$work/repo/eslint.config.mjs"
check "the scaffold config lints clean" 0 'PASS  lint' '' lint
check "the scaffold config keeps the floor" 0 'every full-lint rule holds' '' lint-floor
printf 'export function bare(value: any) {\n  return value;\n}\n' >"$work/repo/src/bare.ts"
check "the doc rules reach the repo's sources" 1 'jsdoc/require-jsdoc' '' lint
rm "$work/repo/src/bare.ts"

config_with '  { ignores: ["generated/"] },'
printf 'export const x: any = 1\n' >"$work/repo/generated/out.ts"
cp "$work/repo/generated/out.ts" "$work/repo/generated/more.ts"
check "ignoring files needs a reason" 1 'error: linting is off for generated/more.ts and 1 more; ' '' lint-floor
config_with '  { name: "exception: protoc writes them", ignores: ["generated/"] },'
check "with one it passes and warns" 0 'warning: eslint.config.mjs: exception: protoc writes them \(generated/\)' 'error' lint lint-floor
config_with '  { ignores: ["generated/"] },'
echo 'generated/' >>"$work/repo/.gitignore"
check "ignoring what git ignores needs none" 0 'every full-lint rule holds' 'warning' lint lint-floor

config_with '  { rules: { "max-depth": "warn" } },'
check "a rule lowered to a warning fails the floor" 1 'error: max-depth is a warning' '' lint-floor
config_with '  { rules: { "max-depth": ["error", 9] } },'
check "a rule with loosened options fails the floor" 1 'error: max-depth has different options' '' lint-floor
config_with '  { files: ["src/**/*.ts"], rules: { "jsdoc/require-jsdoc": "off" } },'
check "a rule turned off for some files fails the floor" 1 'error: jsdoc/require-jsdoc is off for src/index.ts' '' lint-floor

rm -r "$work/repo/generated"
config_with '  { name: "exception: the parser is one long switch", rules: { "max-depth": "off" } },'
check "a named exception passes with a warning" 0 'warning: eslint.config.mjs: exception: the parser is one long switch \(max-depth\)' 'error' lint lint-floor
config_with '  { name: "exception: the parser is one long switch", rules: { "max-depth": "off" } },
  { rules: { "max-params": "off" } },'
check "an exception does not cover another entry's rule" 1 'error: max-params is off' 'error: max-depth' lint-floor
config_with '  { name: "exception: one long switch", files: ["src/parser.ts"], rules: { "max-depth": "off" } },
  { files: ["src/index.ts"], rules: { "max-depth": "off" } },'
check "nor its own rule for another file" 1 'error: max-depth is off for src/index.ts' '' lint-floor
config_with '  { name: "exception: one long switch", plugins: { own: { rules: { none: { create: () => ({}) } } } }, rules: { "max-depth": "off" } },
  { rules: { "own/none": "error" } },'
check "a later entry can use a plugin that an exception defines" 0 'every full-lint rule holds' '' lint lint-floor
config_with '  { linterOptions: { reportUnusedDisableDirectives: "off" } },'
printf '/* eslint-disable max-depth */\n%s' "$good" >"$work/repo/src/index.ts"
check "a stale eslint-disable fails whatever the repo sets" 1 'Unused eslint-disable directive' '' lint
printf '%s' "$good" >"$work/repo/src/index.ts"
config_with '  { name: "exception:", rules: { "max-depth": "off" } },'
check "an exception needs a reason" 1 'error: max-depth is off' '' lint-floor
config_with '  { rules: { "max-depth": "off" } }, // exception: a comment is not an exception'
check "a comment is not an exception" 1 'error: max-depth is off' '' lint-floor
mkdir "$work/repo/src/nested"
cp "$work/repo/src/index.ts" "$work/repo/src/nested/index.ts"
sed 's|"./node_modules|"../../node_modules|' "$work/repo/eslint.config.mjs" >"$work/repo/src/nested/eslint.config.mjs"
cp "$root/typescript/scaffold/eslint.config.mjs" "$work/repo/eslint.config.mjs"
check "a folder's own config is held to the floor too" 1 '^ *src/nested/eslint.config.mjs: error: max-depth is off for src/nested/' '' lint-floor
rm -r "$work/repo/src/nested"
GITHUB_ACTIONS=true
export GITHUB_ACTIONS
config_with '  { name: "exception: one long switch", rules: { "max-depth": "off" } },'
check "an exception is annotated on GitHub" 0 '^::warning file=eslint.config.mjs::exception: one long switch \(max-depth\)' '' lint-floor
unset GITHUB_ACTIONS
cp "$root/typescript/scaffold/eslint.config.mjs" "$work/repo/eslint.config.mjs"

check "the fixture type-checks" 0 'PASS  types' '' types
printf 'export const first = (items: string[]): string => items[0];\n' >"$work/repo/src/loose.ts"
check "a strict flag fails the type gate" 1 'TS2322' '' types
sed -i 's/"noUncheckedIndexedAccess": true/"noUncheckedIndexedAccess": false/' "$work/repo/tsconfig.json"
check "turning the flag off in tsconfig.json does not lower the floor" 1 'TS2322' '' types
rm "$work/repo/src/loose.ts"

check "a repo without vitest is told how to add it" 1 'npm install --save-dev --save-exact vitest' '' coverage
# shellcheck disable=SC2016 # the stand-in expands its own arguments
printf '#!/usr/bin/env bash\necho "vitest args: $*"\n' >"$work/repo/node_modules/.bin/vitest"
chmod +x "$work/repo/node_modules/.bin/vitest"
check "the coverage floor is on the command line" 0 'vitest args: run .*--coverage.thresholds.lines=95 --coverage.thresholds.functions=95 --coverage.thresholds.branches=95 --coverage.thresholds.statements=95' '' coverage

check "a repo with no lockfile fails the lockfile gate" 1 'no package-lock.json' '' lockfile

# U+200D joins two emoji into one; anywhere else a reader cannot see it.
printf '// \xf0\x9f\x91\xa9\xe2\x80\x8d\xf0\x9f\x92\xbb and \xe2\x9d\xa4\xef\xb8\x8f\xe2\x80\x8d\xf0\x9f\x94\xa5\n' >"$work/repo/src/joined.ts"
check "a joined emoji passes bidi-hygiene" 0 'PASS  bidi-hygiene' '' bidi-hygiene
printf 'export const user\xe2\x80\x8dName = 1;\n' >"$work/repo/src/joined.ts"
check "a joiner inside a name does not" 1 'src/joined.ts:1:' '' bidi-hygiene
git -C "$work/repo" add src/joined.ts
rm "$work/repo/src/joined.ts"
check "a deleted file that is still tracked is not searched" 0 'PASS  bidi-hygiene' '' bidi-hygiene

printf '{ "name": "fixture", "version": "0.0.0", "type": "module", "devDependencies": { "globals": "16.0.0" } }\n' >"$work/repo/package.json"
{ echo 'import globals from "globals";' && cat "$root/typescript/scaffold/eslint.config.mjs"; } >"$work/repo/eslint.config.mjs"
check "a dependency only eslint.config.mjs imports is in use" 0 'PASS  unused' '' unused

cp "$root/typescript/scaffold/eslint.config.mjs" "$work/repo/eslint.config.mjs"
printf '{ "name": "fixture", "version": "0.0.0", "type": "module" }\n' >"$work/repo/package.json"
printf 'import "./index.js";\n' >"$work/repo/src/index.spec.ts"
check "a spec file may import the entry point" 0 'PASS  dependency-graph' '' dependency-graph
rm "$work/repo/src/index.spec.ts"
printf 'export const dead = 1;\n' >"$work/repo/src/dead.tsx"
check "a dead .tsx file is found" 1 'src/dead.tsx' '' unused
rm "$work/repo/src/dead.tsx"

printf '\n/**\n * Runs every job.\n * @param jobs - What to run, in order.\n */\nexport function runAll(jobs: readonly (() => void)[]): void {\n  jobs.forEach((job) => job());\n}\n' >>"$work/repo/src/index.ts"
(cd "$work/repo" && XDG_CACHE_HOME="$work/cache" "$root/bin/full-lint" typescript fix >/dev/null 2>&1)
check "one fix leaves both lint and format clean" 0 'all gates pass' '' lint format
printf '%s' "$good" >"$work/repo/src/index.ts"

# A checkout's path is not the repo's to choose.
mkdir "$work/coverage"
mv "$work/repo" "$work/coverage/repo"
repo="$work/coverage/repo"
echo 'export  const two=2' >>"$repo/src/index.ts"
check "a checkout under a folder named coverage is still formatted" 1 'src/index.ts' '' format
mv "$work/coverage/repo" "$work/repo"
repo="$work/repo"

rm "$root/typescript/node_modules"
mkdir "$root/typescript/node_modules"
check "a real directory where the toolchain link belongs is an error" 1 'typescript/node_modules has to be a link' '' types
rmdir "$root/typescript/node_modules"

if [[ "$failures" -gt 0 ]]; then
	echo "$failures typescript gate test(s) failed"
	exit 1
fi
echo "all typescript gate tests pass"
