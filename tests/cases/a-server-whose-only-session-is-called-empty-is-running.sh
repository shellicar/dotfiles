#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the status view counts a server as running when its only session is called ""'

# Asked for session names alone, this server prints one empty line, which a
# check that counts non-empty lines reads as no server.
fake_window '' 0
tmux_says() {
  case "$*" in
    "-u -L up "*) fake_listing "$@" ;;
    "-u -L down "*) FAKE_SESSIONS='' fake_listing "$@" ;;
    *) fail "unexpected: tmux $*" ;;
  esac
}

server_running up || fail "a server with a \"\" session read as not running"
server_running down && fail "a server that does not answer read as running"

# The status view itself: one label with a snapshot and its server up.
dir=$(snapshot_dir up)
snap_file "$dir/current.snap" "$(saved_shell '' 0:a 0; saved_shell '' 1:b 0)"
SERVER_DIR=$WORK/no-sockets
row=$(status_rows)
assert_eq "$row" "$(snap_line up "$(when '2026-10-09 12:00')" 1 2 2 running '1 window')"
