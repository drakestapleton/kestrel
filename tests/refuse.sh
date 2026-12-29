#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Terminal requests with a wrong size must stop the program.
# Started by tests/run.sh, inside a private empty folder.
set -eu
for a in a b c d e f g; do rc=0; "$BUILD/test/refuse" $a || rc=$?; echo "$a $rc"; test $rc = 103; done
rc=0; "$BUILD/test/refuse" || rc=$?; test $rc = 2
rc=0; "$BUILD/test/refuse" z || rc=$?; test $rc = 3
