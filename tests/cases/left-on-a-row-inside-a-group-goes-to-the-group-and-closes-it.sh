#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "right opens a group and left closes it; left on a row inside a group goes to the group and closes it"

# Closing from inside a group would otherwise leave the cursor on a line that
# is no longer on the list.
#
# The command here is a stand-in: group g1 holds a, b and c, group g2 holds d
# and e, under one heading.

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
  PICKER_LABELS=' L1 '
  ROWS="L1${TAB}label$NL"
  for g in g1 g2; do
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

press() {
  KEYS=$*
  picker_loop > "$WORK/screen"
  AT=$(picker_id_at "$CUR")
}

# Closed: L1, g1, g2.
press
assert_eq "$COUNT" 3

press right
assert_eq "$OPENED" ' g1 '
assert_eq "$COUNT" 6
assert_eq "$AT" g1

# Right on a row does nothing.
press down right
assert_eq "$AT" a
assert_eq "$OPENED" ' g1 '

# Left on the group closes it.
press up left
assert_eq "$AT" g1
assert_eq "$OPENED" ' '
assert_eq "$COUNT" 3

# Left on a row inside it: to the group, closed.
press right down down left
assert_eq "$AT" g1
assert_eq "$OPENED" ' '
assert_eq "$COUNT" 3

# The other group stays as it was.
press down right up right down down left
assert_eq "$AT" g1
assert_eq "$OPENED" ' g2 '

# Left on a closed group does nothing.
press left
assert_eq "$AT" g1
assert_eq "$OPENED" ' g2 '
