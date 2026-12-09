#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'an uppercase Claude session id is saved, and typed, in lowercase'

UPPER=04F4EBC0-3717-441F-8297-1EF9301EDA42
LOWER=04f4ebc0-3717-441f-8297-1ef9301eda42
FAKE_SESSIONS="\$0${FUS}main"
FAKE_PANES="\$0${FUS}0${FUS}code${FUS}lay${FUS}0${FUS}/a${FUS}zsh${FUS}100
\$0${FUS}0${FUS}code${FUS}lay${FUS}1${FUS}/b${FUS}zsh${FUS}110"
tmux_says() {
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_option "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_build "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

PROC_ROOT=$WORK/proc
mkdir -p "$HOME" "$WORK/a"

# Claude Code writes ids in lowercase; an id in uppercase, in its file or in a
# snapshot, is kept to that one form.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
fake_claude_session 200 "$UPPER" 7100
fake_proc 110 7000 '' -zsh
save_server >/dev/null 2>&1 || fail "the save failed"

expected="$(snap_record main 0 code lay 0 /a zsh "claude $LOWER" claude)
$(snap_record main 0 code lay 1 /b zsh '')"
actual=$(sed 1,2d "$(snapshot_dir fake)/current.snap")
assert_eq "$actual" "$expected"

panes=$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude $UPPER" claude
  snap_record main 0 code lay 1 "$WORK/b" zsh ''
)
plan_for_server "$panes" || fail "the plan failed"
execute_plan "$panes" >/dev/null || fail "the restore failed"

expected="claude --resume $LOWER$NL|"
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"
