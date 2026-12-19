#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane record written and read back keeps every field: empty ones, the last one, and newlines inside'

# Four panes of window 3 in the session "", given out of order:
#   0: a cwd with spaces, a backslash, leading and trailing blanks, ':' and
#      '.', and a Claude with a config folder and arguments, the last empty;
#   1: no Claude, so the record ends in three US;
#   2: a Claude with no arguments and no config folder, the last field;
#   3: newlines in the cwd, one of them at its end, and in the config folder.
layout='abcd,270x85,0,0{135x85,0,0,1,134x85,136,0,2}'
records=$(
  snap_record '' 3 ' my win ' "$layout" 3 "/p a/nl${NL}dir${NL}" claude id3 "/c${NL}d" claude
  snap_record '' 3 ' my win ' "$layout" 0 ' /p a/a\b:1.2 ' claude id0 '/c d' claude 'a b' ''
  snap_record '' 3 ' my win ' "$layout" 1 '/p a/a\b' '' '' ''
  snap_record '' 3 ' my win ' "$layout" 2 '/p a/a\b' claude id2 ''
)

snapshot_write fake '2026-10-09 07:05' "$records" || fail "write failed: $SAVE_ERROR"
assert_eq "$(sed -n 1,2p "$SNAP_DIR/current.snap")" "tmux-snapshot 3${NL}saved 2026-10-09 07:05"
assert_eq "$(written_panes)" "$records"
snapshot_accepts "$SNAP_DIR/current.snap" || fail "the file it wrote was refused"

read_back=$(snapshot_panes "$SNAP_DIR/current.snap")
assert_eq "$(count_records "$read_back")" 4

# Every field of the next pane read back, in sorted order.
expect_pane() { # the 9 expected values, then the arguments separated by US
  local rec
  rec=${read_back%%"$RS"*}
  read_back=${read_back#*"$RS"}
  read_back=${read_back#"$NL"}
  parse_pane "$rec" || fail "the record did not parse: $rec"
  assert_eq "$P_SESSION" "$1"
  assert_eq "$P_WIDX" "$2"
  assert_eq "$P_WNAME" "$3"
  assert_eq "$P_LAYOUT" "$4"
  assert_eq "$P_PIDX" "$5"
  assert_eq "$P_PATH" "$6"
  assert_eq "$P_START" "$7"
  assert_eq "$P_CLAUDE_ID" "$8"
  assert_eq "$P_CONFIG" "$9"
  shift 9
  assert_eq "$P_CLAUDE_ARGV" "$1"
}

expect_pane '' 3 ' my win ' "$layout" 0 ' /p a/a\b:1.2 ' claude id0 '/c d' "claude${FUS}a b$FUS"
expect_pane '' 3 ' my win ' "$layout" 1 '/p a/a\b' '' '' '' ''
expect_pane '' 3 ' my win ' "$layout" 2 '/p a/a\b' claude id2 '' ''
expect_pane '' 3 ' my win ' "$layout" 3 "/p a/nl${NL}dir${NL}" claude id3 "/c${NL}d" claude

# The window is one window of four panes, not split at the newlines.
assert_eq "$(snapshot_windows "$(snapshot_panes "$SNAP_DIR/current.snap")")" "$(snap_line '' 3 ' my win ' 4)"
