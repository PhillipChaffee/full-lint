"""Exercise native consumer entrypoints with controlled OSV findings and exit codes."""

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[1]
baseline = json.loads(Path(sys.argv[1]).read_text())
for language in ("kotlin", "swift"):
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        shutil.copytree(root/language/f"init-{language}-repo/templates", work, dirs_exist_ok=True)
        test_bin = work/"test-tools"
        test_bin.mkdir()
        scanner = test_bin/"osv-scanner"
        scanner.write_text("""#!/usr/bin/env python3
import os, pathlib, shutil, sys
output = next(value.split("=", 1)[1] for value in sys.argv if value.startswith("--output-file="))
import json
report = json.loads(pathlib.Path("test-report.json").read_text())
if "-r" not in sys.argv:
    report["results"] = report["results"][:-1]
pathlib.Path(output).write_text(json.dumps(report))
sys.exit(int(os.environ["SCANNER_STATUS"]))
""")
        scanner.chmod(0o755)
        for result in baseline["results"]:
            name = Path(result["source"]["path"]).name
            result["source"]["path"] = str(work/("gradle/verification-metadata.xml" if name.endswith(".xml") else name))
        tooling = work/"generator/package-lock.json"
        tooling.parent.mkdir()
        tooling.write_text('{"lockfileVersion":3,"packages":{}}')
        extra = {"source": {"path": str(tooling)}, "packages": [
            {"package":{"name":"fixture","version":"1","ecosystem":"npm"},
             "licenses":["MIT"]}]}
        for case in ("clean", "error", "license", "advisory"):
            package = extra["packages"][0]
            package["license_violations"] = ["UNKNOWN"] if case == "license" else []
            package["vulnerabilities"] = [{"id":"fixture"}] if case == "advisory" else []
            (work/"test-report.json").write_text(json.dumps({"results":
                (baseline["results"] if language == "kotlin" else []) + [extra]}))
            env = dict(os.environ, PATH=str(test_bin)+":"+os.environ["PATH"],
                       SCANNER_STATUS=str(42 if case == "error" else int(case != "clean")))
            command = ["./run-gates.sh", "dependencies" if language == "kotlin" else "recursive-dependencies"]
            result = subprocess.run(command, cwd=work, env=env, capture_output=True)
            if (result.returncode == 0) != (case == "clean"):
                sys.exit(f"{language} {case}: {result.stdout.decode()} {result.stderr.decode()}")
            print(f"PASS {language} {case}")
