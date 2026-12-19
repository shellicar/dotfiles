#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude session file that is not JSON, is empty, has no sessionId, or has one that is not a UUID gives no session, and the save still succeeds'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110
fake_pane main 0 2 /c 120
fake_pane main 0 3 /d 130
fake_pane main 0 9 /z 190

# Each pane's shell runs a Claude whose start time is 7100.
for p in 100 110 120 130; do
  fake_proc "$p" 7000 "$((p + 100))" -zsh
  fake_proc "$((p + 100))" 7100 '' claude
done
mkdir -p "$HOME/.claude/sessions"
printf '{"pid":200,"sessionId":"04f4eb' > "$HOME/.claude/sessions/200.json"
: > "$HOME/.claude/sessions/210.json"
printf '{"pid":220,"procStart":"7100","kind":"interactive"}' > "$HOME/.claude/sessions/220.json"
printf '{"pid":230,"sessionId":"x; touch pwned","procStart":"7100"}' > "$HOME/.claude/sessions/230.json"

# Pane 9 runs a Claude whose file is live, so the save is seen reading them.
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$SESSION_C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"
fake_option_is_set @snapshot-error && fail "the save was marked as failed: $(fake_option_value @snapshot-error)"

expected=$(
  saved_shell main 0 0 /a
  saved_shell main 0 1 /b
  saved_shell main 0 2 /c
  saved_shell main 0 3 /d
  saved_claude main 0 9 /z "$SESSION_C"
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
