#!/usr/bin/env bash
# Check SwiftPM's declared import graph on the iOS simulator target.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
sdk_version=$(xcrun --sdk iphonesimulator --show-sdk-version)
swift build --scratch-path "$work" --sdk "$sdk" --triple "arm64-apple-ios$sdk_version-simulator" \
	--force-resolved-versions --explicit-target-dependency-import-check error \
	-Xswiftc -warnings-as-errors
