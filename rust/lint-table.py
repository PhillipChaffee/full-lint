"""Check that the managed block in Cargo.toml holds every lint level Cargo reads."""

from pathlib import Path
import re
import sys
import tomllib

# The markers lib/drift.sh writes around the block.
MANAGED_BLOCK = re.compile(r"^# >>> full-lint managed.*?\n(.*?)^# <<< full-lint managed",
                           re.MULTILINE | re.DOTALL)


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
    block = MANAGED_BLOCK.search(text)
    if block is None:
        return True  # lib/drift.sh reports the missing marker
    managed = lint_levels(tomllib.loads(block[1]))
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


if __name__ == "__main__":
    sys.exit(0 if check_lint_table(Path("Cargo.toml")) else 1)
