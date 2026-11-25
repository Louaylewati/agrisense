import { expect, test } from '@playwright/test';
import { signIn, unique } from './helpers';

// EF-02: full CRUD through the UI (EF-02.6), with rules 7 and 8.

test.describe('Admin manages reference data', () => {
  test.beforeEach(async ({ page }) => {
    await signIn(page, 'admin');
    await page.getByRole('navigation', { name: 'Main navigation' }).getByRole('link', { name: 'Reference data' }).click();
    await expect(page.getByRole('heading', { name: 'Reference data', level: 1 })).toBeVisible();
  });

  test('create, read, update and delete a crop', async ({ page, browserName }) => {
    const name = unique('E2E crop', browserName);
    const renamed = `${name} renamed`;

    await page.getByLabel('Name').fill(name);
    await page.getByLabel('Category').fill('Tree');
    await page.getByRole('button', { name: 'Add' }).click();
    await expect(page.getByRole('status')).toHaveText(`${name} saved.`);
    const row = page.getByRole('row').filter({ hasText: name });
    await expect(row).toContainText('Tree');

    await row.getByRole('button', { name: `Edit ${name}` }).click();
    await page.getByLabel('Name').fill(renamed);
    await page.getByLabel('Category').fill('Fruit tree');
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    const renamedRow = page.getByRole('row').filter({ hasText: renamed });
    await expect(renamedRow).toContainText('Fruit tree');

    await renamedRow.getByRole('button', { name: `Delete ${renamed}` }).click();
    await expect(renamedRow).toContainText(`Delete ${renamed}?`);
    await renamedRow.getByRole('button', { name: 'Yes, delete' }).click();
    await expect(page.getByRole('status')).toHaveText(`${renamed} deleted.`);
    await expect(page.getByRole('row').filter({ hasText: renamed })).toHaveCount(0);

    // Persisted, not just removed from the screen.
    await page.reload();
    await expect(page.getByRole('row').filter({ hasText: renamed })).toHaveCount(0);
  });

  test('create a region and edit it', async ({ page, browserName }) => {
    const name = unique('E2E region', browserName);
    await page.getByRole('tab', { name: 'Regions' }).click();
    await page.getByLabel('Name').fill(name);
    await page.getByLabel('Country').fill('Tunisia');
    await page.getByRole('button', { name: 'Add' }).click();
    const row = page.getByRole('row').filter({ hasText: name });
    await expect(row).toContainText('Tunisia');

    await row.getByRole('button', { name: `Edit ${name}` }).click();
    await page.getByLabel('Country').fill('Algeria');
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(page.getByRole('row').filter({ hasText: name })).toContainText('Algeria');
  });

  test('link a disease to crops (the many-to-many relation)', async ({ page, browserName }) => {
    const name = unique('E2E disease', browserName);
    await page.getByRole('tab', { name: 'Diseases' }).click();
    await page.getByLabel('Name').fill(name);
    await page.getByLabel('Advice for farmers').fill('Remove the affected leaves.');
    await page.getByRole('group', { name: 'Affected crops' }).getByLabel('Bean').check();
    await page.getByRole('group', { name: 'Affected crops' }).getByLabel('Grape').check();
    await page.getByRole('button', { name: 'Add' }).click();
    const row = page.getByRole('row').filter({ hasText: name });
    await expect(row).toContainText('Bean, Grape');

    await row.getByRole('button', { name: `Edit ${name}` }).click();
    await page.getByRole('group', { name: 'Affected crops' }).getByLabel('Grape').uncheck();
    await page.getByRole('button', { name: 'Save', exact: true }).click();
    await expect(page.getByRole('row').filter({ hasText: name })).toContainText('Bean');
    await expect(page.getByRole('row').filter({ hasText: name })).not.toContainText('Grape');
  });

  test('a crop still used by submissions cannot be deleted (rule 7)', async ({ page }) => {
    const bean = page.getByRole('row').filter({ has: page.getByRole('cell', { name: 'Bean', exact: true }) });
    await bean.getByRole('button', { name: 'Delete Bean' }).click();
    await bean.getByRole('button', { name: 'Yes, delete' }).click();
    await expect(page.getByRole('alert')).toContainText('still used');
    await page.reload();
    await expect(page.getByRole('cell', { name: 'Bean', exact: true })).toBeVisible();
  });
});

test.describe('Farmer edits and deletes a request while it waits for the model (rule 8)', () => {
  test('edit the details of a pending request', async ({ page, browserName }) => {
    await signIn(page, 'farmer');
    await page.goto('/history');
    await page.getByRole('article').filter({ hasText: `E2E pending edit ${browserName}` }).getByRole('link').click();

    await expect(page.getByText('You can change or delete this request until the model has diagnosed it.')).toBeVisible();
    await page.getByRole('button', { name: 'Edit details' }).click();
    const form = page.getByRole('form', { name: 'Edit details' });
    await form.getByLabel('Crop').selectOption({ label: 'Tomato' });
    await form.getByLabel('Region (optional)').selectOption({ label: 'Nabeul, Tunisia' });
    await form.getByLabel('What have you noticed? (optional)').fill(`E2E pending edit ${browserName}: yellow edges`);
    await form.getByRole('button', { name: 'Save changes' }).click();

    await expect(page.getByText(`E2E pending edit ${browserName}: yellow edges`)).toBeVisible();
    await page.reload();
    await expect(page.getByText('Nabeul, Tunisia')).toBeVisible();
    await expect(page.getByText(/TOMATO/i).first()).toBeVisible();
  });

  test('delete a pending request after confirming', async ({ page, browserName }) => {
    await signIn(page, 'farmer');
    await page.goto('/history');
    const card = page.getByRole('article').filter({ hasText: `E2E pending delete ${browserName}` });
    await card.getByRole('link').click();

    await page.getByRole('button', { name: 'Delete request' }).click();
    await expect(page.getByText('Delete this request and its photo? This cannot be undone.')).toBeVisible();
    await page.getByRole('button', { name: 'Yes, delete' }).click();

    await expect(page).toHaveURL(/\/history$/);
    await expect(page.getByText(`E2E pending delete ${browserName}`)).toHaveCount(0);
  });
});
