#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a single pane is held while the server has never saved, and saved once it has'

FAKE_SESSIONS="\$0${FUS}work"
one="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}/w${FUS}sh${FUS}101"
two="$one
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}/w${FUS}sh${FUS}102"
tmux_says() {
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_option "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_display "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

PROC_ROOT=$WORK/proc
mkdir -p "$PROC_ROOT/self"
: > "$PROC_ROOT/self/stat"

dir=$(snapshot_dir fake)

# A new server with one pane has nothing worth keeping: held, not failed.
FAKE_PANES=$one
save_server >/dev/null 2>&1 || fail "a held save failed"
[ -e "$dir/current.snap" ] && fail "a never-saved server with one pane was saved"
fake_option_is_set @snapshot-last-save && fail "a held save recorded @snapshot-last-save"

FAKE_PANES=$two
save_server >/dev/null 2>&1 || fail "the two-pane save failed"
assert_eq "$(sed 1,2d "$dir/current.snap" | wc -l | tr -d ' ')" 2
fake_option_is_set @snapshot-last-save || fail "the two-pane save did not record @snapshot-last-save"

# Back down to one pane: the server has saved, so this is the user's layout,
# and it is saved and recorded like any other. The record is put back to 1
# first, so a new value shows this save wrote it.
fake_option -L fake set-option -s @snapshot-last-save 1
FAKE_PANES=$one
save_server >/dev/null 2>&1 || fail "the one-pane save failed"
assert_eq "$(sed 1,2d "$dir/current.snap")" "$(snap_record work 0 code lay 0 /w sh '')"
[ "$(fake_option_value @snapshot-last-save)" != 1 ] || fail "the one-pane save did not record @snapshot-last-save"
