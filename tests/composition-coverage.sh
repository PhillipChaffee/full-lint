#!/usr/bin/env bash
# Run the real coverage and mutation programs on a non-root crate.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cp -R "$root/tests/fixtures/rust-browser-typescript/." "$work/"
cp "$root/rust/rust-toolchain.toml" "$work/"
cd "$work"
git init -q
cargo generate-lockfile --offline
child=crates/child/src/lib.rs
sed '/^#\[cfg(test)\]/,$d' "$root/tests/fixtures/rust-browser-typescript/$child" >"$child"
gate() {
	"$root/bin/full-lint" rust "$@"
}
if gate coverage --serial >result 2>&1; then exit 1; fi
grep -F 'FAIL  coverage' result
grep -F 'crates/child/src/lib.rs' target/lcov.info
grep -x 'FNF:1' target/lcov.info
grep -x 'FNH:0' target/lcov.info
cp "$root/tests/fixtures/rust-browser-typescript/$child" "$child"
gate coverage --serial
gate mutation
python3 -c 'import json; s = json.load(open("target/mutants.out/outcomes.json")); assert s["caught"] > 0 and s["caught"] == s["total_mutants"]'
MUTATION_PACKAGE=composition-child MUTATION_TEST_PACKAGE=composition-child gate mutation
if MUTATION_PACKAGE=no-such-package gate mutation >result 2>&1; then exit 1; fi
grep -Ei 'no.such.package|no packages' result
sed 's/successor(0), 1/successor(0), 2/' "$root/tests/fixtures/rust-browser-typescript/$child" >"$child"
if gate mutation >result 2>&1; then exit 1; fi
grep -E 'cargo mutants failed with exit [1-9][0-9]*' result
