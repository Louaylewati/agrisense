import { Page, expect } from '@playwright/test';
import path from 'node:path';

/** The accounts testing/stack/start-backend.sh creates on the throwaway E2E database (never real ones). */
export const ACCOUNTS = {
  farmer: { username: 'e2e_farmer', password: 'E2e-Farmer-Pass-2026', home: '/request' },
  agronomist: { username: 'e2e_agronomist', password: 'E2e-Agronomist-Pass-2026', home: '/dashboard' },
  admin: { username: 'e2e_admin', password: 'E2e-Admin-Pass-2026', home: '/dashboard' },
} as const;

export type Role = keyof typeof ACCOUNTS;

export const LEAF_PHOTO = path.join(__dirname, '..', '..', 'stack', 'fixtures', 'leaf.png');

/** Signs in through the real form and waits for the role's home page. */
export async function signIn(page: Page, role: Role): Promise<void> {
  const account = ACCOUNTS[role];
  await page.goto('/login');
  await page.getByLabel('Username or email').fill(account.username);
  await page.getByLabel('Password', { exact: true }).fill(account.password);
  await page.getByRole('button', { name: 'Sign in' }).click();
  await expect(page).toHaveURL(new RegExp(`${account.home}$`));
}

/** A name no other browser project or earlier run uses. */
export function unique(prefix: string, browserName: string): string {
  return `${prefix} ${browserName} ${Date.now().toString(36)}`;
}

/** Uploads the leaf photo as the signed-in farmer; returns the new submission's id. */
export async function uploadLeaf(page: Page, description: string): Promise<number> {
  await page.goto('/request');
  await page.getByLabel('Crop').selectOption({ label: 'Bean' });
  await page.getByLabel('What have you noticed? (optional)').fill(description);
  await page.getByLabel(/Leaf photo/).setInputFiles(LEAF_PHOTO);
  await page.getByRole('button', { name: 'Submit for diagnosis' }).click();
  const heading = page.getByRole('heading', { name: /Request #\d+/ });
  await expect(heading).toBeVisible();
  return Number((await heading.textContent())!.match(/#(\d+)/)![1]);
}
