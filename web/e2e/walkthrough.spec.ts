import { test, expect, type Page } from '@playwright/test';
import {
  cursorPage,
  fakeJwt,
  MOCK_STAFF_USER,
  installMockAuth,
  MOCK_SCENES,
  MOCK_TOUR,
  TINY_PNG,
} from './fixtures/mockAuth';

const floor = {
  schema: 'tours360.plan-model/1',
  units: 'm',
  ceiling_height_m: 3,
  rooms: [
    {
      id: 'front',
      polygon: [
        [-2, 0],
        [2, 0],
        [2, 3],
        [-2, 3],
      ],
    },
    {
      id: 'back',
      polygon: [
        [-2, 3],
        [2, 3],
        [2, 6],
        [-2, 6],
      ],
    },
  ],
  walls: [{ id: 'divider', a: [-2, 3], b: [2, 3], thickness_m: 0.12 }],
  openings: [{ kind: 'door', id: 'door', wall_id: 'divider', width_m: 1, offset_m: 1.5 }],
  furniture: [
    {
      id: 'seat',
      kind: 'chair',
      room_id: 'front',
      x: -1.25,
      z: 1,
      yaw_deg: 0,
      width_m: 0.5,
      depth_m: 0.5,
      height_m: 0.9,
    },
  ],
};
const initial = '2026-12-20T02:00:00Z',
  saved = '2026-12-20T02:01:00Z';
const path = '/tours/tour-1/edit?walkthrough=1';
const tour = { ...MOCK_TOUR, scenes: MOCK_SCENES };
async function routes(page: Page, conflict = false, published = false) {
  await installMockAuth(page);
  return tourRoutes(page, conflict, published);
}

async function tourRoutes(page: Page, conflict = false, published = false) {
  await page.route(/\.(jpg|jpeg|png|webp)(\?.*)?$/i, route =>
    route.fulfill({ body: TINY_PNG, contentType: 'image/png' })
  );
  await page.route('**/api/v1/tours/tour-1', route =>
    route.fulfill({
      json: published ? { ...tour, status: 'published', visibility: 'public' } : tour,
    })
  );
  await page.route(/\/tours\/tour-1\/scenes(\?.*)?$/, route =>
    route.fulfill({ json: cursorPage(MOCK_SCENES) })
  );
  await page.route(/\/tours\/tour-1\/floor-plans(\?.*)?$/, route =>
    route.fulfill({ json: cursorPage([]) })
  );
  let model = {
    id: 'metric',
    tour_id: 'tour-1',
    floor_index: 0,
    floor_plan_id: null,
    source: 'video',
    updated_at: initial,
    created_at: initial,
    verified: false,
    plan: floor,
  };
  await page.route(/\/tours\/tour-1\/plan-model(\?.*)?$/, route => {
    if (route.request().method() === 'PUT') {
      const body = route.request().postDataJSON();
      expect(body).toMatchObject({
        expected_updated_at: initial,
        source: 'video',
        floor_index: 0,
        floor_plan_id: null,
      });
      if (conflict)
        return route.fulfill({
          status: 409,
          json: { error: { code: 'PLAN_MODEL_CHANGED', message: 'Layout changed' } },
        });
      model = { ...model, plan: body.plan, updated_at: saved };
    }
    return route.fulfill({ json: model });
  });
  await page.route(/\/plan-model\/confirm\?/, route => {
    expect(new URL(route.request().url()).searchParams.get('expected_updated_at')).toBe(saved);
    expect(route.request().headers()['idempotency-key']).toBeTruthy();
    model = { ...model, verified: true };
    return route.fulfill({ json: model });
  });
  await page.route(/\/public\/tours\/tour-1(\?.*)?$/, route =>
    route.fulfill({
      json: {
        ...tour,
        status: 'published',
        visibility: 'unlisted',
        release_generation: 'rev',
        plan_models: [{ ...model.plan, floor_index: 0, verified: model.verified, north_deg: null }],
      },
    })
  );
  return () => model;
}

