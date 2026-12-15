// Store pictures: each screen in a phone, tilted right then left, with a heading above it.
import { chromium } from 'playwright';
import fs from 'node:fs';
import path from 'node:path';
const raw = process.argv[2] || 'raw', out = process.argv[3] || 'final';
fs.mkdirSync(out, { recursive: true });
const items = [
  ['01_home', 'التطبيق الرسمي', 'دروس الشيخ سلمان بن صالح العماد وخطبه ومؤلفاته في مكان واحد'],
  ['02_quran', 'المصحف الشريف', 'مصحف المدينة برواية حفص، يعمل بلا إنترنت'],
  ['03_home_more', 'جديد الدروس والخطب', 'التلاوات والخطب والمحاضرات والردود، بضغطة واحدة'],
  ['04_lessons', 'السلاسل العلمية', 'الدروس مرتبة على الفنون، مع ما أنجزته من كل سلسلة'],
  ['05_mutun', 'المتون العلمية', '«مفتاح العلوم» بمستوياته السبعة التي رتّبها الشيخ'],
  ['06_library', 'المكتبة', 'كتب الشيخ ومؤلفاته ومحفوظاتك، تُقرأ داخل التطبيق'],
  ['07_more', 'كل ما تحتاجه', 'الأذكار ومواقيت الصلاة والقبلة، واسأل الشيخ'],
];
const kick = ['فتاوى · دروس · خطب', 'كلام الله', 'علم نافع', 'على منهج السلف', 'طريق طالب العلم', 'مكتبة الشيخ', 'رفيقك كل يوم'];
const bgs = [
  ['radial-gradient(circle at 50% 30%,#7A2531,#4A121B 55%,#240709)', '#D9B45E', '#4A121B'],
  ['radial-gradient(circle at 50% 30%,#245566,#123139 55%,#071519)', '#E2BE6A', '#123139'],
];
const b = await chromium.launch();
const p = await b.newPage({ viewport: { width: 1290, height: 2796 } });
let i = 0;
for (const [n, h, s] of items) {
  const img = path.resolve(raw, n + '.png');
  if (!fs.existsSync(img)) continue;
  const [bg, glow, bgc] = bgs[i % 2];
  const nx = items[(items.findIndex(x => x[0] === n) + 1) % items.length][0];
  const img2 = path.resolve(raw, nx + '.png');
  const u = 'file://' + path.resolve('tool/shots/frame.html') + '?' + new URLSearchParams({ k: kick[i % kick.length], h, s, img: 'file://' + img,
    img2: fs.existsSync(img2) ? 'file://' + img2 : '', bg, glow, bgc, side: i % 2 ? 'l' : 'r' });
  await p.goto(u); await p.evaluate(() => document.fonts.ready); await p.waitForTimeout(900);
  await p.screenshot({ path: `${out}/${String(i + 1).padStart(2, '0')}.png` });
  console.log('framed', n); i++;
}
await b.close();
