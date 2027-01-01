# The Rust gate set, registered once for ./gates, the reusable GitHub
# workflow and the GitLab entry point.
# shellcheck shell=bash

# No global RUSTFLAGS="-D warnings": clippy's `-- -D warnings` already denies
# every rustc warning in the workspace's own targets, and RUSTFLAGS would also
# reach [patch] path crates, whose lints cargo does not cap (a vendored fork's
# warnings then fail the build).

# Run once before any gate starts. On a fresh machine every parallel cargo
# gate would start rustup's install of the pinned toolchain into the same
# download dir, and the installs collide ("could not rename 'downloaded'
# file"). With no argument, rustup 1.28+ installs what rust-toolchain.toml
# names.
lang_init_check() {
	if [[ ! -f Cargo.toml ]]; then
		echo "init: no Cargo.toml in $PWD; run cargo init first" >&2
		return 1
	fi
}

lang_drift_check() {
	python3 "$FULL_LINT_ROOT/rust/lint-table.py" &&
		python3 "$FULL_LINT_ROOT/rust/workspace-manifests.py" --inheritance-only
}

prepare_gates() {
	if [[ -f rust-toolchain.toml ]] && command -v rustup >/dev/null; then
		rustup toolchain install
	fi
}

# clippy reads clippy.toml from CLIPPY_CONF_DIR; pointing it at the bundled
# copy only when the repo has none keeps a local clippy.toml in charge.
if [[ ! -f clippy.toml && ! -f .clippy.toml ]]; then
	export CLIPPY_CONF_DIR="$FULL_LINT_ROOT/rust"
fi

config_add .typos.toml rust/.typos.toml
config_add deny.toml rust/deny.toml
config_add clippy.toml rust/clippy.toml
# cargo reads .cargo/config.toml in every gate; its flags can silence rustc.
# A rust-toolchain file wins over the managed rust-toolchain.toml.
config_beside+=(rustfmt.toml .rustfmt.toml .cargo/config.toml .cargo/config .cargo/mutants.toml deny.exceptions.toml rust-toolchain)
config_add .clippy.toml rust/clippy.toml

managed block Cargo.toml rust/Cargo.toml.example
managed file rust-toolchain.toml rust/rust-toolchain.toml

# vendor/ holds third-party sources (`cargo vendor` output, patched forks)
# that this repo reviews against upstream, not against these gates. Every
# gate that walks the tree skips it, as the file-length gate always has.
# shellcheck disable=SC2034 # read by lib/hygiene.sh's dependency scans
osv_excludes=(vendor)

# The Rust files the source gates read: tracked or untracked, .gitignore
# honored, vendor/ skipped at any depth.
rust_sources() {
	git ls-files --cached --others --exclude-standard -- '*.rs' ':(exclude,glob)**/vendor/**'
}

# shellcheck disable=SC2034 # read by bin/full-lint's `tools` command
code_tools=(cargo-llvm-cov arborist)
# shellcheck disable=SC2034
hygiene_tools+=(cargo-deny cargo-shear)
# shellcheck disable=SC2034
mutation_tools=(cargo-mutants)

