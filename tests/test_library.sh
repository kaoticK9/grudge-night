#!/bin/bash
# GODOT=... KEY=... tests/test_library.sh
cd "$(dirname "$0")/.."; T=$(mktemp -d); export HOME_REAL=$HOME LOCALAPPDATA=$T/local WEB=$T/web GRUDGE_LIBRARY=http://127.0.0.1:8123/ GRUDGE_KEY=$(realpath "${KEY:-../keys/update_private.pem}"); mkdir -p $T/local $T/web $T/home
export XDG_DATA_HOME=$T/home
"$GODOT" --headless -s tools/make_catalog.gd -- "$GRUDGE_KEY" - $WEB/catalog.json 2>/dev/null | grep catalog
(cd $WEB && exec python3 -m http.server 8123 >/dev/null 2>&1) & S=$!; sleep 1
timeout 150 "$GODOT" --headless -s tests/test_library.gd 2>&1 | grep -E 'ok  |FAIL|RESULT|SCRIPT|res://'; kill $S; rm -rf "$T"
