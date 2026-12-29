// Проверка веб-сборки в невидимом браузере: поднимает локальный сервер, водит Edge/Chrome по CDP,
// считает ошибки Lua и JS, снимает экраны. Один браузер на весь прогон, сценарии идут подряд.
//
//   node tools/web_smoke.js <папка сборки> <куда снимки> [ключи] --steps="ready;tap:battle;wait:1;shot:fight"
//   node tools/web_smoke.js <папка сборки> <куда снимки> --list=tools/web/scenarios.json [--only=pass,shop]
//
// Ключи (они же поля сценария в --list): size=720x1280  lang=ru  screen=<pvp.debug_screen>  cfg=pvp.debug_popup=pass,...
//   fresh=1 (новый профиль, по умолчанию)  f=<флаги подставной площадки, см. tools/web/fake_platform.js>
//   save='{...}' или @файл.json (сохранение в облаке)  paid=<id оплаченных, но не выданных покупок>  dpr=1
//   platform=poki (Playgama подставляет адаптер Poki; запросы к game-cdn.poki.com отдаёт подставной PokiSDK,
//   его вызовы копятся в window.__poki; сохранение из save кладётся в localStorage ключом progress)
//   pokilang=de (что отвечает подставной PokiSDK.getLanguage(), иначе lang)
// Шаги: ready - дождаться игры | wait:<с> | until:<js>,<с> - ждать условия | shot:<имя> | tap:<кнопка из window.__game.buttons>
//   click:<x>,<y> | hold:<x>,<y>,<мс> | drag:<x1>,<y1>,<x2>,<y2> | key:<клавиша> | size:<w>,<h> | hide | show | fps | prof:<мс> | reload
//   taps:<кнопка>,<раз>,<мс> - быстрые нажатия подряд в одно место
//   monkey:<с>,<зерно> - случайные нажатия, ищет падения | expect:<js> - ошибка, если не истина | js:<выражение> - напечатать | play:<с> - играть ходами до конца боя
// SMOKE_SOFT=1 - программная отрисовка (машина без видеокарты), SMOKE_VERBOSE=1 - весь журнал браузера.
// Сообщения площадке собраны в window.__log. Код выхода 1 - были ошибки.
const fs = require('fs');
const path = require('path');
const http = require('http');
const { spawn, spawnSync } = require('child_process');

