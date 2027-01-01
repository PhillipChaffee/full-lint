---
name: init-swift-repo
description: Install and verify the reference gates for an authored SwiftPM iOS adapter.
---

# Bootstrap the iOS adapter

Start in the new adapter package root. Copy the contents of this skill's
`templates/`, including hidden files, to the root. Move `ci.yml` to
`.github/workflows/swift.yml`. Preserve the relative paths inside `.full-lint`.
Keep executable permissions on the scripts.

Run `./install-tools.sh <tool-directory>` on an ARM64 macOS host with the
Xcode the project uses. Never change the project's Swift or Xcode version, or
the `swift-tools-version` in Package.swift, to make a gate pass. In `ci.yml`,
set `runs-on` to a runner with that Xcode and the simulator device type to one
it ships. List a label actionlint does not know in `.github/actionlint.yaml`.
If the runner's default Xcode is not the project's, set `DEVELOPER_DIR` on the
`code` job. Put the tool directory on PATH. Set SWIFT_SCHEME to the
package library scheme and IOS_SIMULATOR_ID to the identifier of an available
iOS simulator. For a package with dependencies, run `swift package resolve`
and stage `Package.resolved` before the first commit. The code gates require
the working lock to match the staged lock on an unborn branch and the
committed lock thereafter. Run `./run-gates.sh code`. Add production Swift
sources to the package's library targets and keep their tests in test targets.

On Linux install the pinned tools and run the hygiene command shown in
the template workflow. Resolve all findings before the first commit.
