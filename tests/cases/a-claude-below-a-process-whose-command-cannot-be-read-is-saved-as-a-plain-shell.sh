#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude below a process stuck in the kernel, which may be its launcher, is saved as a pane that ran nothing'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

fake_proc 100 7000 200 -zsh
fake_proc 200 7010 300 /bin/sh /w/bin/orchestrator-launch --project /w/p
fake_proc_cwd 200 /w
fake_proc 300 7020 "" claude
fake_claude_session 300 "$SESSION_A" 7020
mkdir -p "$PROC_ROOT/200/task/201"
printf "201 (sh) D 1 1 1\n" > "$PROC_ROOT/200/task/201/stat"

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
