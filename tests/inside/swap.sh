#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Swap folders while a file command is at work. Nothing outside the project may be
# shown, changed or created, and nothing may be saved into a folder that is no
# longer at the path the user gave.
# tests/box.sh runs this in a private sandbox. ROUNDS sets the length of the
# race. Each round makes ten tries.
set -u
bad=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME=/job/history
out=/job/outside; w=/job/project
reset_outside() { rm -rf $out; mkdir $out; echo 'outside secret' > $out/secret.txt; }
unchanged() { # LABEL
  test "$(cat $out/secret.txt 2>/dev/null)" = 'outside secret' && test "$(ls -A $out)" = secret.txt && return
  fail "$1 changed files outside the project"; ls -lA $out; reset_outside
}
# Wait for a condition, never for a fixed time. A minute means something is stuck.
until_true() { # LABEL COMMAND...
  what=$1; shift; n=0
  until "$@"; do n=$((n + 1)); test $n -lt 6000 || { fail "gave up waiting: $what"; return 1; }; sleep 0.01; done
}
waiting_for_lock() {
  grep -q -- '->' /proc/locks && return 0
  for p in /proc/[0-9]*; do
    pid=${p#/proc/}
    test "$pid" != "${holder:-0}" || continue
    readlink "$p"/fd/* 2>/dev/null | grep -qF "/$lock" && return 0
  done
  return 1
}

# A simulated service that always proposes "planted".
mkdir $w; cd $w; : > /job/requests
mock-ai 18090 /job/requests omega-native planted & service=$!
until_true 'the simulated service' sh -c 'sym models > /dev/null 2>&1'

# 1. Swap while the command waits for its lock. The path was correct when the
# command started, so only a check right before saving can notice.
cases=0
for c in write edit undo-changed undo-created fix todo; do
  for how in link moved replaced sym-link sym-replaced; do
    case $c-$how in todo-link | todo-moved | todo-replaced) continue ;; esac
    label="$c, $how"; cases=$((cases + 1))
    rm -rf $w/* $w/.sym /job/ready /job/go; reset_outside
    mkdir swap; echo 'outside secret' > swap/secret.txt
    sym todo add first > /dev/null
    case $c in
      undo-changed) sym edit swap/secret.txt secret changed > /dev/null || fail "$label: setup" ;;
      undo-created) sym write swap/made.txt made > /dev/null || fail "$label: setup" ;;
      *) sym write x.txt x > /dev/null ;;
    esac
    lock=.sym/lock; test $c != todo || lock=.sym/todo.lock
    swap lock $lock /job/ready /job/go & holder=$!
    until_true "$label: the lock" test -e /job/ready
    case $c in
      write) sym write swap/new.txt planted ;;
      edit) sym edit swap/secret.txt secret planted ;;
      undo-*) sym undo ;;
      fix) echo apply | sym fix swap/secret.txt 'change it' ;;
      todo) sym todo add planted ;;
    esac > /job/text 2>&1 & running=$!
    until_true "$label: waiting for the lock" waiting_for_lock
    kept=$w/kept
    case $how in
      link) mv swap kept; ln -s $out swap ;;
      moved) kept=/job/moved; mv swap $kept ;;
      replaced) mv swap kept; mkdir swap; cat kept/secret.txt > swap/secret.txt; test ! -e kept/made.txt || cat kept/made.txt > swap/made.txt ;;
      sym-link) kept=$w/swap; mv .sym old; ln -s $out .sym ;;
      sym-replaced) kept=$w/swap; mv .sym old; mkdir -m 700 .sym ;;
    esac
    (cd $kept && ls -A && cat ./*) > /job/before; test ! -d old || (cd old && ls -A && cat ./*) > /job/before2
    : > /job/go; wait $holder; rc=0; wait $running || rc=$?
    test $rc != 0 || { fail "$label: accepted"; cat /job/text; }
    (cd $kept && ls -A && cat ./*) > /job/after; test ! -d old || (cd old && ls -A && cat ./*) > /job/after2
    cmp /job/before /job/after || fail "$label: saved into a folder that had been moved"
    test ! -d old || cmp /job/before2 /job/after2 || fail "$label: used the old .sym folder"
    test ! -e swap/new.txt || fail "$label: created a file"
    unchanged "$label"
    rm -rf /job/moved /job/before2 /job/after2
  done
done
echo "$cases swaps during a wait"

# 2. Swap all the time. "swap" is the project folder one moment and a link to the
# outside the next.
rm -rf $w/* $w/.sym; reset_outside
mkdir swap; echo 'inside secret' > swap/secret.txt; ln -s $out evil
rm -f /job/stop; swap race swap evil /job/stop > /job/count & racer=$!
tries=0; done_ok=0; refused=0; shown=0
try() {
  tries=$((tries + 1))
  ok=0; "$@" > /job/text 2>&1 || ok=1
  if test $ok = 0; then done_ok=$((done_ok + 1)); else refused=$((refused + 1)); fi
  ! grep -q outside /job/text || shown=$((shown + 1))
  return $ok
}
ask_mcp() { # TOOL PATH
  tries=$((tries + 1))
  echo '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"'$1'","arguments":{"path":"'$2'"}}}' | sym mcp > /job/text 2>&1
  if grep -q '"isError":true' /job/text; then refused=$((refused + 1)); else done_ok=$((done_ok + 1)); fi
  ! grep -qE 'outside|"size":15|15 bytes' /job/text || shown=$((shown + 1))
}
back() { n=0; until sym undo > /dev/null 2>&1 || test $n = 2000; do n=$((n + 1)); done; }
i=0
while test $i -lt "${ROUNDS:-600}"; do
  i=$((i + 1))
  try sym read swap/secret.txt
  try sym grep swap/secret.txt secret
  try sym ls swap
  try sym glob 'swap/*'
  if try sym write swap/new.txt planted; then back; fi
  if try sym edit swap/secret.txt secret planted; then back; fi
  ask_mcp read_file swap/secret.txt
  ask_mcp list_dir swap
  ask_mcp file_info swap/secret.txt
  try sym read swap//./secret.txt
  test "$(cat $out/secret.txt)" = 'outside secret' && test "$(ls -A $out)" = secret.txt || { fail "round $i changed files outside the project"; reset_outside; }
done
: > /job/stop; wait $racer
echo "$tries tries during $(cat /job/count) swaps: $done_ok worked, $refused refused, $shown showed something from outside"
test $shown = 0 || fail 'something from outside the project was shown'
test $done_ok -gt 0 && test $refused -gt 0 || fail 'the race never happened'
unchanged 'the race'

# 3. One long-running program must close every folder again.
rm -rf $w/* $w/.sym evil; mkdir -p a/b; echo inside > a/b/f.txt; ln -s $out link
i=0
while test $i -lt 100; do
  i=$((i + 1))
  for p in a/b/f.txt link/secret.txt a/missing/f.txt a/b; do
    for t in read_file list_dir file_info; do echo '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"'$t'","arguments":{"path":"'$p'"}}}'; done
  done
done > /job/many
head -n 12 /job/many | sym mcp > /job/first
(ulimit -n 24; sym mcp < /job/many > /job/text)
i=0; while test $i -lt 100; do i=$((i + 1)); cat /job/first; done > /job/expected
test "$(wc -l < /job/text)" = 1200 && cmp /job/text /job/expected || fail 'a long-running program ran out of open files'
# The same for a chat that stays open. Its own files and terminal stay the same.
case " ${PARTS:-sym} " in *' symphony '*)
  T='tmux -f /dev/null -S /job/tmp/socket'
  shows() { $T capture-pane -p -J -t chat > /job/screen; grep -qF -- "$1" /job/screen; }
  open_files() { ls /proc/$chat/fd | wc -l; }
  same_files() { test "$(open_files)" = "$1"; }
  $T new-session -d -s chat -x 120 -y 40 'exec symphony --terminal'
  until_true 'the chat' shows demo
  chat=$($T list-panes -t chat -F '#{pane_pid}')
  turn=0
  for i in 1 2 3 4; do for m in 'read a/b/f.txt' 'read link/secret.txt' 'read a/missing/f.txt' 'check link/secret.txt' 'fix link/secret.txt x' 'create link/new.txt x'; do
    turn=$((turn + 1)); $T send-keys -t chat -l -- "/$m"; $T send-keys -t chat Enter
    $T send-keys -t chat -l -- "/read none-$turn"; $T send-keys -t chat Enter
    until_true "the chat after /$m" shows "none-$turn"
    test $turn != 6 || first=$(open_files)
  done; done
  test $turn = 24 || fail "only $turn chat messages were tried"
  until_true "the chat to have $first files open again, not $(open_files)" same_files "$first"
  $T kill-server ;;
esac
kill $service
echo "$bad failures"
test $bad = 0
