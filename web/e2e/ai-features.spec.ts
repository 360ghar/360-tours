import { test, expect } from '@playwright/test';
import { installMockAuth, TINY_PNG, MOCK_SCENES, MOCK_TOUR, cursorPage } from './fixtures/mockAuth';

/** `AIJobBase` as `GET /ai/jobs/{id}` returns it. */
const RUNNING_JOB = {
  id: 'job-1',
  job_type: 'generate_tour',
  status: 'processing',
  progress: 42,
  tour_id: 'tour-1',
  scene_id: null,
  error_message: null,
  started_at: '2025-01-01T00:00:00Z',
  completed_at: null,
  created_at: '2025-01-01T00:00:00Z',
  updated_at: '2025-01-01T00:00:00Z',
  actual_duration: null,
};

test.describe('AI Features — unauthenticated', () => {
  test('redirects unauthenticated visitors from /tours/create to /login', async ({ page }) => {
    await page.goto('/tours/create');
    await expect(page).toHaveURL(/\/login$/);
  });

  test('redirects unauthenticated visitors from /tours/:id/edit to /login', async ({ page }) => {
    await page.goto('/tours/test-tour-id/edit');
    await expect(page).toHaveURL(/\/login$/);
  });
});

test.describe('AI Tour Wizard — hermetic (mocked auth + API)', () => {
  test.beforeEach(async ({ page }) => {
    await installMockAuth(page);
  });

  test('opens the AI wizard from the create page and renders step 1', async ({ page }) => {
    await page.goto('/tours/create');
    await page.getByRole('button', { name: 'Build with AI' }).click();

    const dialog = page.getByRole('dialog');
    await expect(dialog).toBeVisible({ timeout: 15000 });
    await expect(dialog.getByText('AI Tour Generation')).toBeVisible();
    await expect(dialog.getByText('Drag & drop 360° images')).toBeVisible();
  });

  for (const scenario of ['stop', 'retry', 'empty', 'quota', 'late'] as const) {
    test('private assembly and ' + scenario, async ({ page }) => {
      const panorama = Buffer.from(TINY_PNG);
      panorama.writeUInt32BE(2, 16);
      panorama.writeUInt32BE(1, 20);
      const key = 'private/photo',
        kind = 'pano_original',
        content_type = 'image/png';
      const calls: string[] = [];
      const scene = MOCK_SCENES[0];
      let attached = false;
      let release!: () => void;
      const delay = new Promise<void>(resolve => {
        release = resolve;
      });
      const draftKeys: string[] = [];
      await page.route('**/api/v1/tours', route => {
        expect(route.request().headers()['idempotency-key']).toBeTruthy();
        expect(route.request().postDataJSON()).toMatchObject({
          source_mode: 'upload',
          visibility: 'private',
        });
        calls.push('draft');
        draftKeys.push(route.request().headers()['idempotency-key']);
        if (scenario === 'quota' && draftKeys.length === 1)
          return route.fulfill({ status: 408, json: { error: { code: 'REQUEST_TIMEOUT' } } });
        return route.fulfill({ json: MOCK_TOUR });
      });
      await page.route('**/api/v1/tours/tour-1/uploads', route => {
        calls.push('ticket');
        return route.fulfill({
          json: {
            key,
            kind,
            multipart: false,
            headers: { 'Content-Type': content_type },
            expires_at: '2099-01-01T00:00:00Z',
            url: new URL('/__e2e_r2__/ai', page.url()).href,
          },
        });
      });
      await page.route('**/__e2e_r2__/ai', route => {
        expect(route.request().headers().authorization).toBeUndefined();
        calls.push('PUT');
        return route.fulfill({ status: 200, headers: { ETag: 'etag' } });
      });
      await page.route('**/api/v1/tours/tour-1/uploads/complete', route => {
        calls.push('complete');
        return route.fulfill({ json: { key, kind, content_type, size_bytes: panorama.length } });
      });
      await page.route('**/api/v1/tours/tour-1/scenes/from-uploads', route => {
        calls.push('attach');
        expect(route.request().postDataJSON()).toEqual({ items: [{ original_key: key }] });
        const fail = scenario === 'retry' && !attached;
        attached = true;
        return route.fulfill({
          json: {
            items: [
              {
                index: 0,
                original_key: key,
                ...(fail ? { error: { code: 'UPLOAD_FAILED', message: 'Try again' } } : { scene }),
              },
            ],
          },
        });
      });
      await page.route('**/api/v1/ai/jobs?*', route => {
        calls.push('poll');
        return route.fulfill({ json: cursorPage([]) });
      });
      await page.route('**/api/v1/tours/tour-1/scenes?*', route =>
        route.fulfill({
          json: cursorPage(
            scenario === 'empty'
              ? [{ ...scene, image_url: '', processing_error: 'NOT_A_PANORAMA: bad' }]
              : [scene]
          ),
        })
      );
      await page.route('**/api/v1/tours/tour-1/worlds?*', route =>
        route.fulfill({ json: cursorPage([]) })
      );
      const keys: string[] = [];
      await page.route('**/api/v1/ai/tours/tour-1/assemble', async route => {
        calls.push('assemble');
        keys.push(route.request().headers()['idempotency-key']);
        if (scenario === 'quota')
          return route.fulfill({
            status: 402,
            json: { error: { code: 'QUOTA_EXCEEDED', message: 'Only 2 credits remain.' } },
          });
        if (scenario === 'retry' && keys.length === 1)
          return route.fulfill({ status: 409, json: { error: { code: 'SCENES_PROCESSING' } } });
        if (scenario === 'late') await delay;
        return route.fulfill({ json: { job: RUNNING_JOB }, status: 202 });
      });
      await page.route('**/api/v1/ai/jobs/job-1', route =>
        route.fulfill({
          json:
            scenario === 'retry'
              ? {
                  job: { ...RUNNING_JOB, status: 'completed' },
                  result: { tour_id: 'tour-1', tour: MOCK_TOUR, scenes: [scene] },
                }
              : { job: RUNNING_JOB, result: null },
        })
      );
      await page.route('**/api/v1/ai/jobs/job-1/cancel', route => {
        calls.push('cancel');
        return route.fulfill({
          json: { job: { ...RUNNING_JOB, status: 'cancelled' }, result: null },
        });
      });
      await page.goto('/tours/create');
      await page.getByRole('button', { name: 'Build with AI' }).click();
      const dialog = page.getByRole('dialog');
      await dialog
        .locator('input[type=file]')
        .first()
        .setInputFiles({ name: 'room.png', mimeType: content_type, buffer: panorama });
      const next = dialog.getByRole('button', { name: 'Next' });
      await expect(next).toBeDisabled();
      await dialog.getByRole('checkbox').check();
      await next.click();
      await next.click();
      await dialog.getByRole('button', { name: 'Generate Tour' }).click();
      if (scenario === 'retry') {
        await dialog.getByRole('button', { name: 'Retry failed uploads' }).click();
        await expect(dialog.getByRole('button', { name: 'Open the editor' })).toBeVisible({
          timeout: 15000,
        });
        expect(keys).toEqual([expect.any(String), keys[0]]);
        expect(calls.filter(c => c === 'draft' || c === 'PUT')).toEqual(['draft', 'PUT']);
        return;
      }
      if (scenario === 'empty') {
        await expect(dialog.getByText(/No processed rooms/)).toBeVisible();
        await expect(dialog.getByRole('button', { name: 'Retry processing' })).toBeVisible();
        await expect(dialog.getByRole('button', { name: 'Open the editor' })).toHaveCount(0);
        expect(calls).not.toContain('assemble');
        return;
      }
      if (scenario === 'quota') {
        await dialog.getByRole('button', { name: 'Retry', exact: true }).click();
        await expect(dialog.getByText(/Only 2 credits remain/)).toBeVisible();
        expect(draftKeys).toEqual([expect.any(String), draftKeys[0]]);
        expect(calls.filter(c => c === 'PUT')).toHaveLength(1);
        return;
      }
      await expect.poll(() => calls.includes('assemble')).toBe(true);
      if (scenario === 'stop') await expect(dialog.getByText('Building your tour…')).toBeVisible();
      expect(calls).toEqual([
        'draft',
        'ticket',
        'PUT',
        'complete',
        'attach',
        'poll',
        'poll',
        'assemble',
      ]);
      await dialog.getByRole('button', { name: 'Close' }).click();
      const guard = page.getByRole('alertdialog');
      await guard.getByRole('button', { name: 'Keep working' }).click();
      await expect(dialog).toBeVisible();
      await dialog.getByRole('button', { name: 'Close' }).click();
      await guard.getByRole('button', { name: 'Stop and close' }).click();
      await expect(dialog).toBeHidden();
      release();
      await expect.poll(() => calls.filter(c => c === 'cancel')).toHaveLength(1);
    });
  }
});
