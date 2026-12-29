#!/usr/bin/env bash
# Verify that the manifest gate rejects stale locks and ungoverned workspace members.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fixture="$root/tests/fixtures/rust-browser-typescript"
cp -R "$fixture/." "$work/"
cd "$work"
git init -q
cargo generate-lockfile --offline
cp Cargo.lock original.lock
gate() {
	"$root/bin/full-lint" rust workspace-manifests --serial
}
gate
sed 's/0.1.0/0.2.0/' "$fixture/crates/child/Cargo.toml" >crates/child/Cargo.toml
if gate >result 2>&1; then exit 1; fi
grep -Ei 'lock file|lockfile' result
cmp Cargo.lock original.lock
sed '/^\[lints\]/,$d' "$fixture/crates/child/Cargo.toml" >crates/child/Cargo.toml
if gate >result 2>&1; then exit 1; fi
grep -F 'must inherit workspace lints' result
cp "$fixture/crates/child/Cargo.toml" crates/child/Cargo.toml
echo 'pub fn undocumented() {}' >>crates/child/src/lib.rs
if cargo check --workspace --locked >result 2>&1; then exit 1; fi
grep -F 'missing documentation for a function' result
