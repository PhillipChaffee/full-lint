# Rust and browser TypeScript composition

The composition contracts use a committed README and design document, a
workspace member, and independent window and worker entrypoints. Run
`tests/composition.sh`, `tests/browser-composition.sh` and
`tests/composition-coverage.sh` from a reference checkout. The last test needs
the pinned cargo-llvm-cov and cargo-mutants tools.

| Check | Observed on the fixture |
| --- | --- |
| Installation | Installing both profiles twice preserved the original commit, README, design document and all three workflow files. |
| Cargo resolution | Changing the child package version failed under `--locked` and left Cargo.lock byte-identical. Removing lint inheritance failed manifest validation. An undocumented public child item failed compilation. |
| Browser boundaries | The worker project rejected `document`. Knip reported an unreferenced shared source file. |
| Coverage | Removing a browser test reduced line, function and statement coverage to 50%. Removing the Rust test left zero of one function covered. Restoring the tests passed both 95% gates. |
| Mutation | The workspace selection and the explicit child/test-package selection each caught both child mutants. |
| Duplicate detection | On the original standalone template the pinned scanner found 18 clones and 6.1% duplication. Deduplicating the npm dependency tree under the unchanged package manifest removed 32 redundant dependency paths. The composed fixture passed the unchanged 5% gate with one clone. |

The Ubuntu amd64 proof exercised both generated TypeScript CI jobs from clean
checkouts, then ran the local TypeScript and Rust commands with npm dependencies
installed. Root Markdown checks include tracked documentation and unignored new
Markdown files across the workspace.
