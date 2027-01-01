#!/bin/bash
# Makes the ONE current build:  REPO=owner/name tools/release.sh "What changed"
# Output in $OUT, which goes on the repo's "download" branch:
#   $KF_NAME-Windows.zip  full download      game-N.pck + update.json  what installed copies fetch
# The zip only has to change when core/boot.gd, project.godot, the Steam plugin or Godot changes:
# an older zip updates itself the first time it's opened. Push the .pck and update.json every time.
# CATALOG must point at the live catalog.json, or approved makers are dropped from the list.
# Needs Godot 4.6.3 (GODOT) and the private key (KEY). build.txt holds the build number.
KF_NAME=KFLauncher; set -e; cd "$(dirname "$0")/.."
: "${GODOT:=godot}" "${KEY:=../keys/update_private.pem}" "${OUT:=../release}"
KEY=$(realpath "$KEY"); rm -rf "$OUT"; mkdir -p "$OUT/$KF_NAME"; OUT=$(realpath "$OUT"); B=$(cat build.txt)
"$GODOT" --headless --import >/dev/null 2>&1 || true
"$GODOT" --headless --export-release Windows "$OUT/$KF_NAME/$KF_NAME.exe" >/dev/null 2>&1
cp -r dist-files/. "$OUT/$KF_NAME/"; rm -f "$OUT/$KF_NAME/.gdignore"
URL=""; [ -n "$REPO" ] && URL="https://raw.githubusercontent.com/$REPO/download/update.json"
printf '[updates]\r\n; Where the game looks for new versions.\r\nurl="%s"\r\n' "$URL" > "$OUT/$KF_NAME/updates.cfg"
cp "$OUT/$KF_NAME/$KF_NAME.pck" "$OUT/game-$B.pck"
"$GODOT" --headless -s tools/sign.gd -- "$KEY" "$OUT/game-$B.pck" "$B" "$1" "$OUT/update.json" 2>/dev/null | grep signed
# the game list: house games from tools/catalog.json, plus every maker already approved
CUR=-; [ -n "$CATALOG" ] && CUR=$(realpath "$CATALOG")
"$GODOT" --headless -s tools/make_catalog.gd -- "$KEY" "$CUR" "$OUT/catalog.json" 2>/dev/null | grep catalog
(cd "$OUT" && zip -qr $KF_NAME-Windows.zip $KF_NAME && rm -r $KF_NAME); ls -la "$OUT"
