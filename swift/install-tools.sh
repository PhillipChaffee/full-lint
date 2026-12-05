#!/usr/bin/env bash
# Install pinned macOS ARM64 analysis tools into the requested directory.
set -euo pipefail
dest=${1:?missing destination directory}
mkdir -p "$dest"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -fsSL https://github.com/realm/SwiftLint/releases/download/0.65.1/portable_swiftlint.zip -o "$work/lint.zip"
echo "c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0  $work/lint.zip" | shasum -a 256 -c -
unzip -qo "$work/lint.zip" -d "$work/lint"
install -m 755 "$work/lint/swiftlint" "$dest/swiftlint"
curl -fsSL https://github.com/aquasecurity/trivy/releases/download/v0.74.0/trivy_0.74.0_macOS-ARM64.tar.gz -o "$work/trivy.tgz"
echo "1caada5e0e2091909357c7525d3aa76f4b660b13821bc143b190c7483e31cc11  $work/trivy.tgz" | shasum -a 256 -c -
tar -xzf "$work/trivy.tgz" -C "$work" trivy
install -m 755 "$work/trivy" "$dest/trivy"
git clone -q https://github.com/tonyarnold/swift-dependency-audit.git "$work/audit"
git -C "$work/audit" checkout -q --detach 14511ddb6ceb7d61206671c77ca693c18f9ad3df
cp "$(dirname "$0")/dependency-audit.resolved" "$work/audit/Package.resolved"
swift build --package-path "$work/audit" --force-resolved-versions -c release
install -m 755 "$work/audit/.build/release/swift-dependency-audit" "$dest/swift-dependency-audit"
curl -fsSL https://github.com/muter-mutation-testing/muter/releases/download/17/muter-17-macos-universal.tar.gz -o "$work/muter.tgz"
echo "77d8fd147fadb25d838e8673cfc78747bf6f17c1b73727197b77c20e3ab54210  $work/muter.tgz" | shasum -a 256 -c -
tar -xzf "$work/muter.tgz" -C "$work" muter
install -m 755 "$work/muter" "$dest/muter"
