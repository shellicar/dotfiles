#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'previous.snap keeps the last layout that differed, however many unchanged saves follow'

TMUX_ANSWERS='fake_listing fake_option fake_display'

# The layout worth keeping: three panes.
fake_pane work 0 0 /a 101
fake_pane work 0 1 /b 102
fake_pane work 0 2 /c 103
save_server >/dev/null 2>&1 || fail "the three-pane save failed"
good=$(cat "$SNAP_DIR/current.snap")

# Closed down to one pane by accident, then saved on every tick after.
FAKE_PANES=''
fake_pane work 0 0 /a 101
save_server >/dev/null 2>&1 || fail "the first one-pane save failed"
assert_eq "$(cat "$SNAP_DIR/previous.snap")" "$good"
# The ticks are minutes apart, so the saved line differs from one save to the
# next; only the panes are the same. Aged here, as the cases run in one minute.
age() {
  sed '2s/.*/saved 2000-01-01 00:00/' "$SNAP_DIR/current.snap" > "$SNAP_DIR/aged" &&
    mv "$SNAP_DIR/aged" "$SNAP_DIR/current.snap"
}
age
save_server >/dev/null 2>&1 || fail "the second one-pane save failed"
age
save_server >/dev/null 2>&1 || fail "the third one-pane save failed"
assert_eq "$(cat "$SNAP_DIR/previous.snap")" "$good"
assert_eq "$(written_panes)" "$(saved_shell work 0 0 /a)"

# A change to the panes, here only a pane's folder, rotates again.
lone=$(cat "$SNAP_DIR/current.snap")
FAKE_PANES=''
fake_pane work 0 0 /b 101
save_server >/dev/null 2>&1 || fail "the save after the folder change failed"
assert_eq "$(cat "$SNAP_DIR/previous.snap")" "$lone"
