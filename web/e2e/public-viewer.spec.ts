/**
 * E2E tests for the public tour viewer.
 *
 * Runs hermetically in the `chromium` project: the backend API is stubbed
 * with `page.route()` and panorama images are fulfilled with a tiny valid
 * PNG, so every assertion is deterministic — no real backend, no network.
 *
 * The previous version of this spec asserted `expect(body).toBeVisible()`
 * (vacuous — always true), so it could not catch viewer regressions.
 */
import { test, expect, type Page } from '@playwright/test';
import { readFile } from 'node:fs/promises';
import { cursorPage, installMockAuth, MOCK_TOUR, TINY_PNG } from './fixtures/mockAuth';

const TOUR_ID = 'test-tour-id';

/** Hotspot fixture helper (full `Hotspot` shape as consumed by the viewer). */
function hotspot(overrides: Record<string, unknown>) {
  return {
    id: 'hs-missing',
    scene_id: 'scene-1',
    type: 'info',
    position: { yaw: 0, pitch: 0 },
    target_scene_id: null,
    title: null,
    description: null,
    icon: null,
    icon_name: null,
    icon_color: null,
    icon_size: 32,
    content: null,
    custom_data: {},
    order_index: 0,
    is_active: true,
    created_at: '2025-01-01T00:00:00Z',
    updated_at: '2025-01-01T00:00:00Z',
    ...overrides,
  };
}

const SCENE_LIVING = {
  id: 'scene-1',
  tour_id: TOUR_ID,
  title: 'Living Room',
  image_url: 'https://example.com/living-room.jpg',
  order_index: 0,
  hotspots: [
    hotspot({
      id: 'hs-info-1',
      scene_id: 'scene-1',
      type: 'info',
      title: 'About this room',
      content: { text: 'Sunny corner room with a fireplace' },
    }),
    hotspot({
      id: 'hs-nav-1',
      scene_id: 'scene-1',
      type: 'navigation',
      title: 'Go to Kitchen',
      target_scene_id: 'scene-2',
      position: { yaw: 45, pitch: 0 },
    }),
  ],
  created_at: '2025-01-01T00:00:00Z',
  updated_at: '2025-01-01T00:00:00Z',
};

const SCENE_KITCHEN = {
  id: 'scene-2',
  tour_id: TOUR_ID,
  title: 'Kitchen',
  image_url: 'https://example.com/kitchen.jpg',
  order_index: 1,
  hotspots: [
    hotspot({
      id: 'hs-kitchen',
      scene_id: 'scene-2',
      type: 'info',
      title: 'Kitchen tip',
      content: { text: 'New quartz countertops' },
    }),
  ],
  created_at: '2025-01-01T00:00:00Z',
  updated_at: '2025-01-01T00:00:00Z',
};

