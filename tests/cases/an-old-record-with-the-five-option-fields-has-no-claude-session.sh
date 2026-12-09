#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'an old record holding @title, @colour, @state, @role and @status after the launcher restores with no Claude session, even when @title reads like one'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
FAKE_SESSIONS="\$0${FUS}main"
tmux_says() {
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fake_build "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

mkdir -p "$HOME" "$WORK/a" "$WORK/b"

# As saves once wrote them: eight fields, then the five options. Pane 0 has no
# launcher and a @title of the form a Claude session takes in the eighth
# field; pane 1 has the launcher and the five empty. Pane 2 is a record as
# saves write them now, so the same read is seen finding a session.
B=753a37ea-0b16-498c-9126-7c1b841d60b5
dir=$(snapshot_dir fake)
mkdir -p "$dir"
snap_file "$dir/current.snap" "$(
  snap_record main 0 code lay 0 "$WORK/a" sh '' "claude $A" colour33 busy watcher "tail${NL}-f"
  snap_record main 0 code lay 1 "$WORK/b" node start-v2.mjs '' '' '' '' ''
  snap_record main 0 code lay 2 "$WORK/b" claude "claude $B" claude
)"
panes=$(snapshot_panes "$(snapshot_find fake)")
plan_for_server "$panes" || fail "the plan failed"

expected="create window: main:0 \"code\" (3 panes)
    pane 0: cwd=$WORK/a
    pane 1: cwd=$WORK/b
      run: start-v2.mjs
    pane 2: cwd=$WORK/b
      run: claude --resume $B"
actual=$(describe_plan "$panes")
assert_eq "$actual" "$expected"

execute_plan "$panes" >/dev/null || fail "the restore failed"
expected='|'
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"
