#!/usr/bin/env bash
# Build the coverage-specific runner from the published CLI crate and its lock.
set -euo pipefail
version=0.2.129
checksum=5fd044ed178958a277eeaf21f3d384287b0f4428d38c019141df01da9c03168c
patch_file=$(cd "$(dirname "$0")" && pwd)/wasm-coverage-runner.patch
patch_hash=$(shasum -a 256 <"$patch_file")
cache="${XDG_CACHE_HOME:-$HOME/.cache}/full-lint/wasm-runner/$version-${patch_hash%% *}"
runner="$cache/full-lint-wasm-test-runner"
if [[ ! -x $runner ]]; then
	mkdir -p "$cache"
	work=$(mktemp -d "$cache/build.XXXXXX")
	trap 'rm -rf "$work"' EXIT
	crate="wasm-bindgen-cli-$version.crate"
	archive="${CARGO_HOME:-$HOME/.cargo}/registry/cache/index.crates.io-1949cf8c6b5b557f/$crate"
	if [[ ! -f $archive ]]; then
		archive="$work/$crate"
		curl --connect-timeout 10 --max-time 300 -fsSL "https://static.crates.io/crates/wasm-bindgen-cli/$crate" -o "$archive"
	fi
	actual=$(shasum -a 256 <"$archive")
	[[ ${actual%% *} == "$checksum" ]] || {
		echo "Checksum mismatch for $crate" >&2
		exit 1
	}
	tar xf "$archive" -C "$work"
	source_dir="$work/wasm-bindgen-cli-$version"
	patch -s -d "$source_dir" -p1 <"$patch_file" >&2
	(cd "$source_dir" && cargo +1.98.0 build --locked --release --bin wasm-bindgen-test-runner --target-dir "$work/target") >&2
	mv -f "$work/target/release/wasm-bindgen-test-runner" "$runner"
fi
printf '%s\n' "$cache"
