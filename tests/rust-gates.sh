#!/usr/bin/env bash
# Self-test for the tree scope of rust/gates.sh through the real entry point
# (bin/full-lint rust <gate>): the source and dependency gates skip vendor/
# at any depth and still read everything else. arborist and osv-scanner are
# stand-ins that print the arguments they were handed, so the test needs no
# tool installed and no network.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

fail() {
	echo "FAIL  $1"
	failures=$((failures + 1))
}

# check <name> <expected exit> <pattern> <absent pattern or ""> <gate>: runs
# one gate serially in the fixture repo with the stand-in tools first on PATH.
check() {
	local name=$1 want=$2 pattern=$3 absent=$4 out rc
	shift 4
	out="$(cd "$work/repo" && PATH="$work/fakes:$PATH" XDG_CACHE_HOME="$work/cache" "$root/bin/full-lint" rust "$@" --serial 2>&1)"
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

mkdir -p "$work/fakes"
for tool in arborist osv-scanner rustup; do
	printf '#!/usr/bin/env bash\necho "%s args: $*"\n' "$tool" >"$work/fakes/$tool"
	chmod +x "$work/fakes/$tool"
done

rm -rf "$work/repo"
mkdir -p "$work/repo/src" "$work/repo/vendor/fork/src" "$work/repo/crates/inner/vendor/dep"
git -C "$work/repo" init -q
echo 'fn clean() {}' >"$work/repo/src/lib.rs"
echo '// TODO(upstream): theirs to resolve' >"$work/repo/vendor/fork/src/lib.rs"
echo '// FIXME(upstream): nested vendor dir' >"$work/repo/crates/inner/vendor/dep/lib.rs"
git -C "$work/repo" add -A

check "todo-policy skips vendor/ at any depth" 0 'PASS  todo-policy' '' todo-policy
check "cognitive reads src/" 0 'arborist args: .*src/lib\.rs' 'vendor/' cognitive
check "advisories skip vendor/" 0 'osv-scanner args: scan -r \. --experimental-exclude vendor$' '' advisories

echo '// TODO: ours' >>"$work/repo/src/lib.rs"
check "todo-policy still fails on the repo's own source" 1 'src/lib\.rs:2:// TODO: ours' 'vendor/' todo-policy

# Parallel cargo gates on a fresh machine each start rustup's install of the
# pinned toolchain into one download dir, and the installs collide; the
# runner installs it once, before any gate starts.
echo 'fn clean() {}' >"$work/repo/src/lib.rs"
check "no toolchain file, no install" 0 'PASS  todo-policy' 'rustup args' todo-policy
printf '[toolchain]\nchannel = "1.98.0"\n' >"$work/repo/rust-toolchain.toml"
check "the pinned toolchain installs before the gates start" 0 'rustup args: toolchain install[[:space:]]*$' '' todo-policy

# Files a tool reads on its own, beside the config the gate passes it, are
# reported like an override: they can switch checks off just the same.
rm -f "$work/repo/rust-toolchain.toml"
mkdir -p "$work/repo/docs" "$work/repo/.cargo" "$work/repo/.github/workflows" "$work/repo/vendor/fork"
for file in _typos.toml docs/typos.toml docs/.markdownlint.json .lycheeignore .gitleaksignore .ignore \
	.shellcheckrc .editorconfig osv-scanner.toml .github/actionlint.yaml \
	rustfmt.toml .cargo/config.toml .cargo/mutants.toml deny.exceptions.toml rust-toolchain; do
	: >"$work/repo/$file"
	check "$file is reported" 0 "^override: $file \(read beside full-lint's config\)\$" '' list
	rm "$work/repo/$file"
done
: >"$work/repo/.cargo/mutants.toml"
check "the nightly mutation run reports them too" 1 '^override: \.cargo/mutants\.toml' '' mutation
rm "$work/repo/.cargo/mutants.toml"
: >"$work/repo/.github/workflows/actionlint.yml"
check "a workflow named after a tool is not" 0 'todo-policy' '^override: ' list
for table in 'Cargo.toml [package.metadata.typos.default]' 'docs/Cargo.toml [workspace.metadata.typos]' 'pyproject.toml [tool.typos.files]'; do
	echo "${table#* }" >"$work/repo/${table%% *}"
	check "a typos table in ${table%% *} is reported" 0 "^override: ${table%% *} \(holds settings" '' list
	rm "$work/repo/${table%% *}"
done
: >"$work/repo/vendor/fork/.editorconfig"
check "a vendored crate's own files are not" 0 'todo-policy' '^override: vendor' list

if [[ "$failures" -gt 0 ]]; then
	echo "$failures rust gate test(s) failed"
	exit 1
fi
echo "all rust gate tests pass"
