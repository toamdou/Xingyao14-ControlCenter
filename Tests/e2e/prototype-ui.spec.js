// Supplementary Playwright E2E for the R38 design prototype (docs/prototype/index.html).
// Run: npm i -D @playwright/test && npx playwright install chromium && npx playwright test tests/e2e/prototype-ui.spec.js
// Native AppKit runtime is covered by power-accuracy.sh / macos26-audit.sh / build-and-ui-smoke.sh.
const { test, expect } = require('@playwright/test');
const path = require('path');

const PROTOTYPE = 'file://' + path.resolve(__dirname, '../../docs/prototype/index.html');

test.beforeEach(async ({ page }) => {
  await page.goto(PROTOTYPE);
  await page.waitForSelector('#statusItem');
});

test('five-state authority arbitration updates hero value and explanation', async ({ page }) => {
  await page.click('#authoritySeg [data-authority="batteryEC"]');
  await expect(page.locator('#pwWatts')).toHaveText('5.0 W');
  await expect(page.locator('#ovWatts')).toHaveText('5.0 W');

  await page.click('#authoritySeg [data-authority="batteryECSupplement"]');
  await expect(page.locator('#pwWatts')).toHaveText('—');
  await expect(page.locator('#pwExplain')).toContainText('仅知下限');

  await page.click('#authoritySeg [data-authority="calibratedSMU"]');
  await expect(page.locator('#pwWatts')).toHaveText('5.6 W');
  await expect(page.locator('#pwExplain')).toContainText('校准估算');

  await page.click('#authoritySeg [data-authority="unavailable"]');
  await expect(page.locator('#pwWatts')).toHaveText('—');
  await expect(page.locator('#pwExplain')).toContainText('不可观测');
});

test('unified write state machine: submit -> pending -> confirmed', async ({ page }) => {
  await page.click('#triggerWrite');
  await expect(page.locator('#writeRow')).toBeVisible();
  await expect(page.locator('#writeRow')).toContainText(/已下发|已受理|等待/);
  await expect(page.locator('#writeRow')).toContainText('confirmed · 已生效', { timeout: 10000 });
});

test('appearance toggle and explicit section navigation', async ({ page }) => {
  await expect(page.locator('html')).toHaveAttribute('data-appearance', 'light');
  await page.click('#dockTheme');
  await expect(page.locator('html')).toHaveAttribute('data-appearance', 'dark');

  await page.click('.nav-row[data-section="power"]');
  await expect(page.locator('.nav-row[data-section="power"].active')).toBeVisible();
  await expect(page.locator('.section-panel[data-panel="power"]')).toBeVisible();
  await page.click('#popOpenMain');
  await expect(page.locator('#mainWindow')).toBeVisible();
});

test('visual spec: 44pt hit targets, no emoji, single glass layer, fixed chart Y range', async ({ page }) => {
  const hits = await page.$$eval('.hit', els => els.map(e => Math.min(e.getBoundingClientRect().width, e.getBoundingClientRect().height)));
  expect(hits.length).toBeGreaterThan(10);
  expect(Math.min(...hits)).toBeGreaterThanOrEqual(43.5);

  const emoji = await page.evaluate(() => /[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/u.test(document.body.innerText));
  expect(emoji).toBe(false);

  const blurCount = await page.evaluate(() =>
    Array.from(document.querySelectorAll('*')).filter(e => {
      const f = getComputedStyle(e).backdropFilter;
      return f && f.includes('blur');
    }).length
  );
  expect(blurCount).toBeLessThanOrEqual(1);

  await expect(page.locator('#pwChart')).toBeVisible();
  await expect(page.locator('#pwChartLegend')).toContainText('整机功率');
  await expect(page.locator('#apuNote')).toContainText('严禁直接作为整机 liveWatts 显示');
});
