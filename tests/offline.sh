#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# File tools, history, guides and protocols without an AI service.
# Started by tests/run.sh, inside a private empty folder.
set -eu
sym=$BUILD/sym
d=$PWD
export SYM_HOME=$d/first; umask 077
"$sym" write demo original; "$sym" edit demo original changed
test "$("$sym" read demo)" = changed; "$sym" grep demo changed | grep '^1:changed$'
"$sym" undo; test "$(cat demo)" = original
echo newer >demo; if "$sym" undo; then exit 1; fi; grep -qx newer demo
ln -s demo alias; if "$sym" write alias other; then exit 1; fi; grep -qx newer demo
if "$sym" adapter /bin/cat forbidden; then exit 1; fi
test "$("$sym" adapter /bin/cat --allow permitted)" = permitted
if SYM_MIC_PERMISSION=deny "$sym" voice --allow-mic; then exit 1; fi
if "$sym" browser open file:///example; then exit 1; fi
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"read_file","arguments":{"path":"demo","offset":1,"max_bytes":3}}}' | "$sym" mcp | jq -e '.result.content[0].text == "ewe"'
printf '%s\n' '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"read_file","arguments":{"path":"alias"}}}' | "$sym" mcp | jq -e '.result.isError'
printf '%s\n' '{"id":"state","type":"get_state"}' | "$sym" rpc | jq -e '.success and .id=="state"'
printf '%s\n' '{"id":"m","type":"get_messages"}' '{"id":"d","type":"get_session_stats"}' '{"id":"c","type":"get_commands"}' | "$sym" --mode=rpc | jq -es '.[0].type=="ready" and .[1].data.messages==[] and .[2].data.totalMessages==0 and .[3].error=="Unknown command: get_commands"'
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":1}}' '{"jsonrpc":"2.0","id":2,"method":"session/new","params":{}}' | "$sym" acp | jq -es '.[0].result.protocolVersion==1 and .[1].result.sessionId!=null'
mkdir share; "$sym" enroll "$d/share"; "$sym" note first-draft
export SYM_HOME=$d/second; "$sym" enroll "$d/share"; "$sym" resume | grep first-draft
mv share offline; "$sym" note second-draft; mv offline share; "$sym" sync
SYM_HOME=$d/first "$sym" export | grep second-draft
diff -r first/events second/events; diff -r share/events first/events
"$sym" forget --local; test -z "$(ls second/events)"; test ! -e second/sync_peers
"$sym" export | grep 'No saved turns'; test -n "$(ls share/events)"
export SYM_HOME=$d/first; f=$(ls share/events | head -1); echo conflict >"share/events/$f"
if "$sym" sync; then exit 1; fi; grep -qx conflict "share/events/$f"
if grep -qx conflict "first/events/$f"; then exit 1; fi
id=$(ls first/events | head -1); "$sym" resume --turn "$id" | cmp - "first/events/$id"
if "$sym" resume --turn ../demo; then exit 1; fi
if printf "no\n" | SYM_STT=/bin/true "$sym" voice; then exit 1; fi
printf "%s\n" '{"id":"trial","type":"get_state"}' | "$sym" --mode rpc | jq -es '.[0].type=="ready" and .[1].success and .[1].id=="trial"'
test "$(SYM_EXTENSIONS=/usr/bin "$sym" extension echo test)" = test
"$sym" guide user > "$d/user.md"; "$sym" guide show docs/handbook/README.md | cmp - "$d/user.md"
for ch in $(grep -oE '\([0-9]{2}-[a-z0-9-]+\.md\)' "$d/user.md" | tr -d '()' | sort -u); do
  "$sym" guide show "$ch" > "$d/ch.md"
  "$sym" guide show "docs/handbook/$ch" | cmp - "$d/ch.md"
