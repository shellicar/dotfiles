#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'a Claude session'"'"'s arguments are saved whole, quotes, newlines and an empty last one included, a separator inside one as an underscore'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
FAKE_SESSIONS="\$0${FUS}main"
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}/b${FUS}zsh${FUS}110"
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

fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude --append-system-prompt '{"a": "b c"}' "one${NL}two" "x${FUS}y${FRS}z" ''
fake_claude_session 200 "$A" 7100
fake_proc 110 7300 '' -zsh

save_server >/dev/null 2>&1 || fail "the save failed"
panes=$(snapshot_panes "$(snapshot_dir fake)/current.snap")
parse_pane "${panes%%"$RS"*}" || fail "the first record did not parse"

expected="claude$FUS--append-system-prompt$FUS{\"a\": \"b c\"}${FUS}one${NL}two${FUS}x_y_z$FUS"
actual=$P_CLAUDE_ARGV
assert_eq "$actual" "$expected"
