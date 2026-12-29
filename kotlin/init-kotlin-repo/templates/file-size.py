"""Limit complete Kotlin source files, including files of top-level declarations."""

from pathlib import Path
import sys

failed = False
for path in Path("src").rglob("*.kt"):
    lines = len(path.read_text().splitlines())
    if lines > 500:
        print(f"{path}: {lines} lines exceeds 500")
        failed = True
sys.exit(int(failed))
