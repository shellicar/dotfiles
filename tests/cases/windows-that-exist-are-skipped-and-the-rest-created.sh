#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a window is skipped only when its session exists and has that index'

TMUX_ANSWERS=fake_listing

# work exists with windows 0 and 2. Window 1 is missing, and so is 2 of notes,
# a session that does not exist even though another session has a window 2.
# Window indexes are compared as the numbers tmux prints, and 10 is not 1.
FAKE_SESSIONS="\$1${FUS}work"
fake_window work 0
fake_window work 2
fake_window work 10

# Given out of order, as a file would never be but a sort must cope with.
panes=$(
  saved_shell work 10:ten 0
  saved_shell work 2:two 0
  saved_shell work 1:one 0
  saved_shell work 0:zero 0
  saved_shell notes 2:todo 0
  saved_shell work 1:one 1
)
panes=$(printf '%s\n' "$panes" | sort_panes)
plan_for_server "$panes"

expected="$(snap_line create-session notes)
$(snap_line create-window notes 2 todo 1)
$(snap_line create-window work 1 one 2)
$(snap_line skip-window work 0)
$(snap_line skip-window work 2)
$(snap_line skip-window work 10)
"
assert_eq "$PLAN" "$expected"
