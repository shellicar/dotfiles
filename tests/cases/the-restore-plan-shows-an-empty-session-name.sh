#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the dry run names a session called "" so it can be seen'

TMUX_ANSWERS=fake_listing

mkdir -p "$WORK/here"
panes=$(
  saved_launcher '' 1:logs 0 "$WORK/here"
  saved_launcher '' 1:logs 1 "$WORK/gone"
)
plan_for_server "$panes"
out=$(describe_plan "$panes")

assert_eq "$out" "create session: \"\"
create window: \"\":1 \"logs\" (2 panes)
    pane 0: cwd=$WORK/here
      run: start-v2.mjs
    pane 1: cwd=$WORK/gone (missing, opens in ~)
      skip start-v2.mjs: dir missing"
