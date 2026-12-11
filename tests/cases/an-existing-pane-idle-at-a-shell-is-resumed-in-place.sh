#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a saved Claude pane whose live pane is idle at a shell, its session running nowhere, gets claude --resume and its id typed'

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

# Pane 0's Claude has exited and left its shell; its file is still there.
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}$WORK/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/b${FUS}zsh${FUS}110"
fake_proc 100 7000 '' -zsh
fake_claude_session 200 "$A" 7100
fake_proc 110 7000 '' -zsh
snap_file "$(snapshot_dir fake)/current.snap" "$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude $A" claude --model opus
  snap_record main 0 code lay 1 "$WORK/b" zsh ''
)"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" "    pane 0: resume: claude --resume $A${NL}      started with, not passed again: --model opus"
expected=''
actual=$(fake_typed_into 100)
assert_eq "$actual" "$expected"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: ran claude --resume $A"
expected="claude --resume $A$NL|"
actual="$(fake_typed_into 100; printf '|')"
assert_eq "$actual" "$expected"
expected=''
actual=$(fake_typed_into 110)
assert_eq "$actual" "$expected"
