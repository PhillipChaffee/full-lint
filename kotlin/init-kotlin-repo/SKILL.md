---
name: init-kotlin-repo
description: Install and verify the canonical Gradle Android library adapter profile.
---

# Bootstrap an authored Kotlin adapter

Copy the contents of templates, including hidden directories, into the
new Android adapter library. Move ci.yml into .github/workflows/kotlin.yml.
Set the Android namespace and Gradle root project name for the library.
Keep authored production Kotlin in src/main and device tests in src/androidTest.

The project owns its language versions. Before running a gate, set these to
what the project already uses, and never change the project to match the
template: the `kotlin-gradle-plugin` version, `sourceCompatibility`,
`targetCompatibility`, `jvmTarget`, `compileSdk` and `minSdk` in
build.gradle.kts, and the JDK and SDK platform in the workflow. The template's
lockfiles, verification metadata and license evidence describe its example
versions. After a version change, regenerate the locks and metadata and review
the license evidence for the new artifacts.

Install the project's JDK and Android SDK platform (the template's examples are
JDK 21 and platform 37) and an API 35 emulator. Run
install-tools.sh with a destination directory and set KOTLIN_TOOLS to that
directory. Add its gradle-9.6.0/bin to PATH. Install the pinned OSV scanner
and repository hygiene tools using the workflow commands. Boot the emulator,
run ./run-gates.sh code and run ./run-gates.sh hygiene on Linux.
Review all lockfile and verification metadata changes before the first commit.
