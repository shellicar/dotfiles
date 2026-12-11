#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a pane planned for a resume that has closed, gone into copy mode, become busy, or that tmux will not respawn by the time the restore acts is skipped, saying why, and the panes after it are still resumed'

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
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/a${FUS}zsh${FUS}110
\$0${FUS}0${FUS}code${FUS}lay${FUS}2${FUS}$WORK/a${FUS}zsh${FUS}120
\$0${FUS}0${FUS}code${FUS}lay${FUS}3${FUS}$WORK/a${FUS}zsh${FUS}130
\$0${FUS}0${FUS}code${FUS}lay${FUS}4${FUS}$WORK/b${FUS}zsh${FUS}140"
for p in 100 110 120 130 140; do fake_proc "$p" 7000 '' -zsh; done
panes=$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude 00000000-0000-4000-8000-000000000000" claude
  snap_record main 0 code lay 1 "$WORK/a" claude "claude 11111111-1111-4111-8111-111111111111" claude
  snap_record main 0 code lay 2 "$WORK/a" claude "claude 22222222-2222-4222-8222-222222222222" claude
  snap_record main 0 code lay 3 "$WORK/a" claude "claude 33333333-3333-4333-8333-333333333333" claude
  snap_record main 0 code lay 4 "$WORK/b" claude "claude $A" claude
)
plan_for_server "$panes" || fail "the plan failed"
plan_claude_panes "$panes" || fail "the pane plan failed"
[ "$(plan_count resume-pane)" = 5 ] || fail "precondition: every pane is planned for a resume: $PLAN"

# Between the plan and the act: pane 0 closes, pane 1 goes into copy mode,
# pane 2's shell starts something, and tmux will not respawn pane 3.
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}$WORK/a${FUS}zsh${FUS}110${FUS}1
\$0${FUS}0${FUS}code${FUS}lay${FUS}2${FUS}$WORK/a${FUS}zsh${FUS}120
\$0${FUS}0${FUS}code${FUS}lay${FUS}3${FUS}$WORK/a${FUS}zsh${FUS}130
\$0${FUS}0${FUS}code${FUS}lay${FUS}4${FUS}$WORK/b${FUS}zsh${FUS}140"
fake_proc 120 7000 220 -zsh
fake_proc 220 7100 '' sleep 100
FAKE_RESPAWN_FAILS=130

out=$(execute_plan "$panes" 2>/dev/null)
expected="pane main:0.0: skip claude --resume 00000000-0000-4000-8000-000000000000: the pane is gone
pane main:0.1: skip claude --resume 11111111-1111-4111-8111-111111111111: the pane is in copy mode
pane main:0.2: skip claude --resume 22222222-2222-4222-8222-222222222222: the pane is busy: its shell is running something
pane main:0.3: skip claude --resume 33333333-3333-4333-8333-333333333333: tmux could not respawn the pane
pane main:0.4: ran claude --resume $A"
actual=$out
assert_eq "$actual" "$expected"

expected="claude --resume $A$NL|"
actual="$(fake_typed_into 140; printf '|')"
assert_eq "$actual" "$expected"
