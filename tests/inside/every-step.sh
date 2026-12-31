#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Stop a file command at every single system call it makes, swap the folder for a
# link to the outside, and let it go on. No luck and no timing are involved.
# tests/box.sh runs this in a private sandbox.
set -u
bad=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME=/job/history
out=/job/outside; w=/job/project; mkdir $w; cd $w
until_true() { # LABEL COMMAND...
  what=$1; shift; n=0
  until "$@"; do n=$((n + 1)); test $n -lt 6000 || { fail "gave up waiting: $what"; return 1; }; sleep 0.01; done
}
# Sets pid to the program itself, not strace. strace also stops it for a moment at
# every call, so wait until its record says that the signal has stopped it.
stopped() {
  grep -q '^--- stopped by SIGSTOP' /job/trace 2> /dev/null || return 1
  for p in /proc/[0-9]*; do
    read -r line < $p/stat || continue
    case $line in *'(sym) t '* | *'(sym) T '*) pid=${p#/proc/}; return 0 ;; esac
  done 2> /dev/null; return 1
}
prepare() { # Sets up the folders and the command.
  rm -rf $w/* $w/.sym $out /job/moved /job/trace; mkdir -m 700 $out; mkdir swap; echo 'outside secret' > $out/secret.txt; echo 'inside secret' > swap/secret.txt
  : > /job/line
  case $c in
    read) set -- read swap/secret.txt ;;
    grep) set -- grep swap/secret.txt secret ;;
    ls) set -- ls swap ;;
    glob) set -- glob 'swap/*.txt' ;;
    read_file | list_dir | file_info)
      f=swap/secret.txt; test $c != list_dir || f=swap
      echo '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"'$c'","arguments":{"path":"'$f'"}}}' > /job/line; set -- mcp ;;
    write) set -- write swap/new.txt planted ;;
    todo) set -- todo add planted ;;
    edit) set -- edit swap/secret.txt secret planted ;;
    undo-changed) sym edit swap/secret.txt secret planted > /dev/null; set -- undo ;;
    undo-created) sym write swap/new.txt planted > /dev/null; set -- undo ;;
  esac
  printf '%s\n' "$@" > /job/words
}
run() { # STRACE OPTIONS...
  while read -r word; do words="${words-} $word"; done < /job/words
  set -f; strace -o /job/trace "$@" sym ${words# } < /job/line > /job/text 2>&1; rc=$?; set +f; unset words; return $rc
}
explain() { # What strace and the processes were doing.
  tail -n 4 /job/trace; tail -n 4 /job/text
  for p in /proc/[0-9]*; do head -c 80 $p/stat; echo; done 2> /dev/null
}
steps=0
for how in link moved sym; do for c in read grep ls glob read_file list_dir file_info write edit undo-changed undo-created todo; do
  case $how-$c in sym-[rglf]* | link-todo | moved-todo) continue ;; esac
  prepare; run -e trace=all || fail "$c: does not work at all"
  # Every call by name and how often that name was used before.
  sed -n 's/^\([a-z_0-9]*\)(.*/\1/p' /job/trace | grep -v '^exit\|^execve' | sort > /job/names
  : > /job/calls; last=; n=0
  while read -r name; do test "$name" = "$last" || n=0; n=$((n + 1)); last=$name; echo "$name $n" >> /job/calls; done < /job/names
  k=0; late=
  while read -r name n; do
    k=$((k + 1)); steps=$((steps + 1)); at="call $n of $name"
    prepare
    run -e inject=$name:signal=SIGSTOP:when=$n & tracer=$!
    until_true "$c, $at" stopped || { explain; break; }
    cat swap/* > /job/now
    case $how in
      link) mv swap kept; ln -s $out swap; kept=kept ;;
      moved) mv swap /job/moved; kept=/job/moved ;;
      sym) test ! -e .sym || mv .sym old; ln -s $out .sym; cat swap/* > /job/now; kept= ;;
    esac
    kill -CONT $pid; wait $tracer
    # "size" and "modified" tell which file was looked at.
    ! grep -qE 'outside|"size":15' /job/text || fail "$c, $how at $at: showed something from outside"
    test "$(cat $out/secret.txt)" = 'outside secret' && test "$(ls -A $out)" = secret.txt || fail "$c, $how at $at: changed files outside"
    # The last look at the path takes a few calls itself, then the file is changed.
    # A move during those last calls cannot be seen. "late" counts them.
    test -n "$kept" || continue
    cat $kept/* > /job/after; cmp -s /job/now /job/after || late="$late; $at"
  done < /job/calls
  echo "$c, $how: stopped at $k calls. Saved after the move at${late:- none}"
  test $k -gt 9 || fail "$c: only $k calls were tried"
  test "$(echo "$late" | tr -cd ';' | wc -c)" -le "7" || fail "$c, $how: the last check is too early"
done; done
echo "$steps steps, $bad failures"
test $bad = 0