async function mockPublicTourApi(
  page: Page,
  { tourStatus = 200, tour }: { tourStatus?: number; tour?: unknown } = {}
) {
  // The public tour payload (scenes are embedded per the public API).
  await page.route(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`), route => {
    if (tourStatus !== 200) {
      void route.fulfill({ status: tourStatus, body: '{}' });
      return;
    }
    void route.fulfill({
      json:
        tour ??
        ({
          ...MOCK_TOUR,
          id: TOUR_ID,
          status: 'published',
          visibility: 'public',
          like_count: 12,
          floor_plans: [],
          main_scene_id: 'scene-1',
          scenes: [SCENE_LIVING, SCENE_KITCHEN],
        } as object),
      status: 200,
    });
  });

  // Analytics events: accepted, never asserted.
  await page.route(new RegExp(`/public/tours/${TOUR_ID}/events(\\?.*)?$`), route =>
    route.fulfill({ status: 204 })
  );

  // Panorama / thumbnail images: fulfill with a tiny valid PNG so the
  // photo-sphere-viewer texture actually loads and markers render.
  await page.route(/\.(jpg|jpeg|png|webp)(\\?.*)?$/i, route =>
    route.fulfill({ body: TINY_PNG, contentType: 'image/png', status: 200 })
  );
}

test.describe('Public Tour Viewer — hermetic (mocked API)', () => {
  test.beforeEach(async ({ page }) => {
    // Fake session so the app boots deterministically without real Supabase.
    await installMockAuth(page);
    mockPublicTourApi(page);
  });

  test('renders the tour title, the viewer canvas, and scene markers', async ({ page }) => {
    await page.goto(`/view/${TOUR_ID}`);

    await expect(page.getByRole('heading', { name: 'E2E Tour' })).toBeVisible({ timeout: 15000 });
    await expect(page.locator('canvas').first()).toBeVisible({ timeout: 15000 });
    // The first scene's markers render once the viewer is ready.
    await expect(page.locator('[data-marker-id="hs-info-1"]')).toBeVisible({ timeout: 15000 });
  });

  test('keeps the provenance label in view on a phone held sideways', async ({ page }) => {
    await page.unroute(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`));
    await mockPublicTourApi(page, {
      tour: {
        ...MOCK_TOUR,
        id: TOUR_ID,
        status: 'published',
        visibility: 'public',
        main_scene_id: 'scene-1',
        scenes: [{ ...SCENE_LIVING, provenance: 'ai_edited' }, SCENE_KITCHEN],
        floor_plans: [
          {
            id: 'fp-1',
            tour_id: TOUR_ID,
            name: 'Ground floor',
            image_url: 'https://example.com/plan.png',
            floor_number: 0,
            markers: [],
          },
        ],
      },
    });
    await page.setViewportSize({ width: 844, height: 390 });
    await page.goto(`/view/${TOUR_ID}`);
    const label = page.getByText('AI edited', { exact: true });
    await expect(label).toBeVisible({ timeout: 15000 });
    await expect(page.getByRole('button', { name: /floor plan/i }).first()).toBeVisible();
    // The label is the topmost element at its own centre: nothing covers it.
    expect(
      await label.evaluate(el => {
        const box = el.getBoundingClientRect();
        const top = document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2);
        return el === top;
      })
    ).toBe(true);
  });

  test('opens the content modal when an info hotspot is clicked', async ({ page }) => {
    await page.goto(`/view/${TOUR_ID}`);

    const marker = page.locator('[data-marker-id="hs-info-1"]');
    await marker.click({ timeout: 15000 });

    await expect(page.getByRole('heading', { name: 'About this room' })).toBeVisible();
    await expect(page.getByText('Sunny corner room with a fireplace')).toBeVisible();
  });

  test('navigates to the target scene when a navigation hotspot is clicked', async ({ page }) => {
    await page.goto(`/view/${TOUR_ID}`);

    // The Kitchen scene's marker must not exist until we navigate to it.
    await expect(page.locator('[data-marker-id="hs-kitchen"]')).toHaveCount(0, {
      timeout: 15000,
    });

    await page.locator('[data-marker-id="hs-nav-1"]').click({ timeout: 15000 });

    // Kitchen marker appears => the viewer actually switched scenes.
    await expect(page.locator('[data-marker-id="hs-kitchen"]')).toBeVisible({ timeout: 15000 });
  });

  test('shows the like count from the tour payload and takes the new count from the like answer', async ({
    page,
  }) => {
    // The public tour has no per-viewer liked flag; POST /like answers {like_count}.
    await page.route(new RegExp(`/public/tours/${TOUR_ID}/like(\\?.*)?$`), route =>
      route.fulfill({ json: { like_count: 13 }, status: 200 })
    );
    await page.goto(`/view/${TOUR_ID}`);

    const likeButton = page.getByRole('button', { name: 'Like this tour' });
    await expect(likeButton).toBeVisible({ timeout: 15000 });
    await expect(likeButton).toHaveAttribute('aria-pressed', 'false');
    await expect(likeButton).toContainText('12');

    await likeButton.click();

    const liked = page.getByRole('button', { name: 'Unlike this tour' });
    await expect(liked).toBeVisible({ timeout: 15000 });
    await expect(liked).toHaveAttribute('aria-pressed', 'true');
    await expect(liked).toContainText('13');
  });

  test('shows Tour Not Found for a missing tour (404)', async ({ page }) => {
    // Re-stub just the tour route with a 404; the other routes stay mocked.
    await page.unroute(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`));
    await page.route(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`), route =>
      route.fulfill({ status: 404, body: '{}' })
    );

    await page.goto(`/view/${TOUR_ID}`);

    await expect(page.getByText('Tour Not Found')).toBeVisible({ timeout: 15000 });
  });

  test('does not treat a draft payload as a playable public tour', async ({ page }) => {
    await page.unroute(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`));
    await page.route(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`), route =>
      route.fulfill({
        json: {
          ...MOCK_TOUR,
          id: TOUR_ID,
          status: 'draft',
          visibility: 'private',
          scenes: [SCENE_LIVING, SCENE_KITCHEN],
        },
        status: 200,
      })
    );

    await page.goto(`/view/${TOUR_ID}`);

    await expect(page.getByText('Tour Not Found')).toBeVisible({ timeout: 15000 });
    await expect(page.locator('[data-testid="panorama-viewer"]')).toHaveCount(0);
  });

  test('distinguishes server failures from 404 and retries', async ({ page }) => {
    await page.unroute(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`));
    await page.route(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`), route =>
      route.fulfill({ status: 500, body: '{}' })
    );

    await page.goto(`/view/${TOUR_ID}`);

    // A 500 is NOT "tour not found" — a retryable error screen is shown.
    await expect(page.getByText("Couldn't load this tour")).toBeVisible({ timeout: 15000 });
    await expect(page.getByText('Tour Not Found')).toHaveCount(0);

    // Fix the backend and retry: the tour loads without a reload.
    await page.unroute(new RegExp(`/public/tours/${TOUR_ID}(\\?.*)?$`));
    mockPublicTourApi(page);

    await page.getByRole('button', { name: 'Retry' }).click();
    await expect(page.getByRole('heading', { name: 'E2E Tour' })).toBeVisible({ timeout: 15000 });
  });
});

