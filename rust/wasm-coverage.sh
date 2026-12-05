#!/usr/bin/env bash
# Measure a Rust package's WebAssembly tests using its locked dependencies.
set -euo pipefail
nightly='nightly-2026-06-01'
manifest=${1:?missing Cargo manifest}
package=${2:?missing package name}
features=()
if [[ -n ${3:-} ]]; then features=(--features "$3"); fi
case ${4:-enabled} in
enabled) ;;
disabled) features+=(--no-default-features) ;;
*)
	echo "Invalid default feature selection" >&2
	exit 2
	;;
esac
[[ $(cargo llvm-cov --version) == 'cargo-llvm-cov 0.9.0' ]]
[[ $(wasm-bindgen-test-runner --version) == 'wasm-bindgen-test-runner 0.2.129' ]]
sysroot=$(rustc "+$nightly" --print sysroot)
host=$(rustc "+$nightly" -vV | sed -n 's/^host: //p')
export AR_wasm32_unknown_unknown="$sysroot/lib/rustlib/$host/bin/llvm-ar"
export CARGO_TARGET_WASM32_UNKNOWN_UNKNOWN_RUNNER=wasm-bindgen-test-runner
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
runtime=$(python3 "$(dirname "$0")/wasm-profiler.py" "$nightly" "$manifest" "$work/profiler")
# Cargo's encoded flags preserve the archive path, including spaces, as one
# linker argument. The explicit cross target limits them to Wasm compilation.
printf -v CARGO_ENCODED_RUSTFLAGS '%s\x1f' -Cinstrument-coverage -Zno-profiler-runtime \
	-Clink-args=--no-gc-sections --cfg=wasm_bindgen_unstable_test_coverage "-Clink-arg=$runtime"
export CARGO_ENCODED_RUSTFLAGS=${CARGO_ENCODED_RUSTFLAGS%$'\x1f'}
export CARGO_LLVM_COV_TARGET_DIR="$work/target"
cargo "+$nightly" llvm-cov test --locked --manifest-path "$manifest" --package "$package" \
	--target wasm32-unknown-unknown --tests --branch --json --summary-only \
	--output-path "$work/coverage.json" ${features[@]+"${features[@]}"}
python3 - "$work/coverage.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as report:
    data = json.load(report)["data"]
if len(data) != 1 or not data[0]["files"]:
    sys.exit("Missing Wasm source coverage")
failed = False
for metric in ("lines", "regions", "functions", "branches"):
    counts = data[0]["totals"][metric]
    covered, total = counts["covered"], counts["count"]
    print(f"{metric}: {covered}/{total}")
    if total == 0:
        failed |= metric != "branches"
    else:
        failed |= covered * 100 < total * 95
sys.exit(int(failed))
PY
