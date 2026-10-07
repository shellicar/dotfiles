#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "space ticks a row; on a group it ticks every member that can be ticked, or unticks them all when they all are, and a protected member is never ticked"

# A group whose members are partly ticked reads as some, the [~] box. A
# protected member does not count towards whether the group is all ticked,
# so a group whose other members are ticked reads as on.
#
# The command here is a stand-in: group g1 holds a, b and c, and c is
# protected; group g2 holds d and e, both protected in the last part.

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

ticked() {
  TICKED=''
  for m in a b c d e; do has "$m" "$SELECTED" && TICKED="$TICKED$m"; done
}

BLOCKED=' c '

# One row: open g1, tick a.
press right down space
ticked
assert_eq "$TICKED" a
picker_group_state g1
assert_eq "$GSTATE" some

# Space again unticks it.
press space
ticked
assert_eq "$TICKED" ''
picker_group_state g1
assert_eq "$GSTATE" off

# On the group: every member but the protected one.
press up space
assert_eq "$AT" g1
ticked
assert_eq "$TICKED" ab
picker_group_state g1
assert_eq "$GSTATE" on

# All that can be ticked are, so space unticks them all.
press space
ticked
assert_eq "$TICKED" ''

# Some ticked: space ticks the rest rather than unticking.
press down down space up up space
ticked
assert_eq "$TICKED" ab

# The protected row itself does not tick.
press down down down space
assert_eq "$AT" c
ticked
assert_eq "$TICKED" ab

# A closed group ticks its members all the same.
press down space
assert_eq "$AT" g2
ticked
assert_eq "$TICKED" abde
picker_group_state g2
assert_eq "$GSTATE" on

# A group with nothing that can be ticked reads as skip and ticks nothing.
SELECTED=' '
BLOCKED=' c d e '
press space
assert_eq "$AT" g2
ticked
assert_eq "$TICKED" ''
picker_group_state g2
assert_eq "$GSTATE" skip
