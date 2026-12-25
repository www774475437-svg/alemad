// Store pictures in the manner of «تبيان القرآن»: each screen in a tilted phone, right then left, the next one behind it.
// node frame.mjs raw out 1440 2560   (Google wants no more than 2:1; Apple 1290 2796)
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';
const [raw = 'raw', out = 'final', w = '1440', h = '2560'] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const items = [ // screen, title, dark, what the screen's own ground is
  ['home', 'دروس الشيخ وخطبه|وكتبه في مكان واحد', 0, 'l'],
  ['live', 'استمع إلى الشيخ مباشرة|وشارك في المجلس', 1, 'l'],
  ['words', 'كلام الشيخ مكتوب|يمشي مع صوته', 0, 'l'],
  ['mutun', 'متون «مفتاح العلوم»|في سبعة مستويات', 0, 'l'],
  ['lessons', 'السلاسل العلمية|مرتبة على الفنون', 0, 'l'],
  ['quran', 'مصحف المدينة|مع الاستماع والتفسير', 0, 'q'],
  ['more', 'الأذكار ومواقيت الصلاة|واسأل الشيخ', 0, 'l'],
  ['dark', 'يريح عينك|في الوضع الداكن', 1, 'd'],
];
const f = n => 'file://' + path.resolve(raw, n + '.png');
const b = await chromium.launch(process.env.CHROME ? { executablePath: process.env.CHROME, args: ['--no-sandbox'] } : {});
const p = await b.newPage({ viewport: { width: +w, height: +h } });
for (const [i, [n, t, d, k]] of items.entries()) {
  const nx = items[(i + 1) % items.length];
  await p.goto('file://' + path.resolve('tool/shots/frame.html') + '?' + new URLSearchParams({ h: t, d, side: i % 2 ? 'l' : 'r', i1: f(n), k1: k, i2: f(nx[0]), k2: nx[3],
    ic: 'file://' + path.resolve('tool/web_icons/Icon-512.png'), t: +h / +w > 2 ? 26 : 27.5 }));
  await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(500);
  await p.screenshot({ path: `${out}/${String(i + 1).padStart(2, '0')}.png` });
}
await b.close();
