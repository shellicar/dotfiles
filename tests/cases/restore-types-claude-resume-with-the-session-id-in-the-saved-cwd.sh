#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'restore types claude --resume and the saved session id into the pane rebuilt in the saved cwd, and nothing into a pane that ran nothing'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

panes=$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A" --model opus
  saved_shell main 0 1 "$WORK/b"
)
plan_for_server "$panes" || fail "the plan failed"
execute_plan "$panes" >/dev/null || fail "the restore failed"

expected="claude --resume $SESSION_A$NL|"
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"

expected='|'
actual="$(fake_typed_in "$WORK/b"; printf '|')"
assert_eq "$actual" "$expected"
