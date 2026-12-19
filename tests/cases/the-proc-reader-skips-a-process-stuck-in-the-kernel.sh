#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the /proc reader walks children of every thread and skips a process with a thread in state D'

# A /proc laid out as Linux lays it out: stat per thread, children per thread,
# cmdline NUL-separated.
proc() { # <pid> <comm> <state per thread...>
  local pid comm tid
  pid=$1 comm=$2
  shift 2
  tid=$pid
  for state in "$@"; do
    mkdir -p "$PROC_ROOT/$pid/task/$tid"
    printf '%s (%s) %s 1 1 1\n' "$tid" "$comm" "$state" > "$PROC_ROOT/$pid/task/$tid/stat"
    : > "$PROC_ROOT/$pid/task/$tid/children"
    tid=$((tid + 1))
  done
}

# 10: the shell. Its second thread (11) has child 20. 20 runs a script, its
# comm holding ') D (' to catch a state read by splitting.
proc 10 zsh S S
printf '20 ' > "$PROC_ROOT/10/task/11/children"
printf 'zsh\000' > "$PROC_ROOT/10/cmdline"
proc 20 'a) D (b' S
printf 'node\000/x/server.mjs\000--resume\000' > "$PROC_ROOT/20/cmdline"

process_reader
assert_eq "$READER" proc
assert_eq "$(proc_command 20)" 'node /x/server.mjs --resume'
assert_eq "$(walk_tree 10)" "10 zsh${NL}20 node /x/server.mjs --resume"

# The same script with one thread stuck in D: its cmdline is not read.
proc 30 node S D
printf 'node\000/x/server.mjs\000' > "$PROC_ROOT/30/cmdline"
printf '30' > "$PROC_ROOT/10/task/10/children"
: > "$PROC_ROOT/10/task/11/children"
assert_eq "$(proc_command 30)" ''
assert_eq "$(walk_tree 10)" "10 zsh${NL}30 "

# A process that has exited has no directory, and reads as nothing.
assert_eq "$(proc_command 99)" ''
