#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a session called "" in the snapshot and not on the server is created like any other'

TMUX_ANSWERS=fake_listing

# No server: the listings fail, so everything in the snapshot is created. The
# first session in sort order is "", and it must start a session in the plan
# rather than read as "no session yet".
FAKE_SESSIONS=''

panes=$(
  saved_shell '' 0:shell 0
  saved_shell '' 0:shell 1
  saved_shell work 2 0
)
plan_for_server "$panes"

expected="$(snap_line create-session '')
$(snap_line create-session work)
$(snap_line create-window '' 0 shell 2)
$(snap_line create-window work 2 code 1)
"
assert_eq "$PLAN" "$expected"
