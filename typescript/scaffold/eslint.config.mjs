// The rules are full-lint's; ./gates links them into node_modules/.full-lint.
// Add this repo's ignores and extra rules after the spread. Turning a
// full-lint rule off or loosening it fails the lint-floor gate unless its
// line ends with "// exception: <reason>", and then CI warns about it.
import fullLint from "./node_modules/.full-lint/eslint.config.mjs";

export default [...fullLint];
