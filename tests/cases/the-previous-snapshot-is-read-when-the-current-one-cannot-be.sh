#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'current.snap is read first, previous.snap when current is missing or refused, the JSON files never'

mkdir -p "$SNAP_DIR"

# Only the old JSON: no snapshot.
printf '{"panes":[]}\n' > "$SNAP_DIR/current.json"
printf '{"panes":[]}\n' > "$SNAP_DIR/previous.json"
snapshot_find fake >/dev/null 2>&1 && fail "the JSON files counted as a snapshot"

# Only previous.snap.
snap_file "$SNAP_DIR/previous.snap" "$(saved_shell old 0:a 0)"
assert_eq "$(snapshot_find fake)" "$SNAP_DIR/previous.snap"

# Both: current wins.
snap_file "$SNAP_DIR/current.snap" "$(saved_shell new 0:a 0)"
assert_eq "$(snapshot_find fake)" "$SNAP_DIR/current.snap"

# current refused: previous, and the refusal is said.
printf 'garbage\n' > "$SNAP_DIR/current.snap"
found=$(snapshot_find fake 2>"$WORK/err")
assert_eq "$found" "$SNAP_DIR/previous.snap"
assert_contains "$(cat "$WORK/err")" "refusing $SNAP_DIR/current.snap"
