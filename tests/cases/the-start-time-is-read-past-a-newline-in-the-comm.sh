#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a process start time is read from field 22 of its stat when its comm holds a newline'

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

# A comm can be set to anything, a newline included, which puts the fields
# after it on the stat file's second line.
PROC_ROOT=$WORK/proc
mkdir -p "$PROC_ROOT/50"
printf '50 (two\nlines) S 1 1 1 0 -1 0 0 0 0 0 0 0 0 0 20 0 1 0 7100 0 0\n' > "$PROC_ROOT/50/stat"

expected=7100
actual=$(proc_start_time 50)
assert_eq "$actual" "$expected"
