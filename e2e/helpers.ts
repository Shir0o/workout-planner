import { Page } from '@playwright/test';

/**
 * Initializes and waits for the Flutter Web application to render and
 * activates semantics accessibility mode so Playwright locators can inspect
 * and interact with Flutter UI text and buttons.
 */
export async function waitForFlutterApp(page: Page): Promise<void> {
  await page.goto('/');

  // Wait for Flutter Web bootstrap and canvas/semantics placeholder to appear
  const placeholder = page.locator('flt-semantics-placeholder, [aria-label="Enable accessibility"]');
  await placeholder.waitFor({ state: 'attached', timeout: 30000 });

  // Trigger accessibility so Flutter generates accessible text nodes in DOM
  await placeholder.first().dispatchEvent('click');

  // Verify key root element appears (exact match or first match)
  await page.getByText('WORKOUT B', { exact: true }).waitFor({ state: 'visible', timeout: 15000 });
}
