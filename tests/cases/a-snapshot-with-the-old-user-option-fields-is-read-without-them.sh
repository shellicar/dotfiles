#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a version 2 snapshot whose records carry @title, @colour, @state, @role and @status is read, the launcher in place and the window whole'

FAKE_SESSIONS="\$0${FUS}main"
FAKE_WINDOWS="\$0${FUS}0"
tmux_says() { fake_listing "$@" || fail "unexpected: tmux $*"; }

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

# Records as a save wrote them while the five options were saved: eight fields,
# then @title, @colour, @state, @role, @status. Pane 0 has no launcher and every
# option set, a newline in @status; pane 1 has a launcher and an empty @status,
# so its record ends in US; pane 2 has no launcher and every option empty, so
# its record ends in six US, the shape most saved records have.
dir=$(snapshot_dir fake)
mkdir -p "$dir"
snap_file "$dir/current.snap" "$(
  snap_record main 3 logs lay 0 /a sh '' 'Build logs' colour33 busy watcher "tail${NL}-f"
  snap_record main 3 logs lay 1 /b node start-v2.mjs 'Build logs' colour33 busy role ''
  snap_record main 3 logs lay 2 /c sh '' '' '' '' '' ''
)"

file=$(snapshot_find fake) || fail "the file was refused"
panes=$(snapshot_panes "$file")
assert_eq "$(count_records "$panes")" 3

parse_pane "${panes%%"$RS"*}" || fail "the first record did not parse"
assert_eq "$P_PIDX" 0
assert_eq "$P_PATH" /a
assert_eq "$P_CMD" sh
assert_eq "$P_LAUNCHER" ''

rest=${panes#*"$RS"}
rest=${rest#"$NL"}
parse_pane "${rest%%"$RS"*}" || fail "the second record did not parse"
assert_eq "$P_PIDX" 1
assert_eq "$P_PATH" /b
assert_eq "$P_LAUNCHER" start-v2.mjs

rest=${rest#*"$RS"}
rest=${rest#"$NL"}
parse_pane "${rest%%"$RS"*}" || fail "the third record did not parse"
assert_eq "$P_PIDX" 2
assert_eq "$P_PATH" /c
assert_eq "$P_CMD" sh
assert_eq "$P_LAUNCHER" ''

# One window of three panes, not split at the newline in @status.
assert_eq "$(snapshot_windows "$panes")" "$(snap_line main 3 logs 3)"

plan_for_server "$panes" || fail "the plan failed"
assert_eq "$PLAN" "$(snap_line create-window main 3 logs 3)$NL"
