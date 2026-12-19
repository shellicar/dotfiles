#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a saved start that no save writes is never typed into a rebuilt pane, and the restore says why'

TMUX_ANSWERS='fake_listing fake_build'
fake_session main

# A snapshot file is text, and what is typed into a pane is run. One pane per
# start, each in a folder of its own; what each has typed is listed by its
# start, so a failure names the one that got through.
panes='' expected='' n=0
add_start() { # <start>
  n=$((n + 1))
  mkdir -p "$WORK/p$n"
  panes=$panes$(saved_claude_as "$1" '' main 0 "$n" "$WORK/p$n" "$SESSION_A")$NL
  expected="${expected}[$1] typed: $NL"
}
add_start ''
add_start vim
add_start 'claude --model opus'
add_start 'claude; touch pwned'
add_start "claude${NL}touch pwned"
add_start "claude \$(touch pwned)"
L=/w/orchestrator-launch
add_start "$L"
add_start "$L --project"
add_start "$L --project /w/p --continue"
add_start "$L --project /w/p; touch pwned"
add_start "$L --project /w/p;touch"
add_start "$L --project \$(touch pwned)"
add_start "$L --project '/w/p'"
add_start "$L --project '/w/p q"
add_start "$L --project '/w/p q';x"
add_start "$L --project '/w/p q' x"
add_start "$L --project '/w/p${NL}touch pwned'"
add_start "$L --project '/w/p$(printf '\003')touch pwned'"
add_start "$L --project p"
add_start "$L  --project /w/p"
add_start "$L --plan /w/p"
add_start "sh $L --project /w/p"
add_start 'bin/orchestrator-launch --project /w/p'
add_start '/w/my-orchestrator-launch --project /w/p'
add_start '/w/orchestrator-launch/evil --project /w/p'
plan_for_server "$panes" || fail "the plan failed"
out=$(execute_plan "$panes") || fail "the restore failed"

actual='' n=0
typed_for() { # <record>
  parse_pane "$1"
  n=$((n + 1))
  actual="${actual}[$P_START] typed: $(fake_typed_in "$WORK/p$n")$NL"
}
each_record "$panes" typed_for
assert_eq "$actual" "$expected"

# US and RS cannot be inside a field, so these are asked directly.
for c in "$US" "$RS"; do
  start_is_known "$L --project '/w/p${c}q'" && fail 'a start holding a separator was accepted'
done
assert_contains "$out" 'pane main:0.1: skip claude: the saved start is not'
