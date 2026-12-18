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
  // Observe the actual mix without changing the game's routing or starting playback.
  await page.addInitScript(() => {
    // Exercise the Safari session request separately from real Chromium audio.
    if (/iPhone|Macintosh/.test(navigator.userAgent) && navigator.maxTouchPoints) {
      Object.defineProperty(navigator, 'audioSession', { value: { type: 'auto' } });
    }
    window.earlySources = 0;
    window.effectsStarted = 0;
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...args) {
      if (!navigator.userActivation.hasBeenActive && this.loop) window.earlySources++;
      if (!this.loop && this.buffer?.duration < 1) window.effectsStarted++;
      return start.apply(this, args);
    };
    const connect = AudioNode.prototype.connect;
    AudioNode.prototype.connect = function (destination, ...args) {
      if (destination === this.context.destination) {
        window.gameAudio = this.context;
        window.meter ??= this.context.createAnalyser();
        connect.call(this, window.meter);
      }
      return connect.call(this, destination, ...args);
    };
  });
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

async function expectSound(page) {
  // Let the menu click finish before checking for sustained music.
  await page.waitForTimeout(1000);
  await page.waitForFunction(() => {
    if (window.gameAudio?.state !== 'running') return false;
    const samples = new Float32Array(window.meter.fftSize);
    window.meter.getFloatTimeDomainData(samples);
    return samples.some(s => Math.abs(s) > 0.001);
  }, null, { timeout: 10000 });
  console.log('  Audio signal detected');
}

async function playWithKeyboard(browser) {
  console.log('keyboard and mouse');
  const { context, page, screen, errors } = await open(browser, { viewport: { width: 1280, height: 720 } });
  await screen('Play');
  await page.locator('canvas').focus();
  await page.keyboard.press('Enter');
  await screen('Choose guardian');
  await expectSound(page);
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
  assert.equal(await page.evaluate(() => window.earlySources), 0, 'Music started before activation');
  // Leave room below PLAY for both hint panels, including a wrapped line on phones.
  await tap(view.w / 2 - 142, view.h - (compact ? 162 : 180));
  await screen('Choose guardian');
  if (name !== 'android') {
    assert.equal(await page.evaluate(() => navigator.audioSession.type), 'playback');
  }
  await expectSound(page);
  assert.ok(await page.evaluate(() => window.effectsStarted > 0), 'No menu sound effect');
  await page.waitForTimeout(500);
  await shot('2-guardian');
  await next();
  await screen('Choose map');
  await page.waitForTimeout(500);
  await shot('3-map');
  await next();
  await screen('Playing');

  await expectSound(page);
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
  await page.evaluate(() => window.gameAudio.suspend());
  await page.evaluate(() => {
    delete document.hidden;
    document.dispatchEvent(new Event('visibilitychange'));
  });
  await tap(view.w / 2, 20);
  await expectSound(page);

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
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=user-gesture-required'],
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
