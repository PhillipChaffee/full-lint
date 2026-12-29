"""Check resolved workspace members, lint levels and lock integrity as Cargo sees them."""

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


def lint_levels(document: dict) -> dict[tuple[str, str], object]:
    """Map each workspace lint to its level."""
    tables = document.get("workspace", {}).get("lints", {})
    return {(tool, lint): level
            for tool, lints in tables.items() for lint, level in lints.items()}


def check_lint_table(manifest_path: Path) -> bool:
    """Require the managed block to hold every lint level Cargo reads.

    lib/drift.sh checks the block line by line; this compares it with the
    parsed manifest, where a table after the block also counts.
    """
    text = manifest_path.read_text()
    _, begin, rest = text.partition("# >>> full-lint managed")
    block, end, _ = rest.partition("# <<< full-lint managed")
    if not begin or not end:
        return True  # lib/drift.sh reports the missing marker
    managed = lint_levels(tomllib.loads("#" + block))
    read = lint_levels(tomllib.loads(text))
    problems = []
    for tool, lint in sorted(read.keys() - managed.keys()):
        problems.append(f"[workspace.lints.{tool}] {lint} is set outside the managed block; "
                        'move it inside with "# exception: <reason>", or delete it')
    for tool, lint in sorted(managed.keys() - read.keys()):
        problems.append(f"[workspace.lints.{tool}] {lint} is in the managed block, but cargo does not read it")
    for tool, lint in sorted(managed.keys()):
        # rustc and clippy read both spellings as one lint.
        plain = lint.replace("-", "_")
        if plain != lint and (tool, plain) in managed:
            problems.append(f"[workspace.lints.{tool}] {lint} and {plain} are the same lint")
    for problem in problems:
        print(f"{manifest_path}: error: {problem}")
    return not problems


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
    if not check_lock and not check_lint_table(Path("Cargo.toml")):
        return 1
    roots = {Path("Cargo.toml")}
    if check_lock:
        roots.update(path for path in local_manifests()
                     if path.with_name("Cargo.lock").exists())
    return int(not all(check_workspace(path, check_lock=check_lock)
                       for path in sorted(roots)))


if __name__ == "__main__":
    sys.exit(main())
