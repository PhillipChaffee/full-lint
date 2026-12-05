"""Build the test runner's locked profiling runtime for intermediate Wasm libraries."""

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tomllib


def metadata(manifest, *options):
    """Resolve a manifest using the pinned coverage compiler."""
    return json.loads(subprocess.check_output([
        "cargo", "+" + nightly, "metadata", "--format-version", "1",
        "--manifest-path", str(manifest), *options,
    ]))


nightly, consumer, directory = sys.argv[1:]
work = Path(directory)
graph = metadata(consumer, "--locked")
packages = graph["packages"]
runtime, = [item for item in packages if item["name"] == "minicov"]
lock = Path(graph["workspace_root"]) / "Cargo.lock"
permitted = {(item["name"], item["version"], item.get("checksum"))
             for item in tomllib.loads(lock.read_text())["package"]}
(work / "src").mkdir(parents=True)
(work / "src/lib.rs").write_text("pub use minicov;\n")
manifest = work / "Cargo.toml"
manifest.write_text(
    '[package]\nname = "full-lint-coverage-runtime"\nversion = "0.0.0"\nedition = "2021"\n'
    '[dependencies]\nminicov = "=' + runtime["version"] + '"\n'
)
shutil.copyfile(lock, work / "Cargo.lock")
metadata(manifest, "--offline")
for item in tomllib.loads((work / "Cargo.lock").read_text())["package"]:
    if item.get("source") and (item["name"], item["version"], item.get("checksum")) not in permitted:
        raise SystemExit(f"Profiling dependency outside the consumer lock: {item['name']}")
target = "wasm32-unknown-unknown"
build = work / "target"
subprocess.run(["cargo", "+" + nightly, "build", "--locked", "--offline",
                "--manifest-path", str(manifest), "--target", target, "--target-dir", str(build)],
               check=True, stdout=sys.stderr)
archive, = (build / target / "debug/deps").glob("libminicov-*.rlib")
print(archive)
