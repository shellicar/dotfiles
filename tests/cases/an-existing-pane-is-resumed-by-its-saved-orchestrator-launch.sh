#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane idle at a shell whose Claude was saved with orchestrator-launch gets the launcher, its project and the session id typed, as the dry run shows'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100

fake_proc 100 7000 '' -zsh
start='/w/bin/orchestrator-launch --project /w/p'
snap_file "$SNAP_DIR/current.snap" "$(saved_claude_as "$start" /w/config main 0 0 "$WORK/a" "$SESSION_A")"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" "    pane 0: resume: $start --resume $SESSION_A"

APPLY=1
cmd_restore >/dev/null 2>&1
expected="$start --resume $SESSION_A$NL|"
actual="$(fake_typed_into 100; printf '|')"
assert_eq "$actual" "$expected"
