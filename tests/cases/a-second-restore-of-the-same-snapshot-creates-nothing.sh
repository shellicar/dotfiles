#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'once a snapshot is restored, planning it again creates nothing'

TMUX_ANSWERS=fake_listing

# The server holds exactly what the snapshot has, under new ids, as it would
# after a first --apply. Names with ':' and '.' are matched as names.
FAKE_SESSIONS="\$4$FUS
\$7${FUS}a:b.c"
fake_window '' 0
fake_window '' 3
fake_window a:b.c 1

panes=$(
  saved_shell '' 0:one 0
  saved_shell '' 3:two 0
  saved_shell '' 3:two 1
  saved_shell a:b.c 1:three 0
)
plan_for_server "$panes"

assert_eq "$(plan_count create-session)" 0
assert_eq "$(plan_count create-window)" 0
assert_eq "$(plan_count skip-window)" 3
