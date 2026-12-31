#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Prove that a save or undo that fails partway never damages a file and that
# undo always matches disk:
#   1. Small full disk (/small, 64 KiB tmpfs)
#   2. Forced syscall errors (EIO / ENOSPC) at every write/sync/rename syscall
#   3. SIGKILL at every single system call
#   4. Frozen lock holders (.sym/lock, .sym/todo.lock, target file lock) give up
#      with a clear message
# test/inside/box.sh runs this with --size 65536 --tmpfs /small.
set -u
bad=0
fail() { echo "FAIL: $*"; bad=$((bad + 1)); }
export SYM_HOME=/job/history

# --------------------------------------------------------- 1. Small full disk
mkdir -p /small/proj; cd /small/proj
# Build an 8 KiB original payload and a 24 KiB replacement payload using only /bin/sh.
s="ORIG0123456789ab"
s="$s$s"; s="$s$s"; s="$s$s"; s="$s$s"; s="$s$s"; s="$s$s"; s="$s$s"; s="$s$s"; s="$s$s"
printf 'HEAD%s' "$s" > /job/orig.txt
b="NEWW0123456789ab"
b="$b$b"; b="$b$b"; b="$b$b"; b="$b$b"; b="$b$b"; b="$b$b"; b="$b$b"; b="$b$b"; b="$b$b"
printf '%s%s%s' "$b" "$b" "$b" > /job/big.txt
cat /job/orig.txt > a.txt
chmod 750 a.txt
# Fill /small so a.txt (8 KiB) fits, backup (8 KiB) fits, but 24 KiB temp hits ENOSPC.
head -c 45056 /dev/zero > /small/filler 2>/dev/null || true

# 1a. sym write on existing file hits ENOSPC
rc=0; sym write a.txt "$(cat /job/big.txt)" > /job/out 2> /job/err || rc=$?
test $rc != 0 || fail 'full disk write existing unexpectedly succeeded'
cmp -s a.txt /job/orig.txt || fail 'full disk write existing damaged a.txt'
test "$(stat -c %a a.txt)" = 750 || fail "full disk write changed mode to $(stat -c %a a.txt)"
test -z "$(ls -A | grep '^\.sym-')" || fail 'full disk write left temp file behind'

# 1b. sym edit on existing file hits ENOSPC
rc=0; sym edit a.txt "HEAD" "$(cat /job/big.txt)" > /job/out 2> /job/err || rc=$?
test $rc != 0 || fail 'full disk edit existing unexpectedly succeeded'
cmp -s a.txt /job/orig.txt || fail 'full disk edit existing damaged a.txt'
test -z "$(ls -A | grep '^\.sym-')" || fail 'full disk edit left temp file behind'

# 1c. sym write on new file hits ENOSPC
rc=0; sym write new.txt "$(cat /job/big.txt)" > /job/out 2> /job/err || rc=$?
test $rc != 0 || fail 'full disk write new unexpectedly succeeded'
test ! -e new.txt || fail 'full disk write new left partial new.txt'
test -z "$(ls -A | grep '^\.sym-')" || fail 'full disk write new left temp file behind'

# 1d. sym undo on full disk never damages post-edit file; after freeing space, undo succeeds
rm -f /small/filler
sym edit a.txt "HEAD" "EDIT" > /dev/null || fail 'setup edit on /small'
cat a.txt > /job/edited.txt
# Fill every remaining byte of /small
head -c 65536 /dev/zero > /small/filler 2>/dev/null || true
rc=0; sym undo > /job/out 2> /job/err || rc=$?
test $rc != 0 || fail 'full disk undo unexpectedly succeeded'
cmp -s a.txt /job/edited.txt || fail 'full disk undo damaged a.txt'
test -z "$(ls -A | grep '^\.sym-')" || fail 'full disk undo left temp file behind'
rm -f /small/filler
sym undo > /dev/null 2> /job/err || fail "undo after freeing space failed: $(cat /job/err)"
cmp -s a.txt /job/orig.txt || fail 'undo after freeing space did not restore original'
test "$(stat -c %a a.txt)" = 750 || fail 'undo after freeing space lost file permissions'
echo "1. Full-disk checks done (bad=$bad)"

