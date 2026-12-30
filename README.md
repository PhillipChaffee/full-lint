<!-- The H1 sits inside the centered header block below. -->

<div align="center">

<img src="./assets/logo.svg" width="72" alt="full-lint logo" />

# full-lint

One folder per language — the strictest setup that stays usable.

[![hygiene](https://github.com/PhillipChaffee/full-lint/actions/workflows/hygiene.yml/badge.svg)](https://github.com/PhillipChaffee/full-lint/actions/workflows/hygiene.yml) [![MIT License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**Same guarantees in every folder · every gate proven to fail · refusals with evidence**

[Quick start](#-quick-start) · [Everyday use](#-everyday-use) · [Changing a default](#️-changing-a-default) · [What it checks](#-what-it-checks) · [Other languages](#️-other-languages)

</div>

Strict lint, docs, complexity, coverage and repo-hygiene gates for a
project, pinned to one full-lint commit. Your repo keeps a 39-line `./gates`
script and a CI file; the gates, tool versions and default configs stay
here.

## 🚀 Quick start

In a Rust or TypeScript repository (GitHub or GitLab):

```bash
curl -fsSL https://raw.githubusercontent.com/PhillipChaffee/full-lint/main/install.sh | bash
```

It reads the language from `Cargo.toml` or `package.json`. In a Rust repo:

```text
init: wrote .github/workflows/full-lint.yml
init: wrote .github/workflows/full-lint-mutation.yml
init: wrote gates
sync: wrote Cargo.toml
sync: wrote rust-toolchain.toml
```

Then install the tools, run the gates, and commit:

```bash
./gates tools
```

```bash
./gates
```

```bash
git add -A && git commit -m "Adopt full-lint"
```

That is the whole setup. CI runs the same `./gates` you run locally.

| the installer writes | what it is |
| --- | --- |
| `gates` | fetches the pinned full-lint commit and runs it |
| `.github/workflows/full-lint.yml` | calls full-lint's reusable workflow at that commit |
| `.github/workflows/full-lint-mutation.yml` | nightly mutation testing |
| `.gitlab-ci.yml` | on GitLab instead: one `include:` with an integrity hash |
| `Cargo.toml` (Rust) | a marked block holding the lint tables |
| `rust-toolchain.toml` (Rust) | the pinned Rust version |
| `eslint.config.mjs` (TypeScript) | three lines that extend full-lint's rules |
| `tsconfig.json`, `vitest.config.ts` (TypeScript) | starting points, written only when missing |

A TypeScript repo keeps `vitest` and `typescript` in its own
`package.json`. ESLint, its plugins, prettier, knip and the rest are
full-lint's: `./gates tools` installs them, and they stay out of your
lockfile.

Options:

```bash
# pin a specific version (default: the newest v* tag, or main)
curl -fsSL .../install.sh | bash -s -- --ref v0.4.0

# set up GitLab, or both forges
curl -fsSL .../install.sh | bash -s -- --gitlab
curl -fsSL .../install.sh | bash -s -- --github --gitlab
```

`./gates tools` needs Linux x86_64, `git`, `curl`, Node.js with npm, and
Python 3; a Rust repo also needs `rustup`. A TypeScript repo runs `npm ci`
first.

## 🧰 Everyday use

```bash
./gates                 # every gate, in parallel
./gates lint coverage   # only the gates you name
./gates code            # one group: code or hygiene
./gates --serial        # one at a time, with live output
./gates fix             # apply the formatters
./gates list            # every gate and the command it runs
```

**Upgrading** is the install command again. It moves every pin to the new
commit and rewrites the managed files:

```bash
curl -fsSL https://raw.githubusercontent.com/PhillipChaffee/full-lint/main/install.sh | bash
```

## 🎛️ Changing a default

**Tool configs.** Put a file with the tool's usual name in your repo and it
replaces full-lint's copy. Every run reports it, so an override is never
silent:

```toml
# .typos.toml
[default.extend-words]
mitex = "mitex"
```

```text
override: .typos.toml (bundled copy not used)
```

This works for `.typos.toml`, `lychee.toml`, `.jscpd.json`,
`.yamllint.yaml`, `.gitleaks.toml` and `.markdownlint-cli2.jsonc`; in Rust
also `clippy.toml` and `deny.toml`; in TypeScript also `knip.jsonc`,
`.dependency-cruiser.cjs` and `.prettierignore`.

Files that a tool reads on its own, such as `.editorconfig` or
`osv-scanner.toml`, also still work, and are reported the same way.

**Lints.** A change to a standard lint needs a written reason. CI passes and
shows a warning for each one; without the reason, `./gates` fails. In Rust,
in the managed block in `Cargo.toml`:

```toml
redundant_pub_crate = "allow"  # exception: contradicts rustc's unreachable_pub
```

In TypeScript, after the spread in `eslint.config.mjs`:

```js
import fullLint from "./node_modules/.full-lint/eslint.config.mjs";

export default [
  ...fullLint,
  { ignores: ["docs/dist/"] },
  {
    name: "exception: the CLI handlers mirror an external API",
    rules: { "max-params": "off" },
  },
];
```

Ignores and extra rules need no reason. The TypeScript compiler flags and
the 95% coverage thresholds cannot be lowered at all: `./gates` passes
them on the command line.

For one place in the code that truly cannot meet a lint:

```rust
#[expect(clippy::unwrap_used, reason = "the regex is a literal checked by a test")]
```

**System packages or timeouts in CI.** Pass inputs to the workflow:

```yaml
jobs:
  full-lint:
    uses: PhillipChaffee/full-lint/.github/workflows/rust.yml@<commit>
    with:
      apt-packages: "libgtk-3-dev libxkbcommon-dev"
      code-timeout-minutes: 30
```

## ✅ What it checks

| group | gates |
| --- | --- |
| code (TypeScript) | eslint (`strictTypeChecked`, jsdoc, cognitive complexity ≤ 15, files ≤ 300 effective lines), `tsc` strict plus 10 flags, prettier, coverage ≥ 95% on lines, functions, branches and statements, knip, lockfile policy, import cycles and orphans |
| code (Rust) | clippy (pedantic, nursery, cargo, restriction picks), rustfmt, rustdoc with `missing_docs` denied, cognitive complexity ≤ 15, files ≤ 1000 effective lines, coverage ≥ 95% on lines, regions and functions, `cargo-deny`, unused dependencies |
| hygiene | spelling, markdown lint, link check, secret scan, copy-paste detection, shellcheck, shfmt, yamllint, actionlint, dependency advisories and licenses, managed-file drift |
| nightly (Rust) | mutation testing (`cargo-mutants`) |

Every tool is pinned and checksum-verified. The reasoning behind each gate
is in [`rust/README.md`](rust/README.md) and
[`typescript/README.md`](typescript/README.md).

## 🗂️ Other languages

Python, Go and shell have the same gates, but still install by copying
templates into your repo; the one-command install covers Rust and
TypeScript today. For those, run `scripts/install-skills.sh` and use the folder's
`init-<lang>-repo` skill.

| folder | lint | types | docs | size gates | coverage | formatter |
| --- | --- | --- | --- | --- | --- | --- |
| [`rust/`](rust/) | clippy: pedantic + nursery + cargo + picks | rustc: `missing_docs` deny | rustdoc: all 10 stable lints | `arborist` 15, cognitive-only. ≤ 1000 effective lines | `llvm-cov` ≥ 95% on lines, regions, functions | `rustfmt` |
| [`python/`](python/) | ruff: ALL, documented ignores | mypy `--strict` | ruff `D` (google) | `complexipy` 15, cognitive-only. ≤ 1000 effective lines | `pytest-cov` ≥ 95% (branch coverage) | `ruff format` |
| [`typescript/`](typescript/) | eslint: `strictTypeChecked` + jsdoc + sonarjs | tsc `strict` + 8 extras | jsdoc: require + check | sonarjs cognitive 15. `max-lines` ≤ 300 effective | vitest ≥ 95% (4 thresholds) | `prettier` |
| [`go/`](go/) | golangci-lint v2: strict extras | `go vet` + staticcheck | revive `exported` + godoclint | `gocognit` 15, cognitive-only. ≤ 750 effective lines | gate script ≥ 95% | `gofumpt` |
| [`swift/`](swift/) | SwiftLint | Swift compiler | public declaration docs | complexity 15, file length 500 | LLVM iOS simulator coverage ≥ 95% | swift-format |
| [`kotlin/`](kotlin/) | Detekt and Android Lint | Kotlin compiler | public KDoc | cognitive complexity 15, class length 500 | device JaCoCo coverage ≥ 95% | ktlint |
| [`shell/`](shell/) | shellcheck: default severity + two optional checks | refused: no shell type checker exists | ast-grep header-comment gate; prose checker refused | cognitive refused (omen probed, failed). ≤ 200 effective lines | gate script ≥ 95% (kcov) | `shfmt -d .` via `.editorconfig` |

To add a language, run the `add-language` skill
(`add-language/SKILL.md`).

## ⚖️ License

MIT. See [LICENSE](LICENSE).
