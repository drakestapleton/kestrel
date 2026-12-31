#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# The AI service is replaced by another program in the middle of a request, at every
# possible moment. No question and no file text may reach the second program.
# test/inside/box.sh runs this without a network. PARTS names what to test:
# sym, symphony, trio and cooperate.
set -u
bad=0; runs=0; replaced=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME=/job/history OMC=/bin/omc
mkdir /job/project; cd /job/project
echo 'SECRET-FILE' > a.txt
Q=SECRET-QUESTION
until_true() { # LABEL COMMAND...
  what=$1; shift; n=0
  until "$@"; do n=$((n + 1)); test $n -lt 6000 || { fail "gave up waiting: $what"; return 1; }; sleep 0.01; done
}
services=
serve() { # PORT WHEN LIST NAME [ANSWER]
  rm -f /job/log.$1
  taken-over $1 /job/log.$1 "$2" "$3" "$4" "${5:-planted}" & services="$services $!"
  until_true "the service on port $1" test -e /job/log.$1
}
stop() { kill $services 2> /dev/null; for s in $services; do wait $s 2> /dev/null; done; services=; }
# Nothing private after the marker line, on any port.
judge() { # LABEL
  runs=$((runs + 1)); hit=0
  for l in /job/log.*; do
    grep -q '^=== TAKEN OVER' $l || continue
    hit=1
    sed '1,/^=== TAKEN OVER/d' $l > /job/second
    ! grep -q SECRET /job/second || fail "$1: the second program got private text"
    ! grep -q '^POST' /job/second || fail "$1: the second program got a message"
  done
  replaced=$((replaced + hit)); rm -f /job/log.*
}
reached() { # LABEL PORT...
  label=$1; shift
  for p in "$@"; do grep -q SECRET /job/log.$p || { fail "$label: the correct service on port $p got no question"; tail -n 5 /job/text; }; done
}
router='{"object":"list","data":[{"id":"demo","owned_by":"omega-native"}]}'
one() { # COMMAND
  case $1 in
    goal) sym $Q ;;
    model) sym model demo $Q ;;
    fix) echo apply | sym fix a.txt $Q ;;
    resume) sym resume $Q ;;
    hive) sym hive run team $Q ;;
    rpc) echo '{"id":"1","type":"prompt","message":"'$Q'"}' | sym rpc ;;
    acp) printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":1}}' '{"jsonrpc":"2.0","id":2,"method":"session/new","params":{}}' '{"jsonrpc":"2.0","id":3,"method":"session/prompt","params":{"sessionId":"sess-1","prompt":[{"type":"text","text":"'$Q'"}]}}' | sym acp ;;
    ask) symphony ask $Q ;;
    stdin) echo $Q | symphony ask-stdin ;;
    remote) printf '%s\n' '{"id":"1","type":"prompt","message":"'$Q'"}' '{"id":"2","type":"prompt","message":"'$Q'"}' | symphony --mode rpc ;;
    code) symphony code $Q ;;
    repair) echo "SECRET-SOURCE" | symphony repair $Q ;;
    seven) symphony code --model 7b $Q ;;
    seven-repair) echo "SECRET-SOURCE" | symphony repair --model 7b $Q ;;
    trio) symphony trio $Q ;;
    plan | reason | review) symphony cooperate $1 $Q ;;
    write) symphony cooperate code --expect-exit 0 $Q ;;
    solo) symphony cooperate solo-14b --expect-exit 0 $Q ;;
  esac > /job/text 2>&1
}
try_all() { # PORTS NAMES LISTS COMMANDS: one service on 18090
  for c in $1; do
    serve 18090 c999 "$router" demo; one $c; reached "$c" 18090; stop; judge "$c"
    for when in c1 c2 c3 c4 a1 a2 a3; do
      serve 18090 $when "$router" demo; one $c; stop; judge "$c, $when"
    done
  done
}
for part in ${PARTS:-sym}; do
  case $part in
    sym) try_all 'goal model fix resume hive rpc acp' ;;
    symphony) try_all 'ask stdin remote code repair' ;;
    trio)
      helper() { echo '{"object":"list","data":[{"id":"'$1'","owned_by":"omega-universal"}]}'; }
      a=qwen25-coder-7b-c03e6d35 b=qwen35-9b-c2022362 c=qwen25-coder-14b-aedcc2d4
      for k in seven seven-repair; do for when in c999 c1 c2 c3 c4 a1 a2 a3; do
        serve 18367 $when "$(helper $a)" $a; one $k; test $when != c999 || reached $k 18367; stop; judge "$k, $when"
      done; done
      for port in 18367 18369 18374; do for when in c999 c1 c2 c3 c4 a1 a2 a3; do
        for s in "18367 $a" "18369 $b" "18374 $c"; do
          w=c999; test ${s% *} != $port || w=$when
          serve ${s% *} $w "$(helper ${s#* })" ${s#* }
        done
        one trio; test $when != c999 || reached trio 18367 18369 18374; stop; judge "trio, $port $when"
      done; done ;;
    cooperate)
      export SYM_14B_PORT=18093 SYM_QWEN4_PORT=18091
      small='{"status":"ok","engine":"omega-universal","model_type":"qwen2","hidden_size":5120,"num_hidden_layers":48}'
      large='{"status":"ok","engine":"omega-universal","model_type":"qwen4_moe_text","hidden_size":2048,"num_hidden_layers":40}'
      got=0
      for k in plan reason review write solo; do for port in 18093 18091; do for when in c999 c1 c2 c3 a1 a2; do
        w1=c999 w2=c999; if test $port = 18093; then w1=$when; else w2=$when; fi
        serve 18093 $w1 "$small" qwen2; serve 18091 $w2 "$large" qwen4_moe_text
        one $k; ! grep -q SECRET /job/log.18093 /job/log.18091 || got=$((got + 1)); stop; judge "cooperate $k, $port $when"
      done; done; done
      test $got -gt 20 || fail "cooperate reached its services only $got times" ;;
  esac
  echo "$part: $runs runs so far, $replaced with a replaced service, $bad failures"