/**
 * Public routes must render without waiting on the auth bootstrap.
 *
 * The router used to be gated on `authStore.isLoading`, so a slow or failing
 * `GET /users/me` blanked the public viewer (and the embedded iframe) for the
 * whole retry window even though those routes are anonymous by contract.
 */
test.describe('Public viewer is independent of the auth bootstrap', () => {
  test.beforeEach(async ({ page }) => {
    await installMockAuth(page);
    mockPublicTourApi(page);

    // Stall the profile fetch that checkAuth awaits. Registered last, so it
    // takes precedence over the fixture's own /users/me handler.
    await page.route('**/api/v1/users/me', async route => {
      await new Promise(resolve => setTimeout(resolve, 30_000));
      await route.abort();
    });
  });

  test('renders /view/:id while checkAuth is still in flight', async ({ page }) => {
    await page.goto(`/view/${TOUR_ID}`);

    await expect(page.getByRole('heading', { name: 'E2E Tour' })).toBeVisible({ timeout: 15000 });
    await expect(page.locator('canvas').first()).toBeVisible({ timeout: 15000 });
  });

  test('renders /embed/:id while checkAuth is still in flight', async ({ page }) => {
    await page.goto(`/embed/${TOUR_ID}`);

    await expect(page.locator('canvas').first()).toBeVisible({ timeout: 15000 });
    await expect(page.locator('[data-marker-id="hs-info-1"]')).toBeVisible({ timeout: 15000 });
  });
});

/**
 * The embed's outbound messages are the contract the Flutter WebView and
 * public/embed.js consume. Loaded top-level (window.parent === window) the page
 * posts to itself, so an in-page listener can observe the same payloads.
 */
