#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# "guide export" and "guide open" must never replace a file that differs from
# the guide. They name the file and stop before anything is written.
set -u
d=$PWD; bad=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME="$d/history"
# "guide open" writes the copy first, then asks a Kestrel window to show it.
# No window answers here, so only the copying is tested.
export TERN_WINDOW_SOCKET="$d/no-window"
"$BUILD/sym" guide export "$d/clean" > /dev/null || fail 'export into a new folder'
list() { (cd "$1" && find . -exec stat -c '%n %F %i %a %s %Y' {} + | sort; find . -type f -exec sha256sum {} + | sort); }
refused() { # FOLDER FILE LABEL [EXIT CODE]
  list "$1" > before
  for p in sym symphony; do
    for c in export open; do
      rc=0; "$BUILD/$p" guide $c "$1" > out 2> err || rc=$?
      test $rc = "${4:-73}" || fail "$3: $p guide $c gave exit code $rc"
      test ! -s out || fail "$3: $p guide $c reported success"
      grep -qxF "  $1/$2" err || { fail "$3: $p guide $c did not name $2"; cat err; }
      list "$1" > after; cmp before after || fail "$3: $p guide $c changed the folder"
    done
  done
}
n=0
for f in contents.md Symphony.md docs/ASSISTANT.md docs/handbook/README.md $(cd clean && find docs -name '*.md' | sort | tail -n 1); do
  test -f "clean/$f" || fail "the guides have no $f"
  n=$((n + 1)); mkdir -p "$d/own$n/$(dirname "$f")"; echo 'my own notes' > "$d/own$n/$f"; echo other > "$d/own$n/other.txt"
  refused "$d/own$n" "$f" "my own $f"
done
# Nearly the same file is still a different file.
for kind in empty short longer changed; do
  mkdir "$d/$kind"; f=$d/$kind/contents.md
  case $kind in
    empty) : > "$f" ;;
    short) head -c -1 clean/contents.md > "$f" ;;
    longer) { cat clean/contents.md; echo; } > "$f" ;;
    changed) sed '1s/O/0/' clean/contents.md > "$f"; ! cmp -s "$f" clean/contents.md || fail 'the changed copy is not different' ;;
  esac
  refused "$d/$kind" contents.md "$kind contents.md"
done
# A file or a link where a guide or a folder belongs.
mkdir "$d/blocked"; echo mine > "$d/blocked/docs"; refused "$d/blocked" docs 'a file named docs' 74
mkdir "$d/linked"; ln -s "$d/clean/contents.md" "$d/linked/contents.md"; refused "$d/linked" contents.md 'a link' 74
mkdir -p "$d/folder/contents.md"; refused "$d/folder" contents.md 'a folder named contents.md' 74

# An unchanged copy may be exported again, and nothing in it is touched.
list clean > before
for p in sym symphony; do
  test "$("$BUILD/$p" guide export "$d/clean")" = "$d/clean/contents.md" || fail "$p cannot export over the same files"
done
list clean > after; cmp before after || fail 'exporting again changed the files'
# Missing files are filled in, and other files in the folder stay.
echo mine > clean/notes.txt; rm -f clean/Symphony.md
"$BUILD/symphony" guide export "$d/clean" > /dev/null && test -f clean/Symphony.md && test "$(cat clean/notes.txt)" = mine || fail 'export did not complete a partial copy'
echo "$n guide names checked, $bad failures"
test $bad = 0
