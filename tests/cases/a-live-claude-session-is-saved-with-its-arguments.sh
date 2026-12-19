#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane running Claude Code is saved with its session id and its arguments, the outermost Claude when one runs another'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

# Pane 0: the shell (100) runs Claude (200), whose tool runs another Claude
# (300) with -p, and each has a live session file. Pane 1 runs nothing.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 300 claude --model opus
fake_proc 300 7200 '' claude -p 'do a thing'
fake_proc 110 7300 '' -zsh
fake_claude_session 200 "$SESSION_A" 7100
fake_claude_session 300 "$SESSION_B" 7200 sdk-cli

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_claude main 0 0 /a "$SESSION_A" --model opus
  saved_shell main 0 1 /b
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