test.describe('Embed outbound messages', () => {
  test.beforeEach(async ({ page }) => {
    await installMockAuth(page);
    mockPublicTourApi(page);
    await page.addInitScript(() => {
      (window as unknown as { __embedMessages: unknown[] }).__embedMessages = [];
      window.addEventListener('message', event => {
        const data = event.data as { type?: string } | null;
        if (data && typeof data.type === 'string') {
          (window as unknown as { __embedMessages: unknown[] }).__embedMessages.push(data);
        }
      });
    });
  });

  test('posts ready with the opening scene, then sceneChange on navigation', async ({ page }) => {
    await page.goto(`/embed/${TOUR_ID}`);
    await expect(page.locator('[data-marker-id="hs-nav-1"]')).toBeVisible({ timeout: 15000 });

    const ready = await page.waitForFunction(
      () =>
        (window as unknown as { __embedMessages: { type: string }[] }).__embedMessages.find(
          m => m.type === 'ready'
        ),
      undefined,
      { timeout: 15000 }
    );
    expect(await ready.jsonValue()).toMatchObject({
      type: 'ready',
      tourId: TOUR_ID,
      data: { sceneCount: 2, currentSceneId: 'scene-1' },
    });

    await page.locator('[data-marker-id="hs-nav-1"]').click();

    const sceneChange = await page.waitForFunction(
      () =>
        (
          window as unknown as { __embedMessages: { type: string; data?: { sceneId?: string } }[] }
        ).__embedMessages.find(m => m.type === 'sceneChange' && m.data?.sceneId === 'scene-2'),
      undefined,
      { timeout: 15000 }
    );
    expect(await sceneChange.jsonValue()).toMatchObject({ type: 'sceneChange' });
  });

  test('honors ?scene= as the opening scene in ready', async ({ page }) => {
    await page.goto(`/embed/${TOUR_ID}?scene=scene-2`);
    await expect(page.locator('canvas').first()).toBeVisible({ timeout: 15000 });

    const ready = await page.waitForFunction(
      () =>
        (window as unknown as { __embedMessages: { type: string }[] }).__embedMessages.find(
          m => m.type === 'ready'
        ),
      undefined,
      { timeout: 15000 }
    );
    expect(await ready.jsonValue()).toMatchObject({
      data: { currentSceneId: 'scene-2' },
    });
  });
});

test('released tile pyramid, metric minimap and manual room link work together', async ({
  page,
}) => {
  await installMockAuth(page);
  const tiles = {
    base_url: 'https://example.com/r1/tiles',
    tile_size: 512,
    levels: [{ width: 1024, cols: 2, rows: 1 }],
    format: 'jpg',
  };
  const scene = {
    ...SCENE_LIVING,
    position_m: { x: 0, y: 1, z: 0, estimated: true },
    assets: { tiles },
    provenance: 'ai_edited',
  };
  const kitchen = { ...SCENE_KITCHEN, position_m: { x: 1, y: 1, z: 2, estimated: false } };
  await mockPublicTourApi(page, {
    tour: {
      ...MOCK_TOUR,
      id: TOUR_ID,
      status: 'published',
      visibility: 'public',
      floor_plans: [],
      scenes: [scene, kitchen],
      plan_models: [
        {
          floor_index: 0,
          verified: false,
          rooms: [
            {
              id: 'k',
              polygon: [
                [0, 0],
                [1, 0],
                [1, 1],
              ],
            },
          ],
        },
      ],
    },
  });
  const tile = page.waitForRequest(r => r.url().includes('/r1/tiles/0/'));
  await page.goto('/view/' + TOUR_ID);
  await expect(page.getByText('AI edited')).toBeVisible();
  await expect(page.getByLabel('Floor layout and viewing direction')).toBeVisible();
  await tile;
  const button = page.getByRole('button', { name: 'Go to Kitchen' });
  await expect(button).toHaveCount(1);
  await button.focus();
  await button.press('Enter');
  await expect(page.locator('[data-marker-id="hs-kitchen"]')).toBeVisible();
});

const releaseBase = 'https://example.com/api/v1/public/tours/' + TOUR_ID + '/media/g/';
const staged = {
  key: 'stage',
  label: 'Staged',
  url: releaseBase + 'b'.repeat(32),
  provenance: 'ai_edited',
};
async function releaseImages(page: Page) {
  await page.route(releaseBase + '*', route =>
    route.fulfill({
      body: TINY_PNG,
      contentType: 'image/png',
      headers: { 'Access-Control-Allow-Origin': '*' },
    })
  );
}
test('buyer guide streams an answer and switches only to released variants', async ({ page }) => {
  await installMockAuth(page);
  const scene = {
    ...SCENE_LIVING,
    scene_metadata: { narration_script: 'A sunny welcome' },
    image_url: releaseBase + 'a'.repeat(32),
    assets: { variants: [staged] },
  };
  await releaseImages(page);
  await mockPublicTourApi(page, {
    tour: {
      ...MOCK_TOUR,
      id: TOUR_ID,
      release_generation: 'g',
      status: 'published',
      visibility: 'public',
      floor_plans: [],
      scenes: [scene, SCENE_KITCHEN],
    },
  });
  await page.route('**/agent/chat*', route =>
    route.fulfill({
      contentType: 'text/event-stream',
      body: 'event: text_chunk\ndata: {"text":"स्वागत"}\n\nevent: done\ndata: {}\n\n',
    })
  );
  await page.goto('/view/' + TOUR_ID);
  await page.getByRole('button', { name: 'Guide & styles' }).click();
  await expect(page.getByText('A sunny welcome')).toBeVisible();
  await page.getByLabel('Language').selectOption('Hindi');
  await page.getByLabel('Ask about this property').fill('Tell me about this room');
  await page.getByRole('button', { name: 'Ask guide' }).click();
  await expect(page.getByText('स्वागत')).toBeVisible();
  await page.getByLabel('Room view').selectOption('stage');
  await expect(page.getByText('AI edited', { exact: true })).toBeVisible();
});

