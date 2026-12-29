#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Options that do nothing are refused, no web server is included, and the
# programs use their own names.
# Started by tests/run.sh, inside a private empty folder.
set -eu
symphony=$BUILD/symphony; sym=$BUILD/sym
export SYM_HOME=$PWD/history
for option in '--url http://127.0.0.1:9' '--url http://example.com' '--model x' '--tools x' '--role x' '--session x' '--unknown'; do
  # Without a terminal the old program printed CONTROLS_OK here and ignored the option.
  rc=0; "$symphony" kestrel $option --check-controls > out 2>&1 || rc=$?
  cat out; test $rc = 64
  grep -qx "symphony: option not supported: ${option%% *}" out; grep -q 'SYM_BACKEND_PORT' out
done
"$symphony" kestrel --sandbox --check-controls | grep 'CONTROLS_OK'

rc=0; SYM_SESSION_DIR=$PWD/home timeout 5 "$symphony" opencode-serve --port 0 > out 2>&1 || rc=$?
test $rc = 64
rc=0; SYM_SESSION_DIR=$PWD/home timeout 5 "$sym" opencode-serve --port 0 > out 2>&1 || rc=$?
test $rc = 64
for p in kestrel symphony sym; do
  if grep -qaiE 'opencode|Atlas|Carly' "$BUILD/$p"; then echo "leftover name in $p"; exit 1; fi
done

rc=0; "$symphony" sessions > out 2>&1 || rc=$?
test $rc = 64; grep -qx 'Use current for the latest --mode rpc chat.' out
"$sym" note 'a draft' > /dev/null
"$sym" export | tee out; grep -qx 'Symphony Saved offline.' out
