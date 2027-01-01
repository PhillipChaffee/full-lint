// What vitest runs and what the coverage gate measures. The 95% thresholds on
// all four axes are not here: ./gates passes them on the command line, so
// they cannot be lowered in this file.
import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    include: ["src/**/*.test.ts"], // Tests live beside their sources; `include` narrowed from the default so `node_modules` never houses a stray test runner target
    coverage: {
      provider: "v8", // Default provider; speeds over istanbul with equivalent accuracy since vitest's ast-aware v8 remapping
      include: ["src/**/*.{ts,tsx}"], // Default is only-imported-files; naming src puts never-imported sources in the report too (they count as uncovered, which is the point)
      exclude: ["**/*.test.ts"], // Tests pad their own axis; the gate measures shipped code, not its harness
      reporter: ["text", "lcov"], // Lcov lands at coverage/lcov.info for the Coveralls upload; text stays in the run log
      reportOnFailure: true, // A red build still uploads its real, red coverage rather than going badge-less
    },
  },
});
