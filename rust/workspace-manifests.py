"""Check resolved workspace members and lock integrity using Cargo's own resolver."""

import json
from pathlib import Path
import subprocess
import sys
import tomllib


def check_workspace(manifest_path: Path, *, check_lock: bool) -> bool:
    """Check every package selected by Cargo, including implicit path members."""
    with manifest_path.open("rb") as manifest:
        document = tomllib.load(manifest)
    if not check_lock and not document.get("workspace", {}).get("members") and not any(
        entry.name == "Cargo.toml" and entry != manifest_path
        for entry in local_manifests()
    ):
        return True
    command = ["cargo", "metadata", "--locked", "--format-version", "1",
               "--manifest-path", str(manifest_path)]
    if not check_lock:
        command.append("--no-deps")
    metadata = json.loads(subprocess.check_output(command))
    members = set(metadata["workspace_members"])
    valid = True
    for package in metadata["packages"]:
        if package["id"] in members:
            path = Path(package["manifest_path"])
            with path.open("rb") as manifest:
                inherits = tomllib.load(manifest).get("lints", {}).get("workspace")
            if inherits is not True:
                print(f"{path}: must inherit workspace lints", file=sys.stderr)
                valid = False
    return valid


def local_manifests() -> list[Path]:
    """Find first-party manifests without traversing build output or vendored code."""
    paths = subprocess.check_output([
        "git", "ls-files", "-z", "--cached", "--others", "--exclude-standard",
        "--", "*Cargo.toml", ":(exclude,glob)**/vendor/**"
    ])
    return [Path(raw.decode()) for raw in paths.split(b"\x00") if raw]


def main() -> int:
    """Return failure for a stale lock or any member bypassing workspace lints."""
    check_lock = "--inheritance-only" not in sys.argv
    roots = {Path("Cargo.toml")}
    if check_lock:
        roots.update(path for path in local_manifests()
                     if path.with_name("Cargo.lock").exists())
    return int(not all(check_workspace(path, check_lock=check_lock)
                       for path in sorted(roots)))


if __name__ == "__main__":
    sys.exit(main())
