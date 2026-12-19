#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the walk looks past a claude -p for an interactive Claude deeper in the same pane'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

# claude -p (200) is nearer the shell, and an interactive Claude (300) runs
# under it. Pane 1 runs nothing; a server of one pane is not saved.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 300 claude -p 'Plan issue 60'
fake_claude_session 200 "$SESSION_A" 7100 sdk-cli
fake_proc 300 7200 '' claude --model opus
fake_claude_session 300 "$SESSION_B" 7200 cli
fake_proc 110 7000 '' -zsh

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_claude main 0 0 /a "$SESSION_B" --model opus
  saved_shell main 0 1 /b
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