# --------------------------------------------------------- helpers for 2 & 3
w=/job/proj
mkdir -p $w
# Modes:
#   write-new     : base=absent, pre=absent, post="NEWDATA"
#   write-existing: base="BASE", pre="STEP1", post="STEP2" (has prior edit in journal!)
#   edit-existing : base="BASE", pre="STEP1", post="STEP2" (has prior edit in journal!)
#   undo-existing : base="BASE", pre="STEP2" (head=2), post="STEP1" (head=1 -> undo -> "BASE")
#   undo-created  : base="BASE" (other.txt), pre=created "CREATED", post=absent
prep() {
  rm -rf $w /job/trace /job/text
  mkdir -p $w
  cd $w
  case $1 in
    write-new)
      ;;
    write-existing)
      printf '%s' 'BASE' > f.txt
      sym write f.txt STEP1 > /dev/null
      ;;
    edit-existing)
      printf '%s' 'BASE' > f.txt
      sym write f.txt STEP1 > /dev/null
      ;;
    undo-existing)
      printf '%s' 'BASE' > f.txt
      sym write f.txt STEP1 > /dev/null
      sym write f.txt STEP2 > /dev/null
      ;;
    undo-created)
      printf '%s' 'OTHER' > other.txt
      sym write other.txt OTHER2 > /dev/null
      sym write f.txt CREATED > /dev/null
      ;;
  esac
}

run_op() { # OP STRACE_ARGS...
  op=$1; shift
  case $op in
    write-new)      strace -o /job/trace "$@" sym write f.txt NEWDATA > /job/text 2>&1 ;;
    write-existing) strace -o /job/trace "$@" sym write f.txt STEP2 > /job/text 2>&1 ;;
    edit-existing)  strace -o /job/trace "$@" sym edit f.txt STEP1 STEP2 > /job/text 2>&1 ;;
    undo-existing)  strace -o /job/trace "$@" sym undo > /job/text 2>&1 ;;
    undo-created)   strace -o /job/trace "$@" sym undo > /job/text 2>&1 ;;
  esac
}

