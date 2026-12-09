#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a Claude pane whose saved cwd is gone is rebuilt in HOME as a plain shell, and the restore says it was skipped'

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
  snap_record main 0 code lay 0 "$WORK/gone" claude "claude $A" claude
  snap_record main 0 code lay 1 "$WORK/b" claude "claude $A" claude
)
plan_for_server "$panes" || fail "the plan failed"
out=$(execute_plan "$panes") || fail "the restore failed"

expected='|'
actual="$(fake_typed_in "$HOME"; printf '|')"
assert_eq "$actual" "$expected"

assert_contains "$out" "pane main:0.0: skip claude --resume $A: dir missing"