test('owner can move furniture, review and confirm the same revision, then walk on web and phone', async ({
  page,
}) => {
  test.setTimeout(120000);
  const latest = await routes(page);
  await page.goto(path);
  const stage = page.getByTestId('plan-walkthrough');
  await expect(stage.locator('canvas')).toBeVisible({ timeout: 50000 });
  await stage.getByRole('button', { name: 'Furnish' }).click();
  await stage.getByLabel('Select furniture').selectOption('seat');
  await stage.getByRole('button', { name: 'Rotate right 15 degrees' }).click();
  await page.keyboard.press('ArrowRight');
  await page.getByRole('button', { name: 'Save layout' }).click();
  await expect(page.getByText(/Layout saved/)).toBeVisible();
  expect(latest().plan.furniture[0].yaw_deg).toBe(15);
  expect(latest().plan.furniture[0].x).toBeCloseTo(-1.15);
  await page.getByRole('button', { name: 'Confirm floor' }).click();
  await page.getByRole('alertdialog').getByRole('button', { name: 'Confirm layout' }).click();
  await expect(page.getByText(/Layout confirmed/)).toBeVisible();
  await page.getByRole('button', { name: 'Done', exact: true }).click();
  await expect(page).toHaveURL(/\/edit$/);
  // Simulate a fresh release of that reviewed revision.
  for (const url of ['/view/tour-1', '/embed/tour-1?minimal=0&branding=0']) {
    const phone = url.includes('embed');
    if (phone) await page.setViewportSize({ width: 375, height: 667 });
    await page.goto(url);
    await page.getByRole('button', { name: 'Walk in 3D' }).click();
    await expect(stage.locator('canvas')).toBeVisible({ timeout: 50000 });
    await expect(stage.getByRole('button', { name: 'Furnish' })).toHaveCount(0);
    await stage.getByRole('button', { name: 'Open door' }).click();
    await expect(stage.getByRole('button', { name: 'Close door' })).toBeVisible();
    const room = stage.getByLabel('Go to room', { exact: true });
    if (phone) {
      const forward = stage.getByRole('button', { name: 'Move forward' });
      await forward.hover();
      await page.mouse.down();
    } else await page.keyboard.down('w');
    try {
      await expect(room).toHaveValue('back', { timeout: 20000 });
    } finally {
      if (phone) await page.mouse.up();
      else await page.keyboard.up('w');
    }
    await stage.getByRole('button', { name: 'Floor plan', exact: true }).click();
    await stage.getByRole('button', { name: 'Go to Room 1' }).press('Enter');
    await expect(room).toHaveValue('front');
    await page.getByRole('button', { name: 'Back to 360°' }).click();
    await expect(stage).toHaveCount(0);
  }
});

test('unconfirmed layouts stay private and a stale edit does not overwrite a new floor', async ({
  page,
}) => {
  test.setTimeout(90000);
  await routes(page, true);
  const response = page.waitForResponse(
    r => r.url().includes('/public/tours/tour-1') && r.request().method() === 'GET'
  );
  await page.goto('/view/tour-1');
  await response;
  await expect(page).toHaveTitle(/E2E Tour/);
  await expect(page.getByRole('button', { name: 'Walk in 3D' })).toHaveCount(0);
  await page.goto(path);
  await page.getByRole('button', { name: 'Doors', exact: true }).click();
  await page.getByRole('button', { name: 'Remove door 1' }).click();
  await page.getByRole('button', { name: 'Save layout' }).click();
  await expect(page.getByText(/changed in another session/)).toBeVisible();
  await expect(page.getByRole('button', { name: 'Save layout' })).toBeDisabled();
  await expect(page.getByRole('button', { name: 'Confirm floor' })).toHaveCount(0);
  await page.keyboard.press('Escape');
  await page.getByRole('alertdialog').getByRole('button', { name: 'Keep editing' }).click();
  await expect(page.getByRole('button', { name: 'Reload', exact: true })).toBeVisible();
});

