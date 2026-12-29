#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Stored chats, their folders and desktop previews.
# Started by tests/run.sh, inside a private empty folder.
set -eu
sym=$BUILD/sym; d=$PWD/chats; mkdir -m 700 "$d"
timeout 45 "$BUILD/test/restart" --driver "$d"
"$sym" desktop preview 'scroll down' | grep -qx 'Preview only\. Would scroll down one step in the selected pane\.'
"$sym" desktop guide 'next tab' | grep -qx "Guide only\. In this window's tab bar, select the tab to the right of the active tab\."
rc=0; "$sym" desktop drive 'scroll down' >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; "$sym" desktop preview 'bad command' >/dev/null 2>&1 || rc=$?; test "$rc" = 64
rc=0; "$sym" sessions export '../bad' >/dev/null 2>&1 || rc=$?; test "$rc" = 64
id=$(basename "$(ls "$d"/.symphony-sessions/sess-* | head -1)")
rc=0; "$sym" sessions export "$id" --session-dir "$d" >/dev/null 2>&1 || rc=$?; test "$rc" = 73
(cd "$d" && "$sym" sessions export "$id" --session-dir "$d") | grep -q '"sha256":'
(cd "$d" && "$sym" sessions forget "$id" --session-dir "$d")
rc=0; (cd "$d" && "$sym" sessions export "$id" --session-dir "$d") >/dev/null 2>&1 || rc=$?; test "$rc" = 73
open=$(mktemp -d /tmp/sym-open.XXXXXXXX); trap 'rm -rf "$open"' EXIT
chmod 775 "$open"
rc=0; "$sym" --mode rpc --no-tools --tools 'read,grep,bash,write' --no-skills --no-rules --no-extensions --no-lsp --no-title --model omega-router/auto --system-prompt /never --session-dir "$open" </dev/null >/dev/null 2>&1 || rc=$?; test "$rc" = 73
mkdir -m 700 "$open/private"; mkdir -m 775 "$open/private/sessions"
rc=0; "$sym" --mode rpc --no-tools --tools 'read,grep,bash,write' --no-skills --no-rules --no-extensions --no-lsp --no-title --model omega-router/auto --system-prompt /never --session-dir "$open/private/sessions" </dev/null >/dev/null || rc=$?; test "$rc" = 0
"$sym" sessions export current --session-dir "$open/private/sessions" | grep -q '"sha256":'
"$sym" sessions forget current --session-dir "$open/private/sessions"
echo "PASS Symphony CLI session and desktop checks"
