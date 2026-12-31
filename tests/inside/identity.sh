#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# No question and no file content may reach a service before it has identified
# itself. tests/box.sh runs this without a network, so the default port 18090
# can be used without meeting a real service.
set -u
bad=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME=/job/state
mkdir -m 700 /job/state; mkdir /job/project; cd /job/project
echo 'SECRET-FILE-CONTENT' > a.txt
log=/job/requests
# Start the simulated service and wait until it is listening.
serve() { # PORT LOG OWNER
  mock-ai "$1" "$2" "$3" planted & service=$!
  n=0; until grep -q ":$(printf %04X "$1") 00000000:0000 0A " /proc/net/tcp; do
    n=$((n + 1)); test $n -lt 300 || { echo 'the simulated service did not start'; exit 1; }; sleep 0.1
  done
}
ask_everything() { # LABEL
  for c in goal model fix resume hive rpc acp ask stdin chat code; do
    : > $log
    case $c in
      goal) sym SECRET-QUESTION ;;
      model) sym model demo SECRET-QUESTION ;;
      fix) echo apply | sym fix a.txt SECRET-QUESTION ;;
      resume) sym resume SECRET-QUESTION ;;
      hive) sym hive run team SECRET-QUESTION ;;
      rpc) echo '{"id":"1","type":"prompt","message":"SECRET-QUESTION"}' | sym rpc ;;
      acp) printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":1}}' '{"jsonrpc":"2.0","id":2,"method":"session/new","params":{}}' '{"jsonrpc":"2.0","id":3,"method":"session/prompt","params":{"sessionId":"sess-1","prompt":[{"type":"text","text":"SECRET-QUESTION"}]}}' | sym acp ;;
      ask) symphony ask SECRET-QUESTION ;;
      stdin) echo SECRET-QUESTION | symphony ask-stdin ;;
      chat) echo '{"id":"1","type":"prompt","message":"SECRET-QUESTION"}' | symphony --mode rpc ;;
      code) OMC=/bin/omc symphony code SECRET-QUESTION ;;
    esac > /job/text 2>&1
    echo "$1 $c: exit $?, $(grep -c '^GET ' $log) checks, $(grep -c '^POST ' $log) messages"
    case $1 in
      stranger*)
        ! grep -q 'SECRET' $log || fail "$1: $c sent private text to an unknown service"
        ! grep -q '^POST ' $log || fail "$1: $c sent a message to an unknown service" ;;
      *)
        # "code" sends the question too. It then rejects the simulated reply.
        grep -q '^GET ' $log || fail "$1: $c did not check the service first"
        grep -q 'SECRET-QUESTION' $log || { fail "$1: $c never reached the correct service"; cat /job/text; } ;;
    esac
  done
}
for port in 18090 18977; do
  if test $port = 18090; then unset SYM_BACKEND_PORT; else export SYM_BACKEND_PORT=$port; fi
  for owner in stranger omega-native; do
    serve $port $log $owner
    ask_everything "$owner-$port"
    : > $log
    rc=0; sym model another-model SECRET-QUESTION > /job/text 2>&1 || rc=$?
    test $rc != 0 && ! grep -q SECRET $log || fail "$owner-$port: a question for another model was sent"
    kill $service; wait $service 2> /dev/null
    sleep 0.1
  done
done
unset SYM_BACKEND_PORT

# A chat checks again before every message, because the first service can stop
# and another program can take its port.
T='tmux -f /dev/null -S /job/tmp/socket'
# A second session keeps tmux running. Without it, closing the only chat stops
# tmux, and the next chat can meet a server that is still shutting down.
$T new-session -d -s hold 'sleep 100000'
wait_for() { n=0; while test $n -lt 600; do $T capture-pane -p -J -t chat > /job/screen; grep -qF -- "$1" /job/screen && return 0; n=$((n + 1)); sleep 0.1; done; cat /job/screen; return 1; }
for c in 'SECRET-QUESTION' '/ask a.txt SECRET-QUESTION' '/fix a.txt SECRET-QUESTION' '/create new.txt SECRET-QUESTION'; do
  : > $log
  serve 18090 $log omega-native
  $T new-session -d -s chat -x 120 -y 40 'symphony --terminal'
  wait_for demo || fail 'the chat did not find the service'
  $T send-keys -t chat -l hello; $T send-keys -t chat Enter
  wait_for planted || fail 'the first message got no reply'
  kill $service; wait $service 2> /dev/null
  : > $log
  serve 18090 $log stranger
  $T send-keys -t chat -l -- "$c"; $T send-keys -t chat Enter
  wait_for 'Local Omega is unavailable' || fail "no clear message after the service changed: $c"
  ! grep -q SECRET $log || fail "chat sent private text after the service changed: $c"
  $T kill-session -t chat; kill $service; wait $service 2> /dev/null; sleep 0.1
done

# With no service at all, both programs say so.
rc=0; symphony ask hello > /job/text 2>&1 || rc=$?; cat /job/text
test $rc = 69 && grep -q 'Local Omega is unavailable' /job/text || fail 'symphony without a service'
rc=0; sym hello > /job/text 2>&1 || rc=$?; cat /job/text
test $rc = 69 && grep -q 'Local Omega is unavailable' /job/text && grep -q 'The goal is saved locally' /job/text || fail 'sym without a service'
rc=0; sym fix a.txt change > /job/text 2>&1 < /dev/null || rc=$?; cat /job/text
test $rc = 69 && grep -q 'Local Omega is unavailable' /job/text || fail 'sym fix without a service'
echo "$bad failures"
test $bad = 0
