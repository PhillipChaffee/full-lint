#!/usr/bin/env bash
# Sets up a new repo the documented way and proves two things about it: every
# gate passes on it as installed, and every gate fails once the defect it
# exists for is seeded, printing that defect. A gate with no defect below
# fails the test, so a new gate cannot arrive unproven.
#
# Needs the network and the pinned tools (`./gates tools`).
# Usage: tests/gates-can-fail.sh <rust|typescript>
# shellcheck disable=SC2016 # the seeded sources and patterns hold backticks
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
lang=${1:?usage: tests/gates-can-fail.sh <rust|typescript>}
work="$(mktemp -d)"
trap 'cd "$root" && rm -rf "$work"' EXIT
export FULL_LINT_DIR="$root" npm_config_update_notifier=false
export root lang work

commit() {
	git add -A && git -c user.name=Test -c user.email=test@example.org -c commit.gpgsign=false commit -qm "$1"
}

# The new repo, by the steps of rust/init-rust-repo and
# typescript/init-typescript-repo.
new_rust() {
	cargo init -q --lib --name fresh . 2>/dev/null
	cat >Cargo.toml <<'TOML'
[package]
name = "fresh"
version = "0.1.0"
edition = "2024"
description = "A counter to try the gates on"
license = "MIT"
repository = "https://github.com/example/fresh"
readme = "README.md"
keywords = ["counter"]
categories = ["development-tools"]

[dependencies]
TOML
	cat >src/lib.rs <<'RUST'
//! A counter to try the gates on.

/// Returns the count after one more item arrives.
#[must_use]
pub const fn next(count: u32) -> u32 {
    count.saturating_add(1)
}

#[cfg(test)]
mod tests;
RUST
	cat >src/tests.rs <<'RUST'
use super::next;

#[test]
fn counts_up() {
    assert_eq!(next(1), 2);
}
RUST
	cargo generate-lockfile -q && "$root/install.sh" rust --github --gitlab
}
new_typescript() {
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
			vitest@5.1.2 @vitest/coverage-v8@5.1.2 typescript@7.1.2
}

# add_crate <dependency line>, in Cargo.toml and the lock.
add_crate() {
	sed -i "s|^\[dependencies\]|&\n$1|" Cargo.toml && cargo generate-lockfile -q
}

add_npm() {
	npm install --package-lock-only --ignore-scripts --silent --no-audit --no-fund "$1"
}

# Each defect sets `reason`, a pattern the failing gate has to print. Empty
# means the gate's tool prints none; `evidence` then has to hold instead.
defect_rust() {
	case $1 in
	format)
		echo 'fn  spaced( ){}' >>src/lib.rs
		reason='Diff in'
		;;
	lint)
		printf '\n/// Opens it.\n#[must_use]\npub fn open(held: Option<u32>) -> u32 {\n    held.unwrap()\n}\n' >>src/lib.rs
		reason='used `unwrap\(\)`'
		;;
	lint/blanket-allow)
		# It would silence the lint that asks an allow for its reason too.
		sed -i '1a #![allow(warnings)]' src/lib.rs
		reason='`allow` attribute without specifying a reason'
		;;
	doc)
		printf '\n/// See [`Missing`].\npub const TWO: u32 = 2;\n' >>src/lib.rs
		reason='unresolved link to `Missing`'
		;;
	tests)
		sed -i 's/next(1), 2/next(1), 3/' src/tests.rs
		reason='assertion `left == right` failed'
		;;
	coverage)
		printf '\n/// Never tested.\n#[must_use]\npub const fn two() -> u32 {\n    2\n}\n' >>src/lib.rs
		evidence="grep -qx FNH:1 target/lcov.info && grep -qx FNF:2 target/lcov.info"
		;;
	cognitive)
		printf 'fn deep(n: u32) { %s work(); %s }\n' "$(printf 'if n > 1 { %.0s' 1 2 3 4 5 6)" "$(printf '} %.0s' 1 2 3 4 5 6)" >>src/lib.rs
		reason='deep'
		;;
	file-length)
		seq -f 'const C%g: u32 = 1;' 1001 >>src/lib.rs
		reason='src/lib\.rs'
		;;
	advisories | deny-advisories)
		add_crate 'smallvec = "=1.6.0"'
		reason='RUSTSEC-2021-0003|GHSA-43w2-9j62-hq99'
		;;
	license-check | deny-licenses)
		add_crate 'buffered-reader = "=1.3.1"'
		reason='buffered-reader'
		;;
	deny-bans)
		add_crate 'openssl = "0.10"'
		reason='openssl'
		;;
	deny-sources)
		add_crate 'itoa = { git = "https://github.com/dtolnay/itoa", tag = "1.0.11" }'
		reason='source-not-allowed'
		;;
	unused-deps)
		add_crate 'smallvec = "1"'
		reason='smallvec'
		;;
	todo-policy)
		echo '// TODO: finish' >>src/lib.rs
		reason='TODO: finish'
		;;
	workspace-manifests)
		sed -i 's/^version = "0.1.0"/version = "0.2.0"/' Cargo.toml
		reason='lock ?file'
		;;
	sync-check)
		sed -i '/^unwrap_used/d' Cargo.toml
		reason='unwrap_used'
		;;
	*) defect_shared "$1" ;;
	esac
}
defect_typescript() {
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
	workflow-lint/yaml)
		printf 'on: push\njobs:\n  a:\n    runs-on: no-such-runner\n    steps:\n      - run: echo ok\n' >.github/workflows/label.yaml
		reason='no-such-runner'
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
defect_shared() {
	local n
	case $1 in
	spell-check)
		# Split, or full-lint's own spell check would read them here.
		printf 'We rec%s it.\n' ieve >>README.md
		reason='rec''ieve'
		;;
	markdown-lint)
		echo '#no space' >>README.md
		reason='MD018'
		;;
	link-check)
		echo '[gone](gone.md)' >>README.md
		reason='gone\.md'
		;;
	secret-scan)
		# Made here, so this file holds no token of its own.
		echo "token = \"ghp_$(openssl rand -hex 18)\"" >notes.txt
		commit "Add a token"
		reason='leaks found'
		;;
	duplication)
		for n in $(seq 12); do echo "export const f$n = (x) => x * $n + (x % 7) - $((n * 3));"; done | tee copy-a.js >copy-b.js
		reason='copy-[ab]\.js'
		;;
	shell-lint)
		printf '#!/bin/sh\necho $1\n' >run.sh
		git add run.sh
		reason='SC2086'
		;;
	shell-format)
		printf '#!/bin/sh\nif true;then echo ok;fi\n' >run.sh
		git add run.sh
		reason='run\.sh'
		;;
	workflow-yaml-lint)
		printf 'on: push\non: push\n' >.github/workflows/twice.yml
		reason='duplication of key'
		;;
	workflow-lint)
		printf 'on: push\njobs:\n  a:\n    runs-on: no-such-runner\n    steps:\n      - run: echo ok\n' >.github/workflows/label.yml
		reason='no-such-runner'
		;;
	*) return 1 ;;
	esac
}

