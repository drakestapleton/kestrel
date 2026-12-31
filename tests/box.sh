#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# Run one full-screen test in a private sandbox: no network, its own terminals,
# and /job as the only writable folder.
#   box.sh PROGRAM [more bwrap options]
set -eu
program=$1; shift
mkdir -p home tmp
for tool in dash tmux ln rmdir stty tty cat chmod env false true grep wc ls cmp printf head tr sort timeout test sha256sum basename pwd mkdir mv rm tail sleep strace time sed find stat; do
  path=/usr/bin/$tool
  test -x "$path" || { echo "This test needs $path." >&2; exit 1; }
  set -- "$@" --ro-bind "$path" "/bin/$tool"
done
libs=/usr/lib/aarch64-linux-gnu
test -d "$libs" || { echo "This test expects the Debian and Ubuntu library folder $libs." >&2; exit 1; }
if test -d /usr/lib/locale; then set -- "$@" --ro-bind /usr/lib/locale /usr/lib/locale; fi
exec bwrap --unshare-all --die-with-parent --clearenv --dev /dev --proc /proc --bind "$PWD" /job \
  "$@" --symlink dash /bin/sh --symlink ../bin /usr/bin \
  --ro-bind "$libs" /lib/aarch64-linux-gnu --ro-bind /lib/ld-linux-aarch64.so.1 /lib/ld-linux-aarch64.so.1 \
  --ro-bind /etc/passwd /etc/passwd --ro-bind /etc/group /etc/group --ro-bind /usr/share/terminfo /usr/share/terminfo \
  --ro-bind "$BUILD/kestrel" /bin/kestrel --ro-bind "$BUILD/symphony" /bin/symphony --ro-bind "$program" /bin/check \
  --chdir /job --setenv HOME /job/home --setenv TMPDIR /job/tmp --setenv PATH /bin --setenv SHELL /bin/sh \
  --setenv LC_ALL C.UTF-8 --setenv TERM xterm-256color --setenv PS1 'kw> ' /bin/check
