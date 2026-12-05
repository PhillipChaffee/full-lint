#!/usr/bin/env bash
# Check the real browser's measured denominators and distinguish infrastructure failures.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
manifest="$root/tests/fixtures/wasm-coverage/Cargo.toml"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
gate() {
	"$root/rust/wasm-coverage.sh" "$manifest" wasm-coverage-proof "$@"
}
if gate >"$work/red" 2>&1; then exit 1; fi
grep -Fx 'lines: 7/8' "$work/red"
grep -Fx 'regions: 7/8' "$work/red"
grep -Fx 'branches: 1/2' "$work/red"
mkdir "$work/coverage with spaces"
TMPDIR="$work/coverage with spaces" gate complete >"$work/green" 2>&1 || {
	cat "$work/green"
	exit 1
}
grep -Fx 'lines: 8/8' "$work/green"
grep -Fx 'regions: 8/8' "$work/green"
grep -Fx 'functions: 2/2' "$work/green"
grep -Fx 'branches: 2/2' "$work/green"
for binary in wasm negative; do
	grep -E "Validated browser profile for .*/${binary}-[[:xdigit:]]+\.wasm$" "$work/green"
done
if gate invalid-profile >"$work/invalid" 2>&1; then exit 1; fi
grep -F 'invalid browser profile' "$work/invalid"
grep -E 'running .*/negative-[[:xdigit:]]+\.wasm' "$work/invalid"
for fault in empty-text-profile empty-raw-profile; do
	if gate "$fault" >"$work/$fault" 2>&1; then exit 1; fi
	grep -E 'running .*/negative-[[:xdigit:]]+\.wasm' "$work/$fault"
done
grep -F 'expected wasm32 raw instrumentation data' "$work/empty-text-profile"
grep -F 'expected positive Total functions' "$work/empty-raw-profile"
if WASM_BINDGEN_TEST_TIMEOUT=5 gate missing-profile >"$work/missing" 2>&1; then exit 1; fi
grep -F 'browser profile was not acknowledged before teardown' "$work/missing"
grep -E 'running .*/negative-[[:xdigit:]]+\.wasm' "$work/missing"
if CHROMEDRIVER="$work/nonexistent-driver" gate complete >"$work/broken" 2>&1; then exit 1; fi
grep -F 'nonexistent-driver' "$work/broken"
gate complete,no-default-proof disabled >"$work/no-default" 2>&1 || {
	cat "$work/no-default"
	exit 1
}
grep -Fx 'branches: 2/2' "$work/no-default"
