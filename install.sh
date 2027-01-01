#!/usr/bin/env bash
# Adds full-lint to the repository it is run in, pinned to one full-lint
# commit, or moves an adopted repository to a newer one:
#
#   curl -fsSL https://raw.githubusercontent.com/PhillipChaffee/full-lint/main/install.sh | bash
#   curl -fsSL .../install.sh | bash -s -- rust --ref v0.4.0 --gitlab
#
# It resolves the ref to a commit, fetches that commit into the cache the
# ./gates stub reads, and hands over to its `full-lint <lang> init`, which
# writes the stub, the CI files and the managed files. Nothing is committed.
# FULL_LINT_DIR=<checkout> installs from that checkout instead of fetching.
set -euo pipefail

repo=https://github.com/PhillipChaffee/full-lint

usage() {
	cat <<'USAGE'
usage: install.sh [language] [--ref <tag|branch|commit>] [--github] [--gitlab]

  language   rust or typescript (default: the one the CI files pin,
             or read from the repository's files)
  --ref      the full-lint version to pin (default: the newest v* tag, or
             main while no tag exists)
  --github   write the GitHub workflows   } default: read from the origin
  --gitlab   write the GitLab include     } remote; GitHub when unknown
USAGE
}

lang="" ref="" forges=()
while [[ $# -gt 0 ]]; do
	case "$1" in
	-h | --help)
		usage
		exit 0
		;;
	--ref)
		[[ $# -ge 2 ]] || { echo "install: --ref needs a value" >&2 && exit 2; }
		ref=$2
		shift
		;;
	--github | --gitlab) forges+=("$1") ;;
	-*)
		echo "install: unknown option '$1'" >&2
		usage >&2
		exit 2
		;;
	*)
		[[ -z "$lang" ]] || { echo "install: one language at a time, got '$lang' and '$1'" >&2 && exit 2; }
		lang=$1
		;;
	esac
	shift
done

top="$(git rev-parse --show-toplevel 2>/dev/null)" || {
	echo "install: run this inside a git repository (git init first)" >&2
	exit 2
}
cd "$top"

# An adopted repo keeps the language its CI files pin.
pinned="$(grep -ohsE 'PhillipChaffee/full-lint/([.]github/workflows|[0-9a-f]{40}/gitlab)/[a-z]+' \
	.github/workflows/*.yml .gitlab-ci.yml | sed 's#.*/##' | sort -u)" || true
if [[ -n "$lang" && -n "$pinned" && "$lang" != "$pinned" ]]; then
	echo "install: the CI files already pin full-lint for $pinned, and a repo holds one language; drop '$lang', or remove those pins first" >&2
	exit 2
fi
lang="${lang:-$pinned}"
if [[ -z "$lang" ]]; then
	if [[ -f Cargo.toml ]]; then
		lang=rust
	elif [[ -f package.json ]]; then
		lang=typescript
	else
		echo "install: no Cargo.toml or package.json here, so the language is unknown; name it: install.sh <language>" >&2
		exit 2
	fi
fi

# Sets sha and label from $ref. The label is the tag or branch name the
# pin's trailing comment carries; a bare commit has none.
resolve_ref() {
	local refs name
	if [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then
		sha=$ref label=""
		return
	fi
	if [[ -z "$ref" ]]; then
		refs="$(git ls-remote --tags --sort=-v:refname "$repo" 'v*')"
		name="$(awk 'NR == 1 { sub("refs/tags/", "", $2); sub(/\^\{\}$/, "", $2); print $2 }' <<<"$refs")"
		ref="${name:-main}"
	fi
	# An annotated tag lists its commit on the peeled ^{} line; take that
	# line when it exists.
	refs="$(git ls-remote "$repo" "refs/tags/$ref" "refs/tags/$ref^{}" "refs/heads/$ref")"
	sha="$(awk '/\^\{\}$/ { peeled = $1 } NR == 1 { first = $1 } END { print peeled ? peeled : first }' <<<"$refs")"
	label=$ref
	if [[ ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
		echo "install: full-lint has no tag or branch '$ref'" >&2
		exit 2
	fi
}

if [[ -n "${FULL_LINT_DIR:-}" ]]; then
	dir=$FULL_LINT_DIR
	if [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then
		sha=$ref label=""
	else
		sha="$(git -C "$dir" rev-parse HEAD)" label="${ref:-main}"
	fi
else
	resolve_ref
	dir="${XDG_CACHE_HOME:-$HOME/.cache}/full-lint/$sha"
	if [[ ! -d "$dir" ]]; then
		# The same fetch-then-rename as the ./gates stub, so both share the
		# cache entry and an interrupted fetch leaves none.
		mkdir -p "${dir%/*}"
		tmp="$(mktemp -d "$dir.fetch.XXXXXX")"
		trap 'rm -rf "$tmp"' EXIT
		checkout="$tmp/$sha"
		mkdir "$checkout"
		git -C "$checkout" init -q
		git -C "$checkout" fetch -q --depth 1 "$repo" "$sha"
		git -C "$checkout" -c advice.detachedHead=false checkout -q FETCH_HEAD
		# Move into the cache parent to avoid nesting inside a winner.
		if ! publish_error="$(mv -f "$checkout" "${dir%/*}" 2>&1)" && [[ ! -d "$dir/.git" ]]; then
			echo "install: cannot publish cache: $publish_error" >&2
			exit 1
		fi
		rm -rf "$tmp"
		trap - EXIT
	fi
fi

if [[ ! -f "$dir/lib/init.sh" ]]; then
	echo "install: full-lint ${label:-$sha} predates the install command; pass a newer --ref" >&2
	exit 2
fi
export FULL_LINT_SHA=$sha FULL_LINT_TAG=$label
exec "$dir/bin/full-lint" "$lang" init "${forges[@]}"
