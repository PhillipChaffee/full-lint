---
name: init-typescript-repo
description: >-
  Initializes a new TypeScript repository with the strictest workable
  enforcement stack: eslint with typescript-eslint's strictTypeChecked typed
  preset, a hand-picked strict slice of eslint-plugin-jsdoc, eslint core
  comment rules, a tsconfig.json with strict plus the eight beyond-strict
  flags, the todo tripwire, prettier, and a CI workflow running the five
  gates. Vitest coverage thresholds enforce >=95% on lines, functions,
  branches and statements, and the gate has been proven to fail a build
  under 95%. Use when the user asks to initialize, bootstrap, or set up a
  new TypeScript project or repository with strict linting, documentation
  enforcement, and a code-coverage gate.
---

# Initialize a strict TypeScript repository

Sets up a brand-new TypeScript repository so that `tsc --noEmit` fails on
any of the strict-plus-eight compiler flags, `eslint .` fails on an
undocumented export, a doc comment that restates the signature, or a comment
that announces unfinished work, and `npm test` fails below 95% on any of the
four coverage axes. Read this repo's `typescript/README.md` for the
reasoning behind every piece; the steps below assume that reasoning and only
record the work.

# Preconditions

For a standalone TypeScript repository, use the steps below. A Rust repository
with browser glue uses the nested profile in the next section.

- Node and a working `npm` with network access to the registry. The pinned
  tools support Node 22 and newer.
- You know the target directory and the package name (kebab-case).

# The project owns its language version

Never set, raise or lower the project's TypeScript or Node version, and never
change them to make a gate pass. In a directory that already has a
package.json, merge the templates into the existing files instead of copying
over them, and keep the project's own:

- `typescript` version in package.json. Add the other devDependencies around
  it. A TypeScript 7 project keeps 7 through the two aliases in
  `typescript/README.md` ("Type checking"); never downgrade it.
- `engines`, `volta` and `.nvmrc`. Point `node-version-file` in ci.yml at the
  file that declares the Node version.
- `target` and `lib` in tsconfig.json. If the project's compiler rejects a
  template flag (TS5023, TS6046), leave that flag out.

If a pinned tool does not support the project's version, use the newest
release of that tool that does. If none exists, leave its gate out and tell
the user which gate is missing and why.

# Browser package in a Rust workspace

Run the Rust installer at the pinned reference revision first. From the existing
consumer worktree, run Python 3.11 or newer on the same reference checkout's
`typescript/init-typescript-repo/browser.py web browser-glue`. The two
arguments are the nested package directory and npm package name. The installer
derives the package and lock from this checkout and writes
`.github/workflows/browser-typescript.yml`. It checks existing generated files
before writing. Running the same command twice preserves history and content.
It is a one-time setup: once the project edits a generated file, its TypeScript
or Node version included, a rerun stops without writing anything.

Place the actual window and worker entrypoints at `src/window/index.ts` and
`src/worker/index.ts` inside the package. Put shared, browser-neutral modules
outside these two directories. Each browser realm has its own strict compiler
project. Keep the declared runtime entrypoints aligned with knip and
dependency-cruiser when changing the layout.

Run `npm ci` and the seven commands in step 7 from the package directory.
The browser workflow runs these in its code job and runs its complete hygiene
job from the repository root. After installing the pinned tools and npm dependencies,
run `./browser-gates.sh` and `./gates` at the root to execute both profiles locally.

# Steps

1. Create the repository directory, `git init` there, and nothing else: the
   template carries the manifest, so no `npm init` runs.
2. Copy every template from this skill's `templates/` directory into the new
   repository root: `tsconfig.json -> tsconfig.json`,
   `eslint.config.mjs -> eslint.config.mjs`,
   `vitest.config.ts -> vitest.config.ts`,
   `package.json -> package.json`,
   `.prettierignore -> .prettierignore`,
   `ci.yml -> .github/workflows/ci.yml`,
   `run-gates.sh -> run-gates.sh` (then `chmod +x run-gates.sh`),
   `knip.jsonc -> knip.jsonc`,
   `.dependency-cruiser.cjs -> .dependency-cruiser.cjs`, `lychee.toml ->
   lychee.toml`, and the shared hygiene copies (`.typos.toml`,
   `.markdownlint-cli2.jsonc`, `.gitleaks.toml`, `.jscpd.json`,
   `.yamllint.yaml`) -> repository root.
3. Substitute exactly one marked value: package.json's
   `"name": "rename-this-package"` becomes the project's own kebab-case
   name. Keep the tool pins verbatim: they are exact versions verified
   together. `typescript` is a range on purpose, the window typescript-eslint
   supports; the lockfile records the version the project runs.
4. Write `.gitignore` with `node_modules/`, `dist/`, `coverage/` — one dir
   per line.
5. `npm install` to materialize package-lock.json, and
   commit the lockfile: CI's `npm ci` gate only pins what the lock carries.
6. Create a minimal gate-conforming skeleton: `src/index.ts` exporting one
   documented function and `src/index.test.ts` covering every line, branch
   and function of it. The doc comment must carry a block description (a
   bare `@param` pair will not pass `jsdoc/require-description`), matching
   parameter names, and `@param name - description` hyphens. Every tag
   description must exist (`jsdoc/require-param-description`,
   `jsdoc/require-returns-description`) and say something
   (`jsdoc/informative-docs`): a description that only restates the name it
   describes — `"@param path - The path."`, or a block that verbalizes the
   function's name — fails. Write one word the signature cannot
   (`"@param path - The module specifier the name is parsed out of."`).
   Templates for
   these two files are NOT shipped: write them fresh, because the coverage
   gate only stays honest when the skeleton is the project's own.
7. Run every gate and make each one pass or fail for a known, acceptable
   reason, in this order:
   - `npm run format:check`
   - `npm run typecheck`
   - `npm run lint`
   - `npm test` (the 95% × 4 axes gate: fails under 95% on lines, functions, branches, or statements)
   - `npm run knip` (the dependency-hygiene gate; config in `knip.jsonc`)
   - `npm run lint:lockfile` (the lockfile policy gate)
   - `npm run lint:graph` (the dependency-cruiser layer/cycle gate)
   `jsdoc/require-description` means an undocumented exported function
   FAILS the build; write the doc — never delete the rule to pass the
   build. The coverage FAIL output names the axis and the aggregate; fix
   the tests, not the thresholds.
8. Wire the free coverage badge: the `ci.yml` template already uploads
   coverage/lcov.info to Coveralls (`coverallsapp/github-action@v2` runs
   on the built-in GITHUB_TOKEN, free for a public repo). Add to the new repository's README:
   `![coverage](https://coveralls.io/github/OWNER/REPO/badge.svg?branch=main)`
   with OWNER/REPO replaced by the GitHub slug, after the first push. No repository secret is needed; a private repo would add a Coveralls
   repo token instead.
9. Commit everything in one bootstrap commit (message style is the repo's
   choice from here on).

# Gates

- After step 7, ALL seven commands run green (or a documented, pre-existing
  decision explains any red), and `npm test` exits 0 at 100% on the
  skeleton.
- `scripts/verify-sync.sh` in this reference repo still passes: templates
  must be edits of the canonical files, not independent forks.
- If `npm install` cannot fetch dependencies or vitest cannot run, STOP and
  report the tooling failure; do not proceed with the gate quietly missing.
