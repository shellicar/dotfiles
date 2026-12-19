#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude saved with a config folder of its own is resumed in a rebuilt pane with that folder in CLAUDE_CONFIG_DIR, quoted for the shell, as the dry run shows'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

panes=$(
  saved_claude_as claude /w/config main 0 0 "$WORK/a" "$SESSION_A"
  saved_claude_as claude "/w/it's; \$(x)" main 0 1 "$WORK/b" "$SESSION_A"
)
plan_for_server "$panes" || fail "the plan failed"

first="CLAUDE_CONFIG_DIR=/w/config claude --resume $SESSION_A"
second="CLAUDE_CONFIG_DIR='/w/it'\\''s; \$(x)' claude --resume $SESSION_A"
dry=$(describe_plan "$panes")
assert_contains "$dry" "run: $first$NL"
assert_contains "$dry" "run: $second"

execute_plan "$panes" >/dev/null || fail "the restore failed"
expected="$first$NL|$second$NL|"
actual="$(fake_typed_in "$WORK/a"; printf '|'; fake_typed_in "$WORK/b"; printf '|')"
assert_eq "$actual" "$expected"
