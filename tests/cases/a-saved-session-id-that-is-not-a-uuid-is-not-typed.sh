#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved Claude session id that is not a UUID is never typed into the pane'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

# A snapshot file is text, and what is typed into a pane is run.
panes=$(
  saved_claude main 0 0 "$WORK/a" "\$(touch $WORK/pwned)"
  saved_claude main 0 1 "$WORK/b" "$SESSION_A; touch $WORK/pwned"
)
plan_for_server "$panes" || fail "the plan failed"
out=$(execute_plan "$panes") || fail "the restore failed"

expected='|'
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"
actual="$(fake_typed_in "$WORK/b"; printf '|')"
assert_eq "$actual" "$expected"

assert_contains "$out" 'pane main:0.0: skip claude: the saved session id is not a UUID'
