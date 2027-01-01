// Check the actual generated GitHub jobs with the fixture's lock-pinned YAML parser.
const { readFileSync } = require("node:fs");
const { createRequire } = require("node:module");
const { resolve } = require("node:path");
const assert = require("node:assert/strict");

const [workflow, directory] = process.argv.slice(2);
const fixtureRequire = createRequire(resolve(directory, "package.json"));
const { parse } = fixtureRequire("yaml");
const document = parse(readFileSync(workflow, "utf8"));
const code = ["npm ci", "npm run format:check", "npm run typecheck", "npm run lint",
  "npm test", "npm run knip", "npm run lint:lockfile", "npm run lint:graph"];
const hygiene = [
  /^typos$/, /^git ls-files .*markdownlint-cli2 /, /^lychee --no-progress \.$/,
  /^gitleaks detect /, /^rc=0; grep -rPn /, /^jscpd$/, /^\.\/gates advisories$/,
  /^\.\/gates license-check$/, /^git ls-files .*shellcheck /, /^git ls-files .*shfmt -d /,
  /^yamllint /, /^actionlint /,
];

function checkJob(name, gates, expectedDirectory) {
  const job = document.jobs[name];
  assert.ok(job.if === undefined, `${name} must run on every workflow trigger`);
  for (const gate of gates) {
    const step = job.steps.find(({ run }) => typeof run === "string" &&
      (typeof gate === "string" ? run === gate : gate.test(run)));
    assert.ok(step, `${name} missing gate ${gate}`);
    assert.ok(step.if === undefined && !step["continue-on-error"], `${name} must enforce ${gate}`);
    assert.equal(step["working-directory"] ?? job.defaults?.run?.["working-directory"] ??
      document.defaults?.run?.["working-directory"] ?? ".",
      expectedDirectory, `${name} working directory for ${gate}`);
  }
}

checkJob("test", code, directory);
checkJob("hygiene", hygiene, ".");
// setup-node resolves this input from the repository root, not the job's directory.
const setupNode = document.jobs.test.steps.find(({ uses }) => uses?.startsWith("actions/setup-node@"));
assert.equal(setupNode.with["node-version-file"], `${directory}/package.json`);
