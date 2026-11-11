import { expect, test } from '@playwright/test';
import { signIn, unique, uploadLeaf } from './helpers';

// EF-03 (workflow), EF-08 (chat), RG-01 and RG-04 through the UI, with the real model.
// Two browser contexts: the farmer and the agronomist work on the same case side by side.

test('a photo goes from upload to closed case: model, review, chat, close', async ({ browser, browserName }) => {
  test.setTimeout(150_000);
  const farmerContext = await browser.newContext();
  const agronomistContext = await browser.newContext();
  const farmer = await farmerContext.newPage();
  const agronomist = await agronomistContext.newPage();

  // 1. The farmer uploads a leaf photo; the worker runs the real model in the background.
  await signIn(farmer, 'farmer');
  const description = unique('E2E workflow', browserName);
  const id = await uploadLeaf(farmer, description);

  await test.step('the diagnosis appears on its own (the page polls the API)', async () => {
    await expect(farmer.getByText('MODEL PREDICTION')).toBeVisible({ timeout: 60_000 });
    await expect(farmer.getByRole('list', { name: 'Class scores' })).toBeVisible();
    await expect(farmer.getByText('Awaiting review').first()).toBeVisible();
  });

  // 2. The agronomist finds it in the review queue by searching for its notes.
  await signIn(agronomist, 'agronomist');
  await test.step('the agronomist finds the case with the queue search', async () => {
    await agronomist.goto('/review');
    await agronomist.getByLabel('Search').fill(description);
    await agronomist.getByRole('button', { name: 'Apply' }).click();
    const row = agronomist.getByRole('row').filter({ hasText: `${id}` });
    await expect(row).toHaveCount(1);
  });

  await agronomist.goto(`/submissions/${id}`);
  await test.step('chat: the farmer asks, the agronomist answers', async () => {
    await farmer.goto(`/submissions/${id}`);
    await farmer.getByLabel('Your message').fill('Should I spray today?');
    await farmer.getByRole('button', { name: 'Send' }).click();
    await expect(agronomist.getByText('Should I spray today?')).toBeVisible({ timeout: 20_000 });

    await agronomist.getByLabel('Your message').fill('Wait until the leaves are dry.');
    await agronomist.getByRole('button', { name: 'Send' }).click();
    await expect(farmer.getByText('Wait until the leaves are dry.')).toBeVisible({ timeout: 20_000 });
  });

  await test.step('the agronomist corrects the label (rule 2) and the status advances (rule 4)', async () => {
    const verdict = agronomist.getByLabel('Verified diagnosis');
    // The option of the model's own answer carries a "(model's prediction)" suffix.
    const powdery = await verdict.locator('option', { hasText: 'Powdery mildew' }).getAttribute('value');
    await verdict.selectOption(powdery!);
    await agronomist.getByLabel('Notes for the farmer (optional)').fill('E2E review note.');
    await agronomist.getByRole('button', { name: /Confirm diagnosis|Save correction/ }).click();
    await expect(agronomist.getByRole('button', { name: 'Close case' })).toBeVisible();
  });

  await test.step('closing makes the case and its chat read-only', async () => {
    await agronomist.getByRole('button', { name: 'Close case' }).click();
    await expect(agronomist.getByText('This case is closed, so the conversation is read-only.')).toBeVisible();

    await farmer.reload();
    await expect(farmer.getByText('E2E review note.')).toBeVisible();
    await expect(farmer.getByText('This case is closed, so the conversation is read-only.')).toBeVisible();
    // Rule 8: a diagnosed or closed case can no longer be edited or deleted by the farmer.
    await expect(farmer.getByRole('button', { name: 'Delete request' })).toHaveCount(0);
  });

  await farmerContext.close();
  await agronomistContext.close();
});

test('a farmer never sees another farmer’s submission (rule 1)', async ({ page, browser }) => {
  // Find the other farmer's case as an agronomist, who may see every case.
  const staff = await browser.newContext();
  const agronomist = await staff.newPage();
  await signIn(agronomist, 'agronomist');
  const search = await agronomist.request.get('/api/submissions/', { params: { search: 'other farmer' } });
  const otherCase = (await search.json()).results[0];
  expect(otherCase.farmer_name).toBe('e2e_other_farmer');
  await staff.close();

  await signIn(page, 'farmer');
  await page.goto('/history');
  await expect(page.getByText('E2E pending edit').first()).toBeVisible();
  await expect(page.getByText('other farmer')).toHaveCount(0);

  expect((await page.request.get(`/api/submissions/${otherCase.id}/`)).status()).toBe(404);
  expect((await page.request.get(`/api/submissions/${otherCase.id}/image/`)).status()).toBe(404);
  await page.goto(`/submissions/${otherCase.id}`);
  await expect(page.getByRole('alert')).toBeVisible();
});
