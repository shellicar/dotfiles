#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude session id that is not a UUID, or is one with a line after it, is never respawned or typed into an existing pane'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/a" 110
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "\$(touch $WORK/pwned)"
  saved_claude main 0 1 "$WORK/a" "$SESSION_A${NL}\$(touch $WORK/pwned)"
)"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" 'pane main:0.0: skip claude: the saved session id is not a UUID'
assert_contains "$out" 'pane main:0.1: skip claude: the saved session id is not a UUID'

expected='||||'
actual="$(fake_respawned_in 100)|$(fake_typed_into 100)|$(fake_respawned_in 110)|$(fake_typed_into 110)|"
assert_eq "$actual" "$expected"