# Single quotes are deliberate: each command is evaluated when its gate runs.
# shellcheck disable=SC2016
{
	gate code format 'cargo fmt --all -- --check'
	# Named on its own because `#![allow(warnings)]` switches off what is only
	# a warning, the lint that asks it for a reason included. Not forbidden:
	# clap's derive expands to an allow of its own.
	gate code lint 'cargo clippy --locked --workspace --all-targets -- -D warnings -D clippy::allow_attributes_without_reason'
	# The doc-quality lints are rustdoc's and fire under no other gate.
	gate code doc 'RUSTDOCFLAGS="-D warnings" cargo doc --locked --workspace --no-deps'
	gate code tests 'cargo test --locked --workspace'
	# Gate and report in one pass: llvm-cov writes the report before it
	# evaluates the fail-under switches, so CI can upload a failing run's
	# report. It lands in target/ so no hygiene gate running beside it scans
	# it.
	gate code coverage 'cargo llvm-cov --locked --workspace --fail-under-lines 95 --fail-under-regions 95 --fail-under-functions 95 --lcov --output-path target/lcov.info'
	if [[ -f full-lint-wasm.toml ]]; then
		gate code wasm-coverage 'python3 "$FULL_LINT_ROOT/rust/wasm-targets.py"'
	fi
	# Threshold 15 is Sonar's S3776 default, the parity anchor every
	# language here gates at; arborist has no config file, so it lives here.
	# Measured divergences from the spec are in rust/README.md.
	gate code cognitive 'rust_sources | xargs -r -d "\n" arborist --threshold 15 --exceeds-only --languages rust'
	gate code file-length '"$FULL_LINT_ROOT/rust/effective-lines-gate.sh"'

	register_hygiene

	gate hygiene deny-advisories 'cargo deny --locked --workspace --config "$(cfg deny.toml)" check advisories'
	gate hygiene deny-licenses 'cargo deny --locked --workspace --config "$(cfg deny.toml)" check licenses'
	gate hygiene deny-bans 'cargo deny --locked --workspace --config "$(cfg deny.toml)" check bans'
	gate hygiene deny-sources 'cargo deny --locked --workspace --config "$(cfg deny.toml)" check sources'
	gate hygiene unused-deps 'cargo shear --locked --deny-warnings'
	gate hygiene todo-policy 'rc=0; git grep --untracked --no-recurse-submodules -nE "TODO|FIXME" -- "*.rs" ":(exclude,glob)**/vendor/**" || rc=$?; test "$rc" -eq 1'
	gate hygiene workspace-manifests 'python3 "$FULL_LINT_ROOT/rust/workspace-manifests.py"'
	gate hygiene sync-check drift_check
}

# Cargo.lock packages with no `source` line are built from this repo's tree.
lang_own_packages() {
	[[ -f Cargo.lock ]] || return 0
	awk '/^\[\[package\]\]/ { emit(); name = ""; src = 0 }
		/^name = / { name = $3; gsub(/"/, "", name) }
		/^source = / { src = 1 }
		function emit() { if (name != "" && !src) print "crates.io " name }
		END { emit() }' Cargo.lock
}

lang_fix() {
	cargo fmt --all
	shell_files | xargs -r -d '\n' shfmt -w
}

# The run's own zero-missed mode exits 2 on any surviving mutant, and
# equivalent mutants (a clamp's boundary comparisons return the same bound
# either way) survive every test, so the floor below is the gate. Any other
# non-zero exit is an internal error and stays red: outcomes.json is written
# incrementally, and a crashed run's partial data must not read as green.
# Floor 85: reason in rust/README.md's mutation-testing section. The results
# land in target/ so no hygiene gate scans the mutated source copies.
lang_mutation() {
	local code=0
	python3 "$FULL_LINT_ROOT/rust/workspace-manifests.py" || return $?
	local args=(--workspace --test-workspace=true --output target --cargo-arg=--locked)
	if [[ -n "${MUTATION_PACKAGE:-}" ]]; then
		args[0]="--package=$MUTATION_PACKAGE"
	fi
	if [[ -n "${MUTATION_TEST_PACKAGE:-}" ]]; then
		args[1]="--test-package=$MUTATION_TEST_PACKAGE"
	fi
	cargo mutants "${args[@]}" || code=$?
	if [[ "$code" -ne 0 && "$code" -ne 2 ]]; then
		echo "cargo mutants failed with exit $code"
		return "$code"
	fi
	python3 - <<'PY'
import json
import sys

with open("target/mutants.out/outcomes.json", encoding="utf-8") as report:
    results = json.load(report)
caught = results["caught"]
total = results["total_mutants"]
if not total:
    sys.exit("mutation run produced no mutants")
score = 100 * caught // total
print(f"mutation score {score}% (caught {caught}/{total}, floor 85)")
sys.exit(0 if score >= 85 else 1)
PY
}