test('a local layout file previews changes, rejects stale geometry and requires an explicit save', async ({
  page,
}) => {
  test.setTimeout(90000);
  const latest = await routes(page);
  await page.goto(path);
  await page.getByRole('button', { name: 'Layout file' }).click();
  const downloaded = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Download layout' }).click();
  const stream = await (await downloaded).createReadStream();
  let text = '';
  for await (const bytes of stream) text += bytes.toString();
  const file = JSON.parse(text);
  expect(file).toMatchObject({
    schema: 'tours360.walkthrough/1',
    revision: initial,
    floor_index: 0,
  });
  const choose = (object: unknown) =>
    page.getByLabel('Preview edited layout').setInputFiles({
      name: 'revision.json',
      mimeType: 'application/json',
      buffer: Buffer.from(JSON.stringify(object)),
    });
  await choose({ ...file, geometry: {} });
  await expect(page.getByText(/geometry changed/)).toBeVisible();
  file.furniture[0].z = 1.75;
  await choose(file);
  await expect(page.getByText(/Imported 1 items/)).toBeVisible();
  expect(latest().plan.furniture[0].z).toBe(1);
  await page.getByRole('button', { name: 'Save layout' }).click();
  await expect(page.getByText(/Layout saved/)).toBeVisible();
  expect(latest().plan.furniture[0].z).toBe(1.75);
});

test('the owner must agree before a live layout is withdrawn', async ({ page }) => {
  test.setTimeout(90000);
  const latest = await routes(page, false, true);
  await page.goto(path);
  await page.getByRole('button', { name: 'Doors', exact: true }).click();
  await page.getByRole('button', { name: 'Remove door 1' }).click();
  await page.getByRole('button', { name: 'Save layout' }).click();
  const dialog = page.getByRole('alertdialog');
  await expect(dialog).toContainText('Saving removes the tour');
  await dialog.getByRole('button', { name: 'Cancel' }).click();
  expect(latest().plan.openings).toHaveLength(1);
  await page.getByRole('button', { name: 'Save layout' }).click();
  await dialog.getByRole('button', { name: 'Save and withdraw' }).click();
  await expect(page.getByText(/Layout saved/)).toBeVisible();
  expect(latest().plan.openings).toHaveLength(0);
});

test('a contour-only estimate directs the owner to add a measured plan', async ({ page }) => {
  test.setTimeout(90000);
  await routes(page);
  await page.route(/\/tours\/tour-1\/plan-model(\?.*)?$/, route =>
    route.fulfill({
      json: {
        id: 'contours',
        tour_id: 'tour-1',
        floor_index: 0,
        source: 'video',
        updated_at: initial,
        created_at: initial,
        verified: false,
        plan: { ...floor, walls: [], openings: [], furniture: null },
      },
    })
  );
  await page.goto(path);
  await expect(page.getByText('This estimate has room outlines only')).toBeVisible();
  await expect(page.getByRole('link', { name: 'Review floor plan' })).toHaveAttribute(
    'href',
    '/tours/tour-1?review=plan'
  );
  await expect(page.getByTestId('plan-walkthrough')).toHaveCount(0);
});

