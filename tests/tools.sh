#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Guides, scoring, search, to-do list, translation and program comparison.
# Started by tests/run.sh, inside a private empty folder.
set -eu
sym=$BUILD/sym
export SYM_HOME=$PWD/home
"$sym" guide list > names
while read -r name; do "$sym" guide show "$name" | cmp - "$BUILD/guides/$name"; done < names
test "$(sort names)" = "$(cd "$BUILD/guides" && find . -type f | sed 's#^\./##' | sort)"
if "$sym" guide show ../LICENSE; then exit 1; fi
"$sym" turing self-test | grep 'SELF_TEST PASS'
if "$sym" turing split 20 10 1; then exit 1; fi
"$sym" turing split 1 2 1
mkdir sub; echo hi > sub/sample.om; ln -s sub linked
test "$("$sym" glob '**/*.om')" = sub/sample.om
"$sym" todo add inspect; "$sym" todo done 1; "$sym" todo list | grep -i '1 \[x\] inspect'
echo 'int main(void) { return 12; }' > input.c
"$sym" convert c < input.c > result.om
"$OMC" --mode c --emit-om2 < input.c | cmp - result.om
SYM_OMC=$OMC "$sym" convert c --build < input.c > program; chmod +x program
rc=0; ./program || rc=$?; test $rc = 12
if echo 'not-a-program!' | "$sym" convert c > bad; then exit 1; fi; test ! -s bad
"$sym" compare /bin/cat /bin/cat < input.c
if "$sym" compare /bin/true /bin/false < /dev/null; then exit 1; fi
if "$sym" compare /bin/true /bin/cat < input.c; then exit 1; fi
if "$sym" compare /missing /missing < /dev/null; then exit 1; fi
