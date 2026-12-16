// Serve only the exported files over loopback, without cross-origin isolation.
const { chromium, devices } = require('playwright');
const { createServer } = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');

const root = process.argv[2] || 'build/web';
const files = new Set(fs.readdirSync(root));
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };
const server = createServer((req, res) => {
  const name = new URL(req.url, 'http://localhost').pathname.slice(1);
  if (!files.has(name)) return res.writeHead(404).end();
  res.setHeader('Content-Type', types[path.extname(name)] || 'application/octet-stream');
  fs.createReadStream(path.join(root, name)).pipe(res);
});

// Phones and tablets to play on. An iPad's browser says it is a Mac.
// Only the iPhone runs at its full pixel density, which is slow without a graphics card.
const ipad = { ...devices['iPad Pro 11 landscape'], deviceScaleFactor: 1, userAgent:
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15' };
const touchDevices = {
  iphone: devices['iPhone 13 landscape'],
  android: { ...devices['Pixel 7 landscape'], deviceScaleFactor: 1 },
  ipad,
};

// Opens the game and collects everything that goes wrong on the page.
async function open(browser, options) {
  const errors = [];
  const context = await browser.newContext(options);
  const page = await context.newPage();
  page.on('pageerror', e => errors.push(e.message));
  page.on('console', msg => {
    if (msg.type() === 'error' || /SCRIPT ERROR:|ERROR:/.test(msg.text())) {
      console.error(msg.text());
      errors.push(msg.text());
    }
  });
  await page.goto('http://127.0.0.1:' + server.address().port + '/index.html');
  const screen = async name => {
    await page.locator('canvas[aria-label="Garden Guard - ' + name + '"]').waitFor({ timeout: 60000 });
    console.log('  ' + name);
  };
  return { context, page, screen, errors };
}

async function playWithKeyboard(browser) {
  console.log('keyboard and mouse');
  const { context, page, screen, errors } = await open(browser, { viewport: { width: 1280, height: 720 } });
  await screen('Play');
  await page.locator('canvas').focus();
  await page.keyboard.press('Enter');
  await screen('Choose guardian');
  await page.mouse.click(750, 660);
  await screen('Choose map');
  await page.mouse.click(750, 660);
  await screen('Playing');
  await page.keyboard.press('p');
  await screen('Paused');
  await page.keyboard.press('p');
  await screen('Playing');
  assert.deepEqual(errors, []);
  await context.close();
}

async function playWithTouch(browser, name, device) {
  console.log(name);
  const { context, page, screen, errors } = await open(browser, device);
  const cdp = await context.newCDPSession(page);
  const shot = async label => {
    if (process.env.SHOTS) await page.screenshot({ path: path.join(process.env.SHOTS, name + '-' + label + '.png') });
  };
  // Same sums as _fit_screen() in main.gd: how many CSS pixels one game unit covers.
  const { width, height } = page.viewportSize();
  const base = Math.min(width / 1280, height / 720);
  const unit = base * Math.min(Math.max(0.73 / base, 1), 1.5);
  const view = { w: width / unit, h: height / unit };
  const compact = view.w < 1240 || view.h < 640;
  const fingers = new Map();
  const send = type => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: [...fingers].map(([id, p]) => ({ id, ...p })) });
  const down = async (id, x, y) => { fingers.set(id, { x: x * unit, y: y * unit }); await send('touchStart'); };
  const move = async (id, x, y) => { fingers.set(id, { x: x * unit, y: y * unit }); await send('touchMove'); };
  const up = async id => { fingers.delete(id); await send('touchEnd'); };
  const tap = async (x, y) => {
    await down(5, x, y);
    await page.waitForTimeout(150);
    await up(5);
  };
  const next = () => compact ? tap(view.w - 98, 48) : tap(view.w / 2 + 112, view.h - 66);

  await screen('Play');
  await page.waitForTimeout(500);
  await shot('1-title');
  await tap(view.w / 2 - 142, view.h - (compact ? 108 : 138));
  await screen('Choose guardian');
  await page.waitForTimeout(500);
  await shot('2-guardian');
  await next();
  await screen('Choose map');
  await page.waitForTimeout(500);
  await shot('3-map');
  await next();
  await screen('Playing');

  // Run with the left thumb while the right one jumps, then pause with a third finger.
  await down(0, 150, view.h - 150);
  await move(0, 210, view.h - 150);
  await page.waitForTimeout(1500);
  await down(1, view.w - 104, view.h - 108);
  await page.waitForTimeout(250);
  await shot('4-play');
  await tap(view.w - 48, 56);
  await screen('Paused');
  await up(1);
  await up(0);
  await page.waitForTimeout(300);
  await shot('5-pause');
  // RESUME is the first button, in the left column on a phone and on top on a tablet.
  if (compact) await tap(view.w / 2 - 137, view.h / 2 - 73);
  else await tap(view.w / 2, view.h / 2 - 140);
  await screen('Playing');

  // Switching apps pauses the run.
  await page.evaluate(() => {
    Object.defineProperty(document, 'hidden', { value: true, configurable: true });
    document.dispatchEvent(new Event('visibilitychange'));
  });
  await screen('Paused');
  await page.evaluate(() => {
    delete document.hidden;
    document.dispatchEvent(new Event('visibilitychange'));
  });

  // Holding the device upright asks to turn it back.
  await page.setViewportSize({ width: height, height: width });
  await screen('Rotate device');
  await page.waitForTimeout(300);
  await shot('6-upright');
  await page.setViewportSize({ width, height });
  await screen('Paused');
  assert.equal(await page.evaluate(() => window.scrollX + window.scrollY), 0, 'The page must not scroll');
  assert.deepEqual(errors, []);
  await context.close();
}

async function run() {
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH,
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  try {
    await playWithKeyboard(browser);
    for (const [name, device] of Object.entries(touchDevices)) await playWithTouch(browser, name, device);
  } finally {
    await browser.close();
  }
}

server.listen(0, '127.0.0.1', () => {
  run().catch(error => {
    console.error(error);
    process.exitCode = 1;
  }).finally(() => server.close());
});
