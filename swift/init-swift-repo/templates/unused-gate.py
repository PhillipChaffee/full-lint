"""Enforce findings emitted as warnings by the pinned Swift dependency audit."""

import json
import subprocess
import sys

output = subprocess.check_output(["swift-dependency-audit", ".", "--output-format", "json"])
targets = json.loads(output)["targets"]
if not targets:
    sys.exit("Missing Swift target audit")
failed = False
for target in targets:
    for kind in ("missingDependencies", "redundantDirectDependencies", "unusedDependencies"):
        if target[kind]:
            print(f"{target['name']} {kind}: {target[kind]}")
            failed = True
sys.exit(int(failed))
