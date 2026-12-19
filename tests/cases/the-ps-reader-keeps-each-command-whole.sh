#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'without /proc, one ps table is read and each command is kept whole'

# This is the reader a Mac uses. The table is what `ps -ww -axo
# pid=,ppid=,command=` prints: right-aligned pids, then the command with its
# own spaces. Whether a Mac's ps prints exactly this is not tested here.
PS_CALLS=$WORK/ps-calls
ps() {
  echo x >> "$PS_CALLS"
  [ "$*" = '-ww -axo pid=,ppid=,command=' ] || fail "unexpected: ps $*"
  printf '%s\n' \
    '    1     0 /sbin/launchd' \
    '  510     1 -zsh' \
    '  620   510 node   /Users/me/very long/server.mjs  --x' \
    ' 6201   620 /bin/sleep 5' \
    '   62   510 node other.mjs'
}

PROC_ROOT=$WORK/no-proc
process_reader
assert_eq "$READER" ps
assert_eq "$(ps_command 620)" 'node   /Users/me/very long/server.mjs  --x'
assert_eq "$(ps_children 510)" "620${NL}62"
assert_eq "$(ps_children 62)" ''

assert_eq "$(walk_tree 510)" "510 -zsh
620 node   /Users/me/very long/server.mjs  --x
62 node other.mjs
6201 /bin/sleep 5"
assert_eq "$(wc -l < "$PS_CALLS" | tr -d ' ')" 1
