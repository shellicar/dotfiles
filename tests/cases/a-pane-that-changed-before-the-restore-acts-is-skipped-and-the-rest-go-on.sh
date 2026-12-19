#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane planned for a resume that has closed, gone into copy mode, become busy, or that tmux will not respawn by the time the restore acts is skipped, saying why, and the panes after it are still resumed'

TMUX_ANSWERS='fake_listing fake_build'
fake_pane main 0 0 "$WORK/a" 100
fake_pane main 0 1 "$WORK/a" 110
fake_pane main 0 2 "$WORK/a" 120
fake_pane main 0 3 "$WORK/a" 130
fake_pane main 0 4 "$WORK/b" 140
for p in 100 110 120 130 140; do fake_proc "$p" 7000 '' -zsh; done
panes=$(
  saved_claude main 0 0 "$WORK/a" 00000000-0000-4000-8000-000000000000
  saved_claude main 0 1 "$WORK/a" 11111111-1111-4111-8111-111111111111
  saved_claude main 0 2 "$WORK/a" 22222222-2222-4222-8222-222222222222
  saved_claude main 0 3 "$WORK/a" 33333333-3333-4333-8333-333333333333
  saved_claude main 0 4 "$WORK/b" "$SESSION_A"
)
plan_for_server "$panes" || fail "the plan failed"
plan_claude_panes "$panes" || fail "the pane plan failed"
[ "$(plan_count resume-pane)" = 5 ] || fail "precondition: every pane is planned for a resume: $PLAN"

# Between the plan and the act: pane 0 closes, pane 1 goes into copy mode,
# pane 2's shell starts something, and tmux will not respawn pane 3.
FAKE_PANES=''
fake_pane main 0 1 "$WORK/a" 110 zsh copy-mode
fake_pane main 0 2 "$WORK/a" 120
fake_pane main 0 3 "$WORK/a" 130
fake_pane main 0 4 "$WORK/b" 140
fake_proc 120 7000 220 -zsh
fake_proc 220 7100 '' sleep 100
FAKE_RESPAWN_FAILS=130

out=$(execute_plan "$panes" 2>/dev/null)
expected="pane main:0.0: skip claude --resume 00000000-0000-4000-8000-000000000000: the pane is gone
pane main:0.1: skip claude --resume 11111111-1111-4111-8111-111111111111: the pane is in copy mode
pane main:0.2: skip claude --resume 22222222-2222-4222-8222-222222222222: the pane is busy: its shell is running something
pane main:0.3: skip claude --resume 33333333-3333-4333-8333-333333333333: tmux could not respawn the pane
pane main:0.4: ran claude --resume $SESSION_A"
actual=$out
assert_eq "$actual" "$expected"

expected="claude --resume $SESSION_A$NL|"
actual="$(fake_typed_into 140; printf '|')"
assert_eq "$actual" "$expected"
