# Kotlin Android adapter profile

Install with [init-kotlin-repo](init-kotlin-repo/SKILL.md). The adapter is an
Android library with Kotlin production sources and on-device instrumentation.

| Layer | Enforced by the code group |
| --- | --- |
| Lint and docs | Detekt 1.23.8 checks public KDoc, size and complexity. Android Lint fails warnings. Production files cannot import test APIs. |
| Types and format | Kotlin compilation treats warnings as errors. ktlint 1.8.0 checks formatting. Each Kotlin source file is limited to 500 lines. |
| Dependencies | Gradle 9.6 strict locks, artifact verification and buildHealth dependency analysis. |
| Advisories and licenses | OSV recursively scans the repository, including both Gradle locks and the complete verification inventory. |
| Coverage | AGP 9.5.3 and JaCoCo 0.8.16 measure Android instrumentation on the installed debug target. |
| Hygiene | Shared repository scans and a Kotlin TODO-marker gate. |

## Coverage proof

Run `./run-gates.sh android` against the API 35 emulator. With a single
test, JaCoCo measured 4/5 lines, 1/2 branches and 17/18 instructions. The
gate exited nonzero. Both tests together covered 5/5 lines, 2/2 branches,
18/18 instructions, 1/1 methods and 1/1 classes and exited zero.

## Local verification

The project owns its Kotlin, JVM target, JDK and compile SDK versions. The
template's values are examples, and the proof above ran on JDK 21 and compile
SDK 37. Run `./run-gates.sh code` with the project's versions and the pinned tools,
then run `./run-gates.sh hygiene` on Linux. The [workflow](ci.yml) installs
the tools and boots the test emulator. The gate uses the connected-device
report for authored Android APIs. A local JVM run cannot exercise those APIs.

The exact license findings and scopes are recorded in
[the license evidence](android/license-evidence.json). A changed build-tool
artifact or an expanded configuration needs a new review. Detekt owns
complexity and documentation rules. ktlint owns formatting.

[Android coverage reports](https://developer.android.com/studio/test/coverage-report)
and [Detekt rules](https://detekt.dev/docs/rules/complexity/) describe the instrumentation
and static checks.

## Mutation scope

The device adapter uses instrumentation tests in an Android process.
JVM PIT executes tests in a JVM worker. A verified device mutation runner
for these instrumentation tests is still unavailable in this profile.
The Android device coverage gate remains mandatory.
