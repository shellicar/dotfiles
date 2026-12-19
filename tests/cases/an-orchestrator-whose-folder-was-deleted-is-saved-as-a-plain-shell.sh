#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude whose orchestrator-launch runs in a folder since deleted is saved as a pane that ran nothing'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

fake_proc 100 7000 200 -zsh
fake_proc 200 7010 300 /bin/sh bin/orchestrator-launch --project p
fake_proc_cwd 200 "/w/tool (deleted)"
fake_proc 300 7020 "" claude
fake_claude_session 300 "$SESSION_A" 7020

# Pane 1's Claude is found, so the save is seen reading them.
fake_proc 110 7000 310 -zsh
fake_proc 310 7120 "" claude
fake_claude_session 310 "$SESSION_B" 7120

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_shell main 0 0 /a
  saved_claude main 0 1 /b "$SESSION_B"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
