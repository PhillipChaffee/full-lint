---
name: init-python-repo
description: >-
  Initializes a new Python repository with the strictest workable enforcement
  stack: ruff with ALL-minus-documented-ignores plus Google-convention docstring
  enforcement (D), mypy --strict with warn_unreachable beyond it, ruff format,
  complexipy as the cognitive-complexity gate at 15, an effective-lines-gate.sh
  file-length gate that fails above 1000 effective lines, and pytest-cov with
  branch coverage gated at >=95% by fail_under. Use when the user asks to
  initialize, bootstrap, or set up a new Python project or repository with
  strict linting, docstring requirements, type checking, complexity and
  file-length limits, and a code-coverage gate.
---

# Initialize a strict Python repository

Sets up a brand-new Python repository so that `ruff check .` fails on any
lint or docstring violation (including every undocumented module, class,
method, function, or package), `mypy .` runs `--strict` plus
`warn_unreachable`, `ruff format --check .` is clean, `complexipy .` fails
on any function above cognitive complexity 15, `./effective-lines-gate.sh`
fails on any file above 1000 effective lines, and `pytest` fails the
build when branch coverage drops under 95%. Read this repo's
`python/README.md` for the reasoning behind every piece; the steps below
assume that reasoning and only record the work.

# Preconditions

One repository, one language: the init skills all write `.github/workflows/ci.yml` (and `mutation.yml` where shipped), so initializing two languages into one repo silently overwrites the first folder's workflows.

- The project's Python with `python -m venv`, and network access to PyPI for
  the ten pinned tools. They support Python 3.10 and newer.
- You know the project name and it is valid in both places it appears
  (PEP 508 `name`, importable package directory).

# The project owns its language version

Never set, raise or lower the project's Python version, and never change it to
make a gate pass. ci.yml and mutation.yml read it from `.python-version`.

- Keep an existing `.python-version`. If there is none, write the lowest
  version the project already supports (its `requires-python` floor, or the
  version its CI runs).
- Keep an existing `requires-python`. Merge the template's `[tool.*]` tables
  into an existing pyproject.toml instead of copying over it.
- A new project uses the version the user names, or else the installed
  `python3`. Write that to `.python-version` and as the `requires-python`
  floor.

If a pinned tool does not support the project's version, use the newest
release of that tool that does. If none exists, leave its gate out and tell
the user which gate is missing and why.

# Steps

1. Create the skeleton: `.python-version` as above, the package directory
   `<name>/` with `__init__.py`, a `tests/` directory, and a `.venv` built
   with that version (`python -m venv .venv`).
2. Install the pinned tools into the venv:
   `pip install "ruff==0.16.6" "mypy==2.3.1" "complexipy==8.0.1" "pytest==9.1.1"
   "pytest-cov==7.1.0" "coverage[toml]==7.16.0" "deptry==0.25.1"
   "vulture==2.16" "import-linter==2.15" "mutmut==3.8.0"` — these pins feed
   `requirements.in`, and `requirements-lock.txt` (which ci.yml and
   mutation.yml install with --require-hashes) resolves the full tree by hash.
3. Copy the templates from this skill's `templates/` directory into the
   repository root: `pyproject.toml -> pyproject.toml`,
   `ci.yml -> .github/workflows/ci.yml` (create the directory),
   `mutation.yml -> .github/workflows/mutation.yml`,
   `run-gates.sh -> run-gates.sh` (then `chmod +x run-gates.sh`),
   `effective-lines-gate.sh -> effective-lines-gate.sh` (then
   `chmod +x effective-lines-gate.sh`),
   `.gitignore -> .gitignore`,
   `vulture-allowlist.py -> vulture-allowlist.py`,
   `.importlinter -> .importlinter`,
   `osv-scanner.toml -> osv-scanner.toml`,
   `requirements.in -> requirements.in`,
   `requirements-lock.txt -> requirements-lock.txt` (the Lockfile
   integrity CI step fails without it), and the shared hygiene copies
   (`lychee.toml`, `.typos.toml`, `.markdownlint-cli2.jsonc`,
   `.gitleaks.toml`, `.jscpd.json`, `.yamllint.yaml`) -> repository root.
   These are byte-copies of the canonical files.
