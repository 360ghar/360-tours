import { test, expect } from '@playwright/test';
import { installMockAuth, cursorPage, MOCK_TOUR, MOCK_SCENES, TINY_PNG } from './fixtures/mockAuth';
test('phone-width draft preview uses JWT only for owner renditions and renders completed variants', async ({
  page,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await installMockAuth(page);
  const requests: { resource: string; authorised: boolean }[] = [];
  const id = 'test-tour-id';
  const preview = '/api/v1/tours/' + id + '/preview/media/';
  const scenes = (origin: string) => [
    {
      ...MOCK_SCENES[0],
      tour_id: id,
      image_url: origin + preview + 'base',
      thumbnail_url: origin + preview + 'thumbnail',
      assets: {
        web: { width: 4096, height: 2048, url: origin + preview + 'base' },
        variants: [
          {
            key: 'modern',
            url: origin + preview + 'edit',
            provenance: 'ai_edited',
            label: 'Modern',
          },
        ],
      },
    },
    { ...MOCK_SCENES[1], tour_id: id },
  ];
  await page.route('**/api/v1/tours/test-tour-id', route =>
    route.fulfill({
      json: { ...MOCK_TOUR, id, scenes: scenes(new URL(route.request().url()).origin) },
    })
  );
  await page.route(/\/api\/v1\/tours\/test-tour-id\/scenes(\?.*)?$/, route =>
    route.fulfill({ json: cursorPage(scenes(new URL(route.request().url()).origin)) })
  );
  await page.route('**/api/v1/tours/test-tour-id/preview/media/*', async route => {
    const request = route.request();
    const resource = request.url().split('/').pop()!;
    const authorised = !!(await request.headerValue('authorization'))?.startsWith('Bearer ');
    requests.push({ resource, authorised });
    await route.fulfill({
      status: authorised ? 200 : 401,
      body: TINY_PNG,
      contentType: 'image/png',
      headers: { 'Access-Control-Allow-Origin': '*' },
    });
  });
  await page.route('https://example.com/kitchen.jpg', async route => {
    requests.push({
      resource: 'external',
      authorised: !!(await route.request().headerValue('authorization')),
    });
    await route.fulfill({ body: TINY_PNG, contentType: 'image/png' });
  });
  await page.goto('/tours/' + id);
  await expect(page.locator('canvas').first()).toBeVisible();
  await expect.poll(() => requests.some(r => r.resource === 'base' && r.authorised)).toBe(true);
  await page.getByLabel('Preview style').selectOption('modern');
  await expect(page.getByText('AI edited', { exact: true })).toBeVisible();
  expect(requests).toContainEqual({ resource: 'edit', authorised: true });
  expect(requests).toContainEqual({ resource: 'thumbnail', authorised: true });
  expect(requests).toContainEqual({ resource: 'external', authorised: false });
  expect(requests.filter(r => r.resource !== 'external' && !r.authorised)).toEqual([]);
  await page.getByText(/AI staging for/).click();
  const start = page.getByRole('button', { name: 'Create room style' });
  await expect(start).toBeDisabled();
  await page.getByRole('checkbox', { name: /AI editing/ }).check();
  await expect(start).toBeEnabled();
  await page.getByRole('combobox', { name: 'Edit', exact: true }).selectOption('declutter');
  await expect(start).toBeDisabled();
  expect(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth)).toBe(true);
  // The app shell hides its overflow, so a page that is too wide loses content without a scroll bar.
  const main = page.locator('#main-content');
  expect(await main.evaluate(el => el.getBoundingClientRect().right <= innerWidth)).toBe(true);
  expect(await main.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
});
