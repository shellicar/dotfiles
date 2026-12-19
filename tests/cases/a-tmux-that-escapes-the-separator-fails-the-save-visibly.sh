#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a tmux that prints the field separator escaped fails the save, marks it, and writes nothing'

FAKE_TMUX_35=1
fake_pane work 0 0 /w 101
fake_pane work 0 1 /w 102
version() {
  [ "$*" = -V ] || return 2
  echo 'tmux 3.5a'
}
TMUX_ANSWERS='version fake_listing fake_option'

save_server >/dev/null 2>&1 && fail "a save of unreadable rows succeeded"
assert_contains "$(fake_option_value @snapshot-error)" 'tmux 3.5a'
[ -e "$SNAP_DIR" ] && fail "a snapshot directory was written"

# Restore stops before planning on rows it cannot read.
snap_file "$SNAP_DIR/current.snap" "$(saved_shell work 0 0)"
err=$( (cmd_restore) 2>&1) && fail "a restore planned against unreadable rows"
assert_contains "$err" 'not supported'