// A self-contained triangle. The parser must be able to render without sidecar URLs.
function triangleModel() {
  const descriptor = JSON.stringify({
    asset: { version: '2.0' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0 }],
    meshes: [{ primitives: [{ attributes: { POSITION: 0 } }] }],
    buffers: [{ byteLength: 36 }],
    bufferViews: [{ buffer: 0, byteLength: 36 }],
    accessors: [
      {
        bufferView: 0,
        componentType: 5126,
        type: 'VEC3',
        count: 3,
        min: [0, 0, 0],
        max: [1, 1, 0],
      },
    ],
  });
  const json = Buffer.from(descriptor.padEnd(Math.ceil(descriptor.length / 4) * 4));
  const header = Buffer.alloc(20);
  header.write('glTF');
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(20 + json.length + 8 + 36, 8);
  header.writeUInt32LE(json.length, 12);
  header.write('JSON', 16);
  const bin = Buffer.alloc(8);
  bin.writeUInt32LE(36);
  bin.write('BIN\0', 4);
  return Buffer.concat([
    header,
    json,
    bin,
    Buffer.from(new Float32Array([0, 0, 0, 1, 0, 0, 0, 1, 0]).buffer),
  ]);
}
test('building-first walkthrough renders GLB, retains attribution and offers rooms if the next model fails', async ({
  page,
}) => {
  await installMockAuth(page);
  const building = {
    id: 'first',
    kind: 'massing',
    format: 'glb',
    url: 'https://example.com/tower.glb',
    status: 'ready',
    provenance: 'map_data',
    created_at: '2026-01-01T00:00:00Z',
  };
  const later = {
    ...building,
    id: 'later',
    url: 'https://example.com/missing.glb',
    created_at: '2026-01-04T00:00:00Z',
  };
  await mockPublicTourApi(page, {
    tour: {
      ...MOCK_TOUR,
      id: TOUR_ID,
      status: 'published',
      visibility: 'public',
      scenes: [SCENE_LIVING, SCENE_KITCHEN],
      worlds: [building, later],
    },
  });
  await page.route('**/tower.glb', route =>
    route.fulfill({
      contentType: 'model/gltf-binary',
      body: triangleModel(),
      headers: { 'Access-Control-Allow-Origin': '*' },
    })
  );
  await page.route('**/missing.glb', route => route.fulfill({ status: 404 }));
  await page.goto('/view/' + TOUR_ID);
  const model = page.getByRole('dialog', { name: '3D tour' });
  await expect(model).toBeVisible();
  await expect(model.getByRole('link', { name: /OpenStreetMap/ })).toHaveAttribute(
    'href',
    'https://www.openstreetmap.org/copyright'
  );
  await expect(model.locator('canvas')).toBeVisible();
  await expect(model.getByRole('status')).toHaveCount(0);
  await model.getByLabel('3D model').selectOption('later');
  await expect(model.getByText('Model unavailable. Retry')).toBeVisible();
  await model.getByRole('button', { name: 'Walk in' }).click();
  await expect(page.locator('[data-marker-id="hs-info-1"]')).toBeVisible();
});

