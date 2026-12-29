#!/usr/bin/env bash
# Self-test for typescript/gates.sh through the real entry point
# (bin/full-lint typescript <gate>), with the real toolchain: it installs
# typescript/package-lock.json into a private cache (network, about half a
# minute cold) and runs the lint, lint-floor and types gates against a
# fixture repo. vitest is a stand-in that prints its arguments.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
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
	out="$(cd "$work/repo" && XDG_CACHE_HOME="$work/cache" "$root/bin/full-lint" typescript "$@" --serial 2>&1)"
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

# The command-line floor is a second list of the scaffold's strict flags.
want="$(grep -oE '^\s*"[A-Za-z]+": true' "$root/typescript/scaffold/tsconfig.json" | grep -oE '[A-Za-z]+' | grep -vE '^(true|skipLibCheck)$' | sort | tr '\n' ' ')"
have="$(grep -E '^ts_floor=' "$root/typescript/gates.sh" | grep -oE -- '--[A-Za-z]+' | sed 's/^--//' | sort | tr '\n' ' ')"
if [[ -n "$want" && "$want" == "$have" ]]; then
	echo "PASS  ts_floor names every strict flag of the scaffold tsconfig"
else
	fail "ts_floor differs from scaffold/tsconfig.json: scaffold [$want] floor [$have]"
fi

# A link from an earlier run would point at another cache; the test owns it.
rm -f "$root/typescript/node_modules"

# A CI hygiene job runs neither `npm ci` nor `./gates tools code`.
mkdir "$work/repo"
git -C "$work/repo" init -q
check "a hygiene gate needs no toolchain and no node_modules" 0 'PASS  bidi-hygiene' '' bidi-hygiene
echo '{}' >"$work/repo/.prettierrc"
check "a prettier config is reported" 0 "^override: .prettierrc \(read beside full-lint's config\)\$" '' list
rm "$work/repo/.prettierrc"
echo '{ "name": "fixture", "knip": {} }' >"$work/repo/package.json"
check "knip settings in package.json are reported" 0 '^override: package.json \(its "knip" key' '' list
rm "$work/repo/package.json"
check "a code gate without the toolchain says how to install it" 1 'toolchain is not installed; run ./gates tools' '' types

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

check "with no eslint config the lint gate runs full-lint's" 0 'PASS  lint' '' lint
check "with no eslint config lint-floor has nothing to judge" 0 'no eslint config here' '' lint-floor
printf 'export function bare(value: any) {\n  return value;\n}\n' >"$work/repo/src/bare.ts"
check "full-lint's rules reach the repo's sources" 1 'no-explicit-any' '' lint
check "the doc rules reach them too" 1 'jsdoc/require-jsdoc' '' lint
rm "$work/repo/src/bare.ts"

cp "$root/typescript/scaffold/eslint.config.mjs" "$work/repo/eslint.config.mjs"
check "the scaffold config lints clean" 0 'PASS  lint' '' lint
check "the scaffold config keeps the floor" 0 'keeps every full-lint rule' '' lint-floor

config_with '  { ignores: ["generated/"] },'
printf 'export const x: any = 1\n' >"$work/repo/generated/out.ts"
check "an added ignore is the repo's call" 0 'keeps every full-lint rule' '' lint-floor

config_with '  { rules: { "max-depth": "off" } },'
check "a rule turned off fails the floor" 1 'error: max-depth is off for ' '' lint-floor
config_with '  { rules: { "max-depth": "warn" } },'
check "a rule lowered to a warning fails the floor" 1 'error: max-depth is a warning' '' lint-floor
config_with '  { rules: { "max-depth": ["error", 9] } },'
check "a rule with loosened options fails the floor" 1 'error: max-depth has different options' '' lint-floor
config_with '  { files: ["src/**/*.ts"], rules: { "jsdoc/require-jsdoc": "off" } },'
check "a rule turned off for some files fails the floor" 1 'error: jsdoc/require-jsdoc is off for src/index.ts' '' lint-floor

config_with '  { rules: { "max-depth": "off" } }, // exception: the parser is one long switch'
check "a marked rule passes with a warning" 0 'warning: eslint.config.mjs:5: exception: max-depth is off \(the parser is one long switch\)' 'error:' lint-floor
config_with '  {
    rules: {
      // exception: the parser is one long switch
      "max-depth": "off",
    },
  },'
check "the marker may sit on a comment line above" 0 'warning: eslint.config.mjs:8: exception: max-depth is off' 'error:' lint-floor
config_with '  {
    rules: {
      "max-depth": "off", // exception: the parser is one long switch
      "max-params": "off",
    },
  },'
check "a marker does not cover the next rule" 1 'error: max-params is off' 'error: max-depth' lint-floor
config_with '  { ignores: ["generated/"] },
  { rules: { "max-depth": "off" } }, // Exception: the parser is one long switch'
check "the documented exception passes the lint gate too" 0 'warning: eslint.config.mjs:6: exception: max-depth is off' 'error' lint lint-floor

config_with '  { rules: { "max-depth": "off" } }, // exception:'
check "a marker needs a reason" 1 'error: max-depth is off' '' lint-floor
GITHUB_ACTIONS=true
export GITHUB_ACTIONS
config_with '  { rules: { "max-depth": "off" } }, // exception: one long switch'
check "a marked rule is annotated on GitHub" 0 '^::warning file=eslint.config.mjs,line=5::exception: max-depth is off' '' lint-floor
unset GITHUB_ACTIONS
cp "$root/typescript/scaffold/eslint.config.mjs" "$work/repo/eslint.config.mjs"

check "the fixture type-checks" 0 'PASS  types' '' types
mkdir -p "$work/repo/packages/a"
printf '%s' "$good" >"$work/repo/packages/a/café.ts"
echo 'export declare const one: number;' >"$work/repo/src/index.d.ts"
check "a file tsconfig.json leaves out is a warning" 0 '^warning: tsconfig.json leaves TypeScript files unchecked: generated/out.ts, packages/a/café.ts$' '' types
sed -i 's/"include": \["src"\]/"include": ["src", "packages", "generated"]/' "$work/repo/tsconfig.json"
check "no warning when every file is checked" 0 'PASS  types' 'unchecked' types
sed -i 's/"include": \["src", "packages", "generated"\]/"include": ["src"]/' "$work/repo/tsconfig.json"
rm -r "$work/repo/packages" "$work/repo/src/index.d.ts"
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

check "clean sources pass bidi-hygiene" 0 'PASS  bidi-hygiene' '' bidi-hygiene
printf '// access \xe2\x80\xae level\n' >"$work/repo/src/spoof.ts"
check "a bidi override fails bidi-hygiene" 1 'src/spoof.ts:1:' '' bidi-hygiene
rm "$work/repo/src/spoof.ts"

rm -f "$root/typescript/node_modules"
if [[ "$failures" -gt 0 ]]; then
	echo "$failures typescript gate test(s) failed"
	exit 1
fi
echo "all typescript gate tests pass"
