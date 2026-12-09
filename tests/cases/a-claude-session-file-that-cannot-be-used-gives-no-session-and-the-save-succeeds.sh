#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a Claude session file that is not JSON, is empty, has no sessionId, or has one that is not a UUID gives no session, and the save still succeeds'

C=25c388cc-3bee-4660-b861-3c8534f8bdd4
FAKE_SESSIONS="\$0${FUS}main"
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}/b${FUS}zsh${FUS}110
\$0${FUS}0${FUS}code${FUS}lay${FUS}2${FUS}/c${FUS}zsh${FUS}120
\$0${FUS}0${FUS}code${FUS}lay${FUS}3${FUS}/d${FUS}zsh${FUS}130
\$0${FUS}0${FUS}code${FUS}lay${FUS}9${FUS}/z${FUS}zsh${FUS}190"
tmux_says() {
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_option "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

PROC_ROOT=$WORK/proc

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
fake_claude_session 290 "$C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"
fake_option_is_set @snapshot-error && fail "the save was marked as failed: $(fake_option_value @snapshot-error)"

expected="$(snap_record main 0 code lay 0 /a zsh '')
$(snap_record main 0 code lay 1 /b zsh '')
$(snap_record main 0 code lay 2 /c zsh '')
$(snap_record main 0 code lay 3 /d zsh '')
$(snap_record main 0 code lay 9 /z zsh "claude $C" claude)"
actual=$(sed 1,2d "$(snapshot_dir fake)/current.snap")
assert_eq "$actual" "$expected"
