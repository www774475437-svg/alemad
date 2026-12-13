// Takes the app's screens from its website copy, as an iPhone 6.7" (1290×2796).
import { chromium } from 'playwright';
import fs from 'node:fs';

const SITE = process.env.SITE || 'https://www774475437-svg.github.io/alemad/';
const out = process.argv[2] || 'raw';
fs.mkdirSync(out, { recursive: true });
const W = 430, H = 932;
const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: 3, locale: 'ar',
  isMobile: true, hasTouch: true,
  userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1' });
await ctx.addInitScript(() => {
  localStorage.setItem('flutter.onboarded', 'true');
  localStorage.setItem('flutter.seenVersion', JSON.stringify('9.9.9'));
});
const page = await ctx.newPage();
const wait = ms => page.waitForTimeout(ms);
async function shot(name) { await wait(2500); await page.screenshot({ path: `${out}/${name}.png` }); console.log('shot', name); }
// The bottom bar: six places from the right, inside [12 .. W-12-66-10].
const barY = H - 10 - 33;
const start = 12, full = W - 24 - 66 - 10, item = (full - 10) / 6;
const tab = i => ({ x: W - 12 - 5 - item * (i + 0.5) - 0 , y: barY });
async function tap(p) { await page.mouse.click(p.x, p.y); }

await page.goto(SITE, { waitUntil: 'networkidle', timeout: 120000 });
await wait(9000);
await shot('01_home');
await page.mouse.wheel(0, 760); await wait(1500);
await shot('02_home_more');
await page.mouse.wheel(0, -2000); await wait(800);
// tabs: 0 الرئيسية 1 الدروس 2 المتون 3 الصوتيات 4 المكتبة 5 المزيد
for (const [i, n] of [[1, '03_lessons'], [2, '04_mutun'], [3, '05_audio'], [4, '06_library'], [5, '07_more']]) {
  await tap(tab(i)); await shot(n);
}
await browser.close();
