#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane whose live pane is idle at a shell, its session running nowhere, gets claude --resume and its id typed'

TMUX_ANSWERS='fake_listing fake_build'

# Pane 0's Claude has exited and left its shell; its file is still there.
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 '' -zsh
fake_claude_session 200 "$SESSION_A" 7100
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A" --model opus
  saved_shell main 0 1 "$WORK/b"
)"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" "    pane 0: resume: claude --resume $SESSION_A${NL}      started with, not passed again: --model opus"
expected=''
actual=$(fake_typed_into 100)
assert_eq "$actual" "$expected"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: ran claude --resume $SESSION_A"
expected="claude --resume $SESSION_A$NL|"
actual="$(fake_typed_into 100; printf '|')"
assert_eq "$actual" "$expected"
expected=''
actual=$(fake_typed_into 110)
assert_eq "$actual" "$expected"
