// The rules are full-lint's; ./gates links them into node_modules/.full-lint.
// Add this repo's own rules after the spread. Ignoring its files, or turning a
// full-lint rule off or loosening it, fails the lint-floor gate, except in an
// entry with name: "exception: <reason>", which CI shows as a warning.
import fullLint from "./node_modules/.full-lint/eslint.config.mjs";

export default [...fullLint];
