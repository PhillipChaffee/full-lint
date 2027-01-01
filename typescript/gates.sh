# The TypeScript gate set, registered once for ./gates, the reusable GitHub
# workflow and the GitLab entry point.
#
# Two installs meet here. The lint toolchain (eslint and its plugins, tsc,
# prettier, knip, dependency-cruiser, lockfile-lint) is full-lint's: it is
# pinned by this folder's package-lock.json and installed by `./gates tools`.
# The browser profile starts from the same manifest, so it lists vitest too.
# vitest is the repo's own devDependency, because its test files import it.
# shellcheck shell=bash

ts_dir="$FULL_LINT_ROOT/typescript"
# `./gates tools` installs the toolchain once per lockfile, outside any
# full-lint commit's cache entry, so moving the pin to a commit with the
# same lockfile reinstalls nothing.
# shellcheck disable=SC2154 # tools_dir is bin/full-lint's
ts_toolchain="$tools_dir/typescript/$(sha256sum "$ts_dir/package-lock.json" | cut -c1-12)/node_modules"
ts_bin="$ts_toolchain/.bin"

# ts_link <target> <link>: leaves a link that is already right alone, because
# another run may be reading it. ln would put the link inside a real directory.
ts_link() {
	[[ "$(readlink "$2")" != "$1" ]] || return 0
	if [[ -e "$2" && ! -L "$2" ]]; then
		echo "full-lint: $2 has to be a link to $1; delete what is there" >&2
		return 1
	fi
	ln -sfn "$1" "$2"
}

# What running the toolchain on this repo takes. eslint resolves two things
# through links: this folder's eslint.config.mjs finds its plugins in
# node_modules beside it, and the repo's eslint.config.mjs reaches this
# folder's as node_modules/.full-lint, a relative path an editor can follow
# too. npm leaves dot-directories in node_modules alone.
ts_ready() {
	if [[ ! -x "$ts_bin/eslint" ]]; then
		echo "full-lint: the TypeScript toolchain is not installed; run ./gates tools" >&2
		return 1
	fi
	if [[ ! -d node_modules ]]; then
		echo "full-lint: no node_modules here; run npm ci" >&2
		return 1
	fi
	ts_link "$ts_toolchain" "$ts_dir/node_modules" &&
		ts_link "$ts_dir" node_modules/.full-lint
}

lang_init_check() {
	if [[ ! -f package.json ]]; then
		echo "init: no package.json in $PWD; run npm init first" >&2
		return 1
	fi
}

# ts_scaffold <file> <name>...: writes the file from scaffold/, unless the
# repo has one by any name the tool reads. A second one would hide it or go
# unread.
ts_scaffold() {
	local file=$1 own
	shift
	for own in "$@"; do
		if [[ -e "$own" ]]; then
			echo "init: kept $own"
			return
		fi
	done
	cp "$ts_dir/scaffold/$file" "$file"
	echo "init: wrote $file"
}

# ts_ignore <line>: has git ignore a folder npm or vitest writes. Every gate
# goes by .gitignore, so a committed report would fail several.
ts_ignore() {
	local rc=0
	# The developer's own global ignores do not reach CI.
	git -c core.excludesFile=/dev/null check-ignore -q "${1#/}x" 2>/dev/null || rc=$?
	# 1 is "not ignored". git refuses to look behind a link, which is the
	# owner's own arrangement.
	[[ "$rc" -eq 1 ]] || return 0
	if [[ -s .gitignore && -n "$(tail -c 1 .gitignore)" ]]; then echo >>.gitignore; fi
	echo "$1" >>.gitignore
	echo "init: added $1 to .gitignore"
}

# The three files a TypeScript repo needs of its own.
lang_init() {
	local old
	ts_ignore node_modules/
	ts_ignore /coverage/ # only vitest's: a source folder can have the name too
	ts_scaffold tsconfig.json tsconfig.json
	ts_scaffold eslint.config.mjs eslint.config.*
	ts_scaffold vitest.config.ts vitest.config.* vite.config.*
	for old in .eslintrc*; do
		if [[ -e "$old" ]]; then echo "init: ESLint no longer reads $old; move its rules to eslint.config.*"; fi
	done
	if ! grep -qE '"vitest"' package.json || ! grep -qE '"@vitest/coverage-v8"' package.json; then
		echo "init: next, add the test runner: npm install --save-dev --save-exact vitest @vitest/coverage-v8"
	fi
}

# prepare_gates <index>...: only the code gates run the toolchain or read
# node_modules; CI's hygiene job has neither.
# shellcheck disable=SC2154 # gate_groups is lib/run.sh's
prepare_gates() {
	local i
	for i in "$@"; do
		if [[ "${gate_groups[$i]}" == code ]]; then
			ts_ready
			return
		fi
	done
}

config_add .typos.toml typescript/.typos.toml
config_add knip.jsonc typescript/knip.jsonc
config_add .dependency-cruiser.cjs typescript/.dependency-cruiser.cjs
config_beside+=(.prettierignore '.prettierrc' '.prettierrc.*' 'prettier.config.*' eslint-suppressions.json '.lockfile-lintrc*' 'lockfile-lint.config.*')
# One indent is the top level, as npm and prettier write package.json; deeper,
# the name is a dependency or a script.
config_inside+=('package.json ^(  |[[:blank:]])"(prettier|lockfile-lint)" *:')

# prettier does not format the CI files: yamllint's default rules want two
# spaces before a comment and none inside braces, prettier writes one of
# each, and no file can satisfy both. yamllint and actionlint own them.
# No bundled ignore file is passed: prettier matches its patterns against the
# path from that file, so a checkout under a folder named coverage was skipped
# whole. By default it reads the repo's own .gitignore and .prettierignore.
ts_prettier() {
	"$ts_bin/prettier" "$@" . '!.github/workflows/**' '!.gitlab-ci.yml'
}

