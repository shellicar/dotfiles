#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude session id that is a valid UUID with a line after it is never typed into the pane'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

# A check that reads line by line passes the first line, and the second would
# be typed after it. The snapshot is text, and what is typed into a pane runs.
panes=$(
  saved_claude main 0 0 "$WORK/a" "$SESSION_A${NL}\$(touch $WORK/pwned)"
  saved_shell main 0 1 "$WORK/b"
)
plan_for_server "$panes" || fail "the plan failed"
execute_plan "$panes" >/dev/null || fail "the restore failed"

expected='|'
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"
