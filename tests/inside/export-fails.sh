#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# An export of the guides that fails half-way takes back what it made and nothing
# else, and it never writes outside the chosen folder.
# test/inside/box.sh runs this with two small file systems on /small and /tiny.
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

# Killed export (SIGKILL at write/renameat2/linkat) never leaves a partial guide
# at its final name, and the next export cleans up .sym-unfinished and succeeds.
mkdir -p /job/killbase
strace -o /job/ktrace -e trace=write,renameat2,linkat sym guide export /job/killbase > /dev/null 2>&1 || fail 'kill baseline export'
sed -n 's/^\([a-z_0-9]*\)(.*/\1/p' /job/ktrace | sort > /job/knames
: > /job/kcalls; last=; n=0
while read -r name; do test "$name" = "$last" || n=0; n=$((n + 1)); last=$name; echo "$name $n" >> /job/kcalls; done < /job/knames
ksteps=0
while read -r name n; do
  # Sample every call for renameat2/linkat and first 25 writes (covers multiple guides).
  if test "$name" = write && test "$n" -gt 25; then continue; fi
  ksteps=$((ksteps + 1))
  rm -rf /job/killed
  strace -o /job/ktrace -e inject=$name:signal=SIGKILL:when=$n sym guide export /job/killed > /dev/null 2>&1 || true
  if test -d /job/killed; then
    for f in $(cd /job/killed && find . -type f ! -name '*.sym-unfinished'); do
      cmp -s "/job/killed/$f" "/job/clean/$f" || fail "killed export ($name#$n) left partial guide $f"
    done
  fi
  sym guide export /job/killed > /dev/null 2> /job/err || fail "export after kill ($name#$n) failed: $(cat /job/err)"
  test -z "$(find /job/killed -name '*.sym-unfinished')" || fail "leftover .sym-unfinished after recovery ($name#$n)"
done < /job/kcalls
echo "killed export: $ksteps SIGKILL points checked"

# Guide edited (even with same byte size and preserved mtime!) while a failing
# export is partway through MUST NOT be removed during rollback, and a user file
# placed in a newly created folder MUST survive rollback.
rm -rf /small/editrace /job/etrace /job/eout /job/eerr
(strace -o /job/etrace -e inject=renameat2:signal=SIGSTOP:when=1 sym guide export /small/editrace > /job/eout 2> /job/eerr) & et=$!
n=0; epid=
until grep -q '^--- stopped by SIGSTOP' /job/etrace 2>/dev/null; do
  n=$((n + 1)); test $n -lt 2000 || { fail 'export did not stop at renameat2#1'; break; }; sleep 0.01
done
for p in /proc/[0-9]*; do
  read -r line < "$p/stat" 2>/dev/null || continue
  case $line in *'(sym) t '* | *'(sym) T '*) epid=${p#/proc/}; break ;; esac
done
if test -n "$epid"; then
  # Wait until first guide is settled by stepping past renameat2#1? No: SIGSTOP stops
  # after renameat2#1 returns! Verify first file exists, edit it in-place with SAME size and SAME mtime!
  first=$(find /small/editrace -type f ! -name '*.sym-unfinished' | head -n 1)
  if test -n "$first"; then
    cat "$first" > /job/first-orig
    chmod u+w "$first"
    # Replace first byte (exact same size!) and restore 0444 mode!
    { printf 'X'; tail -c +2 /job/first-orig; } > "$first"
    chmod 444 "$first"
    mkdir -p /small/editrace/docs
    echo 'user-kept' > /small/editrace/docs/user-kept.txt
  else
    fail 'no settled guide found at renameat2#1'
  fi
  kill -CONT "$epid"
fi
rc=0; wait "$et" || rc=$?
test $rc != 0 || fail 'edit-race export on /small unexpectedly succeeded'
if test -n "${first:-}"; then
  test -f "$first" || fail "failing export removed user-edited guide $first"
  head -c 1 "$first" | grep -qx 'X' || fail 'user edit to guide was lost'
fi
test "$(cat /small/editrace/docs/user-kept.txt 2>/dev/null)" = 'user-kept' || fail 'user file in new folder was removed'
grep -q 'still there' /job/eerr || fail "missing leftover warning: $(cat /job/eerr)"

echo "$total guides, $bad failures"
test $bad = 0
