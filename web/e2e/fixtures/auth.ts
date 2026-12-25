/** Test account and login step for `auth.setup.ts`. */
import type { Page } from '@playwright/test';

export const TEST_USER = {
  phone: process.env.E2E_TEST_USER_PHONE || '',
  password: process.env.E2E_TEST_USER_PASSWORD || '',
};

export const STORAGE_STATE_PATH = 'e2e/.auth/user.json';

function phoneInputValue(phone: string): string {
  return phone.startsWith('+91') ? phone.slice(3) : phone.replace(/^\+/, '');
}

export async function loginWithPhonePassword(page: Page): Promise<void> {
  await page.goto('/login');

  await page.getByLabel(/phone number/i).fill(phoneInputValue(TEST_USER.phone));
  await page.getByRole('button', { name: 'Continue', exact: true }).click();

  await page.getByLabel(/^password$/i).fill(TEST_USER.password);
  await page.getByRole('button', { name: /^sign in$/i }).click();
}
