#!/bin/sh
# Web bundle with the icon, the splash and the portal check.
#   sh tools/build_web.sh            debug   -> bundle/web/GemVanguard
#   sh tools/build_web.sh release    release -> bundle/release/GemVanguard
set -e
cd "$(dirname "$0")/.."
VARIANT=${1:-debug}
OUT=bundle/web; [ "$VARIANT" = release ] && OUT=bundle/release
DEFOLD=${DEFOLD:-"D:/Programs/Defold"}
[ -d "$DEFOLD" ] || DEFOLD="C:/Program Files (x86)/Defold"
[ -d "$DEFOLD" ] || DEFOLD="C:/Defold"
JAVA=$(ls -d "$DEFOLD"/packages/jdk-*/bin/java.exe | tail -1)
JAR=$(ls "$DEFOLD"/packages/defold-*.jar | head -1)
rm -rf "$OUT/GemVanguard"
"$JAVA" -cp "$JAR" com.dynamo.bob.Bob --root . --platform wasm-web --architectures wasm-web \
  --variant "$VARIANT" --archive --bundle-output "$OUT" resolve build bundle
node tools/patch_bundle.js "$OUT/GemVanguard"
