import { test, expect } from '@playwright/test';
import { waitForFlutterApp } from './helpers';

test.describe('Mobile E2E: Workout Planner Suite', () => {
  test.beforeEach(async ({ page }) => {
    await waitForFlutterApp(page);
  });

  test('TodayView loads with Workout A header and A/B/C pills', async ({ page }) => {
    // No sessions logged yet, so the first workout is selected
    await expect(page.getByText('WORKOUT A', { exact: true })).toBeVisible();

    // Check workout metadata
    await expect(page.getByText(/5 exercises/i)).toBeVisible();
    await expect(page.getByText(/~60 min/i)).toBeVisible();

    // Check A/B/C pills
    await expect(page.getByText(/A · next/i)).toBeVisible();
    await expect(page.getByText('B', { exact: true })).toBeVisible();
    await expect(page.getByText('C', { exact: true })).toBeVisible();

    // Switching workout pill works
    await page.getByText('B', { exact: true }).click();
    await expect(page.getByText('WORKOUT B', { exact: true })).toBeVisible();
    await expect(page.getByText(/B · next/i)).toBeVisible();

    // Switch back to A
    await page.getByText('A', { exact: true }).first().click();
    await expect(page.getByText('WORKOUT A', { exact: true })).toBeVisible();
  });

  test('No AI change card without a connected AI', async ({ page }) => {
    await expect(page.getByText(/CHANGED THIS/)).not.toBeVisible();
    await expect(page.getByText('Undo', { exact: true })).not.toBeVisible();
  });

  test('Tapping START WORKOUT transitions to LoggerView', async ({ page }) => {
    const startButton = page.getByText('START WORKOUT A');
    await expect(startButton).toBeVisible();
    await startButton.click();

    // LoggerView top bar elements should now be visible
    await expect(page.getByText(/WORKOUT A ·/i)).toBeVisible();
    await expect(page.getByText(/0 OF 17 SETS/i)).toBeVisible();
    await expect(page.getByRole('button', { name: 'LIST' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'CHIPS' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'FOCUS' })).toBeVisible();
  });

  test('Toggling between LIST, CHIPS, and FOCUS views', async ({ page }) => {
    await page.getByText('START WORKOUT A').click();
    await expect(page.getByText(/0 OF 17 SETS/i)).toBeVisible();

    // Fresh installs open the logger in FOCUS view
    await page.getByRole('button', { name: 'LIST' }).click();

    // In LIST view: set items with full descriptions are rendered as buttons
    await expect(page.getByRole('button', { name: '1 100 kg × 4' })).toBeVisible();

    // Switch to CHIPS view
    await page.getByRole('button', { name: 'CHIPS' }).click();
    // In CHIPS view: set items are shown as rep number chips
    await expect(page.getByRole('button', { name: '4' }).first()).toBeVisible();
    // And full '1 100 kg × 4' button should not exist
    await expect(page.getByRole('button', { name: '1 100 kg × 4' })).not.toBeVisible();

    // Switch to FOCUS view
    await page.getByRole('button', { name: 'FOCUS' }).click();
    // In FOCUS view: exercise/set progress, giant weight display button, and DONE action
    await expect(page.getByText(/EXERCISE 1 OF 5 · SET 1 OF 4/i)).toBeVisible();
    await expect(page.getByRole('button', { name: '100 kg × 4 reps' })).toBeVisible();
    await expect(page.getByRole('button', { name: 'DONE' })).toBeVisible();

    // Switch back to LIST view
    await page.getByRole('button', { name: 'LIST' }).click();
    await expect(page.getByRole('button', { name: '1 100 kg × 4' })).toBeVisible();
  });

  test('Tapping a set to complete it updates the progress bar', async ({ page }) => {
    await page.getByText('START WORKOUT A').click();

    // Initial state: 0 OF 17 SETS
    await expect(page.getByText('0 OF 17 SETS')).toBeVisible();
    await page.getByRole('button', { name: 'LIST' }).click();

    // Tap the first set (Back squat set 1)
    const firstSet = page.getByRole('button', { name: '1 100 kg × 4' });
    await firstSet.click();

    // Progress updates to 1 OF 17 SETS
    await expect(page.getByText('1 OF 17 SETS')).toBeVisible();

    // Tap second set
    const secondSet = page.getByRole('button', { name: '2 100 kg × 4' });
    await secondSet.click();

    // Progress updates to 2 OF 17 SETS
    await expect(page.getByText('2 OF 17 SETS')).toBeVisible();

    // Tap second set again to uncheck/toggle off
    await secondSet.click();
    await expect(page.getByText('1 OF 17 SETS')).toBeVisible();
  });

  test('A logged set and the session survive a reload', async ({ page }) => {
    await page.getByText('START WORKOUT A').click();
    await page.getByRole('button', { name: 'LIST' }).click();
    await page.getByRole('button', { name: '1 100 kg × 4' }).click();
    await expect(page.getByText('1 OF 17 SETS')).toBeVisible();

    await page.reload();
    await waitForFlutterApp(page);

    await expect(page.getByText('RESUME WORKOUT A')).toBeVisible();
    await expect(page.getByText(/IN PROGRESS/)).toBeVisible();

    await page.getByText('RESUME WORKOUT A').click();
    await expect(page.getByText('1 OF 17 SETS')).toBeVisible();
  });
});
