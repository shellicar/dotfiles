#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"

describe 'the dry run and the restore show the arguments a Claude session was started with, without the program and the ones that pick a session'

A=04f4ebc0-3717-441f-8297-1ef9301eda42
B=753a37ea-0b16-498c-9126-7c1b841d60b5
C=25c388cc-3bee-4660-b861-3c8534f8bdd4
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

# Pane 0 keeps three of its options; pane 1 keeps nothing, so shows no line;
# pane 2 keeps --verbose, which follows a bare -r and is not its id, and drops
# the = forms of --resume and --session-id; pane 3, with nothing but -r, shows
# no line.
panes=$(
  snap_record main 0 code lay 0 "$WORK/a" claude "claude $A" \
    claude --model opus --resume "$B" -c --session-id "$C" 'two words' "it's"
  snap_record main 0 code lay 1 "$WORK/a" claude "claude $A" claude --continue
  snap_record main 0 code lay 2 "$WORK/a" claude "claude $A" claude "--resume=$B" "--session-id=$C" -r --verbose
  snap_record main 0 code lay 3 "$WORK/a" claude "claude $A" claude -r
)
plan_for_server "$panes" || fail "the plan failed"

expected="create window: main:0 \"code\" (4 panes)
    pane 0: cwd=$WORK/a
      run: claude --resume $A
      started with, not passed again: --model opus 'two words' 'it'\\''s'
    pane 1: cwd=$WORK/a
      run: claude --resume $A
    pane 2: cwd=$WORK/a
      run: claude --resume $A
      started with, not passed again: --verbose
    pane 3: cwd=$WORK/a
      run: claude --resume $A"
actual=$(describe_plan "$panes")
assert_eq "$actual" "$expected"

expected="pane main:0.0: ran claude --resume $A
  started with, not passed again: --model opus 'two words' 'it'\\''s'
pane main:0.1: ran claude --resume $A
pane main:0.2: ran claude --resume $A
  started with, not passed again: --verbose
pane main:0.3: ran claude --resume $A"
actual=$(execute_plan "$panes")
assert_eq "$actual" "$expected"
