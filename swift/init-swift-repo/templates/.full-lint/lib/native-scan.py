"""Scan every recognized consumer lockfile, delegating only the specified native inputs."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

language, licenses = sys.argv[1:]
root = Path.cwd().resolve()
android_inputs = {root / name for name in (
    "gradle.lockfile", "buildscript-gradle.lockfile", "gradle/verification-metadata.xml")}
with tempfile.TemporaryDirectory() as work:
    output = Path(work) / "osv.json"
    status = subprocess.run(["osv-scanner", "scan", "-r", ".", "--all-packages",
                             "--allow-no-lockfiles", "--licenses=" + licenses,
                             "--format=json", "--output-file=" + str(output)]).returncode
    if status not in (0, 1):
        sys.exit(status)
    android_results = []
    results = json.loads(output.read_text())["results"]
    if results is None and status == 0:
        results = []
    if not isinstance(results, list) or status == 1 and not results:
        sys.exit("Invalid OSV package results")
    for result in results:
        source = Path(result["source"]["path"]).resolve()
        if language == "kotlin" and source in android_inputs:
            android_results.append(result)
            continue
        for package in result["packages"]:
            if package.get("vulnerabilities") or package.get("license_violations"):
                sys.exit(f"Dependency finding in {source}: {package['package']}")
    if language == "kotlin":
        output.write_text(json.dumps({"results": android_results}))
        subprocess.run([sys.executable, root/"license-gate.py", output, root/"gradle.lockfile",
                        root/"gradle/verification-metadata.xml"], check=True)
