#!/usr/bin/env node
// After the build: icon and splash picture into the game folder, then a check against the portal's rules.
//   node tools/patch_bundle.js bundle/release/GemVanguard
//   node tools/patch_bundle.js bundle/poki/GemVanguard --poki   (forciblySetPlatformId = poki, Poki adapter check)
'use strict';
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const argv = process.argv.slice(2);
const poki = argv.includes('--poki');
const app = path.resolve(argv.find(a => !a.startsWith('--')) || '');
const index = path.join(app, 'index.html');
if (!argv.find(a => !a.startsWith('--')) || !fs.existsSync(index)) {
  console.error('usage: node tools/patch_bundle.js <folder with index.html> [--poki]');
  process.exit(2);
}
fs.rmSync(path.join(app, '.gitattributes'), { force: true });
for (const f of ['icon.png', 'emblem.png']) fs.copyFileSync(path.join(ROOT, 'web', f), path.join(app, f));

const bad = [];
// Yandex: setData() without flush answers "queued", not "stored". The game consumes a purchase after that
// answer (main/modules/iap.lua), so it has to mean that the server has the save.
const bridgeJs = path.join(app, 'playgama-bridge.js');
if (fs.existsSync(bridgeJs)) {
  let n = 0;
  const src = fs.readFileSync(bridgeJs, 'utf8').replace(/(await this\.#\w+\.setData\()(\w+)\)/g, (_, a, b) => (n++, `${a}${b},!0)`));
  const done = (src.match(/await this\.#\w+\.setData\(\w+,!0\)/g) || []).length;
  if (done !== 2) bad.push(`playgama-bridge.js has changed: setData with flush found ${done} times instead of 2`);
  if (n) fs.writeFileSync(bridgeJs, src);
}
let bytes = 0;
(function walk(dir) {
  for (const f of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, f.name);
    if (!/^[\w.\-]+$/.test(f.name)) bad.push('file name: ' + p);
    if (f.isDirectory()) walk(p); else bytes += fs.statSync(p).size;
  }
})(app);
for (const f of ['playgama-bridge.js', 'playgama-bridge-config.json', 'dmloader.js', 'icon.png', 'emblem.png']) {
  if (!fs.existsSync(path.join(app, f))) bad.push('missing ' + f);
}
// products in the shop, in the Bridge config and in the docs for the console must be the same list
const ids = s => [...s.matchAll(/\{ id = "(\w+)",\s+kind/g)].map(m => m[1]);
const products = ids(fs.readFileSync(path.join(ROOT, 'main/modules/products.lua'), 'utf8'));
const cfgPath = path.join(app, 'playgama-bridge-config.json');
try {
  const cfg = JSON.parse(fs.readFileSync(cfgPath, 'utf8'));
  const got = (cfg.payments || []).map(p => p.id);
  if (products.join() !== got.join()) bad.push(`products differ: game ${products} / config ${got}`);
  if (poki) {
    // The Poki bundle runs on any host (Poki CDN, Poki Inspector, local check): select the Poki adapter explicitly.
    if (!cfg.platforms || typeof cfg.platforms.poki !== 'object' || cfg.platforms.poki === null) {
      bad.push('platforms.poki is missing in the Bridge config');
    }
    cfg.forciblySetPlatformId = 'poki';
    if (!bad.length) fs.writeFileSync(cfgPath, JSON.stringify(cfg, null, 2) + '\n');
    const js = fs.readFileSync(path.join(app, 'playgama-bridge.js'), 'utf8');
    if (js.indexOf('game-cdn.poki.com') < 0) bad.push('playgama-bridge.js has no Poki adapter');
  } else if (cfg.forciblySetPlatformId) {
    bad.push('a shared portal bundle must not force a platform');
  }
} catch (e) { bad.push('Bridge config: ' + e.message); }
const html = fs.readFileSync(index, 'utf8');
if (/\{\{/.test(html)) bad.push('unfilled {{fields}} in index.html');
if (/<script[^>]+src=["']https?:/i.test(html)) bad.push('index.html loads a script from another site');
if (bytes > 100 * 1024 * 1024) bad.push('over 100 MB');
if (bad.length) {
  console.error('BUNDLE CHECK FAILED\n  ' + bad.join('\n  '));
  process.exit(1);
}
console.log(`bundle ok${poki ? ' (poki)' : ''}: ${(bytes / 1048576).toFixed(2)} MB, ${products.length} products`);
