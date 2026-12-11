#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a thread in state D is found from a stat file with no newline at its end, or with a newline inside its comm, and its process is skipped'

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

PROC_ROOT=$WORK/proc
mkdir -p "$PROC_ROOT/self"
: > "$PROC_ROOT/self/stat"

# 30's second thread is in D, and its stat has no newline at the end. 40's
# only thread is in D, and its comm holds a newline, so the state is on the
# stat file's second line. /proc ends a stat with a newline, but a thread's
# comm can be set to anything.
mkdir -p "$PROC_ROOT/30/task/30" "$PROC_ROOT/30/task/31" "$PROC_ROOT/40/task/40"
printf '30 (node) S 1 1 1\n' > "$PROC_ROOT/30/task/30/stat"
printf '31 (node) D 1 1 1' > "$PROC_ROOT/30/task/31/stat"
printf 'node\000/x/start-v2.mjs\000' > "$PROC_ROOT/30/cmdline"
printf '40 (two\nlines) D 1 1 1\n' > "$PROC_ROOT/40/task/40/stat"
printf 'node\000/x/start-v2.mjs\000' > "$PROC_ROOT/40/cmdline"

expected='|'
actual="$(proc_command 30)|$(proc_command 40)"
assert_eq "$actual" "$expected"