# Verify file integrity AND that sym undo matches disk after any error or SIGKILL.
verify_state() { # OP LABEL
  op=$1; label=$2
  case $op in
    write-new)
      if test ! -e f.txt; then
        # Pre-state: f.txt absent. sym undo must report nothing to undo (and recover cleanly).
        if sym undo > /job/uout 2>&1; then fail "$label: undo succeeded when nothing was created"; fi
        test ! -e f.txt || fail "$label: undo created f.txt"
      else
        got=$(cat f.txt)
        test "$got" = NEWDATA || { fail "$label: damaged f.txt ($got)"; return; }
        sym undo > /job/uout 2>&1 || { fail "$label: undo failed when NEWDATA on disk: $(cat /job/uout)"; return; }
        test ! -e f.txt || fail "$label: undo did not remove f.txt"
      fi
      ;;
    write-existing | edit-existing)
      test -f f.txt || { fail "$label: f.txt disappeared"; return; }
      got=$(cat f.txt)
      if test "$got" = STEP1; then
        # Pre-state: STEP1 on disk; prior edit (BASE -> STEP1) must still undo cleanly!
        sym undo > /job/uout 2>&1 || { fail "$label: prior undo failed when STEP1 on disk: $(cat /job/uout)"; return; }
        test "$(cat f.txt)" = BASE || fail "$label: prior undo did not restore BASE (got $(cat f.txt))"
      elif test "$got" = STEP2; then
        # Post-state: STEP2 on disk; first undo must restore STEP1, second undo must restore BASE!
        sym undo > /job/uout 2>&1 || { fail "$label: undo failed when STEP2 on disk: $(cat /job/uout)"; return; }
        test "$(cat f.txt)" = STEP1 || fail "$label: first undo did not restore STEP1 (got $(cat f.txt))"
        sym undo > /job/uout 2>&1 || { fail "$label: second undo failed: $(cat /job/uout)"; return; }
        test "$(cat f.txt)" = BASE || fail "$label: second undo did not restore BASE (got $(cat f.txt))"
      else
        fail "$label: DAMAGED f.txt (got '$got')"
      fi
      ;;
    undo-existing)
      test -f f.txt || { fail "$label: f.txt disappeared"; return; }
      got=$(cat f.txt)
      if test "$got" = STEP2; then
        # Pre-state: undo did not commit yet; running sym undo must restore STEP1 then BASE!
        sym undo > /job/uout 2>&1 || { fail "$label: retry undo failed when STEP2 on disk: $(cat /job/uout)"; return; }
        test "$(cat f.txt)" = STEP1 || fail "$label: retry undo did not restore STEP1 (got $(cat f.txt))"
        sym undo > /job/uout 2>&1 || { fail "$label: second undo failed: $(cat /job/uout)"; return; }
        test "$(cat f.txt)" = BASE || fail "$label: second undo did not restore BASE (got $(cat f.txt))"
      elif test "$got" = STEP1; then
        # Post-state: undo committed; next sym undo must restore BASE!
        sym undo > /job/uout 2>&1 || { fail "$label: next undo failed when STEP1 on disk: $(cat /job/uout)"; return; }
        test "$(cat f.txt)" = BASE || fail "$label: next undo did not restore BASE (got $(cat f.txt))"
      else
        fail "$label: DAMAGED f.txt (got '$got')"
      fi
      ;;
    undo-created)
      if test -f f.txt; then
        got=$(cat f.txt)
        test "$got" = CREATED || { fail "$label: DAMAGED f.txt (got '$got')"; return; }
        sym undo > /job/uout 2>&1 || { fail "$label: retry undo-created failed: $(cat /job/uout)"; return; }
        test ! -e f.txt || fail "$label: retry undo-created did not remove f.txt"
        sym undo > /job/uout 2>&1 || { fail "$label: undo other.txt failed: $(cat /job/uout)"; return; }
        test "$(cat other.txt)" = OTHER || fail "$label: undo did not restore other.txt"
      else
        # Post-state: f.txt removed; next sym undo must restore other.txt!
        sym undo > /job/uout 2>&1 || { fail "$label: undo other.txt after removed f.txt failed: $(cat /job/uout)"; return; }
        test "$(cat other.txt)" = OTHER || fail "$label: undo did not restore other.txt"
      fi
      ;;
  esac
  # After recovery + undo, no temp files may remain in the project folder.
  left=$(ls -A $w | grep '^\.sym-' || true)
  test -z "$left" || fail "$label: leftover temp file: $left"
}

# --------------------------------------------------------- 2. Forced syscall errors
err_steps=0
for op in write-new write-existing edit-existing undo-existing undo-created; do
  prep $op
  run_op $op -e trace=openat,write,fchmod,fsync,renameat,renameat2,linkat,unlinkat,ftruncate || fail "$op: baseline failed"
  sed -n 's/^\([a-z_0-9]*\)(.*/\1/p' /job/trace | sort > /job/names
  : > /job/calls; last=; n=0
  while read -r name; do test "$name" = "$last" || n=0; n=$((n + 1)); last=$name; echo "$name $n" >> /job/calls; done < /job/names
  k=0
  while read -r name n; do
    k=$((k + 1)); err_steps=$((err_steps + 1))
    prep $op
    run_op $op -e inject=$name:error=EIO:when=$n || true
    verify_state $op "EIO $op $name#$n"
  done < /job/calls
  test $k -gt 5 || fail "$op: only $k error points found"
done
echo "2. Forced EIO checks done ($err_steps points, bad=$bad)"

# --------------------------------------------------------- 3. SIGKILL at EVERY syscall
kill_steps=0
for op in write-new write-existing edit-existing undo-existing undo-created; do
  prep $op
  run_op $op -e trace=all || fail "$op: kill baseline failed"
  sed -n 's/^\([a-z_0-9]*\)(.*/\1/p' /job/trace | grep -v '^exit\|^execve' | sort > /job/names
  : > /job/calls; last=; n=0
  while read -r name; do test "$name" = "$last" || n=0; n=$((n + 1)); last=$name; echo "$name $n" >> /job/calls; done < /job/names
  k=0
  while read -r name n; do
    k=$((k + 1)); kill_steps=$((kill_steps + 1))
    prep $op
    run_op $op -e inject=$name:signal=SIGKILL:when=$n || true
    verify_state $op "SIGKILL $op $name#$n"
  done < /job/calls
  test $k -gt 20 || fail "$op: only $k kill points found"
