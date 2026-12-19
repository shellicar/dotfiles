#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude session file with no entrypoint, or one other than cli, gives no session, and the save still succeeds'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110
fake_pane main 0 9 /z 190

# Both files are live and hold a UUID. Pane 0's has no entrypoint; pane 1's
# names one that is not cli.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
mkdir -p "$HOME/.claude/sessions"
printf '{"pid":200,"sessionId":"%s","procStart":"7100","kind":"interactive"}' "$SESSION_A" > "$HOME/.claude/sessions/200.json"
fake_proc 110 7000 210 -zsh
fake_proc 210 7300 '' claude
fake_claude_session 210 "$SESSION_B" 7300 sdk-ts

# Pane 9 runs an interactive Claude whose file is live, so the save is seen
# reading them.
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$SESSION_C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"
fake_option_is_set @snapshot-error && fail "the save was marked as failed: $(fake_option_value @snapshot-error)"

expected=$(
  saved_shell main 0 0 /a
  saved_shell main 0 1 /b
  saved_claude main 0 9 /z "$SESSION_C"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
