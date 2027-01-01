#!/usr/bin/env bash
# Self-test for install.sh and `full-lint <lang> init`: a fresh adoption, a
# second run, an upgrade of hand-written CI files, the GitLab cases, the
# refusals, and ref resolution. The network cases run against a local bare
# repo that git's url.<base>.insteadOf redirects the github.com URL to.
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
a=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
b=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb

fail() {
	echo "FAIL  $1"
	failures=$((failures + 1))
}

# run_install <name> <expected exit> <pattern> [args...]: runs install.sh in
# the fixture repo; the output stays in $out for further checks.
run_install() {
	local name=$1 want=$2 pattern=$3 rc
	shift 3
	out="$(cd "$work/repo" && XDG_CACHE_HOME="$work/cache" "$root/install.sh" "$@" 2>&1)"
	rc=$?
	if [[ "$rc" -ne "$want" ]]; then
		fail "$name: exit $rc, want $want"
		printf '%s\n' "$out" | sed 's/^/      /'
	elif ! grep -qE -- "$pattern" <<<"$out"; then
		fail "$name: output lacks /$pattern/"
		printf '%s\n' "$out" | sed 's/^/      /'
	else
		echo "PASS  $name"
	fi
}

# expect <name> <command...>: the command must succeed in the fixture repo.
expect() {
	local name=$1
	shift
	if (cd "$work/repo" && "$@") >/dev/null 2>&1; then
		echo "PASS  $name"
	else
		fail "$name"
	fi
}

fresh_repo() {
	rm -rf "$work/repo"
	mkdir -p "$work/repo"
	git -C "$work/repo" init -q
	printf '[package]\nname = "demo"\nversion = "0.1.0"\nedition = "2024"\n' >"$work/repo/Cargo.toml"
}

export FULL_LINT_DIR="$root"

fresh_repo
rm "$work/repo/Cargo.toml"
run_install "no manifest and no language refuses" 2 'language is unknown'
run_install "a Rust install without Cargo.toml refuses" 2 'run cargo init first' rust --ref "$a"
run_install "an unknown option refuses" 2 "unknown option '--bogus'" --bogus
if (cd "$work" && "$root/install.sh" >/dev/null 2>&1) || [[ $? -ne 2 ]]; then
	fail "outside a git repository refuses"
else
	echo "PASS  outside a git repository refuses"
fi

fresh_repo
run_install "a fresh repo is set up" 0 "full-lint $a is set up" --ref "$a"
run_install "a tag name labels the pin" 0 'is set up' --ref v1.2.3
expect "the workflow pins the commit" grep -q "workflows/rust.yml@[0-9a-f]\{40\}  # v1.2.3$" .github/workflows/full-lint.yml
expect "the mutation workflow is written" grep -q 'workflows/rust-mutation.yml@' .github/workflows/full-lint-mutation.yml
expect "the stub is executable" test -x gates
expect "the stub is full-lint's" cmp -s gates "$root/consumer/gates"
expect "the set-up repo passes sync-check" ./gates sync --check
expect "no GitLab file on a GitHub install" test ! -e .gitlab-ci.yml
run_install "a second run changes nothing" 0 '^$' --ref v1.2.3
grep -qE '^(init|sync): (wrote|pinned)' <<<"$out" && fail "a second run rewrote a file"

# An adopted repo with its own workflow layout: the pins move, nothing else.
fresh_repo
mkdir -p "$work/repo/.github/workflows"
cat >"$work/repo/.github/workflows/ci.yml" <<YAML
# pinned to PhillipChaffee/full-lint/.github/workflows/rust.yml@$b in prose
jobs:
  code:
    uses: PhillipChaffee/full-lint/.github/workflows/rust.yml@$b  # v0.1.0, old
    with:
      hygiene: false
  hygiene:
    uses: PhillipChaffee/full-lint/.github/workflows/rust.yml@$b
YAML
run_install "an adopted repo is re-pinned" 0 'init: pinned .github/workflows/ci.yml' --ref "$a"
expect "both uses lines moved" test "$(grep -c "rust.yml@$a\$" "$work/repo/.github/workflows/ci.yml")" -eq 2
expect "the inputs survive" grep -q 'hygiene: false' .github/workflows/ci.yml
expect "the prose line is left alone" grep -q "^# pinned to .*@$b in prose" .github/workflows/ci.yml
expect "no second workflow is added" test ! -e .github/workflows/full-lint.yml

