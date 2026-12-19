#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude session file whose procStart is not the start time of the running pid, or whose pid has exited, gives the pane no session'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110
fake_pane main 0 9 /z 190

# Pane 0: 200 reuses the pid of a Claude that exited, whose file is still
# there, started at another time. Pane 1: 210 is listed as a child but has
# exited by the time it is read, and its file is still there.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' vim notes
fake_claude_session 200 "$SESSION_A" 6100
fake_proc 110 7300 210 -zsh
fake_claude_session 210 "$SESSION_B" 7400

# Pane 9 runs a Claude whose file is live, so the save is seen reading them.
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
