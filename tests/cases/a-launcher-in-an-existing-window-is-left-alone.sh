#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved launcher pane in a window that exists is left alone, though a Claude pane beside it is resumed'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_launcher main 0 0 "$WORK/a"
  saved_claude main 0 1 "$WORK/b" "$SESSION_A"
)"

APPLY=1
cmd_restore >/dev/null 2>&1
expected="|claude --resume $SESSION_A$NL"
actual="$(fake_typed_into 100)|$(fake_typed_into 110; printf x)"
actual=${actual%x}
assert_eq "$actual" "$expected"
