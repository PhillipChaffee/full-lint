# The TypeScript gate set, registered once for ./gates, the reusable GitHub
# workflow and the GitLab entry point.
#
# Two installs meet here. The lint toolchain (eslint and its plugins, tsc,
# prettier, knip, dependency-cruiser, lockfile-lint) is full-lint's: it is
# pinned by this folder's package-lock.json and installed by `./gates tools`.
# vitest is the repo's own devDependency, because its test files import it.
# shellcheck shell=bash

ts_dir="$FULL_LINT_ROOT/typescript"
ts_bin="$ts_dir/node_modules/.bin"

# `./gates tools` installs the toolchain once per lockfile, outside any
# full-lint commit's cache entry, so moving the pin to a commit with the
# same lockfile reinstalls nothing. The link puts it where this folder's
# eslint.config.mjs resolves its plugins from.
# shellcheck disable=SC2154 # tools_dir is bin/full-lint's
ts_toolchain="$tools_dir/typescript/$(sha256sum "$ts_dir/package-lock.json" | cut -c1-12)/node_modules"
if [[ -d "$ts_toolchain" && ! -e "$ts_dir/node_modules" ]]; then
	ln -sfn "$ts_toolchain" "$ts_dir/node_modules"
fi

# The repo's eslint.config.mjs reaches full-lint's rules through this link,
# as a relative path an editor can follow too. node_modules is never
# committed, and npm leaves dot-directories in it alone. Only eslint depends
# on it: tsconfig.json and vitest.config.ts stand alone, so the build and
# `npm test` work on a checkout where ./gates has never run.
if [[ -d node_modules ]]; then
	ln -sfn "$ts_dir" node_modules/.full-lint
fi

lang_init_check() {
	if [[ ! -f package.json ]]; then
		echo "init: no package.json in $PWD; run npm init first" >&2
		return 1
	fi
}

# The three files a TypeScript repo needs of its own. An existing file is
# the repo's and stays as it is: the gates enforce the floor either way.
lang_init() {
	local f
	for f in tsconfig.json eslint.config.mjs vitest.config.ts; do
		if [[ -e "$f" ]]; then
			echo "init: kept $f"
		else
			cp "$ts_dir/scaffold/$f" "$f"
			echo "init: wrote $f"
		fi
	done
	if ! grep -qE '"vitest"' package.json || ! grep -qE '"@vitest/coverage-v8"' package.json; then
		echo "init: next, add the test runner: npm install --save-dev --save-exact vitest @vitest/coverage-v8 typescript"
	fi
}

# prepare_gates <index>...: only the code gates run the toolchain or read
# node_modules; CI's hygiene job has neither.
# shellcheck disable=SC2154 # gate_groups is lib/run.sh's
prepare_gates() {
	local i code=0
	for i in "$@"; do [[ "${gate_groups[$i]}" == code ]] && code=1; done
	[[ "$code" -eq 1 ]] || return 0
	if [[ ! -x "$ts_bin/eslint" ]]; then
		echo "full-lint: the TypeScript toolchain is not installed; run ./gates tools" >&2
		return 1
	fi
	if [[ ! -d node_modules ]]; then
		echo "full-lint: no node_modules here; run npm ci" >&2
		return 1
	fi
}

config_add .typos.toml typescript/.typos.toml
config_add .prettierignore typescript/.prettierignore
config_add knip.jsonc typescript/knip.jsonc
config_add .dependency-cruiser.cjs typescript/.dependency-cruiser.cjs
config_beside+=('.prettierrc' '.prettierrc.*' 'prettier.config.*' eslint-suppressions.json '.lockfile-lintrc*')

# prettier and knip read settings from package.json too.
lang_overrides() {
	[[ -f package.json ]] || return 0
	local key
	for key in prettier knip; do
		node -e 'process.exit(process.argv[1] in JSON.parse(fs.readFileSync("package.json", "utf8")) ? 0 : 1)' "$key" || continue
		report_override package.json "its \"$key\" key, read beside full-lint's config"
	done
}

# prettier does not format the CI files: yamllint's default rules want two
# spaces before a comment and none inside braces, prettier writes one of
# each, and no file can satisfy both. yamllint and actionlint own them.
# prettier reads .gitignore beside the ignore file by default; naming one
# ignore path drops that default, so both are named.
ts_prettier() {
	"$ts_bin/prettier" "$@" . '!.github/workflows/**' '!.gitlab-ci.yml' \
		--ignore-path .gitignore --ignore-path "$(cfg .prettierignore)"
}

