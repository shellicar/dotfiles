#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'previous.snap keeps the last layout that differed, however many unchanged saves follow'

FAKE_SESSIONS="\$0${FUS}work"
tmux_says() {
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_option "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_display "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

PROC_ROOT=$WORK/proc
mkdir -p "$PROC_ROOT/self"
: > "$PROC_ROOT/self/stat"

dir=$(snapshot_dir fake)
pane() { # <pane index> <cwd> <pid>
  printf '$0%s0%scode%slay%s%s%s%s%ssh%s%s' "$FUS" "$FUS" "$FUS" "$FUS" "$1" "$FUS" "$2" "$FUS" "$FUS" "$3"
}

# The layout worth keeping: three panes.
FAKE_PANES="$(pane 0 /a 101)
$(pane 1 /b 102)
$(pane 2 /c 103)"
save_server >/dev/null 2>&1 || fail "the three-pane save failed"
good=$(cat "$dir/current.snap")

# Closed down to one pane by accident, then saved on every tick after.
FAKE_PANES=$(pane 0 /a 101)
save_server >/dev/null 2>&1 || fail "the first one-pane save failed"
assert_eq "$(cat "$dir/previous.snap")" "$good"
# The ticks are minutes apart, so the saved line differs from one save to the
# next; only the panes are the same. Aged here, as the cases run in one minute.
age() {
  sed '2s/.*/saved 2000-01-01 00:00/' "$dir/current.snap" > "$dir/aged" &&
    mv "$dir/aged" "$dir/current.snap"
}
age
save_server >/dev/null 2>&1 || fail "the second one-pane save failed"
age
save_server >/dev/null 2>&1 || fail "the third one-pane save failed"
assert_eq "$(cat "$dir/previous.snap")" "$good"
assert_eq "$(sed 1,2d "$dir/current.snap")" "$(snap_record work 0 code lay 0 /a sh '')"

# A change to the panes, here only a pane's folder, rotates again.
lone=$(cat "$dir/current.snap")
FAKE_PANES=$(pane 0 /b 101)
save_server >/dev/null 2>&1 || fail "the save after the folder change failed"
assert_eq "$(cat "$dir/previous.snap")" "$lone"
