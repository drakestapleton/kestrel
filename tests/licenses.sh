#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Every program prints the license files in this repository.
# Started by tests/run.sh, inside a private empty folder.
set -eu
{ echo '==== LICENSE ===='; echo; cat "$ROOT/LICENSE"
  for f in NOTICE licenses/oh-my-pi.MIT licenses/tern.MIT; do echo; echo "==== $f ===="; echo; cat "$ROOT/$f"; done; } > expected
for p in kestrel symphony sym; do
  for word in licenses licences --licenses; do "$BUILD/$p" "$word" < /dev/null | cmp - expected; done
done
grep -qx 'Independent project. Not affiliated with or endorsed by Stencil Labs or the Oh My Pi authors.' expected
