#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane is resumed while a Claude in another config folder runs a session with the same id'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100

# The pane is idle at a shell. Pid 300, in no pane of this server, is the
# Claude running the same session id. The saved folder holds a file for its pid
# too, left by a Claude that had the pid before.
fake_proc 100 7000 '' -zsh
fake_proc 300 7100 '' claude
fake_claude_session 300 "$SESSION_A" 7100
fake_claude_session 300 "$SESSION_A" 5000 cli "$WORK/config"
snap_file "$SNAP_DIR/current.snap" "$(saved_claude_as claude "$WORK/config" main 0 0 "$WORK/a" "$SESSION_A")"

APPLY=1
cmd_restore >/dev/null 2>&1
expected="CLAUDE_CONFIG_DIR=$WORK/config claude --resume $SESSION_A$NL|"
actual="$(fake_typed_into 100; printf "|")"
assert_eq "$actual" "$expected"