# The stub reads pins from .yml files only, so a pin in a .yaml workflow is
# not one: the install still has to leave ./gates working.
fresh_repo
mkdir -p "$work/repo/.github/workflows"
printf 'jobs:\n  code:\n    uses: PhillipChaffee/full-lint/.github/workflows/rust.yml@%s\n' "$b" >"$work/repo/.github/workflows/ci.yaml"
run_install "a pin in a .yaml workflow does not count" 0 'init: wrote .github/workflows/full-lint.yml' --ref "$a"
expect "./gates works after it" ./gates version

fresh_repo
git -C "$work/repo" remote add origin https://gitlab.com/someone/demo.git
run_install "a GitLab origin gets the include" 0 'init: wrote .gitlab-ci.yml' --ref "$a"
integrity="sha256-$(openssl dgst -sha256 -binary "$root/gitlab/rust.yml" | base64)"
expect "the include carries the commit and integrity" grep -qF "integrity: $integrity" .gitlab-ci.yml
expect "no GitHub workflow on a GitLab install" test ! -e .github
expect "the GitLab-only repo passes sync-check" ./gates sync --check

cat >"$work/repo/.gitlab-ci.yml" <<YAML
include:
  - remote: https://example.com/other.yml
    integrity: sha256-other
  - remote: https://raw.githubusercontent.com/PhillipChaffee/full-lint/$b/gitlab/rust.yml
    integrity: sha256-stale
YAML
run_install "a GitLab pin is moved with its integrity" 0 'init: pinned .gitlab-ci.yml' --ref "$a"
expect "the integrity is recomputed" grep -qF "integrity: $integrity" .gitlab-ci.yml
expect "another include's integrity is left alone" grep -q 'integrity: sha256-other' .gitlab-ci.yml
run_install "a flag adds the second forge" 0 'init: wrote .github/workflows/full-lint.yml' --ref "$a" --github

fresh_repo
printf 'stages: [test]\n' >"$work/repo/.gitlab-ci.yml"
run_install "an include is prepended to a GitLab file without one" 0 'init: pinned .gitlab-ci.yml' --ref "$a" --gitlab
expect "the existing keys survive" grep -q '^stages: \[test\]' .gitlab-ci.yml
expect "the include comes first" test "$(head -n 1 "$work/repo/.gitlab-ci.yml")" = include:

fresh_repo
printf 'include:\n  - local: ci/build.yml\n' >"$work/repo/.gitlab-ci.yml"
run_install "an existing include list is not rewritten" 1 'already has an include: list' --ref "$a" --gitlab
expect "the file is untouched" test "$(wc -l <"$work/repo/.gitlab-ci.yml")" -eq 2

# TypeScript: read from package.json, three small files scaffolded, an
# existing one kept, and no mutation workflow because none is shipped.
rm -rf "$work/repo"
mkdir -p "$work/repo"
git -C "$work/repo" init -q
printf '{ "name": "demo", "version": "0.0.0", "type": "module" }\n' >"$work/repo/package.json"
printf '// mine\n' >"$work/repo/vitest.config.ts"
run_install "a package.json repo is set up as TypeScript" 0 'init: wrote eslint.config.mjs' --ref "$a"
expect "the workflow calls the TypeScript gates" grep -q "workflows/typescript.yml@$a\$" .github/workflows/full-lint.yml
expect "no mutation workflow without a mutation gate" test ! -e .github/workflows/full-lint-mutation.yml
expect "tsconfig.json is scaffolded" grep -q '"strict": true' tsconfig.json
expect "git ignores what npm and vitest write" test "$(cat "$work/repo/.gitignore")" = $'node_modules/\n/coverage/'
mkdir -p "$work/repo/src/coverage"
: >"$work/repo/src/coverage/plan.ts"
expect "but not a source folder named coverage" test "$(git -C "$work/repo" ls-files --others --exclude-standard src)" = src/coverage/plan.ts
rm -r "$work/repo/src"
expect "an existing config is kept" test "$(cat "$work/repo/vitest.config.ts")" = "// mine"
rm "$work/repo/vitest.config.ts" "$work/repo/eslint.config.mjs"
: >"$work/repo/vite.config.ts"
: >"$work/repo/eslint.config.js"
: >"$work/repo/.eslintrc.json"
printf 'node_modules' >"$work/repo/.gitignore"
ln -s /nonexistent "$work/repo/node_modules"
run_install "configs by another name are kept" 0 'init: kept vite.config.ts' --ref "$a"
expect "a config ESLint stopped reading is named" grep -q 'ESLint no longer reads .eslintrc.json' <<<"$out"
expect "a .gitignore with no last newline keeps its last line" test "$(cat "$work/repo/.gitignore")" = $'node_modules\n/coverage/'
expect "with no second vitest config beside them" test ! -e vitest.config.ts
expect "and no second eslint config" test ! -e eslint.config.mjs
expect "the next step names the test runner" grep -q 'npm install --save-dev --save-exact vitest' <<<"$out"
expect "the TypeScript repo passes sync-check" ./gates sync --check
printf '[package]\nname = "helper"\nversion = "0.1.0"\nedition = "2024"\n' >"$work/repo/Cargo.toml"
run_install "an upgrade keeps the pinned language" 0 'init: kept tsconfig.json' --ref "$a"
expect "and sets up no other" test ! -e rust-toolchain.toml
run_install "naming another language refuses" 2 'already pin full-lint for typescript' rust --ref "$a"
rm "$work/repo/Cargo.toml"
git -C "$work/repo" remote add origin https://gitlab.com/someone/demo.git
run_install "the GitLab include names the TypeScript entry point" 0 'init: wrote .gitlab-ci.yml' --ref "$a" --gitlab
expect "its integrity is the TypeScript file's" grep -qF "integrity: sha256-$(openssl dgst -sha256 -binary "$root/gitlab/typescript.yml" | base64)" .gitlab-ci.yml

