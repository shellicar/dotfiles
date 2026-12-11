#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a saved Claude pane is not resumed into a live pane that is busy: a shell running something, or a program that is not a shell'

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

# Pane 0's shell runs a sleep in the background, so tmux still reports the
# shell as its foreground; pane 1 was started on vim, which has no children.
# A pane idle at a shell (2) is resumed, so the restore is seen looking at
# existing panes.
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}$WORK/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/a${FUS}vim${FUS}110
\$0${FUS}0${FUS}code${FUS}lay${FUS}2${FUS}$WORK/b${FUS}bash${FUS}120"
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' sleep 100
fake_proc 110 7000 '' vim notes
fake_proc 120 7000 '' -bash
snap_file "$(snapshot_dir fake)/current.snap" "$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude $A" claude
  snap_record main 0 code lay 1 "$WORK/a" claude "claude $B" claude
  snap_record main 0 code lay 2 "$WORK/b" claude "claude 25c388cc-3bee-4660-b861-3c8534f8bdd4" claude
)"

APPLY=1
out=$(cmd_restore 2>/dev/null)
assert_contains "$out" "pane main:0.0: skip claude: the pane is busy: its shell is running something"
assert_contains "$out" "pane main:0.1: skip claude: the pane is busy: not at a shell"
expected='||claude --resume 25c388cc-3bee-4660-b861-3c8534f8bdd4'
actual="$(fake_typed_into 100)|$(fake_typed_into 110)|$(fake_typed_into 120)"
assert_eq "$actual" "$expected"
