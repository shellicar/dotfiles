#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane whose live pane runs a different session is flagged, and nothing is typed'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100 claude
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
fake_claude_session 200 "$SESSION_B" 7100
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_shell main 0 1 "$WORK/b"
)"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" "    pane 0: DIFFERS: saved claude session $SESSION_A, running $SESSION_B"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: DIFFERS: saved claude session $SESSION_A, running $SESSION_B"
expected=''
actual=$(fake_typed_into 100)
assert_eq "$actual" "$expected"
