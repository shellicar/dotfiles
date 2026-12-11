#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a saved Claude pane is matched to the live pane in its own window, not to a pane with the same pane index in another window'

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

# Window 0, listed first, has a pane at the same pane index as the saved one
# in window 1.
FAKE_WINDOWS="\$0${FUS}0
\$0${FUS}1"
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}$WORK/b${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/b${FUS}zsh${FUS}105
\$0${FUS}1${FUS}logs${FUS}lay${FUS}0${FUS}$WORK/a${FUS}zsh${FUS}110
\$0${FUS}1${FUS}logs${FUS}lay${FUS}1${FUS}$WORK/a${FUS}zsh${FUS}120"
for p in 100 105 110 120; do fake_proc "$p" 7000 '' -zsh; done
snap_file "$(snapshot_dir fake)/current.snap" "$(
  snap_record main 1 logs lay 0 "$WORK/a" claude "claude $A" claude
  snap_record main 1 logs lay 1 "$WORK/a" zsh ''
)"

APPLY=1
cmd_restore >/dev/null 2>&1
expected="|claude --resume $A$NL|"
actual="$(fake_typed_into 100)|$(fake_typed_into 110; printf '|')"
assert_eq "$actual" "$expected"
