#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude started with CLAUDE_CONFIG_DIR is saved with that folder and the session id from its file there, and one without it with no folder'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

CONFIG="$WORK/my config"

# A file under ~/.claude for pane 0's pid, so a read of the wrong folder shows.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
fake_proc_env 200 "CLAUDE_CONFIG_DIR=$CONFIG"
fake_claude_session 200 "$SESSION_A" 7100 cli "$CONFIG"
fake_claude_session 200 "$SESSION_B" 7100
fake_proc 110 7000 210 -zsh
fake_proc 210 7200 '' claude
fake_proc_env 210 HOME=/h
fake_claude_session 210 "$SESSION_B" 7200

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_claude_as claude "$CONFIG" main 0 0 /a "$SESSION_A"
  saved_claude main 0 1 /b "$SESSION_B"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
