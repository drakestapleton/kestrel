#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Run every test. Start it with "make test". Each test gets its own empty
# folder and home folder under build/jobs, and its output is kept there.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=$ROOT/build
T=$BUILD/test
: "${OMC:?Start the tests with make test}"
for tool in bwrap tmux strace jq make; do
  command -v "$tool" > /dev/null || { echo "Missing tool: $tool. README.md lists what the tests need." >&2; exit 1; }
done
test -x /usr/bin/time || { echo 'Missing tool: GNU time at /usr/bin/time.' >&2; exit 1; }
rm -rf "$BUILD/jobs"; mkdir -p "$BUILD/jobs"
passed=0; failed=0
run() { # NAME COMMAND...
  name=$1; shift
  job=$BUILD/jobs/$name
  mkdir -m 700 "$job" "$job/home" "$job/tmp"
  if (umask 077; cd "$job" && exec env -i PATH=/usr/bin:/bin HOME="$job/home" TMPDIR="$job/tmp" LC_ALL=C.UTF-8 TERM=xterm-256color \
      ROOT="$ROOT" BUILD="$BUILD" OMC="$OMC" timeout 1800 "$@" < /dev/null > output.log 2>&1); then
    passed=$((passed + 1)); echo "PASS $name"
  else
    echo "FAIL $name (exit $?), see build/jobs/$name/output.log"; failed=$((failed + 1))
    tail -n 5 "$job/output.log" | sed 's/^/     /'
  fi
}
script() { run "$1" sh "$ROOT/tests/$1.sh"; }
# Scripts in tests/inside run in the same private sandbox as the full-screen
# tests, with a simulated AI service and no network.
inside() { # NAME [more bwrap options]
  name=$1; shift
  run "$name" sh "$ROOT/tests/box.sh" "$ROOT/tests/inside/$name.sh" --ro-bind "$BUILD/sym" /bin/sym \
    --ro-bind "$T/mock_ai" /bin/mock-ai --ro-bind "$T/journal" /bin/journal --ro-bind "$OMC" /bin/omc \
    --ro-bind "$T/swap" /bin/swap --ro-bind "$T/taken_over" /bin/taken-over "$@"
}
box() { program=$1; shift; run "kestrel-$program" sh "$ROOT/tests/box.sh" "$T/$program" "$@"; }

script compiler
script licenses
script guides
script optional
script options
inside paths
inside identity
inside acp-wire
inside swap --setenv PARTS symphony
inside every-step
inside takeover --setenv PARTS 'sym symphony cooperate'
inside export-fails --size 65536 --tmpfs /small --size 65536 --tmpfs /tiny
inside save-safe --size 65536 --tmpfs /small
inside no-proc --tmpfs /proc
run account env BUILD="$BUILD" PROGRAMS='sym symphony' NOTES=no sh "$ROOT/tests/account.sh"

# Kestrel. The first test also checks which settings reach a pane.
run kestrel-pty env SYM_BACKEND_PORT=18099 UNRELATED_TOKEN=must-not-arrive "$T/pty"
for t in reports screen workspace layout progress reuse; do run "kestrel-$t" "$T/$t"; done
script refuse
box symphony
box accept --ro-bind "$OMC" /bin/omc --ro-bind "$BUILD/screen.kestrel.om" /test.om
box restore

# Symphony.
run symphony-chat env SYMPHONY_FMT="$BUILD/om-fmt" "$T/studio"
run symphony-edits env SYM_HOME="$BUILD/jobs/symphony-edits/home/history" "$T/studio" --workspace-test
# Its own network, so another program on this computer cannot take its ports.
run symphony-service bwrap --dev-bind / / --unshare-net --die-with-parent "$T/service"
run symphony-browser "$T/browser"
script rpc
script sessions
script join
script offline
script export
script tools
# Its own network namespace isolates machine-wide abstract boxlock sockets.
run hive bwrap --dev-bind / / --unshare-net --die-with-parent sh "$ROOT/tests/hive.sh"

echo "$passed passed, $failed failed"
test "$failed" = 0
