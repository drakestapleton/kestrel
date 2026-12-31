#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Damaged and unusual editor messages. Each must get the right answer, and text
# must reach the AI service unchanged. Every case is followed by a second
# message, which proves the program still runs and wrote nothing extra.
# The case list was informed by the suite in mehdifanai/blood-acp (MIT).
set -u
bad=0; n=0
export SYM_HOME=/job/state SYM_BACKEND_PORT=18977
mkdir -m 700 /job/state; mkdir /job/project; cd /job/project
log=/job/requests; : > $log
mock-ai 18977 $log omega-native planted & service=$!
i=0; until grep -q ":$(printf %04X 18977) 00000000:0000 0A " /proc/net/tcp; do
  i=$((i + 1)); test $i -lt 300 || { echo 'the simulated service did not start'; exit 1; }; sleep 0.1
done
rep() { printf "%${2}s" '' | sed "s/ /$1/g"; }
alive='{"jsonrpc":"2.0","id":99,"error":{"code":-32601,"message":"Method not found"}}'
send() { # The message is in ../frame
  { echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":1}}'
    echo '{"jsonrpc":"2.0","id":2,"method":"session/new","params":{"cwd":"/job/project"}}'
    cat ../frame; printf '\n%s\n' '{"jsonrpc":"2.0","id":99,"method":"x/unknown"}'; } | sym acp > ../all 2>&1
  sed 1,2d ../all > ../out
}
wrong() { bad=$((bad + 1)); printf 'FAIL %s: %s\n' "$1" "$(head -c 300 ../out)"; }
# In a message, %b turns \\ into \ and \0NNN into one raw byte.
answer() { # NAME EXPECTED-START MESSAGE. An empty expectation means no answer.
  n=$((n + 1)); printf '%b' "$3" > ../frame; send
  { test -z "$2" || printf '%s\n' "$2"; printf '%s\n' "$alive"; } > ../want
  sed 's/,"message":"[^"]*"}}$/}/; s/"result":.*/"result"/' ../out > ../a
  sed 's/,"message":"[^"]*"}}$/}/; s/"result":.*/"result"/' ../want > ../b
  cmp -s ../a ../b || wrong "$1"
}
err() { answer "$1" "{\"jsonrpc\":\"2.0\",\"id\":$2,\"error\":{\"code\":$3,\"message\":\"\"}}" "$4"; }
ok() { answer "$1" '{"jsonrpc":"2.0","id":7,"result":{}}' "$2"; }
reaches() { # NAME TEXT-IN-REQUEST BLOCKS
  n=$((n + 1)); : > $log
  printf '{"jsonrpc":"2.0","id":7,"method":"session/prompt","params":{"sessionId":"sess-1","prompt":%b}}' "$3" > ../frame; send
  printf '%b' "\"$2\"" > ../want
  if ! grep -qF -f ../want $log || ! grep -q '"stopReason":"end_turn"' ../out; then
    wrong "$1"; grep '"messages"' $log | head -c 600; echo
  fi
}
new() { printf '{"jsonrpc":"2.0","id":7,"method":"session/new","params":%s}' "$1"; }
prompt() { printf '{"jsonrpc":"2.0","id":7,"method":"session/prompt","params":{%s}}' "$1"; }

reaches escaped_text 'caf\0303\0251 \0360\0237\0232\0200 end' '[{"type":"text","text":"caf\\u00e9 \\ud83d\\ude80 end"}]'
reaches raw_text '\0303\0251 \0360\0237\0232\0200' '[{"type":"text","text":"\0303\0251 \0360\0237\0232\0200"}]'
reaches file_link 'see\\n[a b.txt](file:///a%20b.txt)' '[{"type":"text","text":"see"},{"type":"resource_link","name":"a b.txt","uri":"file:///a%20b.txt"}]'
reaches blocks_300 "$(rep 'y\\\\n' 299)y" "[$(rep '{"type":"text","text":"y"},' 299){\"type\":\"text\",\"text\":\"y\"}]"

ok byte_order_mark "\0357\0273\0277$(new '{"cwd":"/tmp"}')"
ok new_without_cwd "$(new '{}')"
answer answer_text_id '' '{"jsonrpc":"2.0","id":"r1","result":{"ok":true}}'
answer answer_null_id '' '{"jsonrpc":"2.0","id":null,"error":{"code":1,"message":"x"}}'
answer notification '' '{"jsonrpc":"2.0","method":"custom/x","params":{}}'

err lone_high null -32700 "$(new '{"cwd":"/\\uD800-"}')"
err lone_low null -32700 "$(new '{"cwd":"/\\uDC00-"}')"
err high_then_letter null -32700 "$(new '{"cwd":"/\\uD800\\u0041"}')"
err byte_ff null -32700 "$(new '{"cwd":"/\0377"}')"
err utf8_cut null -32700 "$(new '{"cwd":"/\0342\0202"}')"
err utf8_overlong null -32700 "$(new '{"cwd":"/\0300\0257"}')"
err utf8_surrogate null -32700 "$(new '{"cwd":"/\0355\0240\0200"}')"
err utf8_too_high null -32700 "$(new '{"cwd":"/\0364\0220\0200\0200"}')"
err depth_65 null -32700 "$(new "$(rep '[' 64)$(rep ']' 64)")"
err id_twice null -32600 '{"jsonrpc":"2.0","id":7,"id":8,"method":"session/new","params":{}}'
err cwd_twice 7 -32602 "$(new '{"cwd":"/tmp","\\u0063wd":"/"}')"
err no_method 7 -32600 '{"jsonrpc":"2.0","id":7}'
err init_no_params 7 -32602 '{"jsonrpc":"2.0","id":7,"method":"initialize"}'
err init_text_version 7 -32602 '{"jsonrpc":"2.0","id":7,"method":"initialize","params":{"protocolVersion":"1"}}'
err cwd_relative 7 -32602 "$(new '{"cwd":"a/b"}')"
err cwd_number 7 -32602 "$(new '{"cwd":5}')"
err mcp_object 7 -32602 "$(new '{"cwd":"/tmp","mcpServers":{}}')"
err prompt_empty 7 -32602 "$(prompt '"sessionId":"sess-1","prompt":[]')"
err prompt_image_only 7 -32602 "$(prompt '"sessionId":"sess-1","prompt":[{"type":"image","data":"AA"}]')"
err prompt_bad_block 7 -32602 "$(prompt '"sessionId":"sess-1","prompt":[{"type":"text","text":"ok"},{"type":"text","text":1}]')"

kill $service
echo "$((n - bad)) of $n messages handled correctly"
test $bad = 0
