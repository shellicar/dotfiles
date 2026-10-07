#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "the picker's cursor steps past heading lines and stays put at either end of the list"

# A heading names the disk the groups under it are on. There is nothing to
# tick on it, so the cursor never rests there, not even when the list opens
# with one.
#
# The command here is a stand-in: two groups, a heading above each, and the
# library doing the rest. readkey plays the keys.

git_says() { fail "the picker asks git nothing: git $*"; }

guard_path
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"

stty() { [ "$1" = size ] && { echo '30 80'; return 0; }; return 1; }

PICKER_KEYS=''
picker_header() { :; }
picker_below() { :; }
picker_line() { printf '%s\n' "$2"; }
picker_rebuild() {
  PICKER_GROUPS="${NL}g1${TAB} a b c ${NL}g2${TAB} d e ${NL}"
  PICKER_LABELS=' L1 L2 '
  ROWS="L1${TAB}label$NL"
  for g in g1 g2; do
    [ "$g" = g2 ] && ROWS="${ROWS}L2${TAB}label$NL"
    ROWS="$ROWS$g${TAB}group$NL"
    has "$g" "$OPENED" || continue
    picker_members "$g"
    for m in $MEMBERS; do ROWS="$ROWS$m${TAB}row$NL"; done
  done
  COUNT=$(printf '%s' "$ROWS" | grep -c .)
  PICKED=0
}

KEYS=''
readkey() {
  [ -n "$KEYS" ] || { KEY=quit; return 0; }
  KEY=${KEYS%% *}
  KEYS=${KEYS#"$KEY"}
  KEYS=${KEYS# }
}

# Plays the keys, then quits. AT is the line the cursor is on afterwards.
press() {
  KEYS=$*
  picker_loop > "$WORK/screen"
  AT=$(picker_id_at "$CUR")
}

# The list: L1, g1, L2, g2. It opens with the cursor on line 1, a heading.
press
assert_eq "$AT" g1

press up
assert_eq "$AT" g1

press down
assert_eq "$AT" g2

press down
assert_eq "$AT" g2

press up
assert_eq "$AT" g1

# With g1 open the list is L1, g1, a, b, c, L2, g2.
press right down
assert_eq "$AT" a
press down down down
assert_eq "$AT" g2
press up
assert_eq "$AT" c
