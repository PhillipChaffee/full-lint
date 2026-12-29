"""Run every declared WebAssembly coverage configuration from the workspace root."""

import subprocess
import tomllib
from pathlib import Path

with Path("full-lint-wasm.toml").open("rb") as config:
    targets = tomllib.load(config)["target"]
if not isinstance(targets, list) or not targets:
    raise SystemExit("full-lint-wasm.toml requires at least one [[target]]")
for target in targets:
    if set(target) - {"manifest", "package", "features", "default-features"}:
        raise SystemExit(f"Unknown Wasm target setting: {target}")
    defaults = target.get("default-features", True)
    if not isinstance(defaults, bool):
        raise SystemExit("default-features must be a boolean")
    subprocess.run(
        [
            str(Path(__file__).with_name("wasm-coverage.sh")),
            target["manifest"],
            target["package"],
            target.get("features", ""),
            "enabled" if defaults else "disabled",
        ],
        check=True,
    )
