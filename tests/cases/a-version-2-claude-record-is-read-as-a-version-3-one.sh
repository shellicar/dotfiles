#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a version 2 record of a Claude session is read with the start claude, its id, no config folder, and its arguments whole'

snap_file_v2 "$SNAP_DIR/current.snap" "$(
  snap_record main 0 code lay 0 "/a${NL}b" node "claude $SESSION_A" node /x/claude "one${NL}two" ''
)"

expected=$(snap_record main 0 code lay 0 "/a${NL}b" claude "$SESSION_A" '' node /x/claude "one${NL}two" '')
actual=$(snapshot_panes "$(snapshot_find fake)")
assert_eq "$actual" "$expected"
