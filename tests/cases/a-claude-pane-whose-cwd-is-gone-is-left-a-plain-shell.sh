#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude pane whose saved cwd is gone is rebuilt in HOME as a plain shell, and the restore says it was skipped'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

panes=$(
  saved_claude main 0 0 "$WORK/gone" "$SESSION_A"
  saved_claude main 0 1 "$WORK/b" "$SESSION_A"
)
plan_for_server "$panes" || fail "the plan failed"
out=$(execute_plan "$panes") || fail "the restore failed"

expected='|'
actual="$(fake_typed_in "$HOME"; printf '|')"
assert_eq "$actual" "$expected"

assert_contains "$out" "pane main:0.0: skip claude --resume $SESSION_A: dir missing"
