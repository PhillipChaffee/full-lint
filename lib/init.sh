# `full-lint <lang> init`: adopts full-lint in the repository it runs in, or
# moves an adopted repository to the commit in FULL_LINT_SHA. install.sh is
# the way in: it resolves the commit and execs this from the repo root.
# Every step converges, so a second run changes nothing.
# shellcheck shell=bash

PIN_GITHUB='PhillipChaffee/full-lint/[.]github/workflows/[a-z]+(-mutation)?[.]yml@[0-9a-f]{40}'
PIN_GITLAB='raw[.]githubusercontent[.]com/PhillipChaffee/full-lint/[0-9a-f]{40}/gitlab/[a-z]+[.]yml'

# [.] and not \. in both: awk -v would read the backslash as an escape.

# The trailing comment of a pin line: the tag or branch the commit came from.
init_label() {
	[[ -z "$FULL_LINT_TAG" ]] || printf '  # %s' "$FULL_LINT_TAG"
}

init_integrity() {
	printf 'sha256-%s' "$(openssl dgst -sha256 -binary "$FULL_LINT_ROOT/gitlab/$1.yml" | base64)"
}

# Prints the forges to set up, one per line: every forge that already
# carries a pin (so an upgrade never leaves one behind) plus the flags, or
# the origin remote's forge when there is neither.
init_forges() {
	local found=("${@#--}")
	if grep -qsE "$PIN_GITHUB" .github/workflows/*.yml .github/workflows/*.yaml; then found+=(github); fi
	if grep -qsE "$PIN_GITLAB" .gitlab-ci.yml; then found+=(gitlab); fi
	if [[ ${#found[@]} -eq 0 ]]; then
		if [[ "$(git remote get-url origin 2>/dev/null)" == *gitlab* ]]; then
			found=(gitlab)
		else
			found=(github)
		fi
	fi
	printf '%s\n' "${found[@]}" | sort -u
}

# Rewrites <file> through <awk program>, reporting only a real change.
init_rewrite() {
	local file=$1 tmp
	shift
	tmp="$(mktemp)"
	awk "$@" "$file" >"$tmp"
	if cmp -s "$tmp" "$file"; then
		rm -f "$tmp"
		return 0
	fi
	cat "$tmp" >"$file"
	rm -f "$tmp"
	echo "init: pinned $file"
}

init_write() {
	mkdir -p "$(dirname "$1")"
	cat >"$1"
	echo "init: wrote $1"
}

init_github() {
	local lang=$1 f pinned=0
	for f in .github/workflows/*.yml .github/workflows/*.yaml; do
		grep -qsE "uses:.*$PIN_GITHUB" "$f" || continue
		pinned=1
		# shellcheck disable=SC2016 # an awk program, not shell
		init_rewrite "$f" -v sha="$FULL_LINT_SHA" -v label="$(init_label)" -v pin="uses:.*$PIN_GITHUB" '
			$0 ~ pin { sub(/@[0-9a-f]+.*$/, "@" sha label) }
			{ print }'
	done
	[[ "$pinned" -eq 0 ]] || return 0
	init_write .github/workflows/full-lint.yml <<EOF_CI
permissions:
  contents: read  # least privilege: no job writes to the repo
name: full-lint

on:
  push:
    branches: [main]
  pull_request:

# The called workflow sets no concurrency of its own (its github.workflow
# would be this file's name), so the caller owns it.
concurrency:
  group: \${{ github.workflow }}-\${{ github.ref }}
  cancel-in-progress: true

jobs:
  full-lint:
    uses: PhillipChaffee/full-lint/.github/workflows/$lang.yml@$FULL_LINT_SHA$(init_label)
EOF_CI
	[[ -f "$FULL_LINT_ROOT/.github/workflows/$lang-mutation.yml" ]] || return 0
	init_write .github/workflows/full-lint-mutation.yml <<EOF_CI
permissions:
  contents: read  # least privilege: no job writes to the repo
name: full-lint mutation

on:
  schedule:
    - cron: "23 4 * * *"  # nightly, off the hour so it does not race the shared-runner rush
  workflow_dispatch:  # manual trigger to verify the gate without waiting for the schedule

jobs:
  full-lint:
    uses: PhillipChaffee/full-lint/.github/workflows/$lang-mutation.yml@$FULL_LINT_SHA$(init_label)
EOF_CI
}

init_gitlab() {
	local lang=$1 url integrity
	url="https://raw.githubusercontent.com/PhillipChaffee/full-lint/$FULL_LINT_SHA/gitlab/$lang.yml"
	integrity="$(init_integrity "$lang")"
	if grep -qsE "$PIN_GITLAB" .gitlab-ci.yml; then
		# The integrity line belongs to the remote line above it; any other
		# include's integrity is left alone.
		# shellcheck disable=SC2016 # an awk program, not shell
		init_rewrite .gitlab-ci.yml -v sha="$FULL_LINT_SHA" -v integrity="$integrity" -v pin="remote:.*$PIN_GITLAB" '
			$0 ~ pin { sub(/full-lint\/[0-9a-f]+\//, "full-lint/" sha "/"); print; ours = 1; next }
			ours && /^[ \t]*integrity:/ { sub(/integrity:.*$/, "integrity: " integrity) }
			{ ours = 0; print }'
		return 0
	fi
	if [[ ! -f .gitlab-ci.yml ]]; then
		init_write .gitlab-ci.yml <<EOF_CI
include:
  - remote: $url
    integrity: $integrity
EOF_CI
		return 0
	fi
	# A second top-level include: key would silently replace the first, so
	# an existing list is the owner's to extend.
	if grep -qE '^include:' .gitlab-ci.yml; then
		cat >&2 <<EOF_CI
init: error: .gitlab-ci.yml already has an include: list; add this entry to it and run the install again:
  - remote: $url
    integrity: $integrity
EOF_CI
		return 1
	fi
	init_rewrite .gitlab-ci.yml -v url="$url" -v integrity="$integrity" '
		NR == 1 { print "include:"; print "  - remote: " url; print "    integrity: " integrity; print "" }
		{ print }'
}

init_repo() {
	local lang=$1 forge rc=0
	shift
	if [[ ! "$FULL_LINT_SHA" =~ ^[0-9a-f]{40}$ ]]; then
		echo "init: FULL_LINT_SHA must be the 40-hex full-lint commit to pin; install.sh sets it" >&2
		return 2
	fi
	if declare -F lang_init_check >/dev/null; then
		lang_init_check || return 2
	fi
	while read -r forge; do
		case "$forge" in
		github) init_github "$lang" || rc=1 ;;
		gitlab) init_gitlab "$lang" || rc=1 ;;
		esac
	done < <(init_forges "$@")
	if ! cmp -s gates "$FULL_LINT_ROOT/consumer/gates"; then
		cp "$FULL_LINT_ROOT/consumer/gates" gates
		echo "init: wrote gates"
	fi
	chmod +x gates
	if declare -F lang_init >/dev/null; then
		lang_init || rc=1
	fi
	drift_sync || rc=1
	if [[ "$rc" -ne 0 ]]; then
		echo "init: stopped short; fix the errors above and run the install again" >&2
		return 1
	fi
	cat <<EOF_NEXT

full-lint ${FULL_LINT_TAG:-$FULL_LINT_SHA} is set up. Next:
  ./gates tools    install the pinned tools (Linux x86_64)
  ./gates          run every gate
  git add -A && git commit
EOF_NEXT
}
