#!/usr/bin/env bash
# The documented setup of a new TypeScript repo, end to end: install.sh, the
# test runner, one documented function with its test, then the real gates.
# Whatever the installer and the init skill produce has to pass as it is.
# Needs the network and the hygiene tools on PATH.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
work="$(mktemp -d)"
# ./gates links the toolchain into this checkout; no later check may walk it.
trap 'rm -rf "$work"; rm -f "$root/typescript/node_modules"' EXIT
export FULL_LINT_DIR="$root"
cd "$work"
git init -q

printf '{\n  "name": "fresh",\n  "version": "0.0.0",\n  "type": "module"\n}\n' >package.json
printf 'node_modules/\ncoverage/\n' >.gitignore
"$root/install.sh" typescript --github --gitlab
# Exact versions, so a new major release cannot turn this test red.
npm install --silent --no-audit --no-fund --save-dev --save-exact vitest@5.1.2 @vitest/coverage-v8@5.1.2 typescript@7.1.2

mkdir src
cat >src/index.ts <<'TS'
/**
 * Counts the items held after one more arrives.
 * @param count - How many items the caller already holds.
 * @returns The new total, for the next call.
 */
export function next(count: number): number {
  return count + 1;
}
TS
cat >src/index.test.ts <<'TS'
import { expect, test } from "vitest";

import { next } from "./index.js";

test("counts up", () => {
  expect(next(1)).toBe(2);
});
TS

./gates tools code
./gates code workflow-yaml-lint workflow-lint sync-check
echo "a fresh TypeScript repo passes"
