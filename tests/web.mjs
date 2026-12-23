// Gõ thật vào bản web bằng Chromium. Chạy: bash scripts/build-web.sh && node tests/web.mjs [thư-mục-ảnh]
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const { chromium } = createRequire(import.meta.url)('playwright');
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1280, height: 860 } });
const errors = [];
page.on('pageerror', (e) => errors.push(e.message));
await page.route(/^https?:/, (r) => (process.env.ONLINE ? r.continue() : r.abort()));
await page.goto(pathToFileURL(resolve('dist/tvkey-playground.html')).href);
await page.waitForSelector('#examples button');
const pad = page.locator('#pad');
const clear = async () => { await page.click('#clear'); };
const check = async (want, why) => assert.equal(await pad.inputValue(), want, why);

await pad.click();
await page.keyboard.type('Tieengs Vieetj windows vn, dduwowngf');
await check('Tiếng Việt windows Việt Nam, đường', 'Telex');
await page.keyboard.press('Backspace');
await page.keyboard.press('Backspace');
await check('Tiếng Việt windows Việt Nam, đườ', 'xoá lùi');

await clear();
await page.keyboard.type('toan hoc');
for (let i = 0; i < 4; i++) await page.keyboard.press('ArrowLeft');
await page.keyboard.type('s');
await check('toán hoc', 'quay lại sửa dấu từ cũ');

await clear();
await page.keyboard.type('as\ndd\n');
await check('á\nđ\n', 'xuống dòng');
await page.keyboard.press('Control+A');
await page.keyboard.type('oo');
await check('ô', 'gõ đè vùng chọn');
await page.keyboard.press('Control+Z');
assert.notEqual(await pad.inputValue(), 'ô', 'hoàn tác');

await clear();
await page.click('#method [data-v="2"]');
await page.keyboard.type('Tie6ng1 Vie6t5 mp3');
await check('Tiếng Việt mp3', 'VNI');
await page.click('#method [data-v="0"]');
await clear();
await page.check('#modernTone');
await pad.click();
await page.keyboard.type('hoaf');
await check('hoà', 'dấu kiểu mới');
await page.uncheck('#modernTone');
await page.click('#onoff');
await page.keyboard.type(' aa');
await check('hoà aa', 'tắt tiếng Việt');
await page.click('#onoff');
await clear();
await page.click('#examples button');
await page.waitForFunction(() => document.getElementById('pad').value === 'Tiếng Việt ');

// gõ ra kết quả
await page.waitForTimeout(200);
await clear();
await page.keyboard.type('cocj 500k');
await page.keyboard.press('Tab');
await check('cọc 500.000 đồng (Năm trăm nghìn đồng)', 'số tiền thành chữ');
await clear();
await page.keyboard.type('hopj rawmf thangs gieeng 2027');
await page.keyboard.press('Tab');
await check('họp Thứ Bảy, 20/02/2027', 'ngày âm lịch');
await clear();
await page.keyboard.type('aa 100k');
await page.keyboard.press('Escape');
assert.equal(await page.locator('#hints button').count(), 0, 'Esc ẩn gợi ý');

// quên bật bộ gõ
await clear();
await page.click('#onoff');
await pad.click();
await page.keyboard.type('mai minhf hopj nhes');
await check('mai minhf hopj nhes', 'đang tắt');
await page.click('#rescue');
await check('mai mình họp nhé', 'cứu chữ');
await page.click('#onoff');
await page.keyboard.press('End');
await page.keyboard.type(' ddi');
await check('mai mình họp nhé đi', 'gõ tiếp sau khi cứu');

// chuyển bảng mã
await page.click('nav a[href="#bang-ma"]');
await page.fill('#src', 'Ñoäc laäp - Töï do');
assert.equal(await page.inputValue('#dst'), 'Độc lập - Tự do');
assert.match(await page.textContent('#cvnote'), /VNI/);
await page.setInputFiles('#file', { name: 'cu.txt', mimeType: 'text/plain', buffer: Buffer.from('ViÖt Nam ®Êt n­íc', 'latin1') });
await page.waitForFunction(() => document.getElementById('dst').value === 'Việt Nam đất nước');
await page.selectOption('#to', '3');
assert.equal(await page.inputValue('#dst'), 'Vieät Nam ñaát nöôùc');

const shots = process.argv[2];
for (const [name, width, height, scheme] of [['pc', 1280, 860, 'light'], ['dt', 390, 844, 'dark'], ['hep', 360, 700, 'light']]) {
  await page.setViewportSize({ width, height });
  await page.emulateMedia({ colorScheme: scheme });
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `cuộn ngang ở ${width}px`);
  if (shots) await page.screenshot({ path: `${shots}/${name}-ma.png`, fullPage: true });
  await page.click('nav a[href="#go"]');
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), `cuộn ngang (gõ thử) ở ${width}px`);
  await page.fill('#pad', '');
  await page.click('#tricks button >> nth=3');
  assert.ok(await page.locator('#hints button').count());
  if (shots) await page.screenshot({ path: `${shots}/${name}.png`, fullPage: true });
  await page.click('nav a[href="#bang-ma"]');
}
assert.deepEqual(errors, []);
await browser.close();
console.log('web: đạt');
