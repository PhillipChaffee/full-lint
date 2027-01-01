# Swift iOS adapter profile

Install with [init-swift-repo](init-swift-repo/SKILL.md). The profile targets
SwiftPM library targets. The project owns its Swift and Xcode versions: no
gate checks them, and the import gate builds against the active Xcode's SDK.
The coverage and mutation results below were recorded on Swift 6.4.2 and
Xcode 27.2.

| Layer | Enforced by the code group |
| --- | --- |
| Lint and docs | SwiftLint 0.65.1 strict mode, public declaration docs, complexity and size checks. |
| Types and imports | iOS simulator compilation treats warnings as errors and checks explicit target dependencies. |
| Format | The Xcode swift-format tool checks source, tests and package manifest. |
| Dependencies | Staged lock verified before the first commit, committed lock verified thereafter, frozen SwiftPM resolution, unused-dependency audit and Trivy 0.74.0 package and checkout scans. |
| Coverage | Fresh iOS simulator execution and LLVM coverage for every SwiftPM production library. |
| Hygiene | Recursive OSV scan, shared repository checks and a Swift TODO-marker gate. |

## Coverage proof

Run `./run-gates.sh coverage` with SWIFT_SCHEME and IOS_SIMULATOR_ID set.
One test covered 5/7 lines and 3/4 regions. The gate exited nonzero.
Restoring the second test covered 7/7 lines, 4/4 regions and 1/1 functions
and exited zero. The gate checks each library separately using integer counts.
Swift emits no explicit branch counter in this fixture. LLVM regions measure
the distinct path missed by the first test.

## Local verification

Run `./run-gates.sh code` on ARM64 macOS and `./run-gates.sh hygiene` on
Linux using the pinned tools from [the workflow](ci.yml). SwiftLint handles
declarations and complexity while swift-format owns indentation and braces.
The CI profile uses Xcode production objects and execution profiles because
the fixture produced empty denominators in the xccov target summary.

[SwiftPM documentation](https://docs.swift.org/package-manager/)
and [SwiftLint rules](https://realm.github.io/SwiftLint/rule-directory.html)
describe the compiler and lint settings.

## Nightly mutation

Muter 17 runs the same simulator scheme. The fixture killed the relational
operator mutation from greater-than to less-than. The scheduled gate checks
individual test outcomes and fails on a missing report or a surviving mutant.
Run `./mutation-gate.sh` with the same simulator and scheme variables.
[Muter](https://github.com/muter-mutation-testing/muter)
