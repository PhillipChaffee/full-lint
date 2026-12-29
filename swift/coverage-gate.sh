#!/usr/bin/env bash
# Run the selected adapter's Swift package scheme on a concrete iOS simulator.
set -euo pipefail
scheme=${1:?missing Swift package scheme}
simulator=${2:?missing iOS simulator UUID}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 "$(dirname "$0")/locked-resolution.py"
xcodebuild test -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile -scheme "$scheme" -destination "platform=iOS Simulator,id=$simulator" \
	-enableCodeCoverage YES -parallel-testing-enabled NO -derivedDataPath "$work/build" \
	-resultBundlePath "$work/results.xcresult"
profile="$work/build/Build/ProfileData/$simulator/Coverage.profdata"
swift package --force-resolved-versions describe --type json >"$work/package.json"
python3 - "$work" "$profile" <<'PY'
import json
import subprocess
import sys
from pathlib import Path

work = Path(sys.argv[1])
with (work / "package.json").open(encoding="utf-8") as manifest:
    package = json.load(manifest)
# Xcode suppresses dependency diagnostics. Setting warnings-as-errors globally
# conflicts with that suppression, so enforce warnings on our own build results.
build = json.loads(subprocess.check_output([
    "xcrun", "xcresulttool", "get", "build-results", "--path", str(work / "results.xcresult"),
]))
names = {name for target in package["targets"] for name in (target["name"], target["c99name"])}
for warning in build["warnings"] + build["analyzerWarnings"]:
    if not warning.get("targetName") or warning["targetName"] in names:
        sys.exit(f"Build warning: {warning['message']}")
targets = [target for target in package["targets"] if target["type"] == "library"]
if not targets:
    sys.exit("No production library targets in the adapter package")
for target in targets:
    product = work / "build/Build/Products/Debug-iphonesimulator" / (target["c99name"] + ".o")
    output = subprocess.check_output([
        "xcrun", "llvm-cov", "export", str(product), "-summary-only",
        "-instr-profile=" + sys.argv[2],
    ])
    data, = json.loads(output)["data"]
    for metric in ("lines", "regions", "functions"):
        counts = data["totals"][metric]
        covered, total = counts["covered"], counts["count"]
        print(f"{target['name']} {metric}: {covered}/{total}", flush=True)
        if not total or covered * 100 < 95 * total:
            sys.exit(f"{target['name']}: {metric} below 95% or missing")
PY
