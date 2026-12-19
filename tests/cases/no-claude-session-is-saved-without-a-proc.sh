#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'without /proc, as on macOS, a pane running Claude is saved as one that ran nothing, though its session file is there'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

# 200 is a Claude with a session file, as ps lists it on a Mac.
ps() {
  printf "%s\n" "  100     1 -zsh" "  200   100 claude" "  110     1 -zsh"
}
PROC_ROOT=$WORK/no-proc
fake_claude_session 200 "$SESSION_A" 7100

save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_shell main 0 0 /a
  saved_shell main 0 1 /b
)
actual=$(written_panes)
assert_eq "$actual" "$expected"
