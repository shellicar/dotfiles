#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane is not resumed into a live pane that is busy: a shell running something, or a program that is not a shell'

TMUX_ANSWERS='fake_listing fake_build'

# Pane 0's shell runs a sleep in the background, so tmux still reports the
# shell as its foreground; pane 1 was started on vim, which has no children.
# A pane idle at a shell (2) is resumed, so the restore is seen looking at
# existing panes.
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/a" 110 vim
fake_pane main 0 2 "$WORK/b" 120 bash
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' sleep 100
fake_proc 110 7000 '' vim notes
fake_proc 120 7000 '' -bash
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_claude main 0 1 "$WORK/a" "$SESSION_B"
  saved_claude main 0 2 "$WORK/b" "$SESSION_C"
)"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: skip claude: the pane is busy: its shell is running something"
assert_contains "$out" "pane main:0.1: skip claude: the pane is busy: not at a shell"
expected="||claude --resume $SESSION_C"
actual="$(fake_typed_into 100)|$(fake_typed_into 110)|$(fake_typed_into 120)"
assert_eq "$actual" "$expected"
