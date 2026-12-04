import { defineConfig } from '@playwright/test'

// Browser E2E checks (npm run e2e). See README「画面の自動確認（E2E）」.
// - Rails: test environment + dedicated database program_fitness_e2e, port 3100 (e2e/start-backend.ps1 resets
//   and seeds it on every run). Mail is never sent (test delivery method).
// - Vite: port 5180, /api proxied to Rails 3100.
// - Results (screenshots, traces, HTML report) go to e2e-results/ (git-ignored).
export default defineConfig({
  testDir: './e2e',
  outputDir: './e2e-results/artifacts',
  // The flows share one database: run one test at a time, in file order.
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 90_000,
  expect: { timeout: 10_000 },
  reporter: [
    ['list'],
    ['html', { outputFolder: 'e2e-results/report', open: 'never' }],
    // Machine-readable results (every test with its errors, e.g. the 横へのはみ出し messages)
    ['json', { outputFile: 'e2e-results/results.json' }],
  ],
  use: {
    baseURL: 'http://localhost:5180',
    locale: 'ja-JP',
    timezoneId: 'Asia/Tokyo',
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  projects: [
    { name: 'flows', testMatch: /flows[\\/].*\.spec\.ts/, use: { browserName: 'chromium', viewport: { width: 1280, height: 800 } } },
    {
      name: 'screens-desktop',
      testMatch: /(screens|admin-lists)\.spec\.ts/,
      dependencies: ['flows'],
      use: { browserName: 'chromium', viewport: { width: 1280, height: 800 } },
    },
    {
      name: 'screens-mobile',
      testMatch: /(screens|menu|admin-lists)\.spec\.ts/,
      dependencies: ['flows'],
      use: { browserName: 'chromium', viewport: { width: 375, height: 812 }, isMobile: true, hasTouch: true },
    },
  ],
  webServer: [
    {
      command: 'powershell -NoProfile -ExecutionPolicy Bypass -File e2e/start-backend.ps1',
      url: 'http://localhost:3100/up',
      timeout: 300_000,
      reuseExistingServer: false,
      stdout: 'ignore',
      stderr: 'pipe',
    },
    {
      command: 'npx vite --port 5180 --strictPort',
      url: 'http://localhost:5180',
      timeout: 120_000,
      reuseExistingServer: false,
      env: { BACKEND_URL: 'http://localhost:3100' },
    },
  ],
})
