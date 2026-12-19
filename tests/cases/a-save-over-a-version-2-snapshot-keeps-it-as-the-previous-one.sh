#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the first save over a version 2 snapshot of the same panes keeps it as previous.snap, and the next unchanged save leaves it there'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane work 0 0 /a 101
fake_pane work 0 1 /b 102

snap_file_v2 "$SNAP_DIR/current.snap" "$(
  snap_record work 0 code lay 0 /a sh ''
  snap_record work 0 code lay 1 /b sh ''
)"
expected=$(cat "$SNAP_DIR/current.snap")

save_server >/dev/null 2>&1 || fail "the first save failed"
assert_eq "$(sed -n 1p "$SNAP_DIR/current.snap")" 'tmux-snapshot 3'
actual=$(cat "$SNAP_DIR/previous.snap")
assert_eq "$actual" "$expected"

save_server >/dev/null 2>&1 || fail "the second save failed"
actual=$(cat "$SNAP_DIR/previous.snap")
assert_eq "$actual" "$expected"
