---
name: init-go-repo
description: >-
  Initializes a new Go repository with the strictest workable enforcement
  stack: golangci-lint v2 with the standard set plus hand-picked strict extras
  (gocritic style+performance tags, revive default rules with the exported
  rule, godoclint's deprecated and no-unused-link rules), gofumpt as the
  formatter gate, a pinned tool version, a
  coverage-gate.sh script that fails the build below 95% statement coverage
  with recorded proofs, and an effective-lines-gate.sh file-length gate that
  fails above 750 effective lines. Use when the user asks to initialize,
  bootstrap, or set up a new Go project or repository with strict linting,
  documentation enforcement, and a code-coverage gate.
---

# Initialize a strict Go repository

Sets up a brand-new Go repository so that `golangci-lint run` fails on any
undocumented exported item (revive `exported`), the gofumpt format check and
go vet run as errors, and `./coverage-gate.sh` fails the build below 95%
total statement coverage. Read this reference repo's `go/README.md` for the
reasoning behind every piece; the steps below assume that reasoning and only
record the work.

# Preconditions

One repository, one language: the init skills all write `.github/workflows/ci.yml` (and `mutation.yml` where shipped), so initializing two languages into one repo silently overwrites the first folder's workflows.

- An installed `go` command at 1.23 or newer, for `go mod tidy -diff`. This is
  the developer's tool, not the project's version: go.mod may name an older Go.
- You know the target directory and the module name (`go mod init` takes it).

# Steps

1. Create the repository: `go mod init <module-path>`, then `git init` unless
   already done.
2. Copy every template from this skill's `templates/` directory into the new
   repository root, byte-identical (they pair with the canonical files by the
   entries in `scripts/verify-sync.sh` of the strictest-setups repo):
   `.golangci.yml -> .golangci.yml`, `coverage-gate.sh -> coverage-gate.sh`
   (then `chmod +x coverage-gate.sh`), `effective-lines-gate.sh ->
   effective-lines-gate.sh` (then `chmod +x effective-lines-gate.sh`),
   `run-gates.sh -> run-gates.sh` (then `chmod +x run-gates.sh`),
   `ci.yml -> .github/workflows/ci.yml`, and the shared hygiene copies
   (`lychee.toml`, `.typos.toml`, `.markdownlint-cli2.jsonc`,
   `.gitleaks.toml`, `.jscpd.json`, `.yamllint.yaml`) -> repository root.
3. Leave the Go version alone. The project owns go.mod's `go` and `toolchain`
   lines, and ci.yml reads them. Never set, raise or lower them, and never
   change them to make a gate pass. In a new module `go mod init` has already
   written the installed version. If the pinned golangci-lint does not support
   the project's version, use the newest release that does and tell the user.
4. Install the pinned linter:
   `go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.13.2`
5. Run every gate and make each one pass or fail for a known, acceptable
   reason:
   - `golangci-lint config verify`
   - `go build ./...`
   - `go mod tidy -diff` (the go-native unused-dependency gate)
   - `golangci-lint fmt --diff`
   - `go vet ./...`
   - `golangci-lint run`
   - `go test ./...`
   - `./coverage-gate.sh`
   - `./effective-lines-gate.sh`
   revive `exported` means an undocumented exported item FAILS
   `golangci-lint run`; write the doc comment — never delete the rule to
   pass the build. The effective-lines gate means an over-cap Go file
   FAILS; split the file by responsibility — never raise the threshold to
   pass the build.
6. Review the hand-picked linters in `.golangci.yml` against what the project
   actually is (if it never touches HTTP, `noctx` rests; if it does not build
   dynamic errors, `err113` rests), and drop those with a one-line reason in
   the config. The standard set, revive/exported, gocritic tags, gofumpt, the
   coverage gate and the file-length gate are not negotiable.
7. Wire the free coverage badge: the `ci.yml` template already uploads
   cover.out to Coveralls (`coverallsapp/github-action@v2` runs on the
   built-in GITHUB_TOKEN, free for a public repo).
   Add to the new repository's README:
   `![coverage](https://coveralls.io/github/OWNER/REPO/badge.svg?branch=main)`
   with OWNER/REPO replaced by the GitHub slug, after the first push. No repository secret is needed; a private repo would add a Coveralls
   repo token instead.
8. Commit everything in one bootstrap commit (message style is the repo's
   choice from here on).

# Gates

- After step 5, ALL nine commands run green (or a documented, pre-existing
  decision explains any red).
- `scripts/verify-sync.sh` in this reference repo still passes: templates
  must be edits of the canonical files, not independent forks.
- If `./coverage-gate.sh` cannot run (a package cannot be instrumented, or
  the environment lacks the go toolchain), STOP and report the tooling
  failure; do not proceed with the gate quietly missing.
