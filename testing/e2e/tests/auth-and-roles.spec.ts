import { expect, test } from '@playwright/test';
import { ACCOUNTS, signIn } from './helpers';

// EF-01: authentication and the three roles, through the real UI (EF-01.11 in the matrix).

test.describe('Sign-in and rights per role', () => {
  for (const role of ['farmer', 'agronomist', 'admin'] as const) {
    test(`${role} signs in and lands on their own home page`, async ({ page }) => {
      await signIn(page, role);
      await expect(page.getByRole('navigation', { name: 'Main navigation' })).toBeVisible();
      await expect(page.getByText(ACCOUNTS[role].username.replace('e2e_', ''), { exact: false }).first()).toBeVisible();
    });
  }

  test('a wrong password is refused with a message and no session', async ({ page }) => {
    await page.goto('/login');
    await page.getByLabel('Username or email').fill(ACCOUNTS.farmer.username);
    await page.getByLabel('Password', { exact: true }).fill('not-the-password');
    await page.getByRole('button', { name: 'Sign in' }).click();
    await expect(page.getByRole('alert')).toBeVisible();
    await expect(page).toHaveURL(/\/login/);
  });

  test('signed-out visitors are sent to the sign-in page', async ({ page }) => {
    await page.goto('/review');
    await expect(page).toHaveURL(/\/login\?returnUrl=%2Freview/);
  });

  test('a farmer only sees farmer pages and cannot open staff or admin pages', async ({ page }) => {
    await signIn(page, 'farmer');
    const nav = page.getByRole('navigation', { name: 'Main navigation' });
    await expect(nav.getByRole('link', { name: 'New request' })).toBeVisible();
    await expect(nav.getByRole('link', { name: 'Review queue' })).toHaveCount(0);
    await expect(nav.getByRole('link', { name: 'Users' })).toHaveCount(0);

    for (const url of ['/review', '/dashboard', '/users', '/reference-data', '/audit-log']) {
      await page.goto(url);
      await expect(page).toHaveURL(/\/request$/);
    }
  });

  test('an agronomist reviews but cannot manage users or reference data', async ({ page }) => {
    await signIn(page, 'agronomist');
    const nav = page.getByRole('navigation', { name: 'Main navigation' });
    await expect(nav.getByRole('link', { name: 'Review queue' })).toBeVisible();
    await expect(nav.getByRole('link', { name: 'Users' })).toHaveCount(0);
    await expect(nav.getByRole('link', { name: 'Reference data' })).toHaveCount(0);

    for (const url of ['/users', '/reference-data', '/audit-log']) {
      await page.goto(url);
      await expect(page).toHaveURL(/\/dashboard$/);
    }
  });

  test('the API itself refuses what the UI hides (403 for an agronomist)', async ({ page }) => {
    await signIn(page, 'agronomist');
    // The page's own cookies are used: this is the same session as the UI.
    const response = await page.request.get('/api/audit-log/');
    expect(response.status()).toBe(403);
  });

  test('signing out ends the session', async ({ page }) => {
    await signIn(page, 'farmer');
    await page.getByRole('button', { name: 'Log out' }).click();
    await expect(page).toHaveURL(/\/login$/);
    await page.goto('/history');
    await expect(page).toHaveURL(/\/login/);
  });
});
