#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane idle at a shell is not resumed when its session is running in another pane, and says where'

TMUX_ANSWERS='fake_listing fake_build'

# The session was moved: pane 1 now runs it, as pid 210.
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/b" 110 claude
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 210 -zsh
fake_proc 210 7100 '' claude
fake_claude_session 210 "$SESSION_A" 7100
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_shell main 0 1 "$WORK/b"
)"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: skip claude: already running elsewhere (pid 210)"
expected=''
actual=$(fake_typed_into 100)
assert_eq "$actual" "$expected"
