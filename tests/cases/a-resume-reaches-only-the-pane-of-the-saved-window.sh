#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane is matched to the live pane in its own window, not to a pane with the same pane index in another window'

TMUX_ANSWERS='fake_listing fake_build'

# Window 0, listed first, has a pane at the same pane index as the saved one
# in window 1.
fake_pane main 0 0 "$WORK/b" 100
fake_pane main 0 1 "$WORK/b" 105
fake_pane main 1:logs 0 "$WORK/a" 110
fake_pane main 1:logs 1 "$WORK/a" 120
for p in 100 105 110 120; do fake_proc "$p" 7000 '' -zsh; done
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 1:logs 0 "$WORK/a" "$SESSION_A"
  saved_shell main 1:logs 1 "$WORK/a"
)"

APPLY=1
cmd_restore >/dev/null 2>&1
expected="|claude --resume $SESSION_A$NL|"
actual="$(fake_typed_into 100)|$(fake_typed_into 110; printf '|')"
assert_eq "$actual" "$expected"
