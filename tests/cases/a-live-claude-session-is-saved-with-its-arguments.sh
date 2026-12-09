#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a pane running Claude Code is saved with its session id and its arguments, the outermost Claude when one runs another'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
B=753a37ea-0b16-498c-9126-7c1b841d60b5
FAKE_SESSIONS="\$0${FUS}main"
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}/b${FUS}zsh${FUS}110"
tmux_says() {
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_option "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

PROC_ROOT=$WORK/proc

# Pane 0: the shell (100) runs Claude (200), whose tool runs another Claude
# (300) with -p, and each has a live session file. Pane 1 runs nothing.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 300 claude --model opus
fake_proc 300 7200 '' claude -p 'do a thing'
fake_proc 110 7300 '' -zsh
fake_claude_session 200 "$A" 7100
fake_claude_session 300 "$B" 7200 sdk-cli

save_server >/dev/null 2>&1 || fail "the save failed"

expected="$(snap_record main 0 code lay 0 /a zsh "claude $A" claude --model opus)
$(snap_record main 0 code lay 1 /b zsh '')"
actual=$(sed 1,2d "$(snapshot_dir fake)/current.snap")
assert_eq "$actual" "$expected"
