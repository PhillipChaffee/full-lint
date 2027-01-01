# Config resolution. Each entry maps the file name a consumer repo would use
# to the copy full-lint bundles; a gate asks `cfg <name>` for the path to pass
# its tool. A consumer file of that name wins over the bundled copy (the repo
# owner's call, not full-lint's), and every such override is reported so it
# never passes silently. So is every file a tool reads on its own, beside the
# config it is passed, from any folder of the repo: it can switch a check off
# just the same, as can a table for the tool in a manifest.
# shellcheck shell=bash

config_names=()
config_bundled=()
config_beside=()

config_add() {
	config_names+=("$1")
	config_bundled+=("$FULL_LINT_ROOT/$2")
}

config_add .markdownlint-cli2.jsonc shared/.markdownlint-cli2.jsonc
config_add .gitleaks.toml .gitleaks.toml
config_add .jscpd.json .jscpd.json
config_add .yamllint.yaml .yamllint.yaml
config_add lychee.toml lychee.toml

config_beside+=(
	typos.toml _typos.toml
	'.markdownlint.*' '.markdownlint-cli2.*'
	.lycheeignore .ignore
	.gitleaksignore
	.shellcheckrc shellcheckrc
	.editorconfig # shfmt
	osv-scanner.toml
	.github/actionlint.yaml .github/actionlint.yml
)

# Manifests that can hold a tool's settings, as "<file name> <pattern>".
config_inside=(
	'Cargo.toml ^\[(workspace|package)\.metadata\.typos[].]'
	'pyproject.toml ^\[tool\.typos[].]'
)

cfg() {
	local i
	for i in "${!config_names[@]}"; do
		[[ "${config_names[$i]}" == "$1" ]] || continue
		if [[ -f "$1" ]]; then
			printf '%s\n' "$PWD/$1"
		else
			printf '%s\n' "${config_bundled[$i]}"
		fi
		return 0
	done
	echo "full-lint: no bundled config named $1" >&2
	return 1
}

report_override() {
	echo "override: $1 ($2)"
	annotate "$1" "override: $1 ($2)"
}

report_overrides() {
	local file inside
	for file in "${config_names[@]}"; do
		[[ -f "$file" ]] && report_override "$file" "bundled copy not used"
	done
	while IFS= read -r -d '' file; do
		[[ " ${config_names[*]} " == *" $file "* ]] || report_override "$file" "read beside full-lint's config"
	done < <(git ls-files -z --cached --others --exclude-standard -- \
		"${config_beside[@]/#/:(glob)**/}" ':(exclude,glob)**/vendor/**' 2>/dev/null)
	for inside in "${config_inside[@]}"; do
		while IFS= read -r -d '' file; do
			report_override "$file" "holds settings a tool adds to full-lint's config"
		done < <(git grep --untracked -zlE "${inside#* }" -- ":(glob)**/${inside%% *}" ':(exclude,glob)**/vendor/**' 2>/dev/null)
	done
}
