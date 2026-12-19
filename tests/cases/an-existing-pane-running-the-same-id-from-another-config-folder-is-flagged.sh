#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane whose live pane runs the same session id from another config folder is flagged as differing, and nothing is typed'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100 claude

fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
fake_claude_session 200 "$SESSION_A" 7100
snap_file "$SNAP_DIR/current.snap" "$(saved_claude_as claude "$WORK/config" main 0 0 "$WORK/a" "$SESSION_A")"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: DIFFERS: saved claude session $SESSION_A, running $SESSION_A from another config folder"
expected=''
actual=$(fake_typed_into 100)
assert_eq "$actual" "$expected"
