#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Print the language reference that the pinned compiler carries inside itself.
set -eu
cat <<'END'
<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Omega reference

The pinned compiler printed everything on this page while this project was being built. It has four parts: the language summary, short topics, the example programs and the error catalog.

END
"$OMC" --agent skill | sed -e '1,/^# Omega Language Reference$/d'
echo
echo '## Topics'
"$OMC" --agent topics | sed -n 's/^\([a-z_][a-z_0-9]*\) - .*/\1/p' | while read -r name; do
  echo
  "$OMC" --agent topic "$name" | sed -e 's/^# /### /' -e '/^Citations:$/,/^$/d'
done
echo
echo '## Example programs'
"$OMC" --agent examples | grep '\.om$' | while read -r name; do
  printf '\n### %s\n\n```text\n' "$name"
  "$OMC" --agent example "$name" | sed 's/ <[^<>@ ]*@[^<>@ ]*>//'
  printf '```\n'
done
printf '\n## Error catalog\n\nOne JSON record per line.\n\n```text\n'
"$OMC" --agent errors | sed 's/,"citations":\[.*\]}$/}/'
printf '```\n'
