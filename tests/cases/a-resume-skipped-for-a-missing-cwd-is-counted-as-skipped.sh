#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a planned resume whose saved cwd is gone is not respawned, and the summary counts it skipped, not resumed'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/gone" "$SESSION_A"
  saved_shell main 0 1 "$WORK/b"
)"

APPLY=1
out=$(cmd_restore 2>&1)
assert_contains "$out" "pane main:0.0: skip claude --resume $SESSION_A: dir missing"
assert_contains "$out" "claude panes in existing windows: 0 resumed, 0 ok, 0 differ, 1 skipped"

expected='|'
actual="$(fake_respawned_in 100)|$(fake_typed_into 100)"
assert_eq "$actual" "$expected"
