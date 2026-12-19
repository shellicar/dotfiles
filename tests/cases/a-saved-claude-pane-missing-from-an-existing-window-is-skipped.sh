#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane whose index is not in the live window is skipped, saying so'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_shell main 0 0 "$WORK/a"
  saved_shell main 0 1 "$WORK/b"
  saved_claude main 0 2 "$WORK/a" "$SESSION_A"
)"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.2: skip claude: no such pane on the server"
expected='|'
actual="$(fake_typed_into 100)|$(fake_typed_into 110)"
assert_eq "$actual" "$expected"
