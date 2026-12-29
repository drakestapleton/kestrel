#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# The build and Symphony refuse a compiler that is not the pinned one.
# Started by tests/run.sh, inside a private empty folder.
set -eu
cp "$OMC" changed
printf 'x' >> changed
rc=0; make -s -C "$ROOT" OMC="$PWD/changed" pin 2> message || rc=$?
cat message; test $rc != 0; grep -q '^Refused: ' message
rc=0; make -s -C "$ROOT" OMC="$PWD/missing" pin 2> message || rc=$?
test $rc != 0; grep -q 'compiler not found' message
make -s -C "$ROOT" OMC="$OMC" pin
printf 'om2\nfn main to int\nret 0\nend\n' > good.om
OMC="$OMC" "$BUILD/symphony" check --expect-exit 0 < good.om
chmod +x changed
rc=0; OMC="$PWD/changed" "$BUILD/symphony" check --expect-exit 0 < good.om > out 2> message || rc=$?
cat message; test $rc != 0; grep -q 'pinned Omega compiler' message