done
test "$(grep -oE '\([0-9]{2}-[a-z0-9-]+\.md\)' "$d/user.md" | tr -d '()' | sort -u | wc -l)" = 3
"$sym" guide agent > "$d/agent.md"; "$sym" guide show docs/ASSISTANT.md | cmp - "$d/agent.md"
"$sym" guide user list > "$d/user.list"
grep -qx 'Symphony.md' "$d/user.list"; grep -qx 'docs/handbook/README.md' "$d/user.list"
grep -qx 'docs/omega/TUTORIAL.md' "$d/user.list"
if grep -qx 'docs/ASSISTANT.md' "$d/user.list"; then exit 1; fi
"$sym" guide agent list > "$d/agent.list"
grep -qx 'docs/ASSISTANT.md' "$d/agent.list"
if grep -qx 'Symphony.md' "$d/agent.list"; then exit 1; fi
if grep -qx 'docs/handbook/README.md' "$d/agent.list"; then exit 1; fi
rc=0; "$sym" guide user bogus >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; "$sym" guide agent bogus >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; "$sym" guide user list extra >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; "$sym" guide show missing/doc.md >/dev/null 2>&1 || rc=$?; test "$rc" = 1
rc=0; "$sym" guide show 01-getting >/dev/null 2>&1 || rc=$?; test "$rc" = 1
rc=0; "$sym" guide show ../LICENSE >/dev/null 2>&1 || rc=$?; test "$rc" = 1
rc=0; "$sym" guide show ../README.md >/dev/null 2>&1 || rc=$?; test "$rc" = 1
"$sym" guide show tutorial > "$d/tutorial.md"; test -s "$d/tutorial.md"
exp="$("$sym" guide export "$d/book")"; test "$exp" = "$d/book/contents.md"
test "$(stat -c %a "$d/book/contents.md")" = 444
grep -q 'docs/handbook/README.md' "$d/book/contents.md"
grep -q 'docs/ASSISTANT.md' "$d/book/contents.md"
grep -q 'Symphony.md' "$d/book/contents.md"
for lnk in $(grep -oE '\]\([^)]+\.md\)' "$d/book/contents.md" | sed 's/^\](\(.*\))$/\1/' | sort -u); do
  test -f "$d/book/$lnk"; test "$(stat -c %a "$d/book/$lnk")" = 444
done
for ch in $(grep -oE '\([0-9]{2}-[a-z0-9-]+\.md\)' "$d/user.md" | tr -d '()' | sort -u); do
  test -f "$d/book/docs/handbook/$ch"; test "$(stat -c %a "$d/book/docs/handbook/$ch")" = 444
  grep -q '\[Contents\](../../contents.md)' "$d/book/docs/handbook/$ch"
done
head -c "$(wc -c < "$d/user.md")" "$d/book/docs/handbook/README.md" | cmp - "$d/user.md"
grep -q '\[Contents\](../../contents.md)' "$d/book/docs/handbook/README.md"
test "$("$sym" guide export "$d/book")" = "$d/book/contents.md"
rc=0; "$sym" guide export ../escape >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; "$sym" guide export >/dev/null 2>&1 || rc=$?; test "$rc" = 64
ln -s "$d/book" "$d/book_link"
rc=0; "$sym" guide export "$d/book_link" >/dev/null 2>&1 || rc=$?; test "$rc" = 74
mkdir "$d/book_sym"; echo keep > "$d/target.txt"; ln -s "$d/target.txt" "$d/book_sym/contents.md"
rc=0; "$sym" guide export "$d/book_sym" >/dev/null 2>&1 || rc=$?; test "$rc" = 74
grep -qx keep "$d/target.txt"
mkdir "$d/book_sym2"; ln -s "$d/target.txt" "$d/book_sym2/Symphony.md"
rc=0; "$sym" guide export "$d/book_sym2" >/dev/null 2>&1 || rc=$?; test "$rc" = 74
test -L "$d/book_sym2/Symphony.md"; grep -qx keep "$d/target.txt"
cp "$BUILD/test/ws_mock" "$d/ws_mock"
cp "$BUILD/test/dm_mock" "$d/dm_mock"
"$d/ws_mock" "$d/open.sock" "$d/open.req" ok 2 & wpid=$!
i=0; while [ ! -S "$d/open.sock" ] && [ "$i" -lt 50 ]; do i=$((i + 1)); sleep 0.02; done; test -S "$d/open.sock"
out1="$(TERN_WINDOW_SOCKET="$d/open.sock" TERN_WINDOW_PANE=42 "$sym" guide open "$d/openbook")"
test "$out1" = "$d/openbook/contents.md"
out2="$(TERN_WINDOW_SOCKET="$d/open.sock" env -u TERN_WINDOW_PANE "$sym" guide open "$d/openbook" 01-getting-started.md)"
test "$out2" = "$d/openbook/docs/handbook/01-getting-started.md"
wait "$wpid"
jq -es --arg p1 "$d/openbook/contents.md" --arg p2 "$d/openbook/docs/handbook/01-getting-started.md" \
  'length==2 and .[0].files[0].path==$p1 and .[0].place=="default" and .[0].pane==42 and .[0].wait==false and .[1].files[0].path==$p2 and (.[1]|has("pane")|not) and .[1].wait==false' "$d/open.req"
