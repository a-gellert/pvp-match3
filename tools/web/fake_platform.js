// Подставная площадка для проверок в браузере (tools/web_smoke.js вставляет файл в страницу).
// Журнал window.__log: всё, что игра сообщила площадке. Реклама показывается и закрывается, покупки
// проходят, облако хранит сохранение в window.__cloud, таблица рекордов заполнена.
// Поведение меняют флаги window.__f (ключ --f=adFail,cloudFail,...):
//   adFail      видео закрывают раньше награды        noAds    реклама не поддерживается
//   cloudFail   облако не читается                    noPay    покупок нет
//   writeFail   облако читается, но не пишется (сценарий может снять флаг: window.__f.writeFail=0)
//   buyCancel   игрок закрывает окно оплаты           guest    игрок не вошёл в аккаунт
//   plain       без подстановок: только журнал сообщений
function __spy() {
  var real = window.bridge, log = window.__log, F = window.__f || {};
  var bind = function (o, k) { var v = o[k]; return typeof v === 'function' ? v.bind(o) : v; };
  var over = function (o, fake) {
    return new Proxy({}, { get: function (_, k) {
      var d = Object.getOwnPropertyDescriptor(fake, k);
      return d ? (d.get ? d.get() : d.value) : bind(o, k);
    } });
  };
  var wait = function (ms) { return new Promise(function (r) { setTimeout(r, ms); }); };
  var handlers = {}, emit = function (name, s) { (handlers[name] || []).forEach(function (f) { f(s); }); };
  var on = function (name, f) { (handlers[name] = handlers[name] || []).push(f); };
  window.__emit = emit; // события площадки из сценария: __emit('pause_state_changed', true)
  var parts = {
    platform: over(real.platform, {
      on: on, language: window.__lang || 'ru',
      sendMessage: function (x) { log.push(x); return Promise.resolve(); },
      getServerTime: function () { return Promise.resolve(Date.now()); }
    })
  };
  if (!F.plain) {
    var price = { starter: 99, no_ads: 199, season_pass: 249, gem_card: 199, fund: 299, gems_s: 59, gems_m: 179, gems_l: 449, gems_xl: 999 };
    var owned = window.__owned = (window.__paid || []).map(function (id, i) { return { id: id, purchaseToken: 'old' + i }; });
    var user = { in: !F.guest }, serial = 0;
    var show = function (kind, ev, states) {
      log.push('ad:' + kind);
      states.reduce(function (p, s) { return p.then(function () { return wait(s === 'opened' ? 60 : 400); }).then(function () { log.push(kind + ':' + s); emit(ev, s); }); }, Promise.resolve());
    };
    parts.advertisement = over(real.advertisement, {
      isInterstitialSupported: !F.noAds, isRewardedSupported: !F.noAds, on: on,
      showInterstitial: function () { show('interstitial', 'interstitial_state_changed', ['opened', 'closed']); },
      showRewarded: function (p) { log.push('placement:' + p); show('rewarded', 'rewarded_state_changed', F.adFail ? ['opened', 'closed'] : ['opened', 'rewarded', 'closed']); }
    });
    parts.payments = over(real.payments, {
      isSupported: !F.noPay,
      getCatalog: function () { return Promise.resolve(Object.keys(price).map(function (id) { return { id: id, price: price[id] + ' YAN', priceValue: price[id], priceCurrencyCode: 'YAN' }; })); },
      purchase: function (id) {
        log.push('buy:' + id);
        return wait(150).then(function () {
          if (F.buyCancel) throw new Error('closed');
          var item = { id: id, purchaseToken: 't' + (++serial) };
          owned.push(item);
          return item;
        });
      },
      getPurchases: function () { return Promise.resolve(owned.slice()); },
      consumePurchase: function (id) {
        log.push('consume:' + id);
        owned = window.__owned = owned.filter(function (x) { return x.id !== id; });
        return Promise.resolve({});
      }
    });
    parts.storage = over(real.storage, {
      get: function (keys) {
        if (F.cloudFail) return wait(100).then(function () { throw new Error('no network'); });
        return Promise.resolve(keys.map(function (k) { return (window.__cloud || {})[k] || null; }));
      },
      set: function (keys, values) {
        if (F.cloudFail || F.writeFail) { log.push('cloud:write!'); return Promise.reject(new Error('no network')); }
        window.__cloud = window.__cloud || {};
        keys.forEach(function (k, i) { window.__cloud[k] = JSON.parse(JSON.stringify(values[i])); });
        log.push('cloud:save');
        return Promise.resolve();
      }
    });
    parts.leaderboards = over(real.leaderboards, {
      type: 'in_game',
      setScore: function (id, v) { log.push('score:' + v); return Promise.resolve(); },
      getEntries: function () {
        var names = ['Марина К.', 'dragon_77', 'Олег', 'Ayşe 🐉', 'João', 'kot-voin', 'Света', 'Mr. Pink', '', 'Тимур'];
        return Promise.resolve(names.map(function (n, i) { return { id: i === 6 ? 'me' : 'p' + i, name: n, score: 3240 - i * 260, rank: i + 1 }; }));
      }
    });
    parts.player = over(real.player, {
      isAuthorizationSupported: true, id: 'me',
      get isAuthorized() { return user.in; },
      authorize: function () { user.in = true; log.push('authorize'); return Promise.resolve(); }
    });
    parts.social = over(real.social, { isRateSupported: true, rate: function () { log.push('rate'); return Promise.resolve(); } });
  }
  window.bridge = new Proxy(real, {
    set: function (t, k, v) { t[k] = v; return true; },
    get: function (t, k) { return parts[k] || bind(t, k); }
  });
}
