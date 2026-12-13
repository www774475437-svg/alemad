// Store pictures: each screen in a phone, tilted right then left, with a heading above it.
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';
const raw = process.argv[2] || 'raw', out = process.argv[3] || 'final';
fs.mkdirSync(out, { recursive: true });
const items = [
  ['01_home', 'التطبيق الرسمي', 'دروس الشيخ سلمان بن صالح العماد وخطبه ومؤلفاته في مكان واحد'],
  ['02_home_more', 'المصحف وجديد الدروس', 'المصحف الشريف وآية اليوم، ثم جديد التلاوات والخطب والردود'],
  ['03_lessons', 'السلاسل العلمية', 'الدروس مرتبة على الفنون، مع ما أنجزته من كل سلسلة'],
  ['04_mutun', 'المتون العلمية', '«مفتاح العلوم» بمستوياته السبعة التي رتّبها الشيخ'],
  ['05_audio', 'الصوتيات', 'استمع وأكمل من حيث توقفت، ونزّل للاستماع بلا إنترنت'],
  ['06_library', 'المكتبة', 'كتب الشيخ ومؤلفاته ومحفوظاتك، تُقرأ داخل التطبيق'],
  ['07_more', 'كل ما تحتاجه', 'الأذكار ومواقيت الصلاة والقبلة، واسأل الشيخ'],
];
const bgs = [
  ['linear-gradient(160deg,#5E1B24,#2A0E12)', '#C9A54C'],
  ['linear-gradient(160deg,#1D3F4A,#0E1F26)', '#E2B95B'],
];
const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 1290, height: 2796 } });
fs.copyFileSync(path.resolve('assets/fonts/Tajawal-Bold.ttf'), path.resolve('tool/shots/Tajawal-Bold.ttf'));
let i = 0;
for (const [n, h, s] of items) {
  const img = path.resolve(raw, n + '.png');
  if (!fs.existsSync(img)) continue;
  const [bg, glow] = bgs[i % 2];
  const u = 'file://' + path.resolve('tool/shots/frame.html') + '?' + new URLSearchParams({ h, s, img: 'file://' + img, bg, glow, side: i % 2 ? 'l' : 'r' });
  await p.goto(u); await p.waitForTimeout(700);
  await p.screenshot({ path: `${out}/${String(i + 1).padStart(2, '0')}.png` });
  console.log('framed', n); i++;
}
await b.close();
