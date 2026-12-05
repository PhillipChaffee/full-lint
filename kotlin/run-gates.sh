#!/usr/bin/env bash
# Run the Android adapter gates from the Gradle library root.
# shellcheck disable=SC1091,SC2016,SC2154
set -uo pipefail
FULL_LINT_ROOT="$(cd "$(dirname "$0")/.full-lint" && pwd -P)"
export FULL_LINT_ROOT
source "$FULL_LINT_ROOT/lib/run.sh"
source "$FULL_LINT_ROOT/lib/configs.sh"
source "$FULL_LINT_ROOT/lib/hygiene.sh"
config_add .typos.toml .typos.toml
gate code toolchain 'gradle --version | grep -Fx "Gradle 9.6.0"'
gate code lint 'java -jar "$KOTLIN_TOOLS/detekt.jar" --build-upon-default-config --config detekt.yml --input src'
gate code file-length 'python3 file-size.py'
gate code format 'java -jar "$KOTLIN_TOOLS/ktlint.jar" "src/**/*.kt"'
gate code android 'gradle --dependency-verification=strict lintDebug buildHealth createDebugCoverageReport && python3 coverage-gate.py build/reports/coverage/androidTest/debug/connected/report.xml'
gate code dependencies 'python3 "$FULL_LINT_ROOT/lib/native-scan.py" kotlin "$license_allow"'
gate code todo-policy 'rc=0; git -c submodule.recurse=false grep --untracked -nE "TODO|FIXME" -- "*.kt" "*.kts" || rc=$?; test "$rc" -eq 1'
register_hygiene language-supplies-dependency-scans
gate hygiene source-duplication 'jscpd --config "$(cfg .jscpd.json)" src'
indices=$(select_gates "$@") || exit 2
read -r -a selected <<<"$(echo "$indices" | tr '\n' ' ')"
run_gates 0 "${selected[@]}"
