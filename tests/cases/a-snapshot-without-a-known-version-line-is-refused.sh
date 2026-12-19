#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a file with no version line, one this does not know, or no saved line, is refused by name'

mkdir -p "$SNAP_DIR"

# A pane line where the version line should be: nothing in it is read.
saved_shell work 0 0 > "$SNAP_DIR/current.snap"
msg=$(snapshot_accepts "$SNAP_DIR/current.snap" 2>&1) && fail "a file with no version line was accepted"
assert_contains "$msg" "refusing $SNAP_DIR/current.snap: no version line"
assert_contains "$msg" "work"

printf 'tmux-snapshot 9\n%s\n' "$(saved_shell work 0 0)" > "$SNAP_DIR/current.snap"
msg=$(snapshot_accepts "$SNAP_DIR/current.snap" 2>&1) && fail "an unknown version was accepted"
assert_contains "$msg" "refusing $SNAP_DIR/current.snap: its version line is 'tmux-snapshot 9'"

: > "$SNAP_DIR/current.snap"
msg=$(snapshot_accepts "$SNAP_DIR/current.snap" 2>&1) && fail "an empty file was accepted"
assert_contains "$msg" "refusing $SNAP_DIR/current.snap: no version line"

# The version line with no saved line after it: a pane line in its place.
printf 'tmux-snapshot 3\n%s\n' "$(saved_shell work 0 0)" > "$SNAP_DIR/current.snap"
msg=$(snapshot_accepts "$SNAP_DIR/current.snap" 2>&1) && fail "a file with no saved line was accepted"
assert_contains "$msg" "refusing $SNAP_DIR/current.snap: its second line is 'work"
assert_contains "$msg" "expected 'saved YYYY-MM-DD HH:MM'"

printf 'tmux-snapshot 3\nsaved yesterday\n' > "$SNAP_DIR/current.snap"
snapshot_accepts "$SNAP_DIR/current.snap" 2>/dev/null && fail "a saved line with no time was accepted"

snap_file "$SNAP_DIR/current.snap" "$(saved_shell work 0 0)"
snapshot_accepts "$SNAP_DIR/current.snap" || fail "a well-formed file was refused"
assert_eq "$(snapshot_saved "$SNAP_DIR/current.snap")" '2026-10-09 12:00'

# Neither file is readable, so there is no snapshot, and neither is changed.
printf 'tmux-snapshot 3\n%s\n' "$(saved_shell work 0 0)" > "$SNAP_DIR/previous.snap"
printf 'tmux-snapshot 9\n' > "$SNAP_DIR/current.snap"
before=$(cksum "$SNAP_DIR/current.snap" "$SNAP_DIR/previous.snap")
found=$(snapshot_find fake 2>/dev/null) && fail "found a snapshot in refused files: $found"
assert_eq "$(cksum "$SNAP_DIR/current.snap" "$SNAP_DIR/previous.snap")" "$before"
