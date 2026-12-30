#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# "kestrel join": the workspace outlives its viewer, a viewer that stops
# reading cannot freeze the jobs, and a new join takes over from the old one.
# Each viewer is its own private tmux server. Stopping that server stands in
# for a laptop with its lid closed.
set -u
K=$BUILD/kestrel; W=$PWD; name=join$$
tm() { s=$1; shift; TMUX_TMPDIR=$W timeout 10 tmux -f /dev/null -L "$s" "$@"; }
fail() { echo "$1" >&2; exit 1; }
# view NAME [join|attach]. A viewer name is used once.
view() { views="$views $1"; tm "$1" new-session -d -x 100 -y 30 "'$K' ${2:-join} $name; sleep 60" || fail "no view $1"; }
screen_has() { n=0; while [ $n -lt 50 ]; do tm "$1" capture-pane -p | grep -q "$2" && return 0; n=$((n + 1)); sleep 0.2; done; return 1; }
server() { tm "$1" display-message -p '#{pid}'; }
count() { cat "$W/ticks" 2>/dev/null || echo 0; }
moving() { a=$(count); sleep 1; [ "$(count)" != "$a" ]; }
views=; frozen=
clean() {
  [ -n "$frozen" ] && kill -CONT "$frozen" 2>/dev/null
  for v in $views; do tm "$v" kill-server 2>/dev/null; done
  [ -s "$W/host" ] && kill "$(cat "$W/host")" 2>/dev/null
}
trap clean EXIT

view first
screen_has first shell || screen_has first 'Pane 1' || fail 'join did not open a workspace'
tm first send-keys C-b c
tm first send-keys "echo \$PPID > '$W/host'; echo bash=\${BASH_VERSION%%.*}" Enter
screen_has first 'bash=' || fail 'the pane shell did not answer'
screen_has first 'bash=[0-9]' || fail 'the pane shell is not bash'
host=$(cat "$W/host")

view declined attach
screen_has declined 'already attached' || fail 'plain attach was not declined'

# Lid closed on a quiet screen: nothing is being written, so only takeover helps.
frozen=$(server first); kill -STOP "$frozen"
view second
screen_has second 'D detach' || fail 'a new join did not take over a quiet viewer'
kill -CONT "$frozen"; frozen=

# Lid closed while a job fills the screen: the job must keep running.
tm second send-keys "i=0; while :; do i=\$((i+1)); echo \$i > '$W/ticks'; head -c 3000 /dev/urandom | base64 -w 99; done" Enter
sleep 1; moving || fail 'the job did not start'
frozen=$(server second); kill -STOP "$frozen"; sleep 12
moving || fail 'a viewer that stopped reading froze the job'
view third
screen_has third 'D detach' || fail 'could not come back'
moving || fail 'the job stopped after coming back'
kill -CONT "$frozen"; frozen=

# Losing the viewer entirely must not end the workspace.
tm third kill-server
sleep 1; kill -0 "$host" 2>/dev/null || fail 'the workspace died with its viewer'
moving || fail 'the job died with its viewer'
view last
screen_has last 'D detach' || fail 'could not rejoin'
tm last send-keys C-b q; tm last send-keys y
n=0; while kill -0 "$host" 2>/dev/null; do n=$((n + 1)); [ $n -lt 50 ] || fail 'q y did not quit'; sleep 0.2; done
rm -f "$W/host"
echo 'PASS kestrel join'
