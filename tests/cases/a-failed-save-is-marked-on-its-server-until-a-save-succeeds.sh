#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a failed save sets @snapshot-error on its server, a successful one unsets it, a skipped one leaves it'

TMUX_ANSWERS='fake_listing fake_option fake_display'
fake_pane work 0 0 /w 101
fake_pane work 0 1 /w 102

# A file where the label's directory should be: the save cannot write.
mkdir -p "${SNAP_DIR%/*}"
: > "$SNAP_DIR"
save_server >/dev/null 2>&1 && fail "a save that could not write succeeded"
fake_option_is_set @snapshot-error || fail "the failed save did not set @snapshot-error"
assert_contains "$(fake_option_value @snapshot-error)" "cannot create $SNAP_DIR"

# One pane in a server that has never saved is skipped, not failed: the mark
# stays.
FAKE_PANES=''
fake_pane work 0 0 /w 101
save_server >/dev/null 2>&1 || fail "a skipped save failed"
fake_option_is_set @snapshot-error || fail "a skipped save cleared @snapshot-error"

# The directory can be written again: the save succeeds and the mark goes.
fake_pane work 0 1 /w 102
rm "$SNAP_DIR"
save_server >/dev/null 2>&1 || fail "the save failed"
fake_option_is_set @snapshot-error && fail "a successful save left @snapshot-error set"
[ -f "$SNAP_DIR/current.snap" ] || fail "no snapshot written"