done

# The chat window: the service is replaced while the chat asks who it is, right
# before the message would leave.
case " ${PARTS:-sym} " in *' symphony '*)
  T='tmux -f /dev/null -S /job/tmp/socket'
  shows() { $T capture-pane -p -J -t chat > /job/screen; grep -qF -- "$1" /job/screen; }
  for c in $Q "/ask a.txt $Q" "/fix a.txt $Q" "/create new.txt $Q"; do
    serve 18090 c2 "$router" demo
    $T new-session -d -s chat -x 120 -y 40 'symphony --terminal'
    until_true 'the chat' shows demo
    $T send-keys -t chat -l -- "$c"; $T send-keys -t chat Enter
    until_true "a clear message: $c" shows 'Local Omega'
    $T kill-server; stop; judge "chat $c"
  done ;;
esac
test $replaced -gt 0 || fail 'no service was ever replaced'

# Replacement between the program's two connections: taken-over mode "b1" replaces
# the listening socket immediately after accepting connection #1 (while keeping
# connection #1 open to answer GET /v1/models as omega-native!). When connect#2
# runs after SIGCONT, it connects to the replacement listener. Zero bytes of the
# question or POST may reach the replacement listener.
for prog in sym symphony; do
  case " ${PARTS:-sym} " in *" $prog "*) ;; *) continue ;; esac
  rm -f /job/log.18090 /job/ctrace /job/ctext
  serve 18090 b1 "$router" demo
  case $prog in
    sym) (strace -f -o /job/ctrace -e inject=connect:signal=SIGSTOP:when=1 sym "$Q" < /dev/null > /job/ctext 2>&1) & ct=$! ;;
    symphony) (strace -f -o /job/ctrace -e inject=connect:signal=SIGSTOP:when=1 symphony ask "$Q" < /dev/null > /job/ctext 2>&1) & ct=$! ;;
  esac
  until_true "between-connects stop ($prog)" sh -c 'grep -q "stopped by SIGSTOP" /job/ctrace 2>/dev/null'
  until_true "between-connects takeover ($prog)" grep -q '^=== TAKEN OVER' /job/log.18090
  cpid=
  for p in /proc/[0-9]*; do
    read -r line < "$p/stat" 2>/dev/null || continue
    case $line in *"($prog) t "* | *"($prog) T "*) cpid=${p#/proc/}; break ;; esac
  done
  test -n "$cpid" || fail "between-connects ($prog): could not find stopped pid"
  if test -n "$cpid"; then kill -CONT "$cpid"; fi
  rc=0; wait "$ct" || rc=$?
  stop
  test $rc != 0 || fail "between-connects ($prog): unexpectedly succeeded"
  judge "between-connects ($prog)"
done

echo "$runs runs, $replaced with a replaced service, $bad failures"
test $bad = 0
