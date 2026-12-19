#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane is matched to the live pane in its own session, not to a pane with the same window and pane index in another session'

TMUX_ANSWERS='fake_listing fake_build'

# work, listed first, has a pane at the same window and pane index as the
# saved one in main.
FAKE_SESSIONS="\$1${FUS}work
\$0${FUS}main"
fake_pane work 0 0 "$WORK/b" 100
fake_pane main 0 0 "$WORK/a" 110
fake_pane main 0 1 "$WORK/a" 120
for p in 100 110 120; do fake_proc "$p" 7000 '' -zsh; done
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_shell main 0 1 "$WORK/a"
)"

APPLY=1
cmd_restore >/dev/null 2>&1
expected="|claude --resume $SESSION_A$NL|"
actual="$(fake_typed_into 100)|$(fake_typed_into 110; printf '|')"
assert_eq "$actual" "$expected"
