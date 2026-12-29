#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Limits on parallel requests.
# Started by tests/run.sh, inside a private empty folder.
set -eu
sym=$BUILD/sym; d=$PWD
export SYM_HOME=$d/home
"$sym" hive plan x a a | grep 'forecast_workers=1 '
echo example >case1; : >case2
"$sym" hive plan x --calibrate /bin/cat /bin/cat case1 -- --estimate 1 2 1 500000 task | grep 'forecast_workers=1 '
"$sym" hive plan x --calibrate /bin/cat /bin/true case1 -- --estimate 1 2 1 500000 task | grep 'forecast_workers=0 '
"$sym" hive plan x --calibrate /bin/cat /bin/true case1 case2 -- job | grep 'verified_matches=1 cases=2 forecast_weight_q16=32768'
if "$sym" hive run x --adapter /bin/cat --allow --calibrate /missing /bin/cat case1 -- later; then exit 1; fi
if "$sym" hive plan x --calibrate /bin/cat /bin/cat missing -- later; then exit 1; fi
"$sym" hive plan x --estimate 1 2 2 2000000 first 0 2 1 0 second | grep 'forecast_workers=0 '
"$sym" hive plan x --estimate 1 2 1 2000000 first 1 2 2 10 second | grep 'task=2 '
if "$sym" hive plan x --estimate 2 1 0 0 first; then exit 1; fi
rc=0; "$sym" hive other x mission || rc=$?; test $rc = 64
mkfifo ready hold; exec 8<>ready 9<>hold
"$sym" hive run x --adapter "$BUILD/test/worker" --allow a b c d e f >initial & group=$!
trap 'echo 123456 >&9; wait "$group" || true' EXIT
for label in a b c d e f; do read -r signal <&8; test "$signal" = ready; done
"$sym" hive status x |grep 'free_parent=0 free_host=0'
SYM_HOME="$d/other" "$sym" hive status y |grep 'free_parent=6 free_host=0'
rc=0; SYM_HOME="$d/other" "$sym" hive run y --adapter /bin/cat --allow seventh || rc=$?; test $rc = 75
echo 123456 >&9; wait "$group"; trap - EXIT
"$sym" hive status x |grep 'free_parent=6 free_host=6'
"$sym" hive run y --adapter /bin/cat --allow recovered | grep recovered
echo "Hive checks passed"
