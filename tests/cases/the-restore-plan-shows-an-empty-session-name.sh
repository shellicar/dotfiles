#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the dry run names a session called "" so it can be seen'

TMUX_ANSWERS=fake_listing

mkdir -p "$WORK/here"
panes=$(
  saved_claude '' 1:logs 0 "$WORK/here" "$SESSION_A"
  saved_claude '' 1:logs 1 "$WORK/gone" "$SESSION_A"
)
plan_for_server "$panes"
out=$(describe_plan "$panes")

assert_eq "$out" "create session: \"\"
create window: \"\":1 \"logs\" (2 panes)
    pane 0: cwd=$WORK/here
      run: claude --resume $SESSION_A
    pane 1: cwd=$WORK/gone (missing, opens in ~)
      skip claude --resume $SESSION_A: dir missing"