test('expiring co-view invitations require an explicit join and accept only released rooms', async ({
  page,
}) => {
  await installMockAuth(page);
  await page.setViewportSize({ width: 390, height: 844 });
  const invite = 'k'.repeat(43);
  const messages: string[] = [];
  await mockPublicTourApi(page, {
    tour: {
      ...MOCK_TOUR,
      id: TOUR_ID,
      status: 'published',
      visibility: 'public',
      release_generation: 'g',
      scenes: [SCENE_LIVING, SCENE_KITCHEN],
    },
  });
  await page.routeWebSocket('**/public/tours/*/co-view', socket => {
    socket.onMessage(data => {
      messages.push(String(data));
      socket.send(JSON.stringify({ type: 'scene', scene_id: 'scene-2' }));
    });
  });
  await page.goto('/view/' + TOUR_ID + '#co_view=' + invite);
  const join = page.getByRole('button', { name: 'Join live tour' });
  await expect(join).toBeVisible();
  expect(page.url()).not.toContain(invite);
  expect(messages).toHaveLength(0);
  const panel = await page.getByRole('complementary').boundingBox();
  const viewer = await page.getByTestId('panorama-viewer').boundingBox();
  if (!panel || !viewer) throw new Error('Missing invitation or panorama');
  expect(viewer.y + viewer.height).toBeLessThanOrEqual(panel.y);
  await join.click();
  await expect(page.locator('[data-marker-id="hs-kitchen"]')).toBeVisible();
  expect(JSON.parse(messages[0])).toEqual({ type: 'join', invite });
  await page.getByRole('button', { name: 'Leave live tour' }).click();
  await page.getByRole('button', { name: 'Dismiss' }).click();
  await expect(join).toHaveCount(0);
});
test('the signed-in owner can lead room changes and end the invitation', async ({ page }) => {
  await installMockAuth(page);
  const tour = {
    ...MOCK_TOUR,
    id: TOUR_ID,
    status: 'published',
    visibility: 'public',
    release_generation: 'g',
    scenes: [SCENE_LIVING, SCENE_KITCHEN],
  };
  await mockPublicTourApi(page, { tour });
  await page.route('**/api/v1/tours/test-tour-id', route => route.fulfill({ json: tour }));
  await page.route(/\/api\/v1\/tours\/test-tour-id\/scenes(\?.*)?$/, route =>
    route.fulfill({ json: cursorPage(tour.scenes) })
  );
  const frames: string[] = [];
  await page.routeWebSocket('**/public/tours/*/co-view', socket => {
    socket.onMessage(data => {
      const frame = JSON.parse(String(data));
      frames.push(frame.type === 'scene' ? frame.scene_id : frame.type);
      if (frame.type === 'host' && frame.token)
        socket.send(
          JSON.stringify({
            type: 'ready',
            scene_id: frame.scene_id,
            expires_in: 1800,
            invite: 'i'.repeat(43),
          })
        );
    });
  });
  await page.goto('/tours/' + TOUR_ID);
  await page.getByRole('button', { name: 'Lead a live tour' }).click();
  await page.getByRole('button', { name: 'Start live tour' }).click();
  await expect(page.getByRole('button', { name: 'Copy private invitation' })).toBeVisible();
  await page.getByRole('combobox', { name: 'Live room' }).selectOption('scene-2');
  await expect.poll(() => frames).toContain('scene-2');
  await page.getByRole('button', { name: 'End live tour' }).click();
  await expect.poll(() => frames).toContain('end');
});

// Synthetic Gaussian clouds (512 and 1024 points) encoded by splat-transform
// 3.13.1, --sog-version 2. No captured property data.
test('the SOG preview renders while detail is withheld, then refines on the same canvas', async ({
  page,
}) => {
  test.setTimeout(45000);
  await installMockAuth(page);
  await mockPublicTourApi(page, {
    tour: {
      ...MOCK_TOUR,
      id: TOUR_ID,
      status: 'published',
      visibility: 'public',
      scenes: [SCENE_LIVING],
      worlds: [
        {
          id: 'sample',
          provenance: 'ai_generated',
          kind: 'exterior',
          format: 'sog',
          url: 'https://example.com/test.sog',
          status: 'ready',
          created_at: '2026-01-01T00:00:00Z',
        },
      ],
    },
  });
  const data = await readFile('e2e/fixtures/synthetic.sog');
  await page.addInitScript(raw => {
    const original = window.fetch;
    window.fetch = async (input, init) => {
      if (String(input) !== 'https://example.com/test.sog') return original(input, init);
      const bytes = Uint8Array.from(atob(raw), c => c.charCodeAt(0));
      const end = 41 + new DataView(bytes.buffer).getUint32(18, true);
      return new Response(
        new ReadableStream({
          start(controller) {
            controller.enqueue(bytes.slice(0, 8));
            controller.enqueue(bytes.slice(8, end));
            window.addEventListener(
              'releaseDetail',
              () => {
                controller.enqueue(bytes.slice(end));
                controller.close();
              },
              { once: true }
            );
          },
        }),
        { headers: { 'Content-Length': String(bytes.length) } }
      );
    };
  }, data.toString('base64'));
  const errors: string[] = [];
  page.on('pageerror', e => errors.push(e.message));
  await page.goto('/view/' + TOUR_ID);
  const dialog = page.getByRole('dialog', { name: '3D tour' });
  await expect(dialog.getByText('Preview · loading detail…')).toBeVisible({ timeout: 20000 });
  const canvas = dialog.locator('canvas');
  await expect(canvas).toBeVisible();
  await canvas.evaluate(node => node.setAttribute('data-preview', 'yes'));
  await page.evaluate(() => window.dispatchEvent(new Event('releaseDetail')));
  await expect(dialog.getByRole('status')).toHaveCount(0, { timeout: 20000 });
  await expect(canvas).toHaveAttribute('data-preview', 'yes');
  await dialog.getByRole('button', { name: 'Walk in' }).click();
  expect(errors).toEqual([]);
});

