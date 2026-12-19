#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'on a tmux that escapes the separator, the status view fails and says why instead of claiming there is nothing'

# Two labels hold snapshots and both servers answer, through a tmux that prints
# the separator as '\037'.
FAKE_TMUX_35=1
fake_window work 0
tmux_says() {
  [ "$*" = -V ] && { echo 'tmux 3.5a'; return 0; }
  case "$*" in "-u -L one "* | "-u -L two "*) ;; *) fail "unexpected: tmux $*" ;; esac
  fake_listing "$@" && return 0
  [ $? -eq 2 ] || return 1
  fail "unexpected: tmux $*"
}

SERVER_DIR=$WORK/no-sockets
for label in one two; do
  snap_file "$(snapshot_dir "$label")/current.snap" "$(saved_shell work 0 0)"
done

( cmd_status ) > "$WORK/out" 2> "$WORK/err" && fail "the status view succeeded on a tmux it cannot read"
assert_contains "$(cat "$WORK/err")" 'tmux printed the field separator as something else (tmux 3.5a)'
assert_not_contains "$(cat "$WORK/out")" 'no snapshots'
