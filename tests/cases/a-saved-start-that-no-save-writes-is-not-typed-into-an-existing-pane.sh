#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved start that no save writes is never typed into an existing pane, which is not respawned, and the dry run and the restore say why'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100

fake_proc 100 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(saved_claude_as 'claude; touch pwned' '' main 0 0 "$WORK/a" "$SESSION_A")"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" 'pane 0: skip claude: the saved start is not'

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" 'pane main:0.0: skip claude: the saved start is not'

expected='|'
actual="$(fake_respawned_in 100)|$(fake_typed_into 100)"
assert_eq "$actual" "$expected"
