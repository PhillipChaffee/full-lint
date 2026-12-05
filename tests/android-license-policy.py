"""Check the full Android scan and challenge the build-only exception boundaries."""

import copy
import json
import subprocess
import sys
import tempfile
from pathlib import Path

policy, fixture, evidence = map(Path, sys.argv[1:])
target = "com.googlecode.juniversalchardet:juniversalchardet:1.0.3"
original_report = json.loads(evidence.read_text())
for mutation in ("control", "release", "scope", "version", "hash", "additional-hash",
                 "trusted-artifact", "artifact", "advisory", "missing"):
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        report = copy.deepcopy(original_report)
        for relative in ("buildscript-gradle.lockfile", "gradle.lockfile", "gradle/verification-metadata.xml"):
            destination = root / relative
            destination.parent.mkdir(exist_ok=True)
            contents = (fixture / relative).read_text()
            if mutation in ("scope", "release") and relative == "gradle.lockfile":
                contents += target + "=" + ("releaseRuntimeClasspath" if mutation == "release" else "futureTool") + "\n"
            if mutation == "version":
                contents = contents.replace(target, target[:-1] + "4")
            if mutation == "hash":
                contents = contents.replace("757bfe906193b8b651e79dc26cd67d6b55d0770a2cdfb0381591504f779d4a76", "0" * 64)
            if mutation == "artifact":
                contents = contents.replace('name="juniversalchardet-1.0.3.jar"', 'name="added.jar"')
            if mutation == "additional-hash" and relative.endswith(".xml"):
                start = contents.index('<sha256 value="757bfe')
                contents = contents[:start] + contents[start:].replace(
                    "/>", '><also-trust value="' + "0" * 64 + '"/></sha256>', 1)
            if mutation == "trusted-artifact" and relative.endswith(".xml"):
                contents = contents.replace("</configuration>", '<trusted-artifacts><trust group="example"/></trusted-artifacts></configuration>')
            destination.write_text(contents)
        if mutation == "missing":
            report["results"].pop()
        for result in report["results"]:
            result["source"]["path"] = str(root / ("gradle/verification-metadata.xml" if result["source"]["path"].endswith(".xml") else Path(result["source"]["path"]).name))
            for item in result["packages"]:
                if mutation == "advisory" and item["package"]["name"] == target.rsplit(":", 1)[0]:
                    item["vulnerabilities"] = [{"id": "synthetic-test-advisory"}]
        (root / "scan.json").write_text(json.dumps(report))
        process = subprocess.run([sys.executable, policy, root/"scan.json", root/"gradle.lockfile", root/"gradle/verification-metadata.xml"], capture_output=True)
        if (process.returncode == 0) != (mutation == "control"):
            raise SystemExit(f"{mutation}: {process.stderr.decode()}")
        print(f"PASS {mutation}")
