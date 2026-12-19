#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude saved with no config folder is not resumed while its session runs elsewhere with CLAUDE_CONFIG_DIR naming ~/.claude'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100

# The pane is idle at a shell. Pid 300, in no pane of this server, is the
# Claude running the same session id.
fake_proc 100 7000 '' -zsh
fake_proc 300 7100 '' claude
fake_proc_env 300 "CLAUDE_CONFIG_DIR=$HOME/.claude"
fake_claude_session 300 "$SESSION_A" 7100
snap_file "$SNAP_DIR/current.snap" "$(saved_claude main 0 0 "$WORK/a" "$SESSION_A")"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: skip claude: already running elsewhere (pid 300)"
expected=''
actual=$(fake_typed_into 100)
assert_eq "$actual" "$expected"
