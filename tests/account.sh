#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# The program on a local port belongs to another person on this computer. It gives
# all the right answers and still gets no byte. The
# test makes pretend accounts in a private space of its own.
# BUILD names the folder with the programs. PROGRAMS names what to test.
set -eu
if test "${1:-}" != inside; then
  here=$(cd "$(dirname "$0")" && pwd); build=$(cd "$BUILD" && pwd)
  if unshare --user --map-auto --map-root-user --mount true 2> /dev/null; then
    exec unshare --user --map-auto --map-root-user --net --mount --pid --fork --kill-child sh "$here/account.sh" inside
  fi
  # Some systems do not allow that. A container without a network does as well.
  # Prefer a native-architecture local image so QEMU user-mode emulation is never used.
  image=${IMAGE:-}
  if test -z "$image" && command -v docker > /dev/null 2>&1; then
    want_arch=amd64; test "$(uname -m)" != aarch64 || want_arch=arm64
    for cand in ubuntu:24.04 debian:12-slim golang:1.26-bookworm rigmark-quality-runtime:0.4 $(docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -v '<none>' | head -n 12); do
      arch=$(docker image inspect "$cand" --format '{{.Architecture}}' 2>/dev/null || true)
      if test "$arch" = "$want_arch"; then
        if docker run --rm --network none --entrypoint /bin/sh "$cand" -c 'command -v setpriv >/dev/null' 2>/dev/null; then
          image=$cand; break
        fi
      fi
    done
    test -n "$image" || image=ubuntu:24.04
  fi
  if test -n "$image" && docker image inspect "$image" > /dev/null 2>&1; then
    exec docker run --rm --network none -v "$here:/test:ro" -v "$build:/build:ro" --tmpfs /mnt:exec \
      -e BUILD=/build -e "PROGRAMS=$PROGRAMS" -e "NOTES=${NOTES:-yes}" --entrypoint /bin/sh "$image" /test/account.sh inside
  fi
  echo 'NOT RUN: this computer cannot make pretend accounts (unshare and docker were tried).'; exit 0
fi
set +e
bad=0; runs=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
test -e /test || { mount -t proc proc /proc && mount -t tmpfs tmpfs /mnt && ip link set lo up; } || { echo 'FAIL: no private space'; exit 1; }
mkdir -m 755 /mnt/bin && mkdir -m 777 /mnt/job && chmod 755 /mnt || exit 1
for p in $PROGRAMS; do cp "$BUILD/$p" /mnt/bin/$p; done
if test -x "$BUILD/taken_over"; then cp "$BUILD/taken_over" /mnt/bin/taken-over; else cp "$BUILD/test/taken_over" /mnt/bin/taken-over; fi
chmod 755 /mnt/bin/*
cd /mnt/job; PATH=/mnt/bin:$PATH
as() { who=$1; shift; exec setpriv --reuid $who --regid $who --clear-groups env -i PATH="$PATH" HOME=/mnt/job/home$who SYM_HOME=/mnt/job/history$who "$@"; }
for who in 2000 3000; do mkdir -m 777 home$who work$who; done
serve() { # PORT ACCOUNT
  rm -f log.$1; (as $2 taken-over $1 /mnt/job/log.$1 c999 '{"object":"list","data":[{"id":"demo","owned_by":"omega-native"}]}' demo planted) & servers="${servers:-} $!"
  n=0; until test -e log.$1; do n=$((n + 1)); test $n -lt 3000 || { fail "no service on port $1"; return; }; sleep 0.01; done
}
stop() { kill ${servers:-} 2> /dev/null; for s in ${servers:-}; do wait $s 2> /dev/null; done; servers=; }
one() { # PROGRAM SETTINGS...
  p=$1; shift
  (cd work2000; case $p in sym) as 2000 "$@" sym SECRET ;; symphony) as 2000 "$@" symphony ask SECRET ;; esac) > text 2>&1; rc=$?; runs=$((runs + 1))
}
ok() { test $rc = 0 && grep -q planted text && grep -q SECRET log.18090 || { fail "$p, $1: did not work (exit code $rc)"; cat text; }; }
no() { test $rc != 0 && test ! -s log.18090 || fail "$p, $1: a stranger was asked (exit code $rc)"; grep -q 'Another account' text || { fail "$p, $1: no clear message"; cat text; }; }
for p in $PROGRAMS; do
  # Your own account, the system, a service account, one that cannot be seen.
  for who in 2000 0 987 65534 61200; do serve 18090 $who; one $p; stop; ok "service of account $who"; done
  for who in 1000 3000 60000; do serve 18090 $who; one $p; stop; no "service of account $who"; done
  serve 18090 3000; one $p SYM_AI_ACCOUNT=3000; stop; ok 'the account you named'
  serve 18090 3000; one $p SYM_AI_ACCOUNT=30001; stop; no 'another account than you named'
  serve 18090 3000; one $p SYM_AI_ACCOUNT=; stop; no 'an empty setting'
  if test "$p" = sym; then
    serve 18090 3000; (cd work2000; as 2000 $p models) > text 2>&1; rc=$?; stop; no 'the list of models'
  fi
done
# The notes service gets the question and the access token.
if test "${NOTES:-yes}" = yes; then for p in $PROGRAMS; do for who in 2000 3000; do
  serve 18090 2000; serve 18080 $who; one $p SYM_CORTEX_PORT=18080 SYM_CORTEX_AUTO=1 CORTEX_TOKEN=SECRET-TOKEN; stop; ok "notes service of account $who"
  if test $who = 2000; then grep -q SECRET log.18080 || fail "$p: your own notes service was not asked"
  else test ! -s log.18080 || fail "$p: the notes service of another person got something"; fi
done; done; fi
echo "$runs questions, $bad failures"
test $bad = 0
