// The lint floor: a repo's eslint.config.mjs extends full-lint's, and this
// check fails when a full-lint rule ends up off or with different options
// for any file the repo lints. A line that names the rule and carries
// "// Exception: <reason>" (on it or on the line above) turns the error
// into a warning. Ignoring a path is the repo's call and is not judged.
//
// Run from the repo root: node eslint-floor.mjs
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

import { ESLint } from "eslint";

const CONFIG_NAMES = [
  "eslint.config.mjs",
  "eslint.config.js",
  "eslint.config.cjs",
  "eslint.config.ts",
  "eslint.config.mts",
];
const EXTENSIONS = ["js", "cjs", "mjs", "jsx", "ts", "cts", "mts", "tsx"];

const ownConfig = CONFIG_NAMES.find((name) => existsSync(name));
if (ownConfig === undefined) {
  console.log("no eslint config here: the lint gate runs full-lint's as it is");
  process.exit(0);
}

const base = new ESLint({
  overrideConfigFile: fileURLToPath(
    new URL("eslint.config.mjs", import.meta.url),
  ),
});
const own = new ESLint();

const files = execFileSync(
  "git",
  [
    "ls-files",
    "--cached",
    "--others",
    "--exclude-standard",
    "-z",
    "--",
    ...EXTENSIONS.map((ext) => `*.${ext}`),
  ],
  { encoding: "utf8", maxBuffer: 1 << 28 },
)
  .split("\0")
  .filter((file) => file !== "" && existsSync(file));

/** @type {Map<string, { problem: string, file: string }>} */
const findings = new Map();
for (const file of files) {
  if ((await own.isPathIgnored(file)) || (await base.isPathIgnored(file))) {
    continue;
  }
  const wanted = (await base.calculateConfigForFile(file))?.rules ?? {};
  const actual = (await own.calculateConfigForFile(file))?.rules ?? {};
  for (const [rule, [severity, ...options]] of Object.entries(wanted)) {
    if (severity === 0 || findings.has(rule)) {
      continue;
    }
    const [ownSeverity = 0, ...ownOptions] = actual[rule] ?? [];
    if (ownSeverity < severity) {
      const state = ownSeverity === 0 ? "off" : "a warning";
      findings.set(rule, { problem: `is ${state}`, file });
    } else if (JSON.stringify(ownOptions) !== JSON.stringify(options)) {
      findings.set(rule, { problem: "has different options", file });
    }
  }
}

const lines = readFileSync(ownConfig, "utf8").split("\n");
/**
 * Finds the reason a config line gives for changing a rule.
 * @param {string} rule - The rule's full name, as the config writes it.
 * @returns {{ line: number, reason: string } | undefined} The 1-based line
 *   that names the rule and its reason, when it has one.
 */
function exceptionFor(rule) {
  const marker = /\/\/\s*exception:\s*(\S.*)$/i;
  for (const [index, text] of lines.entries()) {
    if (!text.includes(`"${rule}"`) && !text.includes(`'${rule}'`)) {
      continue;
    }
    // The line above counts only when it is a comment of its own, so one
    // rule's marker never covers the rule on the next line.
    const above = lines[index - 1] ?? "";
    const reason = (
      marker.exec(text) ?? (/^\s*\/\//.test(above) ? marker.exec(above) : null)
    )?.[1];
    if (reason !== undefined) {
      return { line: index + 1, reason };
    }
  }
  return undefined;
}

let errors = 0;
for (const [rule, { problem, file }] of [...findings].sort()) {
  const exception = exceptionFor(rule);
  if (exception === undefined) {
    errors += 1;
    console.log(
      `${ownConfig}: error: ${rule} ${problem} for ${file}; full-lint sets it. Restore it, or mark the line that changes it "// Exception: <reason>"`,
    );
    continue;
  }
  const message = `exception: ${rule} ${problem} (${exception.reason})`;
  console.log(`warning: ${ownConfig}:${String(exception.line)}: ${message}`);
  if (process.env["GITHUB_ACTIONS"] === "true") {
    console.log(
      `::warning file=${ownConfig},line=${String(exception.line)}::${message}`,
    );
  }
}
if (errors > 0) {
  process.exit(1);
}
console.log(
  `lint-floor: ${ownConfig} keeps every full-lint rule for ${String(files.length)} files`,
);
