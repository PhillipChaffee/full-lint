---
name: init-rust-repo
description: >-
  Initializes a new Rust repository that adopts full-lint's strict Rust stack by
  reference to one pinned full-lint commit, not by copying configs: a committed
  ./gates stub, caller workflows for full-lint's reusable GitHub workflows (and a
  GitLab include when the repo lives on GitLab), and the managed Cargo.toml lint
  block. The repo keeps its own Rust version. The gates are clippy pedantic/nursery/cargo plus
  restriction picks, the rustdoc stable group and missing_docs denied, arborist
  cognitive complexity at 15, a 1000 effective-line file cap, cargo llvm-cov at
  >=95% on lines, regions and functions, cargo-deny, cargo-shear, and the shared
  hygiene gates, run the same way locally, on GitHub and on GitLab. Use when the
  user asks to initialize, bootstrap, or set up a new Rust project or repository
  with strict linting, documentation enforcement, and a code-coverage gate.
---

# Initialize a strict Rust repository

Sets up a brand-new Rust repository so that `./gates` runs full-lint's Rust
gates at one pinned full-lint commit: `cargo check` fails on any
undocumented public item, `cargo doc` fails on any broken doc link, clippy's
strict groups run as errors, any function above cognitive complexity 15 or
file above 1000 effective lines fails, and coverage below 95% fails the
build. The repo copies none of full-lint's configs; they arrive with the
pin. Read full-lint's `rust/README.md` for the reasoning behind every
piece; the steps below assume that reasoning and only record the work.

# Preconditions

- Linux x86_64 for `./gates tools` (the pinned binaries are Linux x86_64
  assets; the install script refuses elsewhere).
- `git`, `curl`, `rustup` 1.28 or newer, Node.js with
  npm, and Python 3.11 or newer with `venv` (markdownlint-cli2, jscpd and yamllint
  install through them).
- You know the target directory, the package name, and whether the repo is
  on GitHub, GitLab, or both.

# Steps

1. Create the repository: `cargo init --lib <name>` (or `cargo init <name>`
   for a binary). Fill the `[package]` metadata clippy's `cargo` group
   checks: `description`, `license`, `repository`, `readme`, `keywords`,
   `categories`.
2. Run full-lint's installer from the repository root. It pins the newest
   `v*` tag's commit (main while no tag exists), writes `./gates` and the CI
   files, and adds the managed `[workspace.lints]` block and
   `[lints] workspace = true` to Cargo.toml. It leaves the Rust version
   alone: never add or change `rust-toolchain.toml`, `rust-version` or
   `edition` to make a gate pass.

   ```bash
   curl -fsSL https://raw.githubusercontent.com/PhillipChaffee/full-lint/main/install.sh | bash
   ```

   It picks GitHub or GitLab from the origin remote; pass
   `bash -s -- --gitlab`, or `--github --gitlab` for both, when there is no
   remote yet. `--ref <tag|branch|commit>` pins another version. On GitHub
   it writes `.github/workflows/full-lint.yml` and
   `full-lint-mutation.yml`; on GitLab, a `.gitlab-ci.yml` include with its
   `integrity` hash.
3. A crate whose build links system libraries passes them to the code job
   in `full-lint.yml` (`with: apt-packages: "<packages>"`); rust/README.md
   lists the other inputs. Pass any required `apt-packages` to the mutation
   caller too. Mutation accepts `timeout-minutes`, `package` and
   `test-package` and defaults to mutating and testing the whole workspace.
   Set `[lints] workspace = true` in every member manifest. Commit the
   resolver lock before running the gates.
4. Edit the managed block by hand only to add a line with a trailing
   `# exception: <reason>`; a changed or removed canonical line fails
   `sync-check`.
5. `./gates tools`, then `./gates`. Make every gate pass or fail for a
   known, acceptable reason. `missing_docs = "deny"` means an undocumented
   pub item FAILS the build: write the doc or scope a
   `#[expect(missing_docs, reason = "...")]`, never weaken the lint. An
   over-threshold function or over-cap file FAILS: split it, never raise a
   threshold. A config the repo must differ on (say, a crate name for
   `.typos.toml`) goes in a repo file of that name; `./gates` then reports
   `override: <file> (bundled copy not used)` on every run.
6. Prove the coverage gate: comment out one test, run
   `./gates coverage`, and see it fail below 95%; restore the test and see
   it pass.
7. Merge the comment rules from full-lint's `rust/AGENTS.md.example` into
   the new repo's `AGENTS.md` as its "Comment and doc-comment rules"
   section (adapt the last rule's domain mention to the project's).
8. Wire the free coverage badge: the reusable workflow uploads
    `target/lcov.info` to Coveralls on the built-in GITHUB_TOKEN (free for
    a public repo). Add to the README, after the first push:
    `![coverage](https://coveralls.io/github/OWNER/REPO/badge.svg?branch=main)`
    with OWNER/REPO replaced by the GitHub slug.
9. Commit everything in one bootstrap commit: `gates`, the CI files,
    Cargo.toml, Cargo.lock, the sources, AGENTS.md.

# Gates

- After step 5, `./gates` prints `all gates pass` (or a documented,
  pre-existing decision explains any red).
- Step 6 saw the coverage gate fail, then pass.
- If `./gates tools` or the coverage gate cannot run (no llvm-tools, a
  crate that cannot be instrumented, a non-Linux machine), STOP and report
  the tooling failure; do not proceed with a gate quietly missing.

# Upgrading later

Run the installer again (with `--ref` for a specific version). It moves the
SHA and tag comment in every CI file, updates the GitLab `integrity`,
refreshes `./gates` and rewrites the managed block. Then run `./gates`.
