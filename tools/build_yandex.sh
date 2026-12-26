#!/bin/sh
# Archive for the Yandex Games console: dist/gem-vanguard-yandex.zip
set -e
cd "$(dirname "$0")/.."
sh tools/lua/run_all.sh test
node tools/check_fonts.js
sh tools/build_web.sh release
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/zip.ps1 -App bundle/release/GemVanguard -Zip dist/gem-vanguard-yandex.zip
