#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'an old record holding @title, @colour, @state, @role and @status after the launcher restores with no Claude session, even when @title reads like one'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

# As saves once wrote them: eight fields, then the five options. Pane 0 has no
# launcher and a @title of the form a Claude session takes in the eighth
# field; pane 1 has the launcher and the five empty. Pane 2 is a record as
# later version 2 saves wrote them, so the same read is seen finding a session.
snap_file_v2 "$SNAP_DIR/current.snap" "$(
  snap_record main 0 code lay 0 "$WORK/a" sh '' "claude $SESSION_A" colour33 busy watcher "tail${NL}-f"
  snap_record main 0 code lay 1 "$WORK/b" node start-v2.mjs '' '' '' '' ''
  snap_record main 0 code lay 2 "$WORK/b" claude "claude $SESSION_B" claude
)"
panes=$(snapshot_panes "$(snapshot_find fake)")
plan_for_server "$panes" || fail "the plan failed"

expected="create window: main:0 \"code\" (3 panes)
    pane 0: cwd=$WORK/a
    pane 1: cwd=$WORK/b
    pane 2: cwd=$WORK/b
      run: claude --resume $SESSION_B"
actual=$(describe_plan "$panes")
assert_eq "$actual" "$expected"

execute_plan "$panes" >/dev/null || fail "the restore failed"
expected='|'
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"
