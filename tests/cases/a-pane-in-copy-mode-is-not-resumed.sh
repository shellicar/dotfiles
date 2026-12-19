#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane whose live pane is in copy mode is skipped, saying so, and another pane in the same restore is still resumed'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100 zsh copy-mode
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_claude main 0 1 "$WORK/b" "$SESSION_B"
)"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" "    pane 0: skip claude: the pane is in copy mode"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: skip claude: the pane is in copy mode"

expected="|$WORK/b|claude --resume $SESSION_B"
actual="$(fake_respawned_in 100)|$(fake_respawned_in 110)|$(fake_typed_into 110)"
assert_eq "$actual" "$expected"
