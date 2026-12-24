import { test, expect } from '@playwright/test';
import { showcaseListings, showcasePage } from '../src/test/fixtures/showcase';

test.describe('Landing Page', () => {
  test.beforeEach(async ({ page }) => {
    // This smoke suite runs without a backend. HomePage.test exercises live-shaped listings.
    await page.route(/\/properties\?ids=(114|96)$/, route =>
      route.fulfill({ json: showcasePage([]) })
    );
  });

  test('keeps the creation destination through registration', async ({ page }) => {
    await page.goto('/');
    await page.getByRole('link', { name: 'Create a tour' }).first().click();
    await expect(page).toHaveURL(/\/register$/);
    expect(await page.evaluate(() => history.state.usr?.from)).toBe('/tours/create');
  });

  test('closes the mobile menu with Escape and follows the section links', async ({ page }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    await page.goto('/');
    const open = page.getByRole('button', { name: 'Open menu' });
    await open.click();
    const menu = page.getByRole('navigation', { name: 'Mobile' });
    await expect(menu).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(menu).toBeHidden();
    await expect(open).toBeFocused();
    await open.click();
    await menu.getByRole('link', { name: 'Ways to create' }).click();
    await expect(page.locator('#features')).toBeInViewport();
    await expect(menu).toBeHidden();
  });

  test('opens a demo on demand when no listings are available and returns focus', async ({
    page,
  }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.goto('/');
    const demo = page.getByRole('button', { name: 'Open living room demo' });
    await expect(demo).toBeVisible();
    await expect(page.locator('canvas')).toHaveCount(0);
    await demo.focus();
    await demo.press('Enter');
    const room = page.getByRole('dialog', { name: 'Living room demo' });
    await expect(room).toBeVisible();
    await expect(room.getByRole('button', { name: 'Close demo' })).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(room).toBeHidden();
    await expect(demo).toBeFocused();
    await expect(page.locator('canvas')).toHaveCount(0);
  });

  test('lets landscape visitors reach a room caption without advancing the story', async ({
    page,
  }) => {
    await page.setViewportSize({ width: 844, height: 390 });
    await page.emulateMedia({ reducedMotion: 'no-preference' });
    await page.route(/\/properties\?ids=114$/, route =>
      route.fulfill({ json: showcasePage(showcaseListings.filter(item => item.id === 114)) })
    );
    await page.route('**/floor_plan.jpg', route => route.abort());
    await page.goto('/?view=open-house');
    const next = page.getByRole('button', { name: 'Next view' });
    await next.scrollIntoViewIfNeeded();
    await expect(next).toBeInViewport();
    await expect(page.getByRole('link', { name: 'Explore Living room' })).toHaveAttribute(
      'href',
      '/showcase/114?room=living'
    );
    await next.click();
    await expect(page.getByRole('link', { name: 'Explore Bedroom' })).toHaveAttribute(
      'href',
      '/showcase/114?room=primary'
    );
  });

  test('should display the landing page correctly', async ({ page }) => {
    await page.goto('/');

    // Check page title (app is branded "360 Tours" — see index.html + VITE_APP_NAME)
    await expect(page).toHaveTitle(/360 Tours/);

    // Check hero section is visible
    await expect(page.locator('h1')).toBeVisible();
  });

  test('should have working navigation links', async ({ page }) => {
    await page.goto('/');

    // Check login link is visible
    const loginLink = page.getByRole('link', { name: /login|sign in/i });
    if (!(await loginLink.first().isVisible())) {
      const menuButton = page.getByRole('button', { name: /open menu/i });
      if (await menuButton.isVisible()) {
        await menuButton.click();
      }
    }
    await expect(loginLink.first()).toBeVisible();

    // Check signup link is visible
    const signupLink = page.getByRole('link', {
      name: /sign up|get started|register|start free/i,
    });
    await expect(signupLink.first()).toBeVisible();
  });

  test('should be responsive without horizontal overflow', async ({ page }) => {
    await page.goto('/');

    // A responsive layout must not overflow horizontally at any common
    // viewport (previously asserted `body` visibility — always true, vacuous).
    const viewports = [
      { width: 1280, height: 720 },
      { width: 768, height: 1024 },
      { width: 375, height: 667 },
      { width: 320, height: 568 },
    ];
    for (const viewport of viewports) {
      await page.setViewportSize(viewport);
      const overflow = await page.evaluate(
        () => document.documentElement.scrollWidth - document.documentElement.clientWidth
      );
      expect(
        overflow,
        `horizontal overflow of ${overflow}px at ${viewport.width}x${viewport.height}`
      ).toBeLessThanOrEqual(1);
    }
  });
});

test('panorama preview uses a local object URL and keeps one canonical', async ({ page }) => {
  await page.goto('/360-photo-viewer');
  const file = page.locator('input[type="file"]');
  await file.setInputFiles('public/demo/living-room-panorama.webp');
  await expect(page.getByRole('img', { name: /interactive 360 degree/i })).toHaveAttribute(
    'style', /blob:/
  );
  await expect(page.locator('link[rel="canonical"]')).toHaveCount(1);
  await expect(page.locator('meta[name="description"]')).toHaveCount(1);
});
