import { defineConfig, devices } from '@playwright/test';

/**
 * End-to-end tests of the AgriSense dashboard (ISO 25010: functional suitability, compatibility,
 * usability). They drive real browsers against the real stack: Django on a throwaway database,
 * the background worker running the trained model, and the Angular dev server.
 *
 *   npx playwright test                       # all browsers
 *   npx playwright test --project=firefox     # one browser
 *   E2E_BROWSERS=chromium,firefox npx playwright test
 *
 * Reports: testing/reports/e2e/ (HTML report, JUnit XML, traces and screenshots of failures).
 */
const REPORTS = '../reports/e2e';
const ALL_BROWSERS = ['chromium', 'firefox', 'webkit'];
const browsers = (process.env.E2E_BROWSERS ?? ALL_BROWSERS.join(','))
  .split(',')
  .map((name) => name.trim())
  .filter((name) => ALL_BROWSERS.includes(name));

const DEVICES: Record<string, (typeof devices)[string]> = {
  chromium: devices['Desktop Chrome'],
  firefox: devices['Desktop Firefox'],
  webkit: devices['Desktop Safari'],
};

export default defineConfig({
  testDir: './tests',
  outputDir: `${REPORTS}/artifacts`,
  // One worker: the browsers share one SQLite database and one model worker, and the journeys
  // are long; running them one after the other keeps the results deterministic.
  workers: 1,
  fullyParallel: false,
  retries: 0,
  timeout: 90_000,
  expect: { timeout: 15_000 },
  reporter: [
    ['list'],
    ['html', { outputFolder: `${REPORTS}/html`, open: 'never' }],
    ['junit', { outputFile: `${REPORTS}/junit.xml` }],
  ],
  use: {
    baseURL: 'http://localhost:4300',
    locale: 'en-US',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
    video: 'off',
  },
  projects: browsers.map((name) => ({ name, use: { ...DEVICES[name] } })),
  webServer: [
    {
      command: 'BACKEND_PORT=8100 bash ../stack/start-backend.sh',
      url: 'http://127.0.0.1:8100/admin/login/',
      timeout: 120_000,
      reuseExistingServer: false,
      stdout: 'pipe',
    },
    {
      command: 'npx ng serve --port 4300 --proxy-config ../../testing/e2e/proxy.e2e.json',
      cwd: '../../apps/dashboard',
      url: 'http://localhost:4300',
      timeout: 180_000,
      reuseExistingServer: false,
    },
  ],
});
