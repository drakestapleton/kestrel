#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Optional features stay off and contact nothing until someone sets them up.
# Started by tests/run.sh, inside a private empty folder.
set -eu
sym=$BUILD/sym; symphony=$BUILD/symphony
unset SYM_CORTEX_PORT SYM_CORTEX_SPACE SYM_CORTEX_AUTO CORTEX_TOKEN || true
rc=0; "$sym" cortex health > out 2>&1 || rc=$?; cat out; test $rc = 69; grep -q '^Notes are off\.' out
for command in list 'remember color blue' 'recall color' export; do
  rc=0; strace -qq -f -e trace=connect -e signal=none -o calls "$symphony" brain $command > out 2>&1 || rc=$?
  test $rc != 0; test ! -s calls; grep -qE 'Brain is off|Brain unavailable' out
done
# With a port and a token, a missing space is refused before any request.
rc=0; SYM_CORTEX_PORT=9 CORTEX_TOKEN=x strace -qq -f -e trace=connect -e signal=none -o calls "$sym" cortex recall word > out 2>&1 || rc=$?
cat out; test $rc = 64; test ! -s calls; grep -q 'Choose a notes space' out
# Chat tries only the loopback address and the chosen port.
rc=0; SYM_BACKEND_PORT=9 strace -qq -f -e trace=connect -e signal=none -o calls "$symphony" ask hello > out 2>&1 || rc=$?
cat out calls; test $rc != 0; grep -q 'Local Omega is unavailable' out
grep -q 'sin_port=htons(9), sin_addr=inet_addr("127.0.0.1")' calls
if grep -v 'sin_port=htons(9), sin_addr=inet_addr("127.0.0.1")' calls | grep connect; then exit 1; fi
rc=0; SYM_BACKEND_PORT=99999 strace -qq -f -e trace=connect -e signal=none -o calls "$symphony" ask hello > out 2>&1 || rc=$?
test $rc != 0; test ! -s calls
rc=0; SYM_BACKEND_PORT=9 "$sym" models > out 2>&1 || rc=$?
test $rc != 0; grep -q 'Local Omega is unavailable' out
