#!/bin/bash
# Stands in for GitHub's tool in tests. State lives in $FAKE. Logs every call.
echo "$*" >> $FAKE/log
case "$1 $2" in
 "api user") [ -f $FAKE/in ] && echo samlam || { echo "To get started, run: gh auth login" >&2; exit 4; };;
 "auth login") echo "! First copy your one-time code: AB12-CD34" >&2; echo "Open this URL to continue in your web browser: https://github.com/login/device" >&2; for i in $(seq 1 100); do [ -f $FAKE/authorized ] && { touch $FAKE/in; echo "Logged in as samlam" >&2; exit 0; }; sleep 0.1; done; exit 1;;
 "api repos/samlam/kf-games") [ -f $FAKE/repo ] && echo 'true,false' || { echo "Not Found (HTTP 404)" >&2; exit 1; };;
 "api repos/other/games") echo 'false,false';;
 "repo create") touch $FAKE/repo; echo https://github.com/$3;;
 "release create") [ -f $FAKE/broken ] && { echo "HTTP 502: upload failed" >&2; exit 1; }; shift 3; for a in "$@"; do [ -f "$a" ] && cp "$a" $WEB/; done; exit 0;;
 "api -X") case "$*" in *issues*) cat $FAKE/issue 2>/dev/null;; *) for a in "$@"; do [ -f "$a" ] && { cp "$a" $FAKE/put.json; case "$*" in *covers/*) cp "$a" $FAKE/cover.json;; esac; }; done; echo abc;; esac;;
 "issue create") shift 2; while [ $# -gt 0 ]; do [ "$1" = --body ] && echo "$2" > $FAKE/issue; shift; done;;
 "issue close") echo closed;;
 *catalog.json*) echo sha123;;
 *) exit 1;;
esac