"$d/ws_mock" "$d/fail.sock" "$d/fail.req" fail 1 & wpid=$!
i=0; while [ ! -S "$d/fail.sock" ] && [ "$i" -lt 50 ]; do i=$((i + 1)); sleep 0.02; done; test -S "$d/fail.sock"
rc=0; TERN_WINDOW_SOCKET="$d/fail.sock" "$sym" guide open "$d/openbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 1
wait "$wpid"
"$d/dm_mock" "$d/dm_ok.sock" "$d/dm_ok.req" ok 2 & wpid=$!
i=0; while [ ! -S "$d/dm_ok.sock" ] && [ "$i" -lt 50 ]; do i=$((i + 1)); sleep 0.02; done; test -S "$d/dm_ok.sock"
dout1="$(env -u TERN_WINDOW_SOCKET -u TERN_WINDOW_PANE TERN_PANE_SOCKET="$d/dm_ok.sock" TERN_PANE=60129542198 TERN_WINDOW_KEY="" "$sym" guide open "$d/dmbook" contents)"
test "$dout1" = "$d/dmbook/contents.md"
dout2="$(env -u TERN_WINDOW_SOCKET -u TERN_PANE_SOCKET -u TERN_PANE KESTREL_DAEMON_SOCKET="$d/dm_ok.sock" "$sym" guide open relbook tutorial)"
test "$dout2" = "$d/relbook/docs/omega/TUTORIAL.md"
wait "$wpid"
jq -es --arg p1 "$d/dmbook/contents.md" --arg p2 "$dout2" \
  'length==2 and .[0].files[0].path==$p1 and .[0].place=="default" and .[0].pane==60129542198 and .[0].wait==false and .[1].files[0].path==$p2 and (.[1]|has("pane")|not) and .[1].wait==false' "$d/dm_ok.req"
"$d/dm_mock" "$d/dm_unr.sock" "$d/dm_unr.req" unrouted 1 & wpid=$!
i=0; while [ ! -S "$d/dm_unr.sock" ] && [ "$i" -lt 50 ]; do i=$((i + 1)); sleep 0.02; done; test -S "$d/dm_unr.sock"
rc=0; env -u TERN_WINDOW_SOCKET TERN_PANE_SOCKET="$d/dm_unr.sock" TERN_PANE=77 "$sym" guide open "$d/dmbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 69
wait "$wpid"
"$d/dm_mock" "$d/dm_fail.sock" "$d/dm_fail.req" fail 1 & wpid=$!
i=0; while [ ! -S "$d/dm_fail.sock" ] && [ "$i" -lt 50 ]; do i=$((i + 1)); sleep 0.02; done; test -S "$d/dm_fail.sock"
rc=0; env -u TERN_WINDOW_SOCKET TERN_PANE_SOCKET="$d/dm_fail.sock" "$sym" guide open "$d/dmbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 1
wait "$wpid"
rc=0; env -u TERN_WINDOW_SOCKET -u TERN_PANE_SOCKET -u KESTREL_DAEMON_SOCKET -u TERN_DAEMON_SOCKET "$sym" guide open "$d/openbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 69
rc=0; env -u TERN_WINDOW_SOCKET TERN_PANE_SOCKET="$d/missing.sock" "$sym" guide open "$d/openbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 74
rc=0; env -u TERN_WINDOW_SOCKET TERN_PANE_SOCKET="$d/dm_ok.sock" TERN_PANE=abc "$sym" guide open "$d/openbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; TERN_WINDOW_SOCKET="$d/missing.sock" "$sym" guide open "$d/openbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 74
rc=0; TERN_WINDOW_SOCKET="$d/open.sock" TERN_WINDOW_PANE=abc "$sym" guide open "$d/openbook" user >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; TERN_WINDOW_SOCKET="$d/open.sock" "$sym" guide open "$d/openbook" missing/doc.md >/dev/null 2>&1 || rc=$?; test "$rc" = 1
printf '%s\n' \
  '{"jsonrpc":"2.0","id":10,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"guide_list","arguments":{"scope":"user"}}}' \
  '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"guide_list","arguments":{"scope":"agent"}}}' \
  '{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"guide_list","arguments":{"scope":"user","filter":"01-getting"}}}' \
  '{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{"name":"guide_show","arguments":{"name":"user","max_bytes":200}}}' \
  '{"jsonrpc":"2.0","id":15,"method":"tools/call","params":{"name":"guide_show","arguments":{"name":"01-getting-started.md","offset":0,"max_bytes":200}}}' \
  '{"jsonrpc":"2.0","id":16,"method":"tools/call","params":{"name":"guide_show","arguments":{"name":"tutorial","max_bytes":200}}}' \
  '{"jsonrpc":"2.0","id":17,"method":"tools/call","params":{"name":"guide_search","arguments":{"query":"argview","max_bytes":4096}}}' \
  '{"jsonrpc":"2.0","id":18,"method":"tools/call","params":{"name":"guide_list","arguments":{"scope":"bogus"}}}' \
  '{"jsonrpc":"2.0","id":19,"method":"tools/call","params":{"name":"guide_show","arguments":{"name":"../LICENSE"}}}' \
  '{"jsonrpc":"2.0","id":20,"method":"tools/call","params":{"name":"guide_search","arguments":{"query":""}}}' \
  '{"jsonrpc":"2.0","id":21,"method":"tools/call","params":{"name":"guide_search","arguments":{"query":"zzz_nonexistent_token_999"}}}' \
  | "$sym" mcp > "$d/mcp_guides.json"
