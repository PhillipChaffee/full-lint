# Rust for tests/gates-can-fail.sh, which sources this file: a new repo by the
# steps of rust/init-rust-repo, and a defect for each gate only this language has.
# shellcheck shell=bash
# shellcheck disable=SC2016 # the seeded sources and patterns hold backticks
# shellcheck disable=SC2034,SC2154 # reason, evidence, bypasses and root are the test's

new_repo() {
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

# add_crate <dependency line>, in Cargo.toml and the lock.
add_crate() {
	sed -i "s|^\[dependencies\]|&\n$1|" Cargo.toml && cargo generate-lockfile -q
}

# Ways past a gate that its own defect does not cover.
bypasses=(lint/blanket-allow)

defect() {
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
export -f add_crate
