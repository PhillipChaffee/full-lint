"""Validate the committed dependency lock before starting concurrent Swift checks."""

import json
import subprocess
import tempfile
from pathlib import Path

manifest = subprocess.check_output(["swift", "package", "dump-package"])
if json.loads(manifest)["dependencies"]:
    lock = Path("Package.resolved")
    prefix = subprocess.check_output(["git", "rev-parse", "--show-prefix"], text=True).strip()
    committed = subprocess.check_output(["git", "show", "HEAD:" + prefix + lock.name])
    if not lock.is_file() or lock.read_bytes() != committed:
        raise SystemExit("Package.resolved must match the committed dependency lock")
    with tempfile.TemporaryDirectory() as build:
        subprocess.run(["swift", "package", "--scratch-path", build, "--force-resolved-versions",
                        "show-dependencies", "--format", "json"], stdout=subprocess.DEVNULL, check=True)
