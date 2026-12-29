#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Every program printed in the guides compiles and does what the text says.
# Started by tests/run.sh, inside a private empty folder.
set -eu
count=0
for page in $(cd "$ROOT/guides" && grep -rl '^```omega$' . | sort); do
  rm -f part.*
  awk '/^```omega$/{n++; on=1; next} /^```$/{on=0} on{print > ("part." n)}' "$ROOT/guides/$page"
  for part in part.*; do
    want=$(sed -n 's/^note expect exit //p' "$part"); test -n "$want"
    "$OMC" --out program < "$part"; chmod +x program
    rc=0; ./program < /dev/null > out || rc=$?
    echo "$page $part exit $rc, expected $want"; test "$rc" = "$want"
    line=$(sed -n 's/^note expect output //p' "$part")
    if test -n "$line"; then test "$(cat out)" = "$line"; fi
    count=$((count + 1))
  done
done
# Three lines counted by the finished tutorial program.
awk '/^```omega$/{n++; on=1; next} /^```$/{on=0} on && n==3{print}' "$ROOT/guides/docs/omega/TUTORIAL.md" > lines.om
"$OMC" --out lines < lines.om; chmod +x lines
test "$(printf 'a\nb\nc\n' | ./lines)" = 3
OMC="$OMC" "$BUILD/symphony" check --input 'one
two
' --expect-line 2 < lines.om > /dev/null
echo "$count guide programs checked"; test "$count" -ge 10
