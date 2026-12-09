#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'restore types claude --resume and the saved session id into the pane rebuilt in the saved cwd, and nothing into a pane that ran nothing'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
FAKE_SESSIONS="\$0${FUS}main"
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

mkdir -p "$HOME" "$WORK/a" "$WORK/b"

panes=$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude $A" claude --model opus
  snap_record main 0 code lay 1 "$WORK/b" zsh ''
)
plan_for_server "$panes" || fail "the plan failed"
execute_plan "$panes" >/dev/null || fail "the restore failed"

expected="claude --resume $A$NL|"
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"

expected='|'
actual="$(fake_typed_in "$WORK/b"; printf '|')"
assert_eq "$actual" "$expected"
