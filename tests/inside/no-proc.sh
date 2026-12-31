#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Files are reached through /proc/self/fd. When /proc is missing or is something
# else, every file command must refuse. tests/box.sh runs this with an empty
# folder on /proc.
set -u
bad=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME=/job/history
test ! -e /proc/self || fail 'this test needs a sandbox without /proc'
mkdir -p /job/project/d; cd /job/project; echo secret > a.txt; echo secret > d/b.txt
for kind in empty fake; do
  # A folder that only looks right: the same names, leading somewhere else.
  if test $kind = fake; then n=3; mkdir -p /job/other/d; echo other > /job/other/a.txt; mkdir -p /proc/self/fd; while test $n -lt 12; do ln -s /job/other /proc/self/fd/$n; n=$((n + 1)); done; fi
  for c in 'read a.txt' 'read d/b.txt' 'grep a.txt secret' ls 'ls d' 'glob *' 'write n.txt x' 'write d/n.txt x' 'edit a.txt secret x' undo 'todo add x' 'note x' 'guide export /job/guides'; do
    set -f; if sym $c > /job/text 2>&1; then fail "$kind /proc: sym $c worked"; fi; set +f
    ! grep -q 'secret\|other' /job/text || fail "$kind /proc: sym $c showed a file"
  done
done
test "$(cat a.txt d/b.txt)" = 'secret
secret' && test "$(ls)" = 'a.txt
d' && test "$(ls d)" = b.txt || fail 'a file was changed'
test "$(cat /job/other/a.txt)" = other && test "$(ls /job/other)" = 'a.txt
d' || fail 'something was written to the wrong folder'
test ! -e /job/guides || test -z "$(ls -A /job/guides)" || fail 'guides were written'
echo "$bad failures"
test $bad = 0
