#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude session'"'"'s arguments are saved whole, quotes, newlines and an empty last one included, a separator inside one as an underscore'

TMUX_ANSWERS='fake_listing fake_option'
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude --append-system-prompt '{"a": "b c"}' "one${NL}two" "x${FUS}y${FRS}z" ''
fake_claude_session 200 "$SESSION_A" 7100
fake_proc 110 7300 '' -zsh

save_server >/dev/null 2>&1 || fail "the save failed"
panes=$(snapshot_panes "$SNAP_DIR/current.snap")
parse_pane "${panes%%"$RS"*}" || fail "the first record did not parse"

expected="claude$FUS--append-system-prompt$FUS{\"a\": \"b c\"}${FUS}one${NL}two${FUS}x_y_z$FUS"
actual=$P_CLAUDE_ARGV
assert_eq "$actual" "$expected"
