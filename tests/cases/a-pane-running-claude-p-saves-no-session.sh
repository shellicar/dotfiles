#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a pane whose script runs claude -p saves no session: a -p run'"'"'s file has entrypoint sdk-cli, and only an interactive Claude (cli) is a session'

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

# Pane 0: a script (200) runs claude -p (300). Pane 1: claude -p runs straight
# from the shell. Both files are live and say kind interactive, as a -p run's
# do.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 300 sh /x/orchestrate.sh
fake_proc 300 7200 '' claude -p 'Plan issue 60'
fake_claude_session 300 "$A" 7200 sdk-cli
fake_proc 110 7000 310 -zsh
fake_proc 310 7300 '' claude -p 'Build issue 61'
fake_claude_session 310 "$B" 7300 sdk-cli

# Pane 9 runs an interactive Claude whose file is live, so the save is seen
# reading them.
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"

expected="$(snap_record main 0 code lay 0 /a zsh '')
$(snap_record main 0 code lay 1 /b zsh '')
$(snap_record main 0 code lay 9 /z zsh "claude $C" claude)"
actual=$(sed 1,2d "$(snapshot_dir fake)/current.snap")
assert_eq "$actual" "$expected"
