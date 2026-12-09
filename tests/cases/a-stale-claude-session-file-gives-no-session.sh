#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a Claude session file whose procStart is not the start time of the running pid, or whose pid has exited, gives the pane no session'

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

# Pane 0: 200 reuses the pid of a Claude that exited, whose file is still
# there, started at another time. Pane 1: 210 is listed as a child but has
# exited by the time it is read, and its file is still there.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' vim notes
fake_claude_session 200 "$A" 6100
fake_proc 110 7300 210 -zsh
fake_claude_session 210 "$B" 7400

# Pane 9 runs a Claude whose file is live, so the save is seen reading them.
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"

expected="$(snap_record main 0 code lay 0 /a zsh '')
$(snap_record main 0 code lay 1 /b zsh '')
$(snap_record main 0 code lay 9 /z zsh "claude $C" claude)"
actual=$(sed 1,2d "$(snapshot_dir fake)/current.snap")
assert_eq "$actual" "$expected"
