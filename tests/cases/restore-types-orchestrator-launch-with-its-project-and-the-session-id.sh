#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude saved with orchestrator-launch is resumed by the launcher, its project and the session id, typed as saved, into a rebuilt pane'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

quoted="'/w/my tool/orchestrator-launch' --project '/w/it'\\''s; \$(x)/p'"
panes=$(
  saved_claude_as '/w/bin/orchestrator-launch --project /w/p' /w/config main 0 0 "$WORK/a" "$SESSION_A"
  saved_claude_as "$quoted" /w/config main 0 1 "$WORK/b" "$SESSION_A"
)
plan_for_server "$panes" || fail "the plan failed"
execute_plan "$panes" >/dev/null || fail "the restore failed"

expected="/w/bin/orchestrator-launch --project /w/p --resume $SESSION_A$NL|$quoted --resume $SESSION_A$NL|"
actual="$(fake_typed_in "$WORK/a"; printf '|'; fake_typed_in "$WORK/b"; printf '|')"
assert_eq "$actual" "$expected"
