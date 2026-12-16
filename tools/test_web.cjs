// Serve only the exported files over loopback, without cross-origin isolation.
const { chromium } = require('playwright');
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

async function run() {
  const browser = await chromium.launch({
    executablePath: process.env.CHROME_PATH,
    args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'],
  });
  try {
    const errors = [];
    const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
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
      console.log(name);
    };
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
