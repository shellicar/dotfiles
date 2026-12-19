#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved config folder that is relative or holds a control character is never typed, into a rebuilt pane or an existing one, and the restore says why'

TMUX_ANSWERS='fake_listing fake_build'

# Window 0 exists, idle at a shell; window 1 is rebuilt.
fake_pane main 0 0 "$WORK/a" 100
fake_proc 100 7000 '' -zsh
mkdir -p "$WORK/c"
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude_as claude "/w/x${NL}touch pwned" main 0 0 "$WORK/a" "$SESSION_A"
  saved_claude_as claude "/w/x$(printf '\003')touch pwned" main 1 0 "$WORK/b" "$SESSION_A"
  saved_claude_as claude config main 1 1 "$WORK/c" "$SESSION_A"
)"

APPLY=1
out=$(cmd_restore 2>/dev/null)
for pane in 0.0 1.0 1.1; do
  assert_contains "$out" "pane main:$pane: skip claude: the saved config folder is not"
done
expected='||||'
actual="$(fake_respawned_in 100)|$(fake_typed_into 100)|$(fake_typed_in "$WORK/b")|$(fake_typed_in "$WORK/c")|"
assert_eq "$actual" "$expected"
