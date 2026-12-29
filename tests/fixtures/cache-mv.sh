#!/usr/bin/env bash
# Limit test publication to portable mv syntax and inject failures at rename time.
set -euo pipefail
if [[ "$1" == -T ]]; then
	echo "fixture: nonportable mv -T" >&2
	exit 1
fi
if [[ "$1" == -f ]]; then shift; fi
case "${CACHE_MOVE_TEST:-}" in
winner)
	cp -R "$1" "$2/"
	echo winner >"$2/${1##*/}/winner"
	;;
failure)
	echo "fixture: cache publication failed" >&2
	exit 1
	;;
esac
exec /bin/mv -f "$@"
