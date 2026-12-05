"""Check the recursive reference scan with the frozen Android profile's scoped rules."""

import json
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
android = root / "kotlin/android"
locations = (android, root / "kotlin/init-kotlin-repo/templates")
with tempfile.TemporaryDirectory() as directory:
    output = Path(directory) / "scan.json"
    status = subprocess.run([
        "osv-scanner", "scan", "-r", ".", "--all-packages",
        "--licenses=" + sys.argv[1], "--format=json", "--output-file=" + str(output),
    ]).returncode
    if status not in (0, 1):
        sys.exit(status)
    groups = {base: [] for base in locations}
    for result in json.loads(output.read_text())["results"]:
        path = Path(result["source"]["path"]).resolve()
        for base in locations:
            if path in (base / "buildscript-gradle.lockfile", base / "gradle.lockfile",
                        base / "gradle/verification-metadata.xml"):
                groups[base].append(result)
                break
        else:
            for package in result["packages"]:
                if package.get("vulnerabilities") or package.get("license_violations"):
                    sys.exit(f"Dependency finding in {path}: {package['package']}")
    for base, results in groups.items():
        output.write_text(json.dumps({"results": results}))
        subprocess.run([sys.executable, android / "license-gate.py", output,
                        base / "gradle.lockfile", base / "gradle/verification-metadata.xml"], check=True)
        if base == android:
            subprocess.run([sys.executable, root / "tests/native-recursive-scan.py", output], check=True)
            subprocess.run([sys.executable, root / "tests/android-license-policy.py",
                            android / "license-gate.py", android, output], check=True)
