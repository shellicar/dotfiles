#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a planned resume whose saved cwd is gone is not respawned, and the summary counts it skipped, not resumed'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
FAKE_SESSIONS="\$0${FUS}main"
FAKE_WINDOWS="\$0${FUS}0"
tmux_says() {
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_build "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

PROC_ROOT=$WORK/proc
mkdir -p "$HOME" "$WORK/a" "$WORK/b" "$(snapshot_dir fake)"

FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}$WORK/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/b${FUS}zsh${FUS}110"
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
snap_file "$(snapshot_dir fake)/current.snap" "$(
  snap_record main 0 code lay 0 "$WORK/gone" claude "claude $A" claude
  snap_record main 0 code lay 1 "$WORK/b" zsh ''
)"

APPLY=1
out=$(cmd_restore 2>&1)
assert_contains "$out" "pane main:0.0: skip claude --resume $A: dir missing"
assert_contains "$out" "claude panes in existing windows: 0 resumed, 0 ok, 0 differ, 1 skipped"

expected='|'
actual="$(fake_respawned_in 100)|$(fake_typed_into 100)"
assert_eq "$actual" "$expected"
