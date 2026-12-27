# Сборка для Poki

## 1. Как устроен Poki SDK

Poki SDK подключён через **Playgama Bridge 2.5.0** (зависимость в `game.project`): в `playgama-bridge.js` уже есть адаптер Poki.
В сборке для Poki в `playgama-bridge-config.json` стоит `"forciblySetPlatformId": "poki"`, поэтому адаптер выбирается на любом хостинге
(CDN Poki, Poki Inspector, локальная проверка). Обычная сборка для Yandex этот ключ не получает.

Что и когда вызывается:

| Функция Poki SDK | Откуда |
|---|---|
| `PokiSDK.init()` | адаптер Playgama при загрузке `playgama-bridge.js`; он же сам подключает `https://game-cdn.poki.com/scripts/v2/poki-sdk.js` |
| `gameLoadingProgress({ percentageDone })` | шаблон `web/engine_template.html`: `ProgressUpdater` → `bridge.setGameLoadingProgress(p)` → адаптер Poki |
| `gameLoadingFinished()` | `platform.game_ready()` в `hide_splash()` (`game.gui_script`) шлёт `GAME_READY` → адаптер Poki |
| `gameplayStart()` / `gameplayStop()` | `platform.lua` (`gameplay_start` / `gameplay_stop`) по переходам: `GAMEPLAY_STARTED` / `GAMEPLAY_STOPPED` |
| `commercialBreak(onStart)` | `platform.interstitial(...)` → `bridge.advertisement.show_interstitial` |
| `rewardedBreak(...)` | `platform.rewarded(...)` → `bridge.advertisement.show_rewarded` |
| `measure(category, what, action)` | `platform.measure(...)` → `bridge.platform.send_custom_message` (бои: `start`, `complete`, `fail`) |
| `getLanguage()` | `platform.language()` (через `html5.run`, если `PokiSDK` есть на странице) |

Правила, которые соблюдает игра:

- `gameplayStart` не отправляется при загрузке и в меню: бой становится «игровым» только после первого действия игрока
  (`app.battle_input` в `game.gui_script`, ставится из `battle_view.lua`: тап по доске, бустер, ульта). Пауза, попап,
  конец боя, скрытая вкладка и реклама дают `gameplayStop`; после снятия паузы/возврата вкладки — снова `gameplayStart`.
- Межстраничная реклама (`commercialBreak`) — только на входе в бой, с 6-го боя, не чаще раза в 180 с (`config.INTERSTITIAL`),
  не после rewarded и не в первой обучающей серии. Если Poki не начал рекламу (`failed`), бой всё равно начинается.
- Награда за rewarded выдаётся только при `rewarded` + `closed`; при закрытии раньше или ошибке — тост «реклама не показана»
  и бесплатный путь остаётся. Кнопка с видео не зелёная и с иконкой (см. `ui`/`popups`).
- На время рекламы звук выключается (`audio.ad_mute`) и ввод заморожен (`platform.is_frozen()`).
- Покупок, лидербордов и оценки на Poki нет: адаптер Playgama их не поддерживает, магазин показывает только бесплатные
  предложения и rewarded. Сохранение — локальное (Playgama storage → `localStorage`), облака на Poki нет.
- `platforms.poki` в `bundle_res/web/playgama-bridge-config.json`, `advertisement.useBuiltInErrorPopup: false` и
  `advertisement.initialInterstitialDelay: 0`: задержку и частоту межстраничной рекламы держит сама игра
  (`config.INTERSTITIAL`), Playgama её не блокирует и не показывает своих попапов об ошибке рекламы.

## 2. Сборка

```sh
sh tools/build_poki.sh
```

Скрипт запускает `sh tools/lua/run_all.sh test`, `node tools/check_fonts.js`, затем `sh tools/build_web.sh poki`
(вариант `release`, выход `bundle/poki/GemVanguard`), патчит конфиг (`tools/patch_bundle.js ... --poki`: проверка
`platforms.poki`, наличие адаптера Poki в `playgama-bridge.js`, `forciblySetPlatformId = "poki"`, список товаров) и пакует
`poki.zip` в корне проекта (внутри `index.html` лежит в корне архива, без внешних `<script src="http...">`).

Если Defold установлен не в `D:/Programs/Defold`, `C:/Program Files (x86)/Defold` или `C:/Defold`, задайте `DEFOLD=...`.
Для LuaJIT-тестов при необходимости задайте `LUAJIT=.../luajit-64.exe`.

## 3. Проверка

```sh
node tools/web_smoke.js bundle/poki/GemVanguard out_poki --list=tools/web/poki_scenarios.json
```

`web_smoke.js` с `platform: "poki"`:

- не подменяет `window.bridge` фальшивой площадкой Yandex;
- перехватывает запрос `https://game-cdn.poki.com/scripts/v2/poki-sdk.js` через CDP `Fetch` и отдаёт подставной `PokiSDK`
  (вызовы копятся в `window.__poki`);
- если в конфиге сборки уже стоит `forciblySetPlatformId: "poki"`, URL-параметр `platform_id=poki` не добавляется.

Сценарии `tools/web/poki_scenarios.json`:

| Сценарий | Что проверяет |
|---|---|
| `poki_load_marks` | `init` → `gameLoadingProgress` → `gameLoadingFinished`; до первого действия нет ни `gameplayStart`, ни `measure`; бустер → `gameplayStart` + `measure(battle, campaign_7, start)`; пауза/продолжить → `gameplayStop` / `gameplayStart`; скрытие вкладки → `gameplayStop`, возврат → `gameplayStart` |
| `poki_rewarded` | rewarded на алмазы: `rewardedBreak` → `rewardedBreak:success`, +5 алмазов, покупок в магазине нет |
| `poki_rewarded_closed` | видео закрыто без награды: `rewardedBreak:error`, алмазы не изменились |
| `poki_interstitial` | 6-й бой из хаба: `gameLoadingFinished` → `commercialBreak` → `commercialBreak:done` → бой; `gameplayStart` только после первого действия |
| `poki_interstitial_no_ad` | Poki не показал рекламу: `commercialBreak` без `:done`, бой всё равно начался, `gameplayStart` не отправлен |

Для запуска на машине без установленных Edge/Chrome укажите `BROWSER_PATH=...chrome.exe` (подойдёт Chromium от Playwright).
`--list=tools/web/scenarios.json` (сценарии Yandex/общие) остаётся отдельным набором.

## 4. Загрузка в Poki

1. `sh tools/build_poki.sh` → `poki.zip` (~4,7 МБ).
2. Загрузить архив в Poki for Developers (или открыть в Poki Inspector) и пройти проверку.
3. Для отладочных прогонов в `tools/web_smoke.js` доступны `--screen=battle`, `--cfg=pvp.autoplay=1` и другие ключи из README.
