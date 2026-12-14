import { fileURLToPath } from "node:url";
import { configDefaults, defineConfig } from "vitest/config";

export default defineConfig({
  resolve: {
    // Point "@" at your source root: "./src" or "." (and add the same `paths` entry to tsconfig.json).
    alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) },
  },
  test: {
    exclude: [...configDefaults.exclude, "e2e/**"],
    // Node 25+ has its own localStorage and sessionStorage (undefined without
    // --localstorage-file), which hide jsdom's in tests that use
    // `environment: "jsdom"`. Turned off so jsdom's are used; the flag also
    // exists on older Node.
    execArgv: ["--no-experimental-webstorage"],
    coverage: {
      provider: "v8",
      // List the folders with unit-testable code (e.g. "lib/**"), not only the
      // files a test imports, so untested code shows up at 0%.
      include: ["src/**/*.{ts,tsx}"],
      exclude: ["src/**/*.test.{ts,tsx}", "src/**/*.d.ts"],
      reporter: ["text", "text-summary", "json-summary"],
      reportsDirectory: "coverage",
      reportOnFailure: true,
      // Add `thresholds` once there are tests: set them a little below the
      // measured numbers so a real drop fails CI but a small refactor doesn't.
    },
  },
});
