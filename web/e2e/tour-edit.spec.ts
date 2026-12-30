/**
 * E2E tests for tour editing.
 *
 * Runs hermetically in the `chromium` project with mocked auth + API: the
 * editor mounts against mocked tour/scenes data and the scene panel behaviors
 * are asserted against real DOM. `tours.spec.ts` covers the login redirect.
 */
import { test, expect } from '@playwright/test';
import { installMockAuth, cursorPage, MOCK_TOUR, MOCK_SCENES, TINY_PNG } from './fixtures/mockAuth';

const TOUR_ID = 'test-tour-id';

test.describe('Tour Editor — hermetic (mocked auth + API)', () => {
  test.beforeEach(async ({ page }) => {
    await installMockAuth(page);
    await page.route('**/api/v1/tours/test-tour-id', route =>
      route.fulfill({
        json: { ...MOCK_TOUR, id: TOUR_ID, scenes: MOCK_SCENES, floor_plans: [] },
        status: 200,
      })
    );
    await page.route(/\/api\/v1\/tours\/test-tour-id\/scenes(\?.*)?$/, route =>
      route.fulfill({ json: cursorPage(MOCK_SCENES), status: 200 })
    );
    await page.route(/\/api\/v1\/tours\/test-tour-id\/floor-plans(\?.*)?$/, route =>
      route.fulfill({ json: cursorPage([]), status: 200 })
    );
    await page.route(/\.(jpg|jpeg|png|webp)(\?.*)?$/i, route =>
      route.fulfill({ body: TINY_PNG, contentType: 'image/png', status: 200 })
    );
  });

  test('drags an estimated marker to a manual position without opening the edit form', async ({
    page,
  }) => {
    const marker = {
      id: 'h',
      scene_id: 'scene-1',
      is_active: true,
      type: 'info',
      title: 'Door',
      auto_source: 'geometry',
      position: { yaw: 0, pitch: 0 },
    };
    const scenes = MOCK_SCENES.map((scene, i) => ({
      ...scene,
      tour_id: TOUR_ID,
      hotspots: i === 0 ? [marker] : [],
    }));
    await page.route(/\/api\/v1\/tours\/test-tour-id\/scenes(\?.*)?$/, route =>
      route.fulfill({ json: cursorPage(scenes) })
    );
    const writes: unknown[] = [];
    await page.route('**/api/v1/hotspots/h/position', route => {
      const position = route.request().postDataJSON();
      writes.push(position);
      return route.fulfill({ json: { ...marker, position, auto_source: 'manual' } });
    });
    await page.goto(`/tours/${TOUR_ID}/edit`);
    const puck = page.locator('[data-marker-id="h"]');
    await expect(puck).toBeVisible({ timeout: 15000 });
    await expect(puck).toHaveClass(/psv-hotspot--estimated/);
    await expect(page.getByRole('button', { name: 'Confirm hotspot Door' })).toBeVisible();
    await puck.hover();
    await page.mouse.down();
    const box = (await puck.boundingBox())!;
    await page.mouse.move(box.x + box.width / 2 + 60, box.y + box.height / 2, { steps: 5 });
    await page.mouse.up();
    await expect(puck).not.toHaveClass(/psv-hotspot--estimated/);
    await expect(page.getByRole('button', { name: 'Confirm hotspot Door' })).toHaveCount(0);
    await expect(page.getByRole('dialog')).toHaveCount(0);
    expect(writes).toEqual([{ yaw: expect.any(Number), pitch: expect.any(Number) }]);
    expect(writes[0]).not.toEqual(marker.position);
    await puck.click();
    await expect(page.getByRole('dialog')).toHaveCount(1);
  });

  test('loads the editor toolbar and the mocked scenes in the scene panel', async ({ page }) => {
    await page.goto(`/tours/${TOUR_ID}/edit`);

    await expect(page.locator('[data-testid="toolbar"]')).toBeVisible({ timeout: 15000 });
    await expect(page.locator('[data-testid="scene-panel"]')).toBeVisible();

    const sceneCards = page.locator('[data-testid="scene-card"]');
    await expect(sceneCards).toHaveCount(2);
    await expect(sceneCards.first()).toContainText('Living Room');
    await expect(sceneCards.nth(1)).toContainText('Kitchen');
  });

  test('selecting a scene marks it as the selected scene', async ({ page }) => {
    await page.goto(`/tours/${TOUR_ID}/edit`);

    const sceneCards = page.locator('[data-testid="scene-card"]');
    await expect(sceneCards).toHaveCount(2, { timeout: 15000 });
    // The first scene is auto-selected on load.
    await expect(sceneCards.first()).toHaveAttribute('aria-pressed', 'true');
    await expect(sceneCards.nth(1)).toHaveAttribute('aria-pressed', 'false');

    await sceneCards.nth(1).click();
    await expect(sceneCards.first()).toHaveAttribute('aria-pressed', 'false');
    await expect(sceneCards.nth(1)).toHaveAttribute('aria-pressed', 'true');
  });

  test('shows the whole tour name on a 320 px phone', async ({ page }) => {
    await page.setViewportSize({ width: 320, height: 640 });
    await page.route('**/api/v1/tours/test-tour-id', route =>
      route.fulfill({
        json: {
          ...MOCK_TOUR,
          id: TOUR_ID,
          title: 'Godrej Meridien, 4 BHK corner home',
          scenes: MOCK_SCENES,
          floor_plans: [],
        },
      })
    );
    await page.goto(`/tours/${TOUR_ID}/edit`);
    const toolbar = page.locator('[data-testid="toolbar"]');
    const title = toolbar.getByRole('heading', { level: 1 });
    await expect(title).toHaveText('Godrej Meridien, 4 BHK corner home', { timeout: 15000 });
    expect(await title.evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
    expect(await title.evaluate(el => el.scrollHeight <= el.clientHeight)).toBe(true);
    // The scene count keeps to one line.
    const count = (await toolbar.getByText('2 scenes').boundingBox())!;
    expect(count.height).toBeLessThan(30);
  });

  test('Save is disabled until there are unsaved changes', async ({ page }) => {
    await page.goto(`/tours/${TOUR_ID}/edit`);

    await expect(page.locator('[data-testid="toolbar"]')).toBeVisible({ timeout: 15000 });
    const saveButton = page.getByRole('button', { name: 'Save' });
    await expect(saveButton).toBeDisabled();
  });

  test('shows the scene strip, hotspot placement, Save, and Publish controls', async ({ page }) => {
    await page.goto(`/tours/${TOUR_ID}/edit`);

    await expect(page.locator('[data-testid="toolbar"]')).toBeVisible({ timeout: 15000 });
    await expect(page.locator('[data-testid="scene-panel"]')).toBeVisible();
    await expect(page.locator('[data-testid="scene-card"]')).toHaveCount(2);
    await expect(page.locator('[data-testid="hotspot-panel"]')).toBeVisible();
    await expect(page.locator('[data-testid="place-hotspot-button"]')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Save' })).toBeDisabled();
    await expect(page.locator('[data-testid="publish-button"]')).toBeEnabled();

    await page.locator('[data-testid="place-hotspot-button"]').click();
    await expect(page.getByRole('button', { name: /Click to place|Tap to place/ })).toBeVisible();
  });

  test('Preview opens the authenticated owner view, not the public /view route', async ({
    page,
  }) => {
    await page.addInitScript(() => {
      window.open = url => {
        (window as unknown as { __previewUrl?: string }).__previewUrl = String(url ?? '');
        return null;
      };
    });

    await page.goto(`/tours/${TOUR_ID}/edit`);
    await expect(page.locator('[data-testid="toolbar"]')).toBeVisible({ timeout: 15000 });
    await page.getByRole('button', { name: 'Preview' }).click();

    const previewUrl = await page.evaluate(
      () => (window as unknown as { __previewUrl?: string }).__previewUrl ?? ''
    );
    expect(previewUrl).toContain(`/tours/${TOUR_ID}`);
    expect(previewUrl).not.toContain('/view/');
  });

  test('moves an estimated room using the keyboard before saving', async ({ page }) => {
    const room = {
      ...MOCK_SCENES[0],
      title: 'Kitchen',
      position_m: { x: 1, y: 1.5, z: 3, estimated: true },
    };
    await page.route(/\/tours\/test-tour-id\/scenes(\?.*)?$/, route =>
      route.fulfill({ json: cursorPage([room]) })
    );
    await page.route('**/tours/test-tour-id/location', route =>
      route.fulfill({ json: { location: null } })
    );
    await page.route('**/tours/test-tour-id/plan-model?*', route =>
      route.fulfill({ status: 404, json: { error: { code: 'PLAN_MODEL_NOT_FOUND' } } })
    );
    let sent: unknown;
    await page.route('**/tours/test-tour-id/scene-positions', route => {
      expect(route.request().method()).toBe('PUT');
      sent = route.request().postDataJSON();
      return route.fulfill({ json: { items: [] } });
    });
    await page.goto('/tours/test-tour-id/edit');
    await page.getByRole('button', { name: 'Positions', exact: true }).first().click();
    await page.getByRole('button', { name: /Kitchen, x 1 m/ }).press('ArrowRight');
    expect(sent).toBeUndefined();
    await page.getByRole('button', { name: 'Save positions' }).click();
    await expect
      .poll(() => sent)
      .toMatchObject({
        items: [{ scene_id: room.id, x: 1.1, y: 1.5, z: 3 }],
        recompute_hotspots: true,
      });
  });
});
