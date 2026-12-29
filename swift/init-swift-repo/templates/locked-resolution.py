"""Validate the dependency lock before starting concurrent Swift checks."""

import json
import subprocess
import tempfile
from pathlib import Path

manifest = subprocess.check_output(["swift", "package", "dump-package"])
if json.loads(manifest)["dependencies"]:
    lock = Path("Package.resolved")
    prefix = subprocess.check_output(["git", "rev-parse", "--show-prefix"], text=True).strip()
    head = subprocess.run(["git", "symbolic-ref", "--quiet", "--no-recurse", "HEAD"],
                          text=True, stdout=subprocess.PIPE, check=False)
    branch = head.stdout.strip()
    unborn = head.returncode == 0 and branch.startswith("refs/heads/") and subprocess.run(
        ["git", "show-ref", "--exists", branch], stderr=subprocess.DEVNULL, check=False
    ).returncode == 2
    reference = ":" if unborn else "HEAD:"
    expected = subprocess.run(["git", "show", reference + prefix + lock.name],
                              stdout=subprocess.PIPE, check=False)
    if expected.returncode or not lock.is_file() or lock.read_bytes() != expected.stdout:
        origin = "staged" if unborn else "committed"
        raise SystemExit(f"Package.resolved must match the {origin} dependency lock")
    with tempfile.TemporaryDirectory() as build:
        subprocess.run(["swift", "package", "--scratch-path", build, "--force-resolved-versions",
                        "show-dependencies", "--format", "json"], stdout=subprocess.DEVNULL, check=True)
