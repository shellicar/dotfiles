#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "the picker scrolls the list to keep the cursor in view, and draws only the lines that fit"

# Ten lines in a pane 8 high: the frame's five lines leave room for three.
#
# The command here is a stand-in: ten plain lines, no groups.

git_says() { fail "the picker asks git nothing: git $*"; }

guard_path
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"

stty() { [ "$1" = size ] && { echo '8 80'; return 0; }; return 1; }

PICKER_KEYS=''
picker_header() { :; }
picker_below() { :; }
picker_line() { printf 'line %s\n' "${2%%"$TAB"*}"; }
picker_rebuild() {
  ROWS=''
  for n in 1 2 3 4 5 6 7 8 9 10; do ROWS="${ROWS}r$n${TAB}row$NL"; done
  COUNT=10
  PICKED=0
}

KEYS=''
readkey() {
  [ -n "$KEYS" ] || { KEY=quit; return 0; }
  KEY=${KEYS%% *}
  KEYS=${KEYS#"$KEY"}
  KEYS=${KEYS# }
}

# The lines the last frame drew.
press() {
  KEYS=$*
  picker_loop > "$WORK/screen"
  AT=$(picker_id_at "$CUR")
  # A frame's first line carries the escapes that clear the screen, so the
  # line is found anywhere in it. Each frame ends with the count.
  DRAWN=$(awk '
    match($0, /line r[0-9]+/) { f = f substr($0, RSTART + 5, RLENGTH - 5) " " }
    / selected / { shown = f; f = "" }
    END { print shown }' "$WORK/screen")
}

press
assert_eq "$AT" r1
assert_eq "$TOP" 1
assert_eq "$DRAWN" 'r1 r2 r3 '

press down down down down down
assert_eq "$AT" r6
assert_eq "$TOP" 4
assert_eq "$DRAWN" 'r4 r5 r6 '
assert_contains "$(cat "$WORK/screen")" 'showing 4-6 of 10'

press up up up
assert_eq "$AT" r3
assert_eq "$TOP" 3
assert_eq "$DRAWN" 'r3 r4 r5 '

press down down down down down down down down down
assert_eq "$AT" r10
assert_eq "$TOP" 8
assert_eq "$DRAWN" 'r8 r9 r10 '