# A bare repo with a fake full-lint stands in for github.com: v0.9.0 is a
# lightweight tag, v0.10.0 an annotated one, so the newest tag is the one
# whose commit is on the peeled line.
unset FULL_LINT_DIR
git init -q -b main "$work/src"
mkdir -p "$work/src/bin" "$work/src/lib"
: >"$work/src/lib/init.sh"
# shellcheck disable=SC2016 # the fake expands its own arguments
printf '#!/usr/bin/env bash\necho "fake full-lint args=$* sha=$FULL_LINT_SHA tag=$FULL_LINT_TAG"\n' >"$work/src/bin/full-lint"
chmod +x "$work/src/bin/full-lint"
commit() {
	git -C "$work/src" add -A
	git -C "$work/src" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m "$1"
	git -C "$work/src" rev-parse HEAD
}
old="$(commit old)"
git -C "$work/src" tag v0.9.0
tagged="$(commit tagged)"
git -C "$work/src" -c user.name=t -c user.email=t@example.com tag -a v0.10.0 -m release
head="$(commit head)"
git clone -q --bare "$work/src" "$work/remote.git"
git -C "$work/remote.git" config uploadpack.allowAnySHA1InWant true
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.file://$work/remote.git.insteadOf" GIT_CONFIG_VALUE_0=https://github.com/PhillipChaffee/full-lint
mkdir "$work/tools"
ln -s "$root/tests/fixtures/cache-mv.sh" "$work/tools/mv"
export PATH="$work/tools:$PATH"

fresh_repo
run_install "the default ref is the newest tag's commit" 0 "args=rust init sha=$tagged tag=v0.10.0\$"
run_install "a lightweight tag resolves" 0 "sha=$old tag=v0.9.0\$" --ref v0.9.0
run_install "a branch resolves and the flags pass through" 0 "args=rust init --gitlab sha=$head tag=main\$" rust --ref main --gitlab
run_install "an unknown ref refuses" 2 "no tag or branch 'nope'" --ref nope
[[ -z "$(find "$work/cache/full-lint" -maxdepth 1 -name '*.fetch*')" ]] || fail "a successful install left a temp dir"
rm -rf "$work/cache/full-lint/$head"
CACHE_MOVE_TEST=failure run_install "a failed publication reports the move error" 1 'fixture: cache publication failed' --ref "$head"
[[ ! -e "$work/cache/full-lint/$head" ]] || fail "a failed publication left a cache entry"
CACHE_MOVE_TEST=winner run_install "a concurrent publication uses the winner" 0 "sha=$head tag=\$" --ref "$head"
[[ -f "$work/cache/full-lint/$head/winner" ]] || fail "a concurrent publication replaced the winner"
[[ ! -e "$work/cache/full-lint/$head/$head" ]] || fail "a concurrent publication nested the losing cache"
run_install "a failed fetch exits non-zero" 128 '' --ref "$b"
[[ ! -e "$work/cache/full-lint/$b" ]] || fail "a failed fetch left a cache entry"
[[ -z "$(find "$work/cache/full-lint" -maxdepth 1 -name '*.fetch*')" ]] || fail "a failed or concurrent publication left a temp dir"
rm "$work/cache/full-lint/$old/lib/init.sh"
run_install "a commit without the install command refuses" 2 'predates the install command' --ref "$old"

if [[ "$failures" -gt 0 ]]; then
	echo "$failures install test(s) failed"
	exit 1
fi
echo "all install tests pass"
