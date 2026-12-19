#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane resumed in place is respawned with the default-command of its session through the default shell when one is set, as a new window gets'

TMUX_ANSWERS='fake_listing fake_build'

# Pane 0 was opened with a command of its own, which ran a Claude and left a
# shell; that Claude has exited.
fake_pane main 0 0 "$WORK/a" 100 sh
fake_pane main 0 1 "$WORK/b" 110
FAKE_START_COMMANDS="100${FUS}sh -c 'claude; exec sh -l'"
fake_proc 100 7000 '' -sh
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_shell main 0 1 "$WORK/b"
)"

FAKE_DEFAULT_COMMAND='exec fish -l'
APPLY=1
cmd_restore >/dev/null 2>&1

expected='/bin/zsh -c exec fish -l'
actual=$(fake_respawned_ran 100)
assert_eq "$actual" "$expected"
