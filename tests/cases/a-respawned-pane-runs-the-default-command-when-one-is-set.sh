#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a pane resumed in place is respawned with the default-command of its session through the default shell when one is set, as a new window gets'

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

# Pane 0 was opened with a command of its own, which ran a Claude and left a
# shell; that Claude has exited.
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}$WORK/a${FUS}sh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/b${FUS}zsh${FUS}110"
FAKE_START_COMMANDS="100${FUS}sh -c 'claude; exec sh -l'"
fake_proc 100 7000 '' -sh
fake_proc 110 7000 '' -zsh
snap_file "$(snapshot_dir fake)/current.snap" "$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude $A" claude
  snap_record main 0 code lay 1 "$WORK/b" zsh ''
)"

FAKE_DEFAULT_COMMAND='exec fish -l'
APPLY=1
cmd_restore >/dev/null 2>&1

expected='/bin/zsh -c exec fish -l'
actual=$(fake_respawned_ran 100)
assert_eq "$actual" "$expected"
