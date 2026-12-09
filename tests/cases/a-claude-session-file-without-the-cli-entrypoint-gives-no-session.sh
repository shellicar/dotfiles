#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a Claude session file with no entrypoint, or one other than cli, gives no session, and the save still succeeds'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
B=753a37ea-0b16-498c-9126-7c1b841d60b5
C=25c388cc-3bee-4660-b861-3c8534f8bdd4
FAKE_SESSIONS="\$0${FUS}main"
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}/b${FUS}zsh${FUS}110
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

# Both files are live and hold a UUID. Pane 0's has no entrypoint; pane 1's
# names one that is not cli.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
mkdir -p "$HOME/.claude/sessions"
printf '{"pid":200,"sessionId":"%s","procStart":"7100","kind":"interactive"}' "$A" > "$HOME/.claude/sessions/200.json"
fake_proc 110 7000 210 -zsh
fake_proc 210 7300 '' claude
fake_claude_session 210 "$B" 7300 sdk-ts

# Pane 9 runs an interactive Claude whose file is live, so the save is seen
# reading them.
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"
fake_option_is_set @snapshot-error && fail "the save was marked as failed: $(fake_option_value @snapshot-error)"

expected="$(snap_record main 0 code lay 0 /a zsh '')
$(snap_record main 0 code lay 1 /b zsh '')
$(snap_record main 0 code lay 9 /z zsh "claude $C" claude)"
actual=$(sed 1,2d "$(snapshot_dir fake)/current.snap")
assert_eq "$actual" "$expected"
