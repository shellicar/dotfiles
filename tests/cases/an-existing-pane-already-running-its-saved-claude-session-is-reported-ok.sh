#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane whose live pane, in a window that exists, runs that same session is reported ok and nothing is typed'

TMUX_ANSWERS='fake_listing fake_build'

# Pane 0 runs the saved session; pane 1 runs nothing and saved nothing.
fake_pane main 0 0 "$WORK/a" 100 claude
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
fake_claude_session 200 "$SESSION_A" 7100
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_shell main 0 1 "$WORK/b"
)"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" "skip window: main:0 (exists)${NL}    pane 0: ok: claude session $SESSION_A already running"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: ok: claude session $SESSION_A already running"
expected=''
actual=$(fake_typed_into 100)
assert_eq "$actual" "$expected"
