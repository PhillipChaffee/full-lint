---
name: init-typescript-repo
description: >-
  Initializes a new TypeScript repository that adopts full-lint's strict
  TypeScript stack by reference to one pinned full-lint commit, not by copying
  configs: a committed ./gates stub, a caller workflow for full-lint's reusable
  GitHub workflow (or a GitLab include), and three small files the repo owns
  (eslint.config.mjs extending full-lint's rules, tsconfig.json,
  vitest.config.ts). The gates are eslint with typescript-eslint's
  strictTypeChecked preset plus jsdoc, sonarjs and size rules, tsc with strict
  plus ten more flags, prettier, vitest coverage at >=95% on lines, functions,
  branches and statements, knip, lockfile-lint, dependency-cruiser, and the
  shared hygiene gates, run the same way locally, on GitHub and on GitLab. Use
  when the user asks to initialize, bootstrap, or set up a new TypeScript
  project or repository with strict linting, documentation enforcement, and a
  code-coverage gate.
---

# Initialize a strict TypeScript repository

Sets up a brand-new TypeScript repository so that `./gates` runs full-lint's
TypeScript gates at one pinned full-lint commit. The repo copies none of
full-lint's lint toolchain or rules; they arrive with the pin. Read
full-lint's `typescript/README.md` for the reasoning behind every piece; the
steps below assume that reasoning and only record the work.

# Preconditions

For a standalone TypeScript repository, use the steps below. A Rust repository
with browser glue uses the nested profile in the next section.

- Linux x86_64 for `./gates tools` (the pinned hygiene binaries are Linux
  x86_64 assets; the install script refuses elsewhere).
- `git`, `curl`, Node 22 or newer with npm and registry access, and Python 3
  with `venv` (yamllint installs through it).
- You know the target directory, the package name (kebab-case), and whether
  the repo is on GitHub, GitLab, or both.

# Browser package in a Rust workspace

Run the Rust installer at the pinned reference revision first. From the existing
consumer worktree, run Python 3.11 or newer on the same reference checkout's
`typescript/init-typescript-repo/browser.py web browser-glue`. The two
arguments are the nested package directory and npm package name. The installer
derives the package and lock from this checkout and writes
`.github/workflows/browser-typescript.yml`. It checks existing generated files
before writing. Running the same command twice preserves history and content.

Place the actual window and worker entrypoints at `src/window/index.ts` and
`src/worker/index.ts` inside the package. Put shared, browser-neutral modules
outside these two directories. Each browser realm has its own strict compiler
project. Keep the declared runtime entrypoints aligned with knip and
dependency-cruiser when changing the layout.

This profile copies its configs from `templates/` into the package, unlike the
steps below, and the package lists its own lint tools. From the package
directory run `npm ci`, then `npm run` with each of `format:check`,
`typecheck`, `lint`, `test`, `knip`, `lint:lockfile` and `lint:graph`.
The browser workflow runs these in its code job and runs its complete hygiene
job from the repository root. After installing the pinned tools and npm dependencies,
run `./browser-gates.sh` and `./gates` at the root to execute both profiles locally.

# Steps

1. Create the repository directory, `git init` there, and write
   `package.json` with the package's name, `"type": "module"`,
   `"engines": { "node": ">=22" }` and `"scripts": { "test": "vitest run" }`.
   Write `.gitignore` with `node_modules/`, `dist/`, `coverage/`.
2. Run full-lint's installer from the repository root. It pins the newest
   `v*` tag's commit (main while no tag exists) and writes `./gates`, the CI
   file, and `eslint.config.mjs`, `tsconfig.json` and `vitest.config.ts`:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/PhillipChaffee/full-lint/main/install.sh | bash
   ```

   It picks GitHub or GitLab from the origin remote; pass
   `bash -s -- --gitlab`, or `--github --gitlab` for both, when there is no
   remote yet. `--ref <tag|branch|commit>` pins another version.
3. Add what the repo itself runs, pinned exactly, and commit the lockfile:

   ```bash
   npm install --save-dev --save-exact vitest @vitest/coverage-v8 typescript@6
   ```

   Add `@types/node` and uncomment `"types": ["node"]` in `tsconfig.json`
   when the sources use Node APIs. Do not add eslint, prettier, knip or
   their plugins: `./gates tools` installs full-lint's pinned copies, and a
   second copy in package.json fails the `unused` gate.
4. Create a minimal gate-conforming skeleton: `src/index.ts` exporting one
   documented function and `src/index.test.ts` covering every line, branch
   and function of it. The doc comment must carry a block description, matching
   parameter names, and `@param name - description` hyphens, and every tag
   description must say something the signature does not
   (`jsdoc/informative-docs`). Write these two files fresh: the coverage gate
   only stays honest when the skeleton is the project's own.
5. `./gates tools`, then `./gates`. Make every gate pass or fail for a
   known, acceptable reason. An undocumented exported function FAILS the
   build: write the doc, never turn the rule off. A rule the repo truly
   cannot meet, or a folder it cannot lint, is changed or ignored in
   `eslint.config.mjs` after the `...fullLint` spread, in an entry of its own
   with `name: "exception: <reason>"`; without that name the `lint-floor`
   gate fails. A config the repo must differ on (`knip.jsonc`
   for a second entry point, `.typos.toml` for a project word) goes in a repo
   file of that name; `./gates` then reports `override: <file>` on every run.
6. Prove the coverage gate: comment out one test, run `./gates coverage`,
   and see it fail below 95%; restore the test and see it pass.
7. Wire the free coverage badge: the reusable workflow uploads
   `coverage/lcov.info` to Coveralls on the built-in GITHUB_TOKEN (free for
   a public repo). Add to the README, after the first push:
   `![coverage](https://coveralls.io/github/OWNER/REPO/badge.svg?branch=main)`
   with OWNER/REPO replaced by the GitHub slug.
8. Commit everything in one bootstrap commit: `gates`, the CI file,
   `package.json`, `package-lock.json`, the three config files, the sources.

# Gates

- After step 5, `./gates` prints `all gates pass` (or a documented,
  pre-existing decision explains any red).
- Step 6 saw the coverage gate fail, then pass.
- If `./gates tools` or `npm install` cannot fetch, or vitest cannot run,
  STOP and report the tooling failure; do not proceed with a gate quietly
  missing.

# Upgrading later

Run the installer again (with `--ref` for a specific version). It moves the
SHA and tag comment in every CI file, updates the GitLab `integrity` and
refreshes `./gates`. Then run `./gates tools` and `./gates`.