test('narrow viewer keeps the scene label clear of the interactive panorama', async ({ page }) => {
  await installMockAuth(page);
  const title = 'Living room and covered terrace with a garden view';
  await mockPublicTourApi(page, {
    tour: {
      ...MOCK_TOUR,
      id: TOUR_ID,
      status: 'published',
      visibility: 'public',
      settings: { branding: { show_watermark: true, watermark_position: 'top-left' } },
      main_scene_id: SCENE_LIVING.id,
      scenes: [{ ...SCENE_LIVING, title }, SCENE_KITCHEN],
      worlds: [
        {
          id: 'interior',
          kind: 'splat',
          format: 'sog',
          url: 'https://example.com/interior.sog',
          status: 'ready',
          provenance: 'video_capture',
          created_at: '2026-01-01T00:00:00Z',
        },
      ],
    },
  });
  await page.setViewportSize({ width: 320, height: 568 });
  await page.goto(`/view/${TOUR_ID}`);
  const marker = page.locator('[data-marker-id="hs-info-1"]');
  await expect(marker).toBeVisible({ timeout: 15000 });
  for (const width of [320, 360, 374]) {
    await page.setViewportSize({ width, height: 568 });
    const label = page.getByText(title, { exact: true }).first();
    await expect(label).toBeVisible();
    const bounds = await label.boundingBox();
    if (!bounds) throw new Error('Scene title is hidden');
    const canvas = await page.locator('canvas').first().boundingBox();
    if (!canvas) throw new Error('Panorama is hidden');
    expect(bounds.x + bounds.width).toBeLessThanOrEqual(width);
    expect(bounds.y + bounds.height).toBeLessThanOrEqual(canvas.y);
    const watermark = page.getByText('Powered by 360 Viewer', { exact: true });
    await expect(watermark).toHaveCSS('text-align', 'left');
    const branding = await watermark.boundingBox();
    if (!branding) throw new Error('Watermark is hidden');
    expect(branding.y + branding.height).toBeLessThanOrEqual(canvas.y);
    for (const name of ['3D', 'Guide']) {
      const action = await page.getByRole('button', { name, exact: true }).boundingBox();
      if (!action) throw new Error(name + ' is hidden');
      expect(action.y + action.height).toBeLessThanOrEqual(branding.y);
    }
    const thumbnail = await page.getByTestId('scene-thumb').first().boundingBox();
    if (!thumbnail) throw new Error('Thumbnail strip is hidden');
    expect(canvas.y + canvas.height).toBeLessThanOrEqual(thumbnail.y);
    await expect(page.getByRole('heading', { name: 'E2E Tour' })).toBeVisible();
  }
  await marker.click();
  await expect(page.getByRole('heading', { name: 'About this room' })).toBeVisible();
});