const [, , BUNDLE, OUT, ...rest] = process.argv;
if (!BUNDLE || !OUT || OUT.startsWith('--')) {
  console.error('usage: node tools/web_smoke.js <bundle_dir> <out_dir> [--steps=... | --list=file.json]');
  process.exit(2);
}
const DEF = { size: '720x1280', lang: 'ru', screen: '', cfg: '', fresh: '1', f: '', save: '', paid: '', dpr: '1', platform: '', pokilang: '', steps: 'ready;wait:1.5;shot:boot' };
const cli = {};
for (const a of rest) {
  const m = a.match(/^--(\w+)(?:=([\s\S]*))?$/);
  if (m) cli[m[1]] = m[2] === undefined ? '1' : m[2];
}
let list = [{ name: 'run', ...cli }];
if (cli.list) {
  const { list: file, only, ...common } = cli;
  list = JSON.parse(fs.readFileSync(file, 'utf8')).map(s => ({ ...s, ...common }));
  if (only) list = list.filter(s => only.split(',').includes(s.name));
}
const PORT = 8760 + Math.floor(Math.random() * 400);
const DBG_PORT = 9360 + Math.floor(Math.random() * 400);
const BROWSER = [process.env.BROWSER_PATH,
  'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Microsoft/Edge/Application/msedge.exe',
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome', '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find(p => p && fs.existsSync(p));
if (!BROWSER) { console.error('No Edge/Chrome found'); process.exit(1); }
if (!fs.existsSync(path.join(BUNDLE, 'index.html'))) { console.error('нет сборки: ' + BUNDLE); process.exit(1); }
fs.mkdirSync(OUT, { recursive: true });
// Сборка для Poki сама выбирает платформу (forciblySetPlatformId в конфиге моста).
let FORCED_POKI = false;
try { FORCED_POKI = JSON.parse(fs.readFileSync(path.join(BUNDLE, 'playgama-bridge-config.json'), 'utf8')).forciblySetPlatformId === 'poki'; } catch {}

// Подставной PokiSDK: Playgama Bridge грузит его как <script src="https://game-cdn.poki.com/scripts/v2/poki-sdk.js">
// (tools/web_smoke.js отвечает на этот запрос через CDP Fetch). Вызовы пишутся в window.__poki.
const POKI_MOCK = `(function () {
  window.__poki = [];
  function log(name, arg) { window.__poki.push(arg === undefined ? name : name + ':' + arg); }
  window.PokiSDK = {
    init: function () { log('init'); return Promise.resolve(); },
    gameLoadingProgress: function (d) { log('gameLoadingProgress', Math.round(((d && d.percentageDone) || 0) * 100)); },
    gameLoadingFinished: function () { log('gameLoadingFinished'); },
    gameplayStart: function () { log('gameplayStart'); },
    gameplayStop: function () { log('gameplayStop'); },
    commercialBreak: function (onStart) {
      log('commercialBreak');
      if (window.__pokiNoAd) return Promise.resolve();
      try { if (typeof onStart === 'function') onStart(); } catch (e) {}
      return new Promise(function (resolve) { setTimeout(function () { log('commercialBreak:done'); resolve(); }, 120); });
    },
    rewardedBreak: function (opts) {
      var onStart = typeof opts === 'function' ? opts : (opts && opts.onStart);
      log('rewardedBreak');
      if (window.__pokiNoAd) return Promise.resolve(false);
      try { if (typeof onStart === 'function') onStart(); } catch (e) {}
      return new Promise(function (resolve) {
        setTimeout(function () {
          var ok = !window.__pokiNoReward;
          log('rewardedBreak:' + (ok ? 'success' : 'error'));
          resolve(ok);
        }, 120);
      });
    },
    measure: function (c, w, a) { log('measure', c + '/' + w + '/' + a); },
    getLanguage: function () { return String(window.__pokiLang || window.__lang || 'en').split('-')[0].toLowerCase(); },
    getURLParam: function () { return null; },
    getDeviceInfo: function () { return { category: 'desktop' }; },
    movePill: function () {}, setDebug: function () {}, captureError: function () {},
    isAdBlocked: function () { return false; }, shareableURL: function () { return Promise.resolve(''); }
  };
})();`;

let cur = { ...DEF };
function page() {
  let html = fs.readFileSync(path.join(BUNDLE, 'index.html'), 'utf8');
  const args = [];
  if (cur.fresh === '1' && !cur.save) args.push('--config=pvp.fresh=1');
  if (cur.screen) args.push(`--config=pvp.debug_screen=${cur.screen}`);
  for (const kv of cur.cfg.split(',').filter(Boolean)) args.push(`--config=${kv}`);
  const re = /(<script id=["']engine-setup["'][^>]*>)/;
  if (!re.test(html)) console.error('WARN: engine-setup script tag not found, parameters not injected');
  html = html.replace(re, `$1\nCUSTOM_PARAMETERS["engine_arguments"] = ${JSON.stringify(args)};`);
  const save = cur.save.startsWith('@') ? fs.readFileSync(cur.save.slice(1), 'utf8') : cur.save;
  const flags = Object.fromEntries(cur.f.split(',').filter(Boolean).map(x => [x, 1]));
  const poki = cur.platform === 'poki';
  const boot = `<script>
// отладочный движок зовёт getError после каждой команды и ждёт видеокарту: без этого 5 кадров вместо 30
if (window.WebGL2RenderingContext) WebGL2RenderingContext.prototype.getError = function () { return 0; };
window.__smoke = 1; window.__log = []; window.__f = ${JSON.stringify(flags)}; window.__lang = ${JSON.stringify(cur.lang)};
window.__pokiLang = ${JSON.stringify(cur.pokilang)}; window.__paid = ${JSON.stringify(cur.paid.split(',').filter(Boolean))};
${save ? (poki ? `try { localStorage.setItem('progress', JSON.stringify(${save})); } catch (e) {}` : `window.__cloud = { progress: ${save} };`) : ''}
Object.defineProperty(navigator, 'language', { get: function () { return ${JSON.stringify(cur.lang)}; } });
${fs.readFileSync(path.join(__dirname, 'web', 'fake_platform.js'), 'utf8')}
</script>`;
  html = html.replace('<head>', '<head>\n' + boot);
  // В сборке для Poki подставная площадка Yandex не нужна: window.bridge остаётся настоящим Playgama Bridge.
  return poki ? html : html.replace('if (engineStarted) return;', 'if (engineStarted) return; __spy();');
}

const MIME = {
  '.html': 'text/html', '.js': 'application/javascript', '.wasm': 'application/wasm', '.css': 'text/css',
  '.png': 'image/png', '.json': 'application/json', '.ogg': 'audio/ogg', '.wav': 'audio/wav', '.jpg': 'image/jpeg',
};
const root = path.resolve(BUNDLE);
const srv = http.createServer((req, res) => {
  const url = decodeURIComponent(req.url.split('?')[0]);
  if (url === '/' || url === '/index.html') {
    res.writeHead(200, { 'Content-Type': 'text/html', 'Cache-Control': 'no-store' });
    res.end(page());
    return;
  }
  const fp = path.resolve(path.join(root, url));
  if (fp.startsWith(root) && fs.existsSync(fp) && fs.statSync(fp).isFile()) {
    res.writeHead(200, { 'Content-Type': MIME[path.extname(fp)] || 'application/octet-stream' });
    fs.createReadStream(fp).pipe(res);
    return;
  }
  if (!/favicon/.test(url)) console.log('[404]', url);
  res.writeHead(404); res.end();
});
const sleep = ms => new Promise(r => setTimeout(r, ms));

srv.listen(PORT, '127.0.0.1', async () => {
  const userData = path.resolve(OUT, '_prof_' + PORT);
  const proc = spawn(BROWSER, [
    '--headless=new', ...(process.env.SMOKE_SOFT ? ['--disable-gpu', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] : ['--enable-gpu', '--ignore-gpu-blocklist', '--use-angle=d3d11']),
    '--autoplay-policy=no-user-gesture-required', `--remote-debugging-port=${DBG_PORT}`,
    '--window-size=1280,1280', `--user-data-dir=${userData}`,
    '--no-first-run', '--no-default-browser-check', 'about:blank',
  ], { stdio: 'ignore' });
  const kill = () => {
    if (process.platform === 'win32') spawnSync('taskkill', ['/pid', String(proc.pid), '/T', '/F'], { stdio: 'ignore' });
    else proc.kill('SIGKILL');
  };
  let ws;
  for (let i = 0; i < 40 && !ws; i++) {
    await sleep(250);
    try {
      const t = (await (await fetch(`http://127.0.0.1:${DBG_PORT}/json`)).json()).find(x => x.type === 'page');
      if (t) ws = new WebSocket(t.webSocketDebuggerUrl);
    } catch {}
  }
  if (!ws) { kill(); srv.close(); console.error('CDP connect failed'); process.exit(1); }

  let msgId = 0, errors = 0;
  const waiting = new Map();
  const cdp = (method, params = {}) => new Promise(res => {
    const id = ++msgId;
    waiting.set(id, res);
    ws.send(JSON.stringify({ id, method, params }));
  });
  ws.addEventListener('message', ev => {
    const d = JSON.parse(ev.data);
    if (d.id && waiting.has(d.id)) { waiting.get(d.id)(d.result); waiting.delete(d.id); return; }
    if (d.method === 'Runtime.consoleAPICalled') {
      const line = d.params.args.map(a => (a.value !== undefined ? a.value : a.description)).join(' ').trim();
      if (/ERROR:[A-Z]+|WARNING:SCRIPT|stack traceback|attempt to (index|call|perform|compare|concatenate)/.test(line)) {
        errors++;
        console.log('[lua-err]', line.slice(0, 900));
      } else if (process.env.SMOKE_VERBOSE) console.log('[console]', line);
    } else if (d.method === 'Runtime.exceptionThrown') {
      errors++;
      const ex = d.params.exceptionDetails;
      console.log('[js-err]', ex.text, (ex.exception && ex.exception.description || '').slice(0, 600));
    } else if (d.method === 'Fetch.requestPaused') {
      // Poki SDK грузится с чужого домена: отдаём вместо него подставной PokiSDK.
      const p = d.params, sdk = /game-cdn\.poki\.com\/scripts\/v2\/poki-sdk\.js/.test(p.request.url);
      ws.send(JSON.stringify({ id: ++msgId, method: 'Fetch.fulfillRequest', params: {
        requestId: p.requestId, responseCode: sdk ? 200 : 404,
        responseHeaders: sdk ? [{ name: 'Content-Type', value: 'application/javascript' }, { name: 'Access-Control-Allow-Origin', value: '*' }] : [],
        body: Buffer.from(sdk ? POKI_MOCK : '').toString('base64'),
      } }));
    }
  });
  await new Promise(r => (ws.readyState === 1 ? r() : ws.addEventListener('open', r)));
  await cdp('Runtime.enable');
  await cdp('Page.enable');
  await cdp('Fetch.enable', { patterns: [{ urlPattern: '*game-cdn.poki.com*' }] });

  let W = 0, H = 0;
  const setSize = async (w, h) => {
    [W, H] = [w, h];
    await cdp('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: Number(cur.dpr), mobile: false });
  };
  const evalJs = async expr => {
    const r = await cdp('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true });
    return r && r.result ? r.result.value : undefined;
  };
  const shot = async name => {
    const s = await cdp('Page.captureScreenshot', { format: 'png' });
    const p = path.join(OUT, `${name}_${W}x${H}.png`);
    fs.writeFileSync(p, Buffer.from(s.data, 'base64'));
    console.log('  shot:', p.replace(/\\/g, '/'));
  };
  const mouse = (type, x, y) => cdp('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 });
  // программная отрисовка медленная: нажатие держим не меньше двух кадров, иначе игра его не увидит
  const frames = k => evalJs(`new Promise(function (ok) { var n = ${k}; (function f() { n-- > 0 ? requestAnimationFrame(f) : ok(1); })(); })`);
  const click = async (x, y) => {
    await mouse('mouseMoved', x, y); await mouse('mousePressed', x, y); await frames(2); await mouse('mouseReleased', x, y); await sleep(200);
  };
  const KEYS = { Escape: 27, Space: 32, Enter: 13, Backspace: 8 };
  // точка игры (виртуальный холст, y вверх) -> точка страницы
  const at = (g, x, y) => [x / g.vw * W, (g.vh - y) / g.vh * H];
  const button = id => evalJs(`(function () { var g = window.__game; if (!g) return null;
    var b = [].concat(g.buttons || []).filter(function (x) { return x.id === ${JSON.stringify(id)}; })[0]; return b && { x: b.x, y: b.y, vw: g.vw, vh: g.vh }; })()`);
  const until = async (cond, sec) => {
    const t0 = Date.now();
    while (Date.now() - t0 < sec * 1000) {
      if (await evalJs(`!!(${cond})`)) return true;
      await sleep(100);
    }
    return false;
  };
  const setHidden = hidden => evalJs(`(function(){
    Object.defineProperty(document, 'hidden', { configurable: true, get: function(){ return ${hidden}; } });
    Object.defineProperty(document, 'visibilityState', { configurable: true, get: function(){ return '${hidden ? 'hidden' : 'visible'}'; } });
    document.dispatchEvent(new Event('visibilitychange'));
  })()`);

  const run = async sc => {
    cur = { ...DEF, ...Object.fromEntries(Object.entries(sc).map(([k, v]) => [k, typeof v === 'object' ? JSON.stringify(v) : String(v)])) };
    const before = errors, t0 = Date.now();
    // чистая память браузера: сценарии не видят сохранений друг друга
    await cdp('Page.navigate', { url: 'about:blank' });
    await cdp('Storage.clearDataForOrigin', { origin: `http://127.0.0.1:${PORT}`, storageTypes: 'indexeddb,local_storage' });
    console.log(`== ${sc.name} (${cur.size}, ${cur.lang}${cur.platform ? ', ' + cur.platform + (FORCED_POKI ? '/forced' : '') : ''}${cur.screen ? ', ' + cur.screen : ''}${cur.f ? ', ' + cur.f : ''})`);
    const fail = async why => { errors++; console.log('  [fail]', why); await shot('fail_' + sc.name); };
    const navUrl = () => `http://127.0.0.1:${PORT}/?n=${++msgId}` + (cur.platform === 'poki' && !FORCED_POKI ? '&platform_id=poki' : '');
    await setSize(...cur.size.split('x').map(Number));
    await cdp('Page.navigate', { url: navUrl() });
    for (const step of cur.steps.split(';').filter(Boolean)) {
      const i = step.indexOf(':');
      const cmd = i < 0 ? step : step.slice(0, i);
      const arg = i < 0 ? '' : step.slice(i + 1);
      const n = arg.split(',').map(Number);
      if (cmd === 'wait') await sleep(n[0] * 1000);
      else if (cmd === 'ready') {
        let up = false;
        for (let k = 0; k < 40 && !up && errors === before; k++) up = await until("window.__game && !document.getElementById('loader')", 1);
        if (!up) { await fail('игра не загрузилась'); break; }
      } else if (cmd === 'until') {
        const cut = arg.lastIndexOf(',');
        if (!await until(arg.slice(0, cut), Number(arg.slice(cut + 1)))) { await fail('не дождались: ' + arg); break; }
      } else if (cmd === 'expect') {
        const v = await evalJs(arg);
        if (!v) await fail('expect ' + arg + ' => ' + JSON.stringify(v));
      } else if (cmd === 'js') console.log('  js', arg.slice(0, 80), '=>', JSON.stringify(await evalJs(arg)));
      else if (cmd === 'taps') {
        const [id, k, ms] = arg.split(',');
        await until(`((window.__game || {}).buttons || []).some(function (b) { return b.id === '${id}'; })`, 6);
        const b = await button(id);
        if (!b) { await fail('нет кнопки ' + id); break; }
        const p = at(b, b.x, b.y);
        for (let j = 0; j < Number(k); j++) { await mouse('mouseMoved', ...p); await mouse('mousePressed', ...p); await frames(2); await mouse('mouseReleased', ...p); await sleep(Number(ms)); }
      }
      else if (cmd === 'tap') {
        let b = null; // кнопка может появиться не сразу: анимация, смена экрана
        for (let k = 0; k < 60 && !b; k++) { if (k) await sleep(100); b = await button(arg); }
        if (!b) { await fail('нет кнопки ' + arg + ', есть: ' + await evalJs('((window.__game || {}).buttons || []).map(function (b) { return b.id; }).join(" | ")')); break; }
        // ниже или выше видимой части списка: прокрутить к кнопке
        for (let k = 0; k < 25 && b && (b.y < 130 || b.y > b.vh - 110); k++) {
          const dy = Math.max(-420, Math.min(420, b.y - b.vh / 2)) / b.vh * H; // вверх по экрану, если кнопка ниже
          const x = W * 0.5, y0 = H * 0.5;
          await mouse('mouseMoved', x, y0); await mouse('mousePressed', x, y0);
          for (let j = 1; j <= 6; j++) { await sleep(20); await mouse('mouseMoved', x, y0 + dy * j / 6); }
          for (let j = 0; j < 4; j++) { await sleep(60); await mouse('mouseMoved', x, y0 + dy); } // без инерции
          await mouse('mouseReleased', x, y0 + dy);
          const was = b.y;
          for (let j = 0, y = NaN; j < 12 && b && y !== b.y; j++) { y = b.y; await sleep(350); b = await button(arg); }
          if (b && Math.abs(b.y - was) < 2) break;
        }
        if (!b) { await fail('кнопка пропала при прокрутке: ' + arg); break; }
        await click(...at(b, b.x, b.y));
      } else if (cmd === 'shot') await shot(arg || sc.name);
      else if (cmd === 'click') await click(n[0], n[1]);
      else if (cmd === 'hold') { // hold:<x>,<y>,<мс>
        await mouse('mouseMoved', n[0], n[1]); await mouse('mousePressed', n[0], n[1]); await sleep(n[2] || 400); await mouse('mouseReleased', n[0], n[1]); await sleep(200);
      }
      else if (cmd === 'drag') {
        await mouse('mouseMoved', n[0], n[1]); await mouse('mousePressed', n[0], n[1]);
        for (let k = 1; k <= 8; k++) { await sleep(25); await mouse('mouseMoved', n[0] + (n[2] - n[0]) * k / 8, n[1] + (n[3] - n[1]) * k / 8); }
        await sleep(100); await mouse('mouseReleased', n[2], n[3]); await sleep(200);
      } else if (cmd === 'key') {
        const p = { key: arg, code: arg, windowsVirtualKeyCode: KEYS[arg] || arg.toUpperCase().charCodeAt(0) };
        await cdp('Input.dispatchKeyEvent', { type: 'keyDown', ...p }); await sleep(60);
        await cdp('Input.dispatchKeyEvent', { type: 'keyUp', ...p }); await sleep(150);
      } else if (cmd === 'size') { await setSize(n[0], n[1]); await sleep(500); }
      else if (cmd === 'hide') await setHidden(true);
      else if (cmd === 'show') await setHidden(false);
      else if (cmd === 'reload') { // облако остаётся, как у настоящего игрока; профиль больше не новый
        const cloud = await evalJs('JSON.stringify((window.__cloud || {}).progress || null)');
        cur.save = cloud === 'null' ? '' : cloud; cur.fresh = '0'; cur.screen = '';
        await cdp('Page.navigate', { url: navUrl() });
        await sleep(300);
      } else if (cmd === 'play') { // бой до конца с ключом pvp.autoplay=1
        if (!await until("window.__game && window.__game.popup !== ''", n[0] || 60)) { await fail('бой не закончился: ' + JSON.stringify(await evalJs('window.__game.battle'))); break; }
      } else if (cmd === 'monkey') { // monkey:<с>,<зерно> - случайные нажатия по видимым кнопкам, бой ведёт pvp.autoplay=1
        let seed = n[1] || 1, taps = 0;
        const rnd = () => (seed = seed * 48271 % 2147483647) / 2147483647;
        const seen = {}, end = Date.now() + n[0] * 1000, was = errors;
        while (Date.now() < end && errors === was) {
          const g = await evalJs('window.__game');
          const list = (g && Array.isArray(g.buttons) ? g.buttons : []).filter(b => b.y > 20 && b.y < g.vh - 20 && b.x > 0 && b.x < g.vw && b.id !== 'surrender');
          // на экране боя вне окон кнопки жмём редко, чтобы бой дошёл до конца
          if (!list.length || (g.screen === 'battle' && !g.popup && rnd() < 0.9)) { await sleep(200); continue; }
          // новые кнопки важнее уже нажатых
          list.sort((x, y) => (seen[g.popup + x.id] || 0) - (seen[g.popup + y.id] || 0) || rnd() - 0.5);
          const b = list[Math.floor(rnd() * rnd() * list.length)];
          seen[g.popup + b.id] = (seen[g.popup + b.id] || 0) + 1;
          taps++;
          await click(...at(g, b.x, b.y));
          if (errors !== was) await fail(`обезьянка: ${g.screen}/${g.tab}/${g.popup || '-'} кнопка «${b.id}» (${Math.round(b.x)},${Math.round(b.y)})`);
        }
        const g = await evalJs('window.__game');
        console.log(`  monkey: ${taps} нажатий, ${Object.keys(seen).length} разных кнопок, боёв ${g && g.battles}`);
        if (errors !== was) break;
      } else if (cmd === 'fps') {
        const ms = n[0] || 2000;
        const v = await evalJs(`new Promise(function (ok) { var n = 0, t = performance.now(); (function f() { n++; performance.now() - t < ${ms} ? requestAnimationFrame(f) : ok(n / ((performance.now() - t) / 1000)); })(); })`);
        console.log('  fps:', v && v.toFixed(1));
      } else if (cmd === 'prof') { // куда уходит время процессора
        await cdp('Profiler.enable'); await cdp('Profiler.start'); await sleep(n[0] || 2000);
        const { profile } = await cdp('Profiler.stop');
        const self = {}, names = Object.fromEntries(profile.nodes.map(x => [x.id, x.callFrame.functionName || '(anon)']));
        profile.samples.forEach((id, k) => { self[names[id]] = (self[names[id]] || 0) + profile.timeDeltas[k] / 1000; });
        console.log('  prof, мс:', Object.entries(self).sort((a, b) => b[1] - a[1]).slice(0, 16).map(x => x[0] + ' ' + x[1].toFixed(0)).join(' | '));
      } else { await fail('неизвестный шаг ' + step); break; }
    }
    console.log(`  ${errors === before ? 'ok' : 'ОШИБКИ: ' + (errors - before)}, ${((Date.now() - t0) / 1000).toFixed(1)} с`);
    return errors === before;
  };
  const bad = [];
  for (const sc of list) {
    try { if (!await run(sc)) bad.push(sc.name); } catch (e) { errors++; bad.push(sc.name); console.log('  [fail] сбой проверялки:', e.stack); }
  }
  console.log(`сценариев: ${list.length}, ошибок: ${errors}${bad.length ? ', не прошли: ' + bad.join(', ') : ''}`);
  ws.close();
  kill();
  srv.close();
  await sleep(400);
  try { fs.rmSync(userData, { recursive: true, force: true }); } catch {}
  process.exit(errors ? 1 : 0);
});