# Every boolean flag scaffold/tsconfig.json sets, bar skipLibCheck. A flag
# on the command line beats the repo's tsconfig, so none can be turned off
# there.
# shellcheck disable=SC2034 # read by the types gate's command string
ts_floor=(--strict --noUncheckedIndexedAccess --exactOptionalPropertyTypes --noImplicitOverride --noFallthroughCasesInSwitch --noImplicitReturns --noPropertyAccessFromIndexSignature --noUncheckedSideEffectImports --verbatimModuleSyntax --noUnusedLocals --noUnusedParameters)
# A file can keep `strict` and still turn off one of the flags it stands
# for, or all of them with noCheck.
ts_floor+=(--noImplicitAny --noImplicitThis --strictBindCallApply --strictBuiltinIteratorReturn --strictFunctionTypes --strictNullChecks --strictPropertyInitialization --useUnknownInCatchVariables --noCheck false)

ts_types() {
	"$ts_bin/tsc" --noEmit -p tsconfig.json "${ts_floor[@]}" || return 1
	# What tsconfig.json leaves out is the repo's call, so it only warns. One
	# that checks nothing, as a root file that only references others, fails.
	local here sources unchecked message f
	here="$(pwd -P)/"
	sources="$(git -c core.quotePath=false ls-files --cached --others --exclude-standard -- \
		'*.ts' '*.tsx' '*.mts' '*.cts' ':!*.d.ts' ':!*.d.mts' ':!*.d.cts' |
		while IFS= read -r f; do if [[ -f "$f" ]]; then echo "$f"; fi; done | sort)"
	unchecked="$(comm -23 <(echo "$sources") \
		<("$ts_bin/tsc" -p tsconfig.json --listFilesOnly | while IFS= read -r f; do echo "${f#"$here"}"; done | sort))"
	[[ -n "$unchecked" ]] || return 0
	if [[ "$unchecked" == "$sources" ]]; then
		echo "tsconfig.json checks none of the TypeScript files in this repo"
		return 1
	fi
	message="tsconfig.json leaves TypeScript files unchecked: ${unchecked//$'\n'/, }"
	echo "warning: $message"
	if [[ "${GITHUB_ACTIONS:-}" == "true" ]]; then echo "::warning file=tsconfig.json::$message"; fi
}

# The repo's eslint config when it has one, else full-lint's as it is.
ts_eslint() {
	local f
	for f in eslint.config.mjs eslint.config.js eslint.config.cjs eslint.config.ts eslint.config.mts; do
		if [[ -f "$f" ]]; then
			"$ts_bin/eslint" "$@"
			return
		fi
	done
	"$ts_bin/eslint" --config "$ts_dir/eslint.config.mjs" "$@"
}

# Thresholds on the command line beat vitest.config.ts, so the 95% floor
# cannot be lowered there. The lcov report is written before the thresholds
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
# spoofing an identifier. Ordinary non-ASCII text passes.
ts_bidi() {
	local files=() rc=0
	mapfile -d '' files < <(git ls-files --cached --others --exclude-standard -z -- '*.ts' '*.tsx' '*.cts' '*.mts' '*.js' '*.cjs' '*.mjs' '*.json' '*.md')
	[[ ${#files[@]} -gt 0 ]] || return 0
	# \x{...} above 0xFF needs a UTF-8 locale; in the C locale grep stops
	# with an error, and only "no match" (1) may read as a pass.
	LC_ALL=C.UTF-8 grep -nP '[\x{202A}-\x{202E}\x{2066}-\x{2069}\x{200B}-\x{200F}\x{2060}-\x{2064}\x{FEFF}\x{00AD}\x{180E}]' -- "${files[@]}" || rc=$?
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
	gate code lint 'ts_eslint . --max-warnings 0'
	gate code lint-floor 'node "$ts_dir/eslint-floor.mjs"'
	gate code coverage ts_coverage
	gate code unused '"$ts_bin/knip" --config "$(cfg knip.jsonc)"'
	gate code lockfile ts_lockfiles
	gate code dependency-graph '"$ts_bin/depcruise" --config "$(cfg .dependency-cruiser.cjs)" --ts-config tsconfig.json src'

	register_hygiene

	gate hygiene bidi-hygiene ts_bidi
	gate hygiene sync-check drift_check
}

# npm has no notion of a workspace package that reads as an unlicensed
# dependency: the repo's own package is not in its lockfile's package list.
lang_own_packages() { :; }

lang_fix() {
	ts_prettier --write
	ts_eslint . --fix
	shell_files | xargs -r -d '\n' shfmt -w
}

lang_mutation() {
	echo "full-lint has no TypeScript mutation gate yet"
	return 2
}
