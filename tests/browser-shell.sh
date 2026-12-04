#!/usr/bin/env bash
# Exercise the registered commands in the runner's conditional evaluation context.
set -euo pipefail
runner=$1
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q
printf '#!/bin/sh\necho %s\n' "\$1" >a.sh
printf '#!/bin/sh\nif true;then echo ok;fi\n' >b.sh
printf '#!/bin/sh\necho ok\n' >'space name.sh'
cp 'space name.sh' z.sh
git add .
add() {
	local name=$1 command=$2 expected
	case "$name" in
	shell-lint) expected=SC2086 ;;
	shell-format) expected=b.sh ;;
	esac
	if eval "$command" >result 2>&1; then
		echo "$name accepted an earlier failing file"
		return 1
	fi
	grep -F "$expected" result
	cp z.sh a.sh
	cp z.sh b.sh
	eval "$command"
	printf '#!/bin/sh\necho %s\n' "\$1" >a.sh
	printf '#!/bin/sh\nif true;then echo ok;fi\n' >b.sh
}
grep -E '^add "shell-(lint|format)"' "$runner" >commands
test "$(wc -l <commands)" -eq 2
# shellcheck disable=SC1091 # commands contains the actual gate registrations
source ./commands
