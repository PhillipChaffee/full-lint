#!/usr/bin/env bash
# Check the actual outcome for every mutation in the simulator test report.
set -euo pipefail
python3 "$(dirname "$0")/locked-resolution.py"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 - "$work/config.yml" "${SWIFT_SCHEME:?set SWIFT_SCHEME}" "${IOS_SIMULATOR_ID:?set IOS_SIMULATOR_ID}" <<'PY'
import json
import sys
from pathlib import Path

command = {"executable": "/usr/bin/xcodebuild", "arguments": [
    "test", "-disableAutomaticPackageResolution", "-onlyUsePackageVersionsFromResolvedFile",
    "-scheme", sys.argv[2], "-destination", "platform=iOS Simulator,id=" + sys.argv[3],
    "-parallel-testing-enabled", "NO",
]}
Path(sys.argv[1]).write_text(json.dumps(command))
PY
muter run --skip-update-check --configuration "$work/config.yml" --format json --output "$work/result.json"
python3 - "$work/result.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as source:
    report = json.load(source)
operators = [op for file in report["fileReports"] for op in file["appliedOperators"]]
if not operators or len(operators) != report["totalAppliedMutationOperators"]:
    sys.exit("No complete mutant execution report")
if any(operator["testSuiteOutcome"] != "failed" for operator in operators):
    sys.exit("A mutant survived or lacked a failing test")
print(f"Killed {len(operators)} of {len(operators)} tested mutants")
PY
