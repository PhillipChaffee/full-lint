"""Install the browser profile in a Rust consumer, preserving its root and history.

Runs from a full-lint checkout: templates/ holds only the files that differ from
the ones a TypeScript repo gets by reference.
"""

import argparse
import json
from pathlib import Path
import re
import subprocess

TEMPLATES = Path(__file__).resolve().parent / "templates"
TYPESCRIPT = TEMPLATES.parents[1]
FULL_LINT = TYPESCRIPT.parent


def swap(text: str, old: str, new: str) -> str:
    """Replace old, which has to be there: these files also change for other reasons."""
    if old not in text:
        raise ValueError(f"browser.py finds nothing to replace: {old!r}")
    return text.replace(old, new)


def swap_line(text: str, start: str, new: str) -> str:
    """Replace each line from start to its end; start has to be there."""
    return swap(re.sub(re.escape(start) + ".*", lambda _: start, text), start, new)


def environment_config(lib: str) -> str:
    """Keep each browser realm's globals within its own source subtree."""
    return swap((TEMPLATES / "tsconfig.realm.json").read_text(), "BROWSER_REALM", lib)


def install(root: Path, directory: str, name: str) -> None:
    """Derive the browser package and its complete CI jobs from canonical templates."""
    if not re.fullmatch(r"[a-z0-9][a-z0-9/-]*", directory) or "//" in directory:
        raise ValueError("use a relative package path of lowercase directory names")
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", name):
        raise ValueError("expected a kebab-case npm package name")
    package = root / directory
    if not package.resolve().is_relative_to(root):
        raise ValueError("package directory escapes the worktree")
    files = {
        package / source.name: source.read_text()
        for source in (TYPESCRIPT / "eslint.config.mjs", TYPESCRIPT / ".prettierignore",
                       TEMPLATES / "vitest.config.ts")
    }
    manifest = json.loads((TYPESCRIPT / "package.json").read_text())
    manifest["name"] = name
    manifest["scripts"]["typecheck"] = " && ".join(
        f"tsc --noEmit -p {project}" for project in (
            ".", "src/window", "src/worker"
        )
    )
    files[package / "package.json"] = json.dumps(manifest, indent=2) + "\n"
    lock = json.loads((TYPESCRIPT / "package-lock.json").read_text())
    lock["name"] = lock["packages"][""]["name"] = name
    files[package / "package-lock.json"] = json.dumps(lock, indent=2) + "\n"
    files[package / "tsconfig.json"] = swap(
        (TYPESCRIPT / "scaffold/tsconfig.json").read_text(),
        '["src", "vitest.config.ts"]', '["src", "vitest.config.ts"],\n  "exclude": ["src/window", "src/worker"]'
    )
    for realm, lib in (("window", "DOM"), ("worker", "WebWorker")):
        files[package / "src" / realm / "tsconfig.json"] = environment_config(lib)
    entries = ["src/window/index.ts", "src/worker/index.ts"]
    files[package / "knip.jsonc"] = swap(
        (TEMPLATES / "knip.jsonc").read_text(), '"src/index.ts"', ", ".join(map(json.dumps, entries))
    )
    entry_pattern = r"^src/(window|worker)/index\\.ts$"
    cruiser = swap((TYPESCRIPT / ".dependency-cruiser.cjs").read_text(), r"^src/index\\.ts$", entry_pattern)
    files[package / ".dependency-cruiser.cjs"] = swap(
        cruiser, r'pathNot: ["node_modules", "\\.d\\.ts$"],',
        f'pathNot: [\n          "{entry_pattern}",\n          "node_modules",\n'
        + r'          "\\.d\\.ts$",'
        + '\n        ],'
    )
    workflow = swap((TEMPLATES / "ci.yml").read_text(), "name: CI", "name: Browser TypeScript")
    workflow = swap(workflow, "  test:\n", f"  test:\n    defaults:\n      run:\n        working-directory: {directory}\n")
    workflow = swap(workflow, "          cache: npm", f"          cache: npm\n          cache-dependency-path: {directory}/package-lock.json")
    # Rust's shared gate derives first-party package names from the workspace lock.
    # Its registry allowlist and scanner pins match the standalone TS profile.
    workflow = swap_line(workflow, "run: osv-scanner scan -r . --licenses=", "run: ./gates license-check")
    workflow = swap(workflow, "run: osv-scanner scan -r .\n", "run: ./gates advisories\n")
    markdown = "git ls-files -z --cached --others --exclude-standard -- '*.md' | xargs -0 -r markdownlint-cli2 --no-globs --"
    workflow = swap(workflow, 'markdownlint-cli2 "**/*.md"', markdown)
    runner = swap_line((TEMPLATES / "run-gates.sh").read_text(), 'add "markdown-lint" ', f'add "markdown-lint" "{markdown}"')
    runner = swap(runner, '"npm run ', f'"npm --prefix {directory} run ')
    runner = swap(runner, '"npm test"', f'"npm --prefix {directory} test"')
    runner = swap(runner, 'add "advisories" "osv-scanner scan -r ."', 'add "advisories" "./gates advisories"')
    runner = swap_line(runner, 'add "license-check" ', 'add "license-check" "./gates license-check"')
    files[root / "browser-gates.sh"] = runner
    files[root / ".github/workflows/browser-typescript.yml"] = swap(
        workflow, "file: coverage/lcov.info", f"file: {directory}/coverage/lcov.info"
    )
    files[package / ".gitignore"] = "node_modules/\ndist/\ncoverage/\n"
    for shared in (TEMPLATES / ".typos.toml", FULL_LINT / "shared/.markdownlint-cli2.jsonc",
                   FULL_LINT / ".gitleaks.toml", FULL_LINT / ".jscpd.json",
                   FULL_LINT / ".yamllint.yaml", FULL_LINT / "lychee.toml"):
        if not (root / shared.name).exists():
            files[root / shared.name] = shared.read_text()
    advisory_files = {root / "browser-gates.sh", root / ".github/workflows/browser-typescript.yml"}
    upgrades = set()
    for path, content in files.items():
        if not path.resolve().is_relative_to(root):
            raise ValueError(f"generated path escapes the worktree: {path}")
        if path.exists() and path.read_text() != content:
            if path in advisory_files and path.read_text() == content.replace("./gates advisories", "osv-scanner scan -r ."):
                upgrades.add(path)
                continue
            raise ValueError(f"existing file differs from generated profile: {path}")
    for path, content in files.items():
        if not path.exists() or path in upgrades:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
    (root / "browser-gates.sh").chmod(0o755)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory")
    parser.add_argument("package_name")
    args = parser.parse_args()
    worktree = subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True)
    install(Path(worktree.strip()).resolve(), args.directory, args.package_name)