test('short landscape viewer fits the panorama inside the viewport', async ({ page }) => {
  await installMockAuth(page);
  await mockPublicTourApi(page);
  await page.setViewportSize({ width: 640, height: 320 });
  await page.goto(`/view/${TOUR_ID}`);
  await expect(page.locator('[data-marker-id="hs-info-1"]')).toBeVisible({ timeout: 15000 });
  const viewer = await page.getByTestId('panorama-viewer').boundingBox();
  if (!viewer) throw new Error('Panorama is hidden');
  expect(viewer.y + viewer.height).toBeLessThanOrEqual(320);
});

async function galleryTour(page: Page) {
  await installMockAuth(page);
  await mockPublicTourApi(page, {
    tour: {
      ...MOCK_TOUR,
      id: TOUR_ID,
      status: 'published',
      visibility: 'public',
      release_generation: 'g',
      scenes: [
        {
          ...SCENE_LIVING,
          image_url: releaseBase + 'a'.repeat(32),
          assets: {
            variants: [staged, { ...staged, key: 'old', url: 'https://example.com/original.jpg' }],
          },
        },
        SCENE_KITCHEN,
      ],
      worlds: [
        {
          id: 'tower',
          kind: 'massing',
          format: 'glb',
          url: 'https://example.com/tower.glb',
          status: 'ready',
          provenance: 'map_data',
          created_at: '2026-01-01T00:00:00Z',
        },
      ],
    },
  });
  await releaseImages(page);
  await page.route('**/tower.glb', route =>
    route.fulfill({
      contentType: 'model/gltf-binary',
      body: triangleModel(),
      headers: { 'Access-Control-Allow-Origin': '*' },
    })
  );
}
test('gallery embed opens at the building, shows only released styles and respects scene commands', async ({
  page,
}) => {
  await galleryTour(page);
  await page.goto('/embed/' + TOUR_ID);
  const model = page.getByRole('dialog', { name: '3D tour' });
  await expect(model).toBeVisible();
  await model.getByRole('button', { name: 'Walk in' }).click();
  await expect(page.locator('[data-marker-id="hs-info-1"]')).toBeVisible();
  await page.getByRole('button', { name: 'Guide & styles' }).click();
  const styles = page.getByLabel('Room view');
  await expect(styles.locator('option')).toHaveCount(2);
  const requested = page.waitForRequest(staged.url);
  await styles.selectOption('stage');
  await requested;
  await expect(page.getByText('AI edited', { exact: true })).toBeVisible();
  await expect(page.getByRole('dialog', { name: 'Tour guide' })).not.toBeVisible();
  await page.getByRole('button', { name: '3D', exact: true }).click();
  await expect(model).toBeVisible();
  await page.evaluate(() => window.postMessage({ type: 'goToScene', sceneId: 'scene-2' }, '*'));
  await expect(model).not.toBeVisible();
  await expect(page.locator('[data-marker-id="hs-kitchen"]')).toBeVisible();
});
for (const mode of ['minimal=1', 'editmode=1', 'scene=scene-2']) {
  test('gallery embed keeps the panorama visible for ' + mode, async ({ page }) => {
    await galleryTour(page);
    await page.goto('/embed/' + TOUR_ID + '?' + mode);
    await expect(
      page.locator(
        mode.startsWith('scene=') ? '[data-marker-id="hs-kitchen"]' : '[data-marker-id="hs-info-1"]'
      )
    ).toBeVisible();
    await expect(page.getByRole('dialog', { name: '3D tour' })).not.toBeVisible();
    await expect(page.getByRole('button', { name: 'Guide & styles' })).toHaveCount(0);
  });
}

test('phone motion controls clear the open panorama bar and scene strip', async ({ page }) => {
  await installMockAuth(page);
  await mockPublicTourApi(page);
  await page.setViewportSize({ width: 375, height: 660 });
  for (const route of ['view', 'embed']) {
    await page.goto(`/${route}/${TOUR_ID}`);
    await expect(page.locator('.psv-navbar--open')).toBeVisible({ timeout: 15000 });
    await expect(page.getByText('Loading room…')).toBeHidden();
    for (const name of ['Enable gyroscope control', 'Enter VR mode']) {
      await page.getByRole('button', { name, exact: true }).click({ trial: true, timeout: 5000 });
    }
    await page.getByTestId('scene-thumb').last().click({ trial: true, timeout: 5000 });
    if (route === 'embed') {
      await page.getByRole('button', { name: 'Next scene' }).click({ trial: true, timeout: 5000 });
    }
  }
});
