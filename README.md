# Gem Vanguard

Turn-based **tap-to-blast battler** for [Yandex Games](https://yandex.ru/games/) and [Poki](https://poki.com/), made with [Defold](https://defold.com/) 1.14, the [Druid](https://github.com/Insality/druid) UI library and [Playgama Bridge](https://github.com/playgama/bridge-defold). Portrait and landscape layouts adapt to any aspect ratio.

- One 7×7 board shared with the enemy: tap a group of two or more gems of one colour and the squad of that colour strikes. Groups of 5 / 7 / 9 leave a line, a bomb or a prism.
- 21 squads in 3 colours, card upgrades, 3–7 moves per turn, 12 commander talents.
- 60 campaign stages in 10 regions with 10 bosses, a heroic version of the whole campaign, the endless Abyss, a daily trial boss, a five-fight gauntlet with relics, an arena with 6 leagues.
- 28-day seasons with a 30-tier pass, daily and weekly quests, 12 achievements, a 7-day calendar, a 40-step prestige road.
- Chests open at once, there is no energy. Chest odds are visible in the game.
- 9 products (Yandex Games), rewarded videos and interstitials on both portals, cloud save and leaderboard on Yandex Games (local save on Poki).
- 10 languages: English, Russian, Turkish, Spanish, Portuguese (BR), Polish, German, French, Italian, Dutch.

| Document | What is inside |
| --- | --- |
| [docs/DESIGN_DOC.md](docs/DESIGN_DOC.md) | rules of the fight, modes, structure (Russian) |
| [docs/ECONOMY.md](docs/ECONOMY.md) | currencies, strength curve, chests, prices, simulation results (Russian) |
| [docs/RELEASE_YANDEX.md](docs/RELEASE_YANDEX.md) | console steps, products, draft and moderation check lists (Russian) |
| [docs/RELEASE_POKI.md](docs/RELEASE_POKI.md) | Poki SDK calls, build and Poki checks (Russian) |
| [docs/QA_DEEPSEEK.md](docs/QA_DEEPSEEK.md) | prompt for an AI tester (Russian) |
| [docs/LOCALIZATION.md](docs/LOCALIZATION.md) | languages and fonts |
| [AGENTS.md](AGENTS.md) | rules for contributors and agents |

## Build

```sh
sh tools/build_web.sh            # debug   -> bundle/web/GemVanguard
sh tools/build_web.sh release    # release -> bundle/release/GemVanguard
sh tools/build_yandex.sh         # tests + release + dist/gem-vanguard-yandex.zip for the console
sh tools/build_poki.sh           # tests + release bundle/poki/GemVanguard (Poki adapter forced) + poki.zip
```

The scripts look for Defold in `D:/Programs/Defold`, `C:/Program Files (x86)/Defold` and `C:/Defold` (override with `DEFOLD=...`).

## Checks

```sh
sh tools/lua/run_all.sh test            # rules, saves, rewards, purchases, ads (LuaJIT, no engine)
sh tools/lua/run_all.sh balance 40      # win rate on every stage
sh tools/lua/run_all.sh economy 40      # 40 days of four player types
node tools/check_fonts.js               # glyphs and equal key sets in all languages

# headless Edge/Chrome with a fake portal (ads, payments, cloud): screenshots and behaviour, exit code 1 on errors
node tools/web_smoke.js bundle/web/GemVanguard out --list=tools/web/scenarios.json
node tools/web_smoke.js bundle/web/GemVanguard out --list=tools/web/scenarios.json --only=first_session,buy_gems --size=1280x720
node tools/web_smoke.js bundle/web/GemVanguard out --screen=shop --lang=de --steps="ready;wait:1;shot:shop"

# Poki build: mocked PokiSDK records init/loading/gameplay/ads/measure in window.__poki
node tools/web_smoke.js bundle/poki/GemVanguard out_poki --list=tools/web/poki_scenarios.json
```

Store screenshots come from a simulated player of the fifth day:

```sh
../_tools/luajit/luajit-64.exe tools/lua/make_save.lua 5 > out/save.json
node tools/web_smoke.js bundle/web/GemVanguard out --list=tools/web/store_shots.json --save=@out/save.json --lang=ru --size=540x960 --dpr=2
```

LuaJIT is taken from `../_tools/luajit/luajit-64.exe` (override with `LUAJIT=...`). Lua errors are printed only by the debug build, so hunt for errors on `bundle/web`. Runner keys and steps are described at the top of [tools/web_smoke.js](tools/web_smoke.js), portal flags in [tools/web/fake_platform.js](tools/web/fake_platform.js).

## Generated assets

Do not edit these by hand:

```sh
node tools/gen_sprites.js        # main/assets/images, game.atlas, main/gui/sprite_sizes.lua, lazy art
node tools/gen_font.js           # main/assets/fonts/main.font (glyphs used by every .lua under main/)
node tools/gen_sounds.js         # SFX + music WAVs and main/sounds.go
powershell -File tools/store_art.ps1   # store/icon_512.png and covers
```

## Dependencies (`game.project`)

Playgama Bridge 2.5.0, defold-event 21, Druid 1.3.0. The font is Nunito Black under the SIL Open Font License ([main/assets/fonts/LICENSE-Nunito.txt](main/assets/fonts/LICENSE-Nunito.txt)).
