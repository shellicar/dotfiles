#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'two Claudes started by orchestrator-launch in one config folder are each saved with the launcher, its project and their own session id'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

CONFIG=$WORK/state/orchestrator

# Pane 0's launcher runs Claude as its child, pane 1's through a shell in
# between, and both run the launcher from /w/tool.
fake_proc 100 7000 200 -zsh
fake_proc 200 7010 300 /bin/sh bin/orchestrator-launch --project /w/projects/p --continue
fake_proc 300 7020 '' claude --settings '{}'
fake_proc 110 7000 210 -zsh
fake_proc 210 7110 250 /bin/sh /w/tool/bin/orchestrator-launch --project /w/projects/p
fake_proc 250 7115 310 /bin/sh -c claude
fake_proc 310 7120 '' claude
for p in 200 210; do fake_proc_cwd "$p" /w/tool; done
for p in 300 310; do fake_proc_env "$p" "CLAUDE_CONFIG_DIR=$CONFIG"; done
fake_claude_session 300 "$SESSION_A" 7020 cli "$CONFIG"
fake_claude_session 310 "$SESSION_B" 7120 cli "$CONFIG"

save_server >/dev/null 2>&1 || fail "the save failed"

start='/w/tool/bin/orchestrator-launch --project /w/projects/p'
expected=$(
  saved_claude_as "$start" "$CONFIG" main 0 0 /a "$SESSION_A" --settings '{}'
  saved_claude_as "$start" "$CONFIG" main 0 1 /b "$SESSION_B"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
