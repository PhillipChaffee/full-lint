#!/usr/bin/env bash
# Sets up a new repo the documented way and proves two things about it: every
# gate passes on it as installed, and every gate fails once the defect it
# exists for is seeded, printing that defect. A gate with no defect below
# fails the test, so a new gate cannot arrive unproven.
#
# Needs the network and the pinned tools (`./gates tools`).
#
# tests/gates-can-fail/<language>.sh defines new_repo, defect and bypasses.
# Usage: tests/gates-can-fail.sh <language>
# shellcheck disable=SC2016 # the seeded sources hold a literal $
set -uo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
lang=${1:?usage: tests/gates-can-fail.sh <language>}
work="$(mktemp -d)"
trap 'cd "$root" && rm -rf "$work"' EXIT
export FULL_LINT_DIR="$root" npm_config_update_notifier=false
export root lang work

commit() {
	git add -A && git -c user.name=Test -c user.email=test@example.org -c commit.gpgsign=false commit -qm "$1"
}

# Each defect sets `reason`, a pattern the failing gate has to print. Empty
# means the gate's tool prints none; `evidence` then has to hold instead.
defect_shared() {
	local n
	case $1 in
	spell-check)
		# Split, or full-lint's own spell check would read them here.
		printf 'We rec%s it.\n' ieve >>README.md
		reason='rec''ieve'
		;;
	markdown-lint)
		echo '#no space' >>README.md
		reason='MD018'
		;;
	link-check)
		echo '[gone](gone.md)' >>README.md
		reason='gone\.md'
		;;
	secret-scan)
		# Made here, so this file holds no token of its own.
		echo "token = \"ghp_$(openssl rand -hex 18)\"" >notes.txt
		commit "Add a token"
		reason='leaks found'
		;;
	duplication)
		for n in $(seq 12); do echo "export const f$n = (x) => x * $n + (x % 7) - $((n * 3));"; done | tee copy-a.js >copy-b.js
		reason='copy-[ab]\.js'
		;;
	shell-lint)
		printf '#!/bin/sh\necho $1\n' >run.sh
		git add run.sh
		reason='SC2086'
		;;
	shell-format)
		printf '#!/bin/sh\nif true;then echo ok;fi\n' >run.sh
		git add run.sh
		reason='run\.sh'
		;;
	workflow-yaml-lint)
		printf 'on: push\non: push\n' >.github/workflows/twice.yml
		reason='duplication of key'
		;;
	workflow-lint)
		printf 'on: push\njobs:\n  a:\n    runs-on: no-such-runner\n    steps:\n      - run: echo ok\n' >.github/workflows/label.yml
		reason='no-such-runner'
		;;
	workflow-lint/yaml)
		printf 'on: push\njobs:\n  a:\n    runs-on: no-such-runner\n    steps:\n      - run: echo ok\n' >.github/workflows/label.yaml
		reason='no-such-runner'
		;;
	*) return 1 ;;
	esac
}

# prove <gate>[/<another way past it>]
prove() {
	local gate=${1%%/*} reason='' evidence='' out rc
	cp -R "$work/fresh" "$work/${1//\//-}" && cd "$work/${1//\//-}" || return 1
	if ! defect "$1"; then
		echo "FAIL  $1 has no defect in tests/gates-can-fail/$lang.sh"
		return 1
	fi
	if git diff --quiet Bootstrapped && [[ -z "$(git status --porcelain)" ]]; then
		echo "FAIL  $1: seeding its defect changed nothing"
		return 1
	fi
	out="$(./gates "$gate" 2>&1)"
	rc=$?
	if [[ "$rc" -ne 0 ]] && grep -qE "^FAIL +$gate\$" <<<"$out" && grep -qE -- "$reason" <<<"$out" && eval "${evidence:-true}"; then
		echo "PASS  $1 fails on its defect"
		return 0
	fi
	echo "FAIL  $1: exit $rc with its defect seeded, want a failure that prints /$reason/ $evidence"
	printf '%s\n' "$out" | sed 's/^/      /'
	return 1
}

# shellcheck source=/dev/null # one file per language
source "$root/tests/gates-can-fail/$lang.sh" || exit 1
export -f commit defect_shared defect prove

mkdir "$work/fresh" && cd "$work/fresh" || exit 1
if ! new_repo >"$work/new.log" 2>&1; then
	echo "FAIL  the new repo installs"
	sed 's/^/      /' "$work/new.log"
	exit 1
fi
printf '# fresh\n\nA counter to try the gates on.\n' >README.md
commit Bootstrap && git tag Bootstrapped
if ! ./gates >"$work/fresh.log" 2>&1; then
	echo "FAIL  every gate passes on a new repo"
	sed 's/^/      /' "$work/fresh.log"
	exit 1
fi
echo "PASS  every gate passes on a new repo"

bypasses+=(workflow-lint/yaml)
if { ./gates list | awk '$1 == "code" || $1 == "hygiene" { print $2 }' && printf '%s\n' "${bypasses[@]}"; } | xargs -P "$(nproc)" -I{} bash -c 'prove {}'; then
	echo "every $lang gate passes on a new repo and fails on its defect"
else
	echo "some $lang gates are unproven"
	exit 1
fi
