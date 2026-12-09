#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a newline inside an argument of a process in a pane is part of that command, so a line after it is never read as a pid or as a separate command'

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

# Pane 0 runs no Claude, but an argument whose second line starts with the pid
# of the Claude in pane 9. Pane 1 runs a script that is not allowlisted, with
# an argument whose second line names the launcher as its second word (a
# reader that took that line's first word as a pid would still see it). Pane
# 9 runs a Claude whose file is live.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' sh -c "echo hi${NL}290 is a number"
fake_proc 110 7000 210 -zsh
fake_proc 210 7100 '' node /x/swe.mjs "notes${NL}x /x/start-v2.mjs"
fake_proc 190 7000 290 -zsh
fake_proc 290 7900 '' claude
fake_claude_session 290 "$C" 7900

save_server >/dev/null 2>&1 || fail "the save failed"

expected="$(snap_record main 0 code lay 0 /a zsh '')
$(snap_record main 0 code lay 1 /b zsh '')
$(snap_record main 0 code lay 9 /z zsh "claude $C" claude)"
actual=$(sed 1,2d "$(snapshot_dir fake)/current.snap")
assert_eq "$actual" "$expected"
