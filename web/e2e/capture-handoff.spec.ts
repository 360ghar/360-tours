/**
 * E2E tests for the "Capture with the app" handoff page (`/tours/capture`).
 *
 * Runs hermetically in the `chromium` project: a fake Supabase session stands
 * in for auth. The page makes no API call of its own. It shows a QR code and
 * the universal link that opens the 360 Tours phone app.
 */
import { test, expect } from '@playwright/test';
import { installMockAuth } from './fixtures/mockAuth';

const QR_NAME = 'QR code that opens the 360 Tours app';
const OPEN_LINK_NAME = 'Open in the 360 Tours app';

test.describe('Capture with the app — hermetic (mocked auth)', () => {
  test.beforeEach(async ({ page }) => {
    await installMockAuth(page);
  });

  test('shows the QR code and the app link for a new property', async ({ page }) => {
    await page.goto('/tours/capture');

    await expect(
      page.getByRole('heading', { level: 1, name: 'Capture with the app' })
    ).toBeVisible();
    const qr = page.getByRole('img', { name: QR_NAME });
    await expect(qr).toBeVisible();
    await expect(qr).toHaveAttribute('src', /^data:image\/png/);
    await expect(page.getByRole('link', { name: OPEN_LINK_NAME })).toHaveAttribute(
      'href',
      'https://api.360ghar.com/tours/create/new'
    );
  });

  test('carries ?property_id=42 into the app link', async ({ page }) => {
    await page.goto('/tours/capture?property_id=42');

    await expect(page.getByRole('img', { name: QR_NAME })).toBeVisible();
    await expect(page.getByRole('link', { name: OPEN_LINK_NAME })).toHaveAttribute(
      'href',
      'https://api.360ghar.com/tours/create/42'
    );
    await expect(page.getByText('The app opens with property #42 selected.')).toBeVisible();
  });

  test('sends an old capture session link to the handoff page', async ({ page }) => {
    await page.goto('/tours/capture/sess-old');

    await expect(page).toHaveURL(/\/tours\/capture$/);
    await expect(
      page.getByRole('heading', { level: 1, name: 'Capture with the app' })
    ).toBeVisible();
  });
});
