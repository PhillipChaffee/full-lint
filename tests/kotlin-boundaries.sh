#!/usr/bin/env bash
# Exercise source, import and duplicate gates with a real Kotlin package.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -R "$root/kotlin/init-kotlin-repo/templates/." "$work"
cd "$work"
package=src/main/kotlin/org/example/coverage
mkdir -p "$package"
cp "$root/tests/fixtures/kotlin-android-coverage/$package/Bridge.kt" "$package"
./run-gates.sh file-length lint
cp "$package/Bridge.kt" "$package/Duplicate.kt"
if ./run-gates.sh source-duplication >"$work/duplicates.log" 2>&1; then exit 1; fi
grep -F 'Bridge.kt' "$work/duplicates.log"
grep -F 'Duplicate.kt' "$work/duplicates.log"
cat >"$package/Boundary.kt" <<'KOTLIN'
package org.example.coverage

import androidx.test.platform.app.InstrumentationRegistry

/** Reads the test instrumentation. */
public fun instrumentation() = InstrumentationRegistry.getInstrumentation()
KOTLIN
if ./run-gates.sh lint >"$work/lint.log" 2>&1; then exit 1; fi
grep -F ForbiddenImport "$work/lint.log"
python3 - "$package/Long.kt" <<'PY'
import sys
from pathlib import Path

Path(sys.argv[1]).write_text("package org.example.coverage\n" + "".join(
    f"private const val VALUE_{i} = {i}\n" for i in range(500)))
PY
if ./run-gates.sh file-length >"$work/length.log" 2>&1; then exit 1; fi
grep -F '501 lines exceeds 500' "$work/length.log"
