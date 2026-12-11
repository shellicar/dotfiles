#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a saved Claude pane whose live pane is in copy mode is skipped, saying so, and another pane in the same restore is still resumed'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
B=753a37ea-0b16-498c-9126-7c1b841d60b5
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

FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}$WORK/a${FUS}zsh${FUS}100${FUS}1
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/b${FUS}zsh${FUS}110"
fake_proc 100 7000 '' -zsh
fake_proc 110 7000 '' -zsh
snap_file "$(snapshot_dir fake)/current.snap" "$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude $A" claude
  snap_record main 0 code lay 1 "$WORK/b" claude "claude $B" claude
)"

dry=$(cmd_restore 2>/dev/null)
assert_contains "$dry" "    pane 0: skip claude: the pane is in copy mode"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: skip claude: the pane is in copy mode"

expected="|$WORK/b|claude --resume $B"
actual="$(fake_respawned_in 100)|$(fake_respawned_in 110)|$(fake_typed_into 110)"
assert_eq "$actual" "$expected"