test('signed-out mobile editor handoff survives registration and password recovery detours', async ({
  page,
}) => {
  test.setTimeout(120000);
  await page.setViewportSize({ width: 375, height: 660 });
  // No seeded browser session. The actual Supabase client handles the local token response.
  await tourRoutes(page);
  await page.route('**/api/v1/auth/identifier-status', route =>
    route.fulfill({
      json: { exists: true, verified: true, has_password: true, next_step: 'password' },
    })
  );
  await page.route('**/auth/v1/token?*', route =>
    route.fulfill({
      json: {
        access_token: fakeJwt(),
        refresh_token: fakeJwt(),
        expires_in: 3600,
        token_type: 'bearer',
        user: {
          id: MOCK_STAFF_USER.supabase_user_id,
          email: MOCK_STAFF_USER.email,
          role: 'authenticated',
        },
      },
    })
  );
  await page.route('**/api/v1/users/me', route => route.fulfill({ json: MOCK_STAFF_USER }));
  await page.route(/\/api\/v1\/(auth\/last-method|customers\/events)$/, route =>
    route.fulfill({ status: 204 })
  );
  await page.goto(path);
  await expect(page).toHaveURL(/\/login$/);
  await page.getByRole('link', { name: 'Sign up' }).click();
  await page.getByRole('link', { name: 'Sign in', exact: true }).click();
  async function identify() {
    await page.getByRole('tab', { name: 'Email' }).click();
    await page.getByPlaceholder('Email address').fill(MOCK_STAFF_USER.email);
    await page.getByRole('button', { name: 'Continue', exact: true }).click();
  }
  await identify();
  await page.getByRole('button', { name: 'Forgot password?' }).click();
  await page.getByRole('link', { name: 'Back to sign in' }).click();
  await identify();
  await page.getByPlaceholder('Password', { exact: true }).fill('fixture-password');
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
  await expect(page).toHaveURL(/\/tours\/tour-1\/edit\?walkthrough=1$/);
  await expect(page.getByTestId('plan-walkthrough').locator('canvas')).toBeVisible({
    timeout: 50000,
  });
});

test('SVG focus stays inside the floor plan after pointer exit and highlights keyboard navigation', async ({
  page,
}) => {
  test.setTimeout(90000);
  await routes(page);
  await page.goto(path);
  const stage = page.getByTestId('plan-walkthrough');
  await stage.getByRole('button', { name: 'Floor plan', exact: true }).click();
  const front = stage.getByRole('button', { name: 'Go to Room 1' });
  const back = stage.getByRole('button', { name: 'Go to Room 2' });
  await front.click();
  await page.mouse.move(1, 1);
  await expect(front).toBeFocused();
  expect(await front.evaluate(el => el.matches(':hover'))).toBe(false);
  await expect.soft(front).toHaveCSS('outline-style', 'none');
  const idle = await back.evaluate(el => getComputedStyle(el).fill);
  await page.keyboard.press('Tab');
  await expect(back).toBeFocused();
  await expect(back).not.toHaveCSS('fill', idle);
  await expect(back).toHaveCSS('outline-style', 'none');
  await page.keyboard.press('Enter');
  await expect(stage.getByLabel('Go to room', { exact: true })).toHaveValue('back');

  await page.getByRole('button', { name: 'Doors', exact: true }).click();
  const wall = page.getByRole('button', { name: 'Wall 1', exact: true });
  const stroke = await wall.evaluate(el => getComputedStyle(el).stroke);
  await page.getByRole('button', { name: 'Remove door 1' }).press('Tab');
  await expect(wall).toBeFocused();
  await expect(wall).not.toHaveCSS('stroke', stroke);
  await expect(wall).toHaveCSS('outline-style', 'none');
});

test('a short landscape map keeps rooms clear of the door action', async ({ page }) => {
  test.setTimeout(90000);
  await routes(page);
  await page.goto(path);
  const stage = page.getByTestId('plan-walkthrough');
  // Embedded hosts can give the viewer less height than the browser viewport.
  await stage.evaluate(el => {
    el.style.width = '667px';
    el.style.height = '216px';
  });
  await stage.getByRole('button', { name: 'Floor plan', exact: true }).click();
  const door = stage.getByRole('button', { name: 'Open door' });
  await expect(door).toBeVisible();
  const chart = stage.locator('.walk-chart');
  const panel = await chart.boundingBox();
  const action = await door.boundingBox();
  if (!panel || !action) throw new Error('Missing floor plan or door control');
  expect(panel.x + panel.width <= action.x || panel.y + panel.height <= action.y).toBe(true);
  await stage.getByRole('button', { name: 'Go to Room 2' }).click();
  await expect(stage.getByLabel('Go to room', { exact: true })).toHaveValue('back');
});
