#!/bin/sh
# Release archive for Poki: tests, fonts, bundle/poki/GemVanguard and poki.zip for upload.
# Poki SDK runs through the Playgama Bridge Poki adapter (see docs/RELEASE_POKI.md).
set -e
cd "$(dirname "$0")/.."
sh tools/lua/run_all.sh test
node tools/check_fonts.js
sh tools/build_web.sh poki
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/zip.ps1 -App bundle/poki/GemVanguard -Zip poki.zip
