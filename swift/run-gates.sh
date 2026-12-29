#!/usr/bin/env bash
# Run the iOS package checks and the reference hygiene checks by name or group.
# shellcheck disable=SC1091,SC2016,SC2154
set -uo pipefail
FULL_LINT_ROOT="$(cd "$(dirname "$0")/.full-lint" && pwd -P)"
export FULL_LINT_ROOT
source "$FULL_LINT_ROOT/lib/run.sh"
source "$FULL_LINT_ROOT/lib/configs.sh"
source "$FULL_LINT_ROOT/lib/hygiene.sh"
config_add .typos.toml .typos.toml
gate code toolchain 'swift --version | grep -F "Swift version 6.4.2" && xcodebuild -version | grep -Fx "Xcode 27.2"'
gate code lint 'swiftlint version | grep -Fx 0.65.1 && swiftlint lint --strict --no-cache --config .swiftlint.yml Sources Tests'
gate code format 'xcrun swift-format lint --strict --recursive Sources Tests Package.swift'
gate code coverage './coverage-gate.sh "${SWIFT_SCHEME:?set SWIFT_SCHEME}" "${IOS_SIMULATOR_ID:?set IOS_SIMULATOR_ID}"'
gate code imports './imports-gate.sh'
gate code unused-deps 'python3 unused-gate.py'
gate code dependencies 'python3 dependency-gates.py "$license_allow"'
gate code todo-policy 'rc=0; git -c submodule.recurse=false grep --untracked -nE "TODO|FIXME" -- "*.swift" || rc=$?; test "$rc" -eq 1'
# SwiftPM lockfiles need the dedicated Trivy and license gates above. The
# remaining repository hygiene tools run in the Linux job.
register_hygiene language-supplies-dependency-scans
gate hygiene recursive-dependencies 'python3 "$FULL_LINT_ROOT/lib/native-scan.py" swift "$license_allow"'
indices=$(select_gates "$@") || exit 2
read -r -a selected <<<"$(echo "$indices" | tr '\n' ' ')"
for index in "${selected[@]}"; do
	case "${gate_names[$index]}" in
	coverage | imports | unused-deps | dependencies)
		python3 locked-resolution.py || exit 1
		break
		;;
	esac
done
run_gates 0 "${selected[@]}"
