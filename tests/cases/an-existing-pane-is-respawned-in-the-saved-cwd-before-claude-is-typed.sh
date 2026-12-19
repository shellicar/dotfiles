#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude pane idle at a shell is respawned in the saved cwd, dropping what was half typed at its prompt, and claude --resume is typed into the fresh shell'

TMUX_ANSWERS='fake_listing fake_build'

# Pane 0's shell has moved away from the saved cwd and has a line half typed
# at its prompt.
fake_pane main 0 0 /tmp 100
fake_pane main 0 1 "$WORK/b" 110
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
printf 'echo PARTIAL; : ' > "$FAKE_TYPED/100"
snap_file "$SNAP_DIR/current.snap" "$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A"
  saved_shell main 0 1 "$WORK/b"
)"

APPLY=1
cmd_restore >/dev/null 2>&1

expected=$WORK/a
actual=$(fake_respawned_in 100)
assert_eq "$actual" "$expected"

expected="claude --resume $SESSION_A$NL|"
actual="$(fake_typed_into 100; printf '|')"
assert_eq "$actual" "$expected"
