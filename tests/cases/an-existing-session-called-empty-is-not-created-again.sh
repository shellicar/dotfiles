#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a session called "" that exists is seen, and only its missing window is created'

TMUX_ANSWERS=fake_listing

# The server has the "" session with window 0. The snapshot has "" with windows
# 0 and 1, and a session called work. Reading "" as no session at all is what
# made a restore try to create it again and fail with "duplicate session: ".
fake_window '' 0

panes=$(
  saved_shell '' 0:shell 0
  saved_shell '' 1:logs 0
  saved_shell work 0 0
)
plan_for_server "$panes"

expected="$(snap_line create-session work)
$(snap_line create-window '' 1 logs 1)
$(snap_line create-window work 0 code 1)
$(snap_line skip-window '' 0)
"
assert_eq "$PLAN" "$expected"
