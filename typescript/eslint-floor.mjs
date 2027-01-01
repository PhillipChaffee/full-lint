// The lint floor: a repo's ESLint config extends full-lint's, and this check
// fails when a file of the repo is ignored, or when a full-lint rule ends up
// off, lowered or with different options for one. The one way past it is a
// config entry named "exception: <reason>". Those entries are taken out before
// the config is judged, and each one is reported as a warning.
//
// Run from the repo root: node eslint-floor.mjs
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

import { ESLint } from "eslint";

const EXTENSIONS = ["js", "cjs", "mjs", "jsx", "ts", "cts", "mts", "tsx"];
const EXCEPTION = /^exception:\s*\S/i;

const base = new ESLint({
  overrideConfigFile: fileURLToPath(
    new URL("eslint.config.mjs", import.meta.url),
  ),
});
const own = new ESLint();

/**
 * Loads one config file of the repo and reports the exceptions it names.
 * @param {string} configFile - The absolute path ESLint found it at.
 * @returns {Promise<ESLint>} ESLint with that config, bar its exceptions.
 */
async function withoutExceptions(configFile) {
  const { default: config } = await import(pathToFileURL(configFile).href);
  const kept = [];
  for (const entry of [await config].flat(Infinity)) {
    if (!EXCEPTION.test(entry.name ?? "")) {
      kept.push(entry);
      continue;
    }
    // An entry the repo adds later may use a plugin this one defines.
    kept.push({ plugins: entry.plugins ?? {} });
    const file = path.relative("", configFile);
    const excused = entry.rules ? Object.keys(entry.rules) : entry.ignores;
    const message = `${entry.name} (${(excused ?? []).join(", ")})`;
    console.log(`warning: ${file}: ${message}`);
    if (process.env["GITHUB_ACTIONS"] === "true") {
      console.log(`::warning file=${file}::${message}`);
    }
  }
  return new ESLint({
    cwd: path.dirname(configFile),
    overrideConfigFile: true,
    overrideConfig: kept,
  });
}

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

/** @type {Map<string, ESLint>} One per config file: a folder can have its own. */
const judged = new Map();
/** @type {Map<string, string[]>} The files each problem shows up in. */
const findings = new Map();

/**
 * Records a problem once per config file, however many files it shows up in.
 * @param {string} configFile - The config that causes it.
 * @param {string} problem - What is wrong, worded to go before "for <file>".
 * @param {string} file - The file it was found on.
 */
function report(configFile, problem, file) {
  const finding = `${path.relative("", configFile)}: error: ${problem}`;
  findings.set(finding, [...(findings.get(finding) ?? []), file]);
}

for (const file of files) {
  const configFile = await own.findConfigFile(file);
  if (configFile === undefined) {
    console.log(
      `error: no ESLint config for ${file}; full-lint's install command writes eslint.config.mjs`,
    );
    process.exit(1);
  }
  if (!judged.has(configFile)) {
    judged.set(configFile, await withoutExceptions(configFile));
  }
  const repo = judged.get(configFile);
  const absolute = path.resolve(file);
  if (await base.isPathIgnored(absolute)) {
    continue;
  }
  if (await repo.isPathIgnored(absolute)) {
    report(configFile, "linting is off", file);
    continue;
  }
  const wanted = (await base.calculateConfigForFile(absolute))?.rules ?? {};
  const actual = (await repo.calculateConfigForFile(absolute))?.rules ?? {};
  for (const [rule, [severity, ...options]] of Object.entries(wanted)) {
    const [ownSeverity = 0, ...ownOptions] = actual[rule] ?? [];
    let problem;
    if (ownSeverity < severity) {
      problem = ownSeverity === 0 ? "is off" : "is a warning";
    } else if (
      severity > 0 &&
      JSON.stringify(ownOptions) !== JSON.stringify(options)
    ) {
      problem = "has different options";
    }
    if (problem !== undefined) {
      report(configFile, `${rule} ${problem}`, file);
    }
  }
}

for (const [finding, [first, ...others]] of [...findings].sort()) {
  const more = others.length > 0 ? ` and ${String(others.length)} more` : "";
  console.log(
    `${finding} for ${first}${more}; restore it, or change it in an entry of its own with name: "exception: <reason>"`,
  );
}
if (findings.size > 0) {
  console.log(
    "lint-floor: a config that lacks most of these has to start from full-lint's, as typescript/scaffold/eslint.config.mjs in full-lint does",
  );
  process.exit(1);
}
console.log(
  `lint-floor: every full-lint rule holds for ${String(files.length)} files`,
);
