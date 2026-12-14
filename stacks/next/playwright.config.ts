import { defineConfig, devices } from "@playwright/test";

// A dedicated port, so the tests never hit a dev server already running on 3000.
// Next allows one `next dev` per project folder: stop your own dev server before `npm run test:e2e`.
const port = Number(process.env.E2E_PORT ?? 3100);
const baseURL = `http://127.0.0.1:${port}`;
const isCI = Boolean(process.env.CI);

export default defineConfig({
  testDir: "./e2e",
  testMatch: "**/*.spec.ts",
  // Flows that need a backend (signed-in, database) get their own config.
  testIgnore: "signed-in/**",
  forbidOnly: isCI,
  // One retry in CI marks a test as flaky in the report; failOnFlakyTests still
  // fails the job, so flakes are not hidden and their traces get uploaded.
  retries: isCI ? 1 : 0,
  failOnFlakyTests: isCI,
  reporter: isCI ? [["github"], ["html", { open: "never" }]] : [["list"], ["html", { open: "never" }]],
  use: {
    baseURL,
    trace: "retain-on-failure",
    screenshot: "only-on-failure",
  },
  projects: [{ name: "chromium", use: { ...devices["Desktop Chrome"] } }],
  webServer: {
    command: `npm run dev -- --hostname 127.0.0.1 --port ${port}`,
    url: baseURL,
    // Always start a fresh server, so tests never run against a stale one.
    reuseExistingServer: false,
    timeout: 120_000,
    env: {
      NEXT_TELEMETRY_DISABLED: "1",
      // Set dummy values here for any key the app reads, and stub external
      // calls in the browser, so a test never reaches a real service.
    },
  },
});
