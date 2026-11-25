import AxeBuilder from '@axe-core/playwright';
import { Page, TestInfo, expect, test } from '@playwright/test';
import { Role, signIn } from './helpers';

// ISO 25010 usability (6.4): no serious or critical WCAG 2.1 A/AA violation on the main pages.
// Minor and moderate findings are attached to the report, not failed on.

const BLOCKING = ['serious', 'critical'];

async function audit(page: Page, testInfo: TestInfo, label: string): Promise<void> {
  const results = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
  await testInfo.attach(`axe-${label}.json`, {
    body: JSON.stringify(results.violations, null, 2),
    contentType: 'application/json',
  });
  const blocking = results.violations
    .filter((violation) => BLOCKING.includes(violation.impact ?? ''))
    .map((violation) => `${violation.impact}: ${violation.id} (${violation.nodes.length}×) ${violation.help}`);
  expect(blocking, `${label}: serious or critical accessibility violations`).toEqual([]);
}

const PAGES: { role: Role | null; path: string; heading: RegExp }[] = [
  { role: null, path: '/login', heading: /Sign in to your account/ },
  { role: 'farmer', path: '/request', heading: /Request a diagnosis/ },
  { role: 'farmer', path: '/history', heading: /Crop health history/ },
  { role: 'agronomist', path: '/dashboard', heading: /./ },
  { role: 'agronomist', path: '/review', heading: /Review queue/ },
  { role: 'admin', path: '/reference-data', heading: /Reference data/ },
];

for (const { role, path, heading } of PAGES) {
  test(`${path} (${role ?? 'signed out'}) has no serious accessibility violations`, async ({ page }, testInfo) => {
    if (role) {
      await signIn(page, role);
    }
    await page.goto(path);
    await expect(page.getByRole('heading', { name: heading }).first()).toBeVisible();
    await page.waitForLoadState('networkidle');
    await audit(page, testInfo, path.slice(1));
  });
}

test('a reviewed submission page has no serious accessibility violations', async ({ page }, testInfo) => {
  await signIn(page, 'farmer');
  await page.goto('/history');
  await page.getByRole('article').filter({ hasText: 'E2E reviewed low-confidence case' }).getByRole('link').click();
  await expect(page.getByText('White coating, not rust.')).toBeVisible();
  await expect(page.getByText(/low, check carefully/)).toBeVisible();
  await page.waitForLoadState('networkidle');
  await audit(page, testInfo, 'submission-reviewed');
});

test('the Arabic interface is right to left and passes the same audit', async ({ page }, testInfo) => {
  await page.goto('/login');
  await page.getByRole('button', { name: /العربية|Arabic/ }).click();
  await expect(page.locator('html')).toHaveAttribute('dir', 'rtl');
  await expect(page.locator('html')).toHaveAttribute('lang', 'ar');
  await audit(page, testInfo, 'login-ar');
});
