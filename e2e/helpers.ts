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

  // Fresh storage starts at onboarding: take the suggested plan.
  const startSuggested = page.getByText('START SUGGESTED PLAN');
  await startSuggested.or(page.getByText('WORKOUT A', { exact: true })).first().waitFor({ state: 'visible', timeout: 15000 });
  if (await startSuggested.isVisible()) {
    await startSuggested.click();
  }

  // With no logged sessions the first workout of the plan is selected.
  await page.getByText('WORKOUT A', { exact: true }).waitFor({ state: 'visible', timeout: 15000 });
}
