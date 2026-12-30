# TypeScript for tests/gates-can-fail.sh, which sources this file: a new repo by the
# steps of typescript/init-typescript-repo, and a defect for each gate only this language has.
# shellcheck shell=bash
# shellcheck disable=SC2016 # the seeded sources and patterns hold backticks
# shellcheck disable=SC2034,SC2154 # reason, evidence, bypasses and root are the test's

new_repo() {
	git init -q
	printf '{\n  "name": "fresh",\n  "version": "0.0.0",\n  "type": "module"\n}\n' >package.json
	printf 'node_modules/\ncoverage/\n' >.gitignore
	mkdir src
	cat >src/index.ts <<'TS'
/**
 * Counts the items held after one more arrives.
 * @param count - How many items the caller already holds.
 * @returns The new total, for the next call.
 */
export function next(count: number): number {
  return count + 1;
}
TS
	cat >src/index.test.ts <<'TS'
import { expect, test } from "vitest";

import { next } from "./index.js";

test("counts up", () => {
  expect(next(1)).toBe(2);
});
TS
	# Exact versions, so a new major release cannot turn this test red.
	"$root/install.sh" typescript --github --gitlab &&
		npm install --silent --no-audit --no-fund --save-dev --save-exact \
			vitest@5.1.2 @vitest/coverage-v8@5.1.2 typescript@6.0.3
}

add_npm() {
	npm install --package-lock-only --ignore-scripts --silent --no-audit --no-fund "$1"
}

# Ways past a gate that its own defect does not cover.
bypasses=(types/one-strict-flag types/no-check types/no-files lint/warnings dependency-graph/alias)

defect() {
	case $1 in
	format)
		echo 'export  const two=2' >>src/index.ts
		reason='src/index\.ts'
		;;
	types)
		echo 'export const two: number = "2";' >>src/index.ts
		reason='TS2322'
		;;
	lint)
		echo 'export const same = (value: any) => value;' >>src/index.ts
		reason='no-explicit-any'
		;;
	lint-floor)
		sed -i 's/\.\.\.fullLint/&, { rules: { "max-depth": "off" } }/' eslint.config.mjs
		reason='max-depth is off'
		;;
	types/one-strict-flag)
		# `strict` stays on, so only the flag itself can restore the check.
		sed -i 's/"strict": true,/&\n    "noImplicitAny": false,/' tsconfig.json
		sed -i 's/count: number)/count)/; s/count + 1/Number(count) + 1/' src/index.ts
		reason='TS7006'
		;;
	types/no-check)
		sed -i 's/"strict": true,/&\n    "noCheck": true,/' tsconfig.json
		echo 'export const two: number = "2";' >>src/index.ts
		reason='TS2322'
		;;
	types/no-files)
		# The shape Vite's templates ship: the root file checks nothing itself.
		mv tsconfig.json tsconfig.app.json
		printf '{\n  "files": [],\n  "references": [{ "path": "./tsconfig.app.json" }]\n}\n' >tsconfig.json
		reason='checks none of the TypeScript files'
		;;
	lint/warnings)
		# eslint-plugin-only-warn's effect, by a rule the repo adds itself.
		sed -i 's/\.\.\.fullLint/&, { rules: { "func-style": ["warn", "expression"] } }/' eslint.config.mjs
		reason='too many warnings'
		;;
	dependency-graph/alias)
		sed -i 's/"strict": true,/&\n    "paths": { "~\/*": [".\/src\/*"] },/' tsconfig.json
		echo 'import "~/b.js";' >src/a.ts
		echo 'import "~/a.js";' >src/b.ts
		reason='no-circular'
		;;
	coverage)
		echo 'export const two = (): number => 2;' >>src/index.ts
		reason='does not meet'
		;;
	unused)
		echo 'export const dead = 1;' >src/dead.ts
		reason='src/dead\.ts'
		;;
	lockfile)
		sed -i '0,/registry\.npmjs\.org/s//registry.example.org/' package-lock.json
		reason='registry\.example\.org'
		;;
	dependency-graph)
		echo 'import "./b.js";' >src/a.ts
		echo 'import "./a.js";' >src/b.ts
		reason='no-circular'
		;;
	advisories)
		add_npm lodash@4.17.15
		reason='lodash'
		;;
	license-check)
		add_npm ffmpeg-static@5.2.0
		reason='GPL'
		;;
	bidi-hygiene)
		printf '// access \xe2\x80\xae level\n' >>src/index.ts
		reason='src/index\.ts:'
		;;
	sync-check)
		echo '# local edit' >>gates
		reason='gates'
		;;
	*) defect_shared "$1" ;;
	esac
}
export -f add_npm
