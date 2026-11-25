import { Page, expect, test } from '@playwright/test';
import { signIn } from './helpers';

// EF-04.5: the dashboard page shows the indicators computed by the API, and its filters change
// them. The expected numbers are read from /api/stats/ with the same filters (the E2E runs one
// test at a time, so nothing else writes in between).

type Stats = { total: number; by_status: Record<string, number> };

const format = (value: number) => value.toLocaleString('en-US');

function metric(page: Page, label: string) {
  return page.locator('.metric-card').filter({ has: page.getByText(label, { exact: true }) }).locator('strong');
}

async function apiStats(page: Page, query = ''): Promise<Stats> {
  const response = await page.request.get(`/api/stats/${query}`);
  expect(response.ok()).toBeTruthy();
  return response.json();
}

async function apply(page: Page): Promise<string> {
  const [response] = await Promise.all([
    page.waitForResponse((r) => r.url().includes('/api/stats/') && r.request().method() === 'GET'),
    page.getByRole('button', { name: 'Apply' }).click(),
  ]);
  expect(response.ok()).toBeTruthy();
  return new URL(response.url()).search;
}

test.describe('Dashboard indicators and filters', () => {
  test.beforeEach(async ({ page }) => {
    await signIn(page, 'agronomist'); // the agronomist's home page is the dashboard
    await expect(page.getByRole('heading', { name: 'Dashboard', level: 1 })).toBeVisible();
  });

  test('shows the indicators the API computes', async ({ page }) => {
    const stats = await apiStats(page);
    expect(stats.total).toBeGreaterThan(0);

    await expect(metric(page, 'Submissions')).toHaveText(format(stats.total));
    await expect(metric(page, 'Awaiting review')).toHaveText(format(stats.by_status.diagnosed));
    await expect(metric(page, 'Model agreement')).toBeVisible();
    await expect(metric(page, 'Average confidence')).toBeVisible();
    // Trend, by label and by crop charts are drawn.
    await expect(page.locator('canvas')).toHaveCount(3);

    // The status strip repeats the counts per status, each linking to the filtered queue.
    for (const [status, count] of Object.entries(stats.by_status)) {
      const link = page.locator(`.status-strip a[href*="status=${status}"]`);
      await expect(link.locator('strong')).toHaveText(String(count));
    }
  });

  test('a region filter narrows the indicators to that region', async ({ page }) => {
    const all = await apiStats(page);
    const regions: { id: number; name: string }[] = await (await page.request.get('/api/regions/')).json();
    const nabeul = regions.find((region) => region.name === 'Nabeul')!;
    const inNabeul = await apiStats(page, `?region=${nabeul.id}`);
    // The seed puts only some cases in Nabeul, so the filter must change the numbers.
    expect(inNabeul.total).toBeGreaterThan(0);
    expect(inNabeul.total).toBeLessThan(all.total);

    await page.getByLabel('Region').selectOption({ label: 'Nabeul, Tunisia' });
    const query = await apply(page);
    expect(query).toContain(`region=${nabeul.id}`);
    await expect(metric(page, 'Submissions')).toHaveText(format(inNabeul.total));

    // Back to all regions: the full numbers return.
    await page.getByLabel('Region').selectOption({ label: 'All regions' });
    await apply(page);
    await expect(metric(page, 'Submissions')).toHaveText(format(all.total));
  });

  test('a date range with no submissions empties the indicators and charts', async ({ page }) => {
    const tomorrow = new Date(Date.now() + 86_400_000).toISOString().slice(0, 10);
    const later = new Date(Date.now() + 7 * 86_400_000).toISOString().slice(0, 10);

    await page.getByLabel('From', { exact: true }).fill(tomorrow);
    await page.getByLabel('To', { exact: true }).fill(later);
    const query = await apply(page);
    expect(query).toContain(`submitted_after=${tomorrow}`);
    expect(query).toContain(`submitted_before=${later}`);

    await expect(metric(page, 'Submissions')).toHaveText('0');
    await expect(page.getByText('No diagnoses in this period.')).toBeVisible();
    await expect(page.getByText('No submissions in this period.')).toBeVisible();
  });
});
