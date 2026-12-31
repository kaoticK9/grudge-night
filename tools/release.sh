#!/bin/bash
# Makes the ONE current build:  REPO=owner/name tools/release.sh "What changed"
# Output in $OUT, to attach to a GitHub release:
#   GrudgeNight-Windows.zip  full download      game-N.pck + update.json  what installed copies fetch
# Needs Godot 4.6.3 (GODOT) and the private key (KEY). build.txt holds the build number.
set -e; cd "$(dirname "$0")/.."
: "${GODOT:=godot}" "${KEY:=../keys/update_private.pem}" "${OUT:=../release}"
KEY=$(realpath "$KEY"); rm -rf "$OUT"; mkdir -p "$OUT/GrudgeNight"; OUT=$(realpath "$OUT"); B=$(cat build.txt)
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless --export-release Windows "$OUT/GrudgeNight/GrudgeNight.exe" >/dev/null 2>&1
cp -r dist-files/. "$OUT/GrudgeNight/"; rm -f "$OUT/GrudgeNight/.gdignore"
URL=""; [ -n "$REPO" ] && URL="https://github.com/$REPO/releases/latest/download/update.json"
printf '[updates]\r\n; Where the game looks for new versions.\r\nurl="%s"\r\n' "$URL" > "$OUT/GrudgeNight/updates.cfg"
cp "$OUT/GrudgeNight/GrudgeNight.pck" "$OUT/game-$B.pck"
"$GODOT" --headless -s tools/sign.gd -- "$KEY" "$OUT/game-$B.pck" "$B" "$1" "$OUT/update.json" 2>/dev/null | grep signed
(cd "$OUT" && zip -qr GrudgeNight-Windows.zip GrudgeNight && rm -r GrudgeNight); ls -la "$OUT"
