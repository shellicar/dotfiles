#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a version 2 record of a launcher is read as a pane that ran nothing'

snap_file_v2 "$SNAP_DIR/current.snap" "$(snap_record main 0 code lay 0 /a node start-v2.mjs)"

expected=$(snap_record main 0 code lay 0 /a '' '' '')
actual=$(snapshot_panes "$(snapshot_find fake)")
assert_eq "$actual" "$expected"