jq -es 'length==12 and (.[0].result.tools|length)==8 and (.[0].result.tools|map(.name)|index("guide_list")!=null and index("guide_show")!=null and index("guide_search")!=null and index("desktop_preview")!=null) and .[1].result.isError==false and (.[1].result.content[0].text|contains("docs/handbook/README.md")) and (.[1].result.content[0].text|contains("docs/ASSISTANT.md")|not) and .[2].result.isError==false and (.[2].result.content[0].text|contains("docs/ASSISTANT.md")) and (.[2].result.content[0].text|contains("Symphony.md")|not) and .[3].result.content[0].text=="docs/handbook/01-getting-started.md\n" and .[4].result.isError==false and (.[4].result.content[0].text|contains("Omega handbook")) and .[5].result.isError==false and (.[5].result.content[0].text|contains("Chapter 1: Getting started")) and .[6].result.isError==false and (.[6].result.content[0].text|length)>20 and .[7].result.isError==false and (.[7].result.content[0].text|contains("docs/ASSISTANT.md")) and .[8].error.code==-32602 and .[9].result.isError==true and .[10].error.code==-32602 and .[11].result.isError==true' "$d/mcp_guides.json"
"$sym" guide tsp user > "$d/tsp_user.bin"
grep -qa 'tsp;o;{"id":"sym-guide","mode":"flow"' "$d/tsp_user.bin"
grep -qa 'tsp;x;{"id":"sym-guide","keep":true}' "$d/tsp_user.bin"
awk 'BEGIN{RS="\033\\\\"} /tsp;f;/{sub(/^.*tsp;f;/,""); print}' "$d/tsp_user.bin" | jq -e '.sf=="sym-guide" and .s==1 and .ops[0][4].c[0].c[0].p.text=="docs/handbook/README.md" and (.ops[0][4].c[0].c[1].p.text|contains("Omega handbook"))'
"$sym" guide tsp user list > "$d/tsp_ulist.bin"
awk 'BEGIN{RS="\033\\\\"} /tsp;f;/{sub(/^.*tsp;f;/,""); print}' "$d/tsp_ulist.bin" | jq -e '(.ops[0][4].c[0].c[1].p.text|contains("docs/handbook/README.md")) and (.ops[0][4].c[0].c[1].p.text|contains("docs/ASSISTANT.md")|not)'
"$sym" guide tsp show 01-getting-started.md > "$d/tsp_ch1.bin"
awk 'BEGIN{RS="\033\\\\"} /tsp;f;/{sub(/^.*tsp;f;/,""); print}' "$d/tsp_ch1.bin" | jq -e '.ops[0][4].c[0].c[0].p.text=="docs/handbook/01-getting-started.md" and (.ops[0][4].c[0].c[1].p.text|contains("Chapter 1: Getting started"))'
"$sym" guide tsp show docs/omega/REFERENCE.md > "$d/tsp_big.bin"
awk 'BEGIN{RS="\033\\\\"} /tsp;f;/{sub(/^.*tsp;f;(c=sg[0-9]+;(m=1;)?)?/,""); printf "%s", $0}' "$d/tsp_big.bin" | jq -e '.sf=="sym-guide" and .ops[0][4].c[0].c[0].p.text=="docs/omega/REFERENCE.md" and (.ops[0][4].c[0].c[1].p.text|length)>10000'
# The reference is long enough to need several frames.
test "$(grep -oa 'tsp;f;c=sg' "$d/tsp_big.bin" | wc -l)" -ge 2
"$sym" guide tsp search argview > "$d/tsp_search.bin"
awk 'BEGIN{RS="\033\\\\"} /tsp;f;/{sub(/^.*tsp;f;/,""); print}' "$d/tsp_search.bin" | jq -e '.ops[0][4].c[0].c[1].p.text|contains("docs/ASSISTANT.md")'
"$sym" guide tsp tutorial > "$d/tsp_tutorial.bin"
awk 'BEGIN{RS="\033\\\\"} /tsp;f;/{sub(/^.*tsp;f;/,""); print}' "$d/tsp_tutorial.bin" | jq -e '.sf=="sym-guide" and (.ops[0][4].c[0].c[1].p.text|length)>20'
rc=0; "$sym" guide tsp show missing/doc.md >/dev/null 2>&1 || rc=$?; test "$rc" = 1
rc=0; "$sym" guide tsp bogus >/dev/null 2>&1 || rc=$?; test "$rc" = 64
printf '\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"b_tut","act":"tutorial"}\033\\\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"b_agent","act":"agent"}\033\\\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"body","act":"link","value":"omega:docs/handbook/01-getting-started.md"}\033\\\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"b_back","act":"back"}\033\\\033_tsp;e;{"ev":"change","sf":"sym-tui","id":"qbox","value":"argview"}\033\\\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"body","act":"link","value":"omega:docs/omega/TUTORIAL.md"}\033\\\033_tsp;e;{"ev":"change","sf":"sym-tui","id":"qbox","value":"argview"}\033\\\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"b_back","act":"back"}\033\\\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"qbox","act":"submit","value":"argview"}\033\\\033_tsp;e;{"ev":"action","sf":"sym-tui","id":"b_quit","act":"quit"}\033\\' | "$sym" guide tui user > "$d/tui.bin"
grep -qa 'tsp;o;{"id":"sym-tui","mode":"screen"' "$d/tui.bin"
grep -qa 'tsp;s;{"sf":"sym-tui","name":"main"' "$d/tui.bin"
grep -qa 'tsp;x;{"id":"sym-tui","keep":false}' "$d/tui.bin"
awk 'BEGIN{RS="\033\\\\"} /tsp;f;/{sub(/^.*tsp;f;/,""); print}' "$d/tui.bin" | jq -es 'length==9 and .[0].s==1 and .[0].ops[0][4].c[1].k=="el" and .[0].ops[0][4].c[1].p.tag=="input" and .[0].ops[0][4].c[2].k=="scroll" and (.[0].ops[0][4].c[2].c[0].c[1].p.text|contains("omega:docs/handbook/01-getting-started.md")) and .[1].s==2 and .[1].ops[0][2].text=="docs/omega/TUTORIAL.md" and .[2].s==3 and .[2].ops[0][2].text=="docs/ASSISTANT.md" and .[3].s==4 and .[3].ops[0][2].text=="docs/handbook/01-getting-started.md" and (.[3].ops[1][2].text|contains("Chapter 1: Getting started")) and .[4].s==5 and .[4].ops[0][2].text=="docs/ASSISTANT.md" and .[5].s==6 and (.[5].ops[1][2].text|contains("omega:docs/ASSISTANT.md")) and .[6].s==7 and .[6].ops[0][2].text=="docs/omega/TUTORIAL.md" and .[7].s==8 and (.[7].ops[1][2].text|contains("omega:docs/ASSISTANT.md")) and .[8].s==9 and (.[8].ops[1][2].text|contains("omega:docs/ASSISTANT.md"))'
echo "Offline integration checks passed"
