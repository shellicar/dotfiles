#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a newline inside an argument of a process in a pane is part of that command, so a line after it is never read as a pid'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 9 /z 190

# Pane 0 runs no Claude, but an argument whose second line starts with the pid
# of the Claude in pane 9. Pane 9 runs a Claude whose file is live.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' sh -c "echo hi${NL}290 is a number"
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$SESSION_C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_shell main 0 0 /a
  saved_claude main 0 9 /z "$SESSION_C"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