# A flag on the command line beats the repo's tsconfig, so none of these can
# be turned off there: every flag scaffold/tsconfig.json sets bar
# skipLibCheck, the flags `strict` stands for, which a file can turn off one
# by one, and noCheck, which turns off all of them.
ts_floor=(
	--strict --noUncheckedIndexedAccess --exactOptionalPropertyTypes
	--noImplicitOverride --noFallthroughCasesInSwitch --noImplicitReturns
	--noPropertyAccessFromIndexSignature --noUncheckedSideEffectImports
	--verbatimModuleSyntax --noUnusedLocals --noUnusedParameters
	--noImplicitAny --noImplicitThis --strictBindCallApply
	--strictBuiltinIteratorReturn --strictFunctionTypes --strictNullChecks
	--strictPropertyInitialization --useUnknownInCatchVariables
	--noCheck false
)

# tsc passes a root file that only references other projects, having checked
# nothing.
ts_types() {
	"$ts_bin/tsc" --noEmit -p tsconfig.json "${ts_floor[@]}" || return 1
	if ! "$ts_bin/tsc" -p tsconfig.json --listFilesOnly | grep -v /node_modules/ >/dev/null; then
		echo "tsconfig.json checks no file of this repo; in place of \"references\", have it extend the config that covers the source, such as ./tsconfig.app.json, and give it an \"include\""
		return 1
	fi
}

# Thresholds on the command line beat vitest.config.ts, so the 95% floor
# cannot be lowered there. What counts is still that file's to say: without
# coverage.include, vitest leaves out a file no test imports. The lcov report is written before the thresholds
# are judged, so CI can upload a failing run's report.
ts_coverage() {
	if [[ ! -x node_modules/.bin/vitest ]]; then
		echo "vitest is not installed here: npm install --save-dev --save-exact vitest @vitest/coverage-v8"
		return 1
	fi
	node_modules/.bin/vitest run --coverage.enabled --coverage.reporter=text --coverage.reporter=lcov --coverage.reportOnFailure \
		--coverage.thresholds.lines=95 --coverage.thresholds.functions=95 --coverage.thresholds.branches=95 --coverage.thresholds.statements=95
}

# The registry over HTTPS, matching package names, sha512 integrity, for
# every lockfile the repo tracks (a docs site with its own package counts).
ts_lockfiles() {
	local lock rc=0 found=0
	while IFS= read -r lock; do
		found=1
		"$ts_bin/lockfile-lint" -p "$lock" -t npm -a registry.npmjs.org -o "https:" -n -i -e false || rc=1
	done < <(git ls-files --cached --others --exclude-standard -- 'package-lock.json' '**/package-lock.json')
	if [[ "$found" -eq 0 ]]; then
		echo "no package-lock.json: commit the lockfile, the install is not reproducible without it"
		return 1
	fi
	return "$rc"
}

# Trojan Source hygiene: bidi overrides and isolates, zero-width and
# direction marks, invisible math marks, the BOM, the soft hyphen and the
# Mongolian vowel separator are invisible to a reviewer and useful for
# spoofing an identifier. Ordinary non-ASCII text passes, and so does the
# joiner (U+200D) between the two halves of an emoji.
ts_bidi() {
	local rc=0
	# \x{...} above 0xFF needs a UTF-8 locale; in the C locale the search stops
	# with an error, and only "no match" (1) may read as a pass.
	LC_ALL=C.UTF-8 git grep --untracked -nP '[\x{202A}-\x{202E}\x{2066}-\x{2069}\x{200B}\x{200C}\x{200E}\x{200F}\x{2060}-\x{2064}\x{FEFF}\x{00AD}\x{180E}]|(?<![\p{So}\p{Sk}\x{FE0F}])\x{200D}|\x{200D}(?!\p{So})' \
		-- '*.ts' '*.tsx' '*.cts' '*.mts' '*.js' '*.cjs' '*.mjs' '*.json' '*.md' || rc=$?
	[[ "$rc" -eq 1 ]]
}

# shellcheck disable=SC2034 # read by bin/full-lint's `tools` command
code_tools=(typescript-toolchain)
# shellcheck disable=SC2034
mutation_tools=()

# Single quotes are deliberate: each command is evaluated when its gate runs.
# shellcheck disable=SC2016
{
	gate code format 'ts_prettier --check'
	gate code types ts_types
	gate code lint '"$ts_bin/eslint" . --max-warnings 0 --report-unused-disable-directives-severity error'
	gate code lint-floor 'node "$ts_dir/eslint-floor.mjs"'
	gate code coverage ts_coverage
	gate code unused '"$ts_bin/knip" --config "$(cfg knip.jsonc)"'
	gate code lockfile ts_lockfiles
	gate code dependency-graph '"$ts_bin/depcruise" --config "$(cfg .dependency-cruiser.cjs)" --ts-config tsconfig.json src'

	register_hygiene

	gate hygiene bidi-hygiene ts_bidi
	gate hygiene sync-check drift_check
}

# npm leaves the repo's own package out of its lockfile's package list. The
# members of an npm workspace are in it, and each needs a license field.
lang_own_packages() { :; }

lang_fix() {
	ts_ready || return 1
	"$ts_bin/eslint" . --fix
	ts_prettier --write
	shell_files | xargs -r -d '\n' shfmt -w
}

lang_mutation() {
	echo "full-lint has no TypeScript mutation gate yet"
	return 2
}
