#!/bin/bash
# GODOT=... KEY=... tests/test_drop.sh
cd "$(dirname "$0")/.."; T=$(mktemp -d); export LOCALAPPDATA=$T/local WEB=$T/web FAKE=$T/fake WORK=$T/work XDG_DATA_HOME=$T/home KF_HOME=$T/kf GRUDGE_LIBRARY=http://127.0.0.1:8126/ GRUDGE_KEY=$(realpath "${KEY:-../keys/update_private.pem}") KF_GH_TEST=$PWD/tests/fake_gh.sh; mkdir -p $T/{local,web,fake,work,home,kf}
"$GODOT" --headless -s tools/make_catalog.gd -- "$GRUDGE_KEY" - $WEB/catalog.json >/dev/null 2>&1
mv $KF_HOME $T/later; export KF_HOME2=$T/later
KF_HOME=$T/later python3 tools/kf_publish.py setup --name Fewer --repo fewer/getout | grep GRUDGE > $WORK/pycard
mkdir $T/kf; (sleep 6; while ! grep -q 'issue close' $FAKE/log 2>/dev/null; do sleep 0.2; done; cp $T/later/* $T/kf/) &
(cd $WEB && exec python3 -m http.server 8126 >/dev/null 2>&1) & S=$!; sleep 1
timeout 200 "$GODOT" --headless -s tests/test_drop.gd 2>&1 | grep -E 'ok  |FAIL|RESULT|SCRIPT|res://|^     '; kill $S; rm -rf "$T"
