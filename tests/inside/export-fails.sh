#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# An export of the guides that fails half-way takes back what it made and nothing
# else, and it never writes outside the chosen folder.
# tests/box.sh runs this with two small file systems on /small and /tiny.
set -u
bad=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME=/job/history TERN_WINDOW_SOCKET=/job/no-window
list() { (cd "$1" && find . -exec stat -c '%n %F %i %a' {} + | sort; find . -type f -exec sha256sum {} + | sort); }
sym guide export /job/clean > /dev/null || fail 'an ordinary export'
total=$(find /job/clean -type f | wc -l)
test "$total" -gt 5 || fail "only $total guides"
programs=sym; test ! -x /bin/symphony || programs='sym symphony'
fails() { # LABEL FOLDER [EXIT CODE]
  test ! -e "$2" || list "$2" > /job/before
  for p in $programs; do for c in export open; do
    rc=0; $p guide $c "$2" > /job/out 2> /job/err || rc=$?
    test $rc = "${3:-74}" || { fail "$1: $p guide $c gave exit code $rc"; cat /job/err; }
    test ! -s /job/out || fail "$1: $p guide $c reported success"
    if test -e /job/before; then list "$2" > /job/after; cmp /job/before /job/after || { fail "$1: $p guide $c left something behind or changed a file"; ls -lR "$2" | head -n 20; }
    else test ! -e "$2" || { fail "$1: $p guide $c left $2 behind"; rm -rf "$2"; }; fi
  done; done
  rm -f /job/before
}
# A full disk, in a new folder, in an empty one and beside the user's own files.
fails 'full disk, new folder' /small/guides
grep -q 'removed again' /job/err || fail 'no word about what was removed'
mkdir /small/guides; fails 'full disk, empty folder' /small/guides
echo mine > /small/guides/mine.txt; mkdir -p /small/guides/docs/own; echo mine > /small/guides/docs/own/note.md
fails 'full disk, own files' /small/guides
# A copy of a guide that was there before stays, although the export did not need it.
cat /job/clean/contents.md > /small/guides/contents.md
fails 'full disk, one guide already there' /small/guides
fails 'full disk, the root of a file system' /tiny
# A folder that cannot be written.
mkdir -p /job/locked/docs; echo mine > /job/locked/docs/mine.md; chmod 500 /job/locked/docs
fails 'locked subfolder' /job/locked
chmod 700 /job/locked/docs; mkdir /job/shut; chmod 500 /job/shut
fails 'locked folder' /job/shut; fails 'new folder in a locked one' /job/shut/new
# The folder for the guides, or one inside it, is a link.
mkdir /job/outside; ln -s /job/outside /job/link; fails 'a link' /job/link
mkdir /job/inner; ln -s /job/outside /job/inner/docs; fails 'a link inside' /job/inner
test -z "$(ls -A /job/outside)" || fail 'an export wrote through a link'
# The way to the folder may contain links. That is the user's own choice.
sym guide export /job/link/below > /dev/null && test -f /job/outside/below/contents.md || fail 'a folder below a link'
# Swap a folder for a link all the time.
mkdir -p /job/busy/docs; rm -rf /job/outside/*; ln -s /job/outside /job/busy/evil
swap race /job/busy/docs /job/busy/evil /job/stop > /job/count & racer=$!
i=0; good=0
while test $i -lt "${ROUNDS:-600}"; do
  i=$((i + 1)); ! sym guide export /job/busy > /dev/null 2>&1 || good=$((good + 1))
  test -z "$(ls -A /job/outside)" || { fail "export $i wrote outside"; rm -rf /job/outside/*; }
done
: > /job/stop; wait $racer
echo "$i exports during $(cat /job/count) swaps, $good completed"
echo "$total guides, $bad failures"
test $bad = 0
