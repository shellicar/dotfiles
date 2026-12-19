#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane running both a launcher and Claude Code is saved with the launcher alone'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110
fake_pane main 0 9 /z 190

# Claude (200) is nearer the shell than the launcher (300), and still loses.
fake_proc 100 7000 '200 210' -zsh
fake_proc 200 7100 '' claude
fake_proc 210 7150 300 node
fake_proc 300 7200 '' node /x/start-v2.mjs
fake_claude_session 200 "$SESSION_A" 7100
fake_proc 110 7300 '' -zsh

# Pane 9 runs a Claude whose file is live, so the save is seen reading them.
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$SESSION_C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_launcher main 0 0 /a
  saved_shell main 0 1 /b
  saved_claude main 0 9 /z "$SESSION_C"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
