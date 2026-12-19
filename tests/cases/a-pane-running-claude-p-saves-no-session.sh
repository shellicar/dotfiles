#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane whose script runs claude -p saves no session: a -p run'"'"'s file has entrypoint sdk-cli, and only an interactive Claude (cli) is a session'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110
fake_pane main 0 9 /z 190

# Pane 0: a script (200) runs claude -p (300). Pane 1: claude -p runs straight
# from the shell. Both files are live and say kind interactive, as a -p run's
# do.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 300 sh /x/orchestrate.sh
fake_proc 300 7200 '' claude -p 'Plan issue 60'
fake_claude_session 300 "$SESSION_A" 7200 sdk-cli
fake_proc 110 7000 310 -zsh
fake_proc 310 7300 '' claude -p 'Build issue 61'
fake_claude_session 310 "$SESSION_B" 7300 sdk-cli

# Pane 9 runs an interactive Claude whose file is live, so the save is seen
# reading them.
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$SESSION_C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_shell main 0 0 /a
  saved_shell main 0 1 /b
  saved_claude main 0 9 /z "$SESSION_C"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
