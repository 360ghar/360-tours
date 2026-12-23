/**
 * E2E tests for the tour creation workflow.
 *
 * Runs hermetically in the `chromium` project: a fake Supabase session +
 * `page.route()` mocks stand in for auth and the backend, so the three-step
 * wizard and the upload pipeline actually complete. The unauthenticated test
 * asserts the real redirect behavior.
 */
import { test, expect } from '@playwright/test';
import {
  installMockAuth,
  MOCK_TOUR,
  MOCK_UPLOAD_RESPONSE,
  cursorPage,
  TINY_PNG,
} from './fixtures/mockAuth';

// A 2:1 IHDR for the bounded intake check. No image decoder runs on the mock server.
const panorama = Buffer.from(TINY_PNG);
panorama.writeUInt32BE(2, 16);
panorama.writeUInt32BE(1, 20);

test.describe('Tour Creation — unauthenticated', () => {
  test('redirects unauthenticated visitors to /login', async ({ page }) => {
    await page.goto('/tours/create');
    await expect(page).toHaveURL(/\/login$/);
  });
});

test.describe('Tour Creation — hermetic (mocked auth + API)', () => {
  test.beforeEach(async ({ page }) => {
    await installMockAuth(page);
    await page.route('**/api/v1/tours', async route => {
      if (route.request().method() === 'POST') {
        await route.fulfill({ json: { ...MOCK_TOUR, id: 'new-tour-id' }, status: 201 });
      } else {
        await route.fulfill({
          json: cursorPage([], 12),
        });
      }
    });
    await page.route(/\/api\/v1\/tours\/[^/]+\/worlds(\?.*)?$/, route =>
      route.fulfill({ json: cursorPage([]) })
    );
    const key = 'private/one';
    const kind = 'pano_original';
    const content_type = 'image/png';
    await page.route('**/api/v1/tours/new-tour-id/uploads', route =>
      route.fulfill({
        json: {
          key,
          kind,
          multipart: false,
          headers: { 'Content-Type': content_type },
          expires_at: '2099-01-01T00:00:00Z',
          url: new URL('/__e2e_r2__/one', page.url()).href,
        },
      })
    );
    await page.route('**/__e2e_r2__/one', route => {
      expect(route.request().method()).toBe('PUT');
      expect(route.request().headers().authorization).toBeUndefined();
      return route.fulfill({ status: 200, headers: { ETag: '"ok"' } });
    });
    await page.route('**/api/v1/tours/new-tour-id/uploads/complete', route =>
      route.fulfill({ json: { key, kind, content_type, size_bytes: panorama.length } })
    );
    await page.route('**/api/v1/tours/new-tour-id/scenes/from-uploads', route => {
      expect(route.request().postDataJSON()).toEqual({
        items: [{ original_key: key, title: 'living-room' }],
      });
      return route.fulfill({
        json: {
          items: [
            {
              index: 0,
              original_key: key,
              scene: { id: 'scene-1', tour_id: 'new-tour-id', image_url: '' },
            },
          ],
        },
      });
    });
  });

  test('shows five choices and marks unavailable ones', async ({ page }) => {
    await page.goto('/tours/create');
    await expect(page.getByRole('heading', { level: 2 })).toHaveText([
      'Capture with the app',
      'Upload 360 photos',
      'Video',
      'Floor plan',
      'Map/building',
    ]);
    await expect(page.getByText('Coming soon', { exact: true })).toHaveCount(3);
  });

  test('walks the three-step wizard: chooser → info → upload', async ({ page }) => {
    await page.goto('/tours/create');

    // Step 0 — chooser with five creation paths.
    await expect(page.getByRole('heading', { name: 'Create New Tour' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Capture with the app' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Upload only' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'Build with AI' })).toBeVisible();

    // Step 1 — tour info.
    await page.getByRole('button', { name: 'Upload only' }).click();
    const titleInput = page.locator('input[name="title"]');
    await expect(titleInput).toBeVisible();
    await titleInput.fill('E2E Create Test');

    // Step 2 — upload scenes (POST /tours is mocked).
    await page.getByRole('button', { name: 'Continue to Upload' }).click();
    await expect(page.getByRole('heading', { name: 'Upload 360° Images' })).toBeVisible();
  });

  test('the capture card opens the handoff page with no property', async ({ page }) => {
    await page.goto('/tours/create');
    await page.getByRole('button', { name: 'Capture with the app' }).click();

    // The card h2 has the same text, so check the URL before the heading.
    await expect(page).toHaveURL(/\/tours\/capture$/);
    await expect(
      page.getByRole('heading', { level: 1, name: 'Capture with the app' })
    ).toBeVisible();
  });

  test('the capture card forwards ?property_id=42 to the app link', async ({ page }) => {
    await page.goto('/tours/create?property_id=42');
    await page.getByRole('button', { name: 'Capture with the app' }).click();

    await expect(page).toHaveURL(/\/tours\/capture\?property_id=42$/);
    await expect(page.getByRole('link', { name: 'Open in the 360 Tours app' })).toHaveAttribute(
      'href',
      'https://api.360ghar.com/tours/create/42'
    );
  });

  test('uploads a file end-to-end and reaches Continue to Editor', async ({ page }) => {
    await page.goto('/tours/create');
    await page.getByRole('button', { name: 'Upload only' }).click();
    await page.locator('input[name="title"]').fill('E2E Create Test');
    await page.getByRole('button', { name: 'Continue to Upload' }).click();
    await expect(page.getByRole('heading', { name: 'Upload 360° Images' })).toBeVisible();

    await page
      .locator('input[type="file"]:not([webkitdirectory])')
      .setInputFiles({ name: 'living-room.png', mimeType: 'image/png', buffer: panorama });
    await expect(page.getByText('living-room.png')).toBeVisible();

    // The signed PUT precedes completion and attachment.
    await expect(page.getByRole('button', { name: 'Upload 1 file' })).toBeDisabled();
    await page.getByRole('checkbox').check();
    await page.getByRole('button', { name: 'Upload 1 file' }).click();
    await expect(
      page
        .getByRole('group', { name: 'living-room.png' })
        .getByText('Uploaded for processing', { exact: true })
    ).toBeVisible({ timeout: 15000 });
    await expect(page.getByRole('button', { name: 'Continue to Editor' })).toBeVisible();
  });

  test('blocks Continue to Editor when every upload fails, then recovers via Retry', async ({
    page,
  }) => {
    let failUpload = true;
    await page.route('**/__e2e_r2__/one', route =>
      failUpload ? route.fulfill({ status: 422 }) : route.fallback()
    );

    await page.goto('/tours/create');
    await page.getByRole('button', { name: 'Upload only' }).click();
    await page.locator('input[name="title"]').fill('E2E Create Test');
    await page.getByRole('button', { name: 'Continue to Upload' }).click();
    await expect(page.getByRole('heading', { name: 'Upload 360° Images' })).toBeVisible();

    await page
      .locator('input[type="file"]:not([webkitdirectory])')
      .setInputFiles({ name: 'living-room.png', mimeType: 'image/png', buffer: panorama });
    await expect(page.getByRole('button', { name: 'Upload 1 file' })).toBeDisabled();
    await page.getByRole('checkbox').check();
    await page.getByRole('button', { name: 'Upload 1 file' }).click();

    // All files failed → Continue is blocked with an inline warning + retry.
    await expect(page.getByText('Storage returned HTTP 422. Retry the upload.')).toBeVisible({
      timeout: 15000,
    });
    await expect(page.getByText('No scenes were uploaded')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Continue to Editor' })).toHaveCount(0);

    // Per-row Retry re-runs the upload for that file and unblocks Continue.
    failUpload = false;
    await page.getByRole('button', { name: 'Retry living-room.png' }).click();
    await expect(
      page
        .getByRole('group', { name: 'living-room.png' })
        .getByText('Uploaded for processing', { exact: true })
    ).toBeVisible({ timeout: 15000 });
    await expect(page.getByRole('button', { name: 'Continue to Editor' })).toBeVisible();
  });

  test('rejects invalid file types; removing them still blocks Continue', async ({ page }) => {
    await page.goto('/tours/create');
    await page.getByRole('button', { name: 'Upload only' }).click();
    await page.locator('input[name="title"]').fill('E2E Create Test');
    await page.getByRole('button', { name: 'Continue to Upload' }).click();
    await expect(page.getByRole('heading', { name: 'Upload 360° Images' })).toBeVisible();

    await page.locator('input[type="file"]:not([webkitdirectory])').setInputFiles({
      name: 'room.insp',
      mimeType: 'application/octet-stream',
      buffer: Buffer.from('x'),
    });
    await page.getByRole('checkbox').check();
    await page.getByRole('button', { name: 'Upload 1 file' }).click();
    await expect(page.getByText(/Export as 360 photo/)).toBeVisible();

    // A rejected file is never uploaded and cannot be retried; with zero
    // scenes the Continue button stays blocked.
    await expect(page.getByRole('button', { name: /Upload \d+ Files/ })).toHaveCount(0);
    await expect(page.getByText('No scenes were uploaded')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Continue to Editor' })).toHaveCount(0);

    // Removing the invalid file still leaves zero scenes — Continue stays blocked.
    await page.getByRole('button', { name: 'Remove room.insp' }).click();
    await expect(page.getByRole('button', { name: 'Continue to Editor' })).toHaveCount(0);
    await expect(page.getByText('Upload a panorama to open the editor.')).toBeVisible();
  });

  test('walks upload through to the editor after a successful scene create', async ({ page }) => {
    await page.route('**/api/v1/tours/new-tour-id', route =>
      route.fulfill({
        json: {
          ...MOCK_TOUR,
          id: 'new-tour-id',
          title: 'E2E Create Test',
          scenes: [
            {
              id: 'scene-1',
              tour_id: 'new-tour-id',
              title: 'living-room',
              image_url: MOCK_UPLOAD_RESPONSE.public_url,
              order_index: 0,
              hotspots: [],
            },
          ],
        },
        status: 200,
      })
    );
    await page.route(/\/api\/v1\/tours\/new-tour-id\/scenes(\?.*)?$/, route => {
      if (route.request().method() === 'GET') {
        return route.fulfill({
          json: cursorPage([
            {
              id: 'scene-1',
              tour_id: 'new-tour-id',
              title: 'living-room',
              image_url: MOCK_UPLOAD_RESPONSE.public_url,
              order_index: 0,
              scene_metadata: null,
              is_processed: true,
              processing_error: null,
              hotspots: [],
            },
          ]),
          status: 200,
        });
      }
      return route.fallback();
    });
    await page.route(/\.(jpg|jpeg|png|webp)(\?.*)?$/i, route =>
      route.fulfill({ body: TINY_PNG, contentType: 'image/png', status: 200 })
    );

    await page.goto('/tours/create');
    await page.getByRole('button', { name: 'Upload only' }).click();
    await page.locator('input[name="title"]').fill('E2E Create Test');
    await page.getByRole('button', { name: 'Continue to Upload' }).click();
    await page
      .locator('input[type="file"]:not([webkitdirectory])')
      .setInputFiles({ name: 'living-room.png', mimeType: 'image/png', buffer: panorama });
    await expect(page.getByRole('button', { name: 'Upload 1 file' })).toBeDisabled();
    await page.getByRole('checkbox').check();
    await page.getByRole('button', { name: 'Upload 1 file' }).click();
    await expect(
      page
        .getByRole('group', { name: 'living-room.png' })
        .getByText('Uploaded for processing', { exact: true })
    ).toBeVisible({ timeout: 15000 });

    await page.getByRole('button', { name: 'Continue to Editor' }).click();
    await expect(page).toHaveURL(/\/tours\/new-tour-id\/edit/);
    await expect(page.locator('[data-testid="toolbar"]')).toBeVisible({ timeout: 15000 });
    await expect(page.locator('[data-testid="scene-panel"]')).toBeVisible();
    await expect(page.locator('[data-testid="scene-card"]')).toContainText('living-room');
  });
});