# prove <gate>[/<another way past it>]
prove() {
	local gate=${1%%/*} reason='' evidence='' out rc
	cp -R "$work/fresh" "$work/${1//\//-}" && cd "$work/${1//\//-}" || return 1
	if ! "defect_$lang" "$1"; then
		echo "FAIL  $1 has no defect in tests/gates-can-fail.sh"
		return 1
	fi
	if git diff --quiet Bootstrapped && [[ -z "$(git status --porcelain)" ]]; then
		echo "FAIL  $1: seeding its defect changed nothing"
		return 1
	fi
	out="$(./gates "$gate" 2>&1)"
	rc=$?
	if [[ "$rc" -ne 0 ]] && grep -qE "^FAIL +$gate\$" <<<"$out" && grep -qE -- "$reason" <<<"$out" && eval "${evidence:-true}"; then
		echo "PASS  $1 fails on its defect"
		return 0
	fi
	echo "FAIL  $1: exit $rc with its defect seeded, want a failure that prints /$reason/ $evidence"
	printf '%s\n' "$out" | sed 's/^/      /'
	return 1
}
export -f commit add_crate add_npm defect_rust defect_typescript defect_shared prove

mkdir "$work/fresh" && cd "$work/fresh" || exit 1
if ! "new_$lang" >"$work/new.log" 2>&1; then
	echo "FAIL  the new repo installs"
	sed 's/^/      /' "$work/new.log"
	exit 1
fi
printf '# fresh\n\nA counter to try the gates on.\n' >README.md
commit Bootstrap && git tag Bootstrapped
if ! ./gates >"$work/fresh.log" 2>&1; then
	echo "FAIL  every gate passes on a new repo"
	sed 's/^/      /' "$work/fresh.log"
	exit 1
fi
echo "PASS  every gate passes on a new repo"

# Ways past a gate that its own defect does not cover.
bypasses=(lint/blanket-allow)
if [[ "$lang" == typescript ]]; then
	bypasses=(types/one-strict-flag types/no-check types/no-files lint/warnings dependency-graph/alias workflow-lint/yaml)
fi
if { ./gates list | awk '$1 == "code" || $1 == "hygiene" { print $2 }' && printf '%s\n' "${bypasses[@]}"; } | xargs -P "$(nproc)" -I{} bash -c 'prove {}'; then
	echo "every $lang gate passes on a new repo and fails on its defect"
else
	echo "some $lang gates are unproven"
	exit 1
fi
