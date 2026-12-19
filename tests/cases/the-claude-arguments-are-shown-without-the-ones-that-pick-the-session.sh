#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the dry run and the restore show the arguments a Claude session was started with, without the program and the ones that pick a session'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

# Pane 0 keeps three of its options; pane 1 keeps nothing, so shows no line;
# pane 2 keeps --verbose, which follows a bare -r and is not its id, and drops
# the = forms of --resume and --session-id; pane 3, with nothing but -r, shows
# no line.
panes=$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A" \
    --model opus --resume "$SESSION_B" -c --session-id "$SESSION_C" 'two words' "it's"
  saved_claude main 0 1 "$WORK/a" "$SESSION_A" --continue
  saved_claude main 0 2 "$WORK/a" "$SESSION_A" "--resume=$SESSION_B" "--session-id=$SESSION_C" -r --verbose
  saved_claude main 0 3 "$WORK/a" "$SESSION_A" -r
)
plan_for_server "$panes" || fail "the plan failed"

expected="create window: main:0 \"code\" (4 panes)
    pane 0: cwd=$WORK/a
      run: claude --resume $SESSION_A
      started with, not passed again: --model opus 'two words' 'it'\\''s'
    pane 1: cwd=$WORK/a
      run: claude --resume $SESSION_A
    pane 2: cwd=$WORK/a
      run: claude --resume $SESSION_A
      started with, not passed again: --verbose
    pane 3: cwd=$WORK/a
      run: claude --resume $SESSION_A"
actual=$(describe_plan "$panes")
assert_eq "$actual" "$expected"

expected="pane main:0.0: ran claude --resume $SESSION_A
  started with, not passed again: --model opus 'two words' 'it'\\''s'
pane main:0.1: ran claude --resume $SESSION_A
pane main:0.2: ran claude --resume $SESSION_A
  started with, not passed again: --verbose
pane main:0.3: ran claude --resume $SESSION_A"
actual=$(execute_plan "$panes")
assert_eq "$actual" "$expected"