4. Adapt the project name and the --cov token — both spell the same token so
   `grep -rn your_package` finds them: `[project] name` and the
   `--cov=<your_package>` token in
   `[tool.pytest.ini_options] addopts`. The package token also appears in
   `[tool.mutmut] source_paths` and the vulture and `.importlinter` package
   lines, so renaming the package directory must update those lines too —
   `pytest` and `mutmut run` fail loudly until the substitution is done.
   That is the template working as intended.
5. Run every gate and make each one pass or fail for a known, acceptable
   reason, in this order:
   - `ruff check .`
   - `ruff format --check .`
   - `mypy .`
   - `pytest`
   - `complexipy .` (any function above cognitive complexity 15 fails;
      remedy: extract a function)
   - `./effective-lines-gate.sh` (any file above 1000 effective lines
      fails; split the file by responsibility — never raise the threshold
      to pass the build)
   - `deptry .` (fires once `[project.dependencies]` declares dependencies;
      a template with no dependencies passes vacuously)
   - `vulture your_package vulture-allowlist.py` (the command carries the
      package name, so update it with the other `your_package` tokens)
   - `lint-imports` (the `root_package` line in `.importlinter` carries the
      package name, so update it with the other `your_package` tokens)
   - `pip install --require-hashes --dry-run -r requirements-lock.txt`
      (the lockfile-integrity gate; the copied lock must satisfy the hash
      check, and the CI step fails without the file)
   The mutation gate does not run in bootstrap: it is the scheduled nightly
   workflow (`mutation.yml`), so nothing to prove at init time beyond the
   workflow file being present.
   The D ruleset is this language's missing-docs equivalent: an undocumented
   module, class, method, function, or package FAILS `ruff check`; write the
   doc (what the signature cannot say), or scope a targeted
   `per-file-ignores` entry with a reason — never delete the rule to pass
   the build. Test files get the tests bar from the template's
   `per-file-ignores`; if the repo's layout differs, adapt the glob there.
   The cyclomatic-family rules (C901, PLR0911, PLR0912) are deliberately
   ignored in the template: cognitive complexity is the only complexity
   metric this stack gates. Test files carry no file-length relief — the
   effective-lines gate caps them identically.
6. Prove the coverage gate the way `python/README.md` records it: all tests
   passing must exit 0, and temporarily commenting ONE test out must fail
   `pytest` with `FAIL Required test coverage of 95.0% not reached` and a
   nonzero exit. Restore the test afterward.
7. Wire the free coverage badge: the `ci.yml` template already uploads the
   coverage report to Coveralls (`coverallsapp/github-action@v2` runs on
   the built-in GITHUB_TOKEN, free for a public repo). Add to the new repository's README:
   `![coverage](https://coveralls.io/github/OWNER/REPO/badge.svg?branch=main)`
   with OWNER/REPO replaced by the GitHub slug, after the first push. No repository secret is needed; a private repo would add a Coveralls
   repo token instead.
8. Commit everything in one bootstrap commit (message style is the repo's
   choice from here on).

# Gates

- After step 5, ALL ten commands run green (or a documented, pre-existing
   decision explains any red), and step 6 showed the gate failing under 95%.
- `mutation.yml` is present as `.github/workflows/mutation.yml`: the
  nightly mutation-score gate the README documents (floor 85, reason
  recorded there), never on the PR path.
- `scripts/verify-sync.sh` in this reference repo still passes: templates
  must be edits of the canonical files, not independent forks.
- If pip cannot install a pinned tool, or a gate cannot run in this
  environment, STOP and report the tooling failure; do not proceed with the
  gate quietly missing.