done
echo "3. SIGKILL at every syscall done ($kill_steps points, bad=$bad)"

# --------------------------------------------------------- 4. Frozen lock holders give up clearly
rm -rf $w/* $w/.sym /job/ready /job/go
cd $w
printf '%s' 'LOCKED' > a.txt
sym write a.txt LOCKED2 > /dev/null
sym todo add item1 > /dev/null

# 4a. Hold .sym/lock -> write, edit, undo must time out with clear message
swap lock .sym/lock /job/ready /job/go & holder=$!
n=0; until test -e /job/ready; do n=$((n + 1)); test $n -lt 2000 || break; sleep 0.01; done
for cmd in 'write b.txt x' 'edit a.txt LOCKED2 LOCKED3' 'undo'; do
  rc=0; timeout 10 sym $cmd > /job/out 2> /job/err || rc=$?
  test $rc != 0 && test $rc != 124 || fail "held .sym/lock: sym $cmd exited $rc"
  grep -qi 'timed out.*lock' /job/err || { fail "held .sym/lock: sym $cmd unclear message: $(cat /job/err)"; }
done
test "$(cat a.txt)" = LOCKED2 && test ! -e b.txt || fail 'held .sym/lock: files changed'
: > /job/go; wait $holder; rm -f /job/ready /job/go

# 4b. Hold .sym/todo.lock -> todo add and todo list must time out with clear message
swap lock .sym/todo.lock /job/ready /job/go & holder=$!
n=0; until test -e /job/ready; do n=$((n + 1)); test $n -lt 2000 || break; sleep 0.01; done
for cmd in 'todo add item2' 'todo list'; do
  rc=0; timeout 10 sym $cmd > /job/out 2> /job/err || rc=$?
  test $rc != 0 && test $rc != 124 || fail "held .sym/todo.lock: sym $cmd exited $rc"
  grep -qi 'timed out.*todo lock' /job/err || { fail "held .sym/todo.lock: sym $cmd unclear message: $(cat /job/err)"; }
done
: > /job/go; wait $holder; rm -f /job/ready /job/go

# 4c. Hold target file lock (a.txt) -> edit and undo must time out with clear message
swap lock a.txt /job/ready /job/go & holder=$!
n=0; until test -e /job/ready; do n=$((n + 1)); test $n -lt 2000 || break; sleep 0.01; done
for cmd in 'edit a.txt LOCKED2 LOCKED3' 'undo'; do
  rc=0; timeout 10 sym $cmd > /job/out 2> /job/err || rc=$?
  test $rc != 0 && test $rc != 124 || fail "held target lock: sym $cmd exited $rc"
  grep -qi 'timed out.*file lock' /job/err || { fail "held target lock: sym $cmd unclear message: $(cat /job/err)"; }
done
test "$(cat a.txt)" = LOCKED2 || fail 'held target lock: a.txt changed'
: > /job/go; wait $holder; rm -f /job/ready /job/go

# Verify normal undo still works immediately once lock is released
sym undo > /dev/null 2> /job/err || fail "undo after lock release failed: $(cat /job/err)"
test "$(cat a.txt)" = LOCKED || fail 'undo after lock release did not restore LOCKED'
echo "4. Lock-timeout checks done (bad=$bad)"

# ----------------------------------------------------- 5. Files over a million bytes
rm -rf $w; mkdir -p $w; cd $w
head -c 2500000 /dev/zero | tr '\0' x > /job/large.txt
printf 'HEAD' | cat - /job/large.txt > large.txt; cat large.txt > /job/large-before.txt
sym edit large.txt HEAD EDIT > /dev/null 2> /job/err || fail "large edit failed: $(cat /job/err)"
printf 'EDIT' | cat - /job/large.txt | cmp -s - large.txt || fail 'large edit wrote the wrong bytes'
sym undo > /dev/null 2> /job/err || fail "large undo failed: $(cat /job/err)"
cmp -s large.txt /job/large-before.txt || fail 'large undo did not restore the file'
echo "5. Large-file checks done (bad=$bad)"
echo "save-safe summary: $err_steps EIO points, $kill_steps SIGKILL points, $bad failures"
test $bad = 0
