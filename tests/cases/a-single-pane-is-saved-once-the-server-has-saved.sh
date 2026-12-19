#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a single pane is held while the server has never saved, and saved once it has'

TMUX_ANSWERS='fake_listing fake_option fake_display'

# A new server with one pane has nothing worth keeping: held, not failed.
fake_pane work 0 0 /w 101
save_server >/dev/null 2>&1 || fail "a held save failed"
[ -e "$SNAP_DIR/current.snap" ] && fail "a never-saved server with one pane was saved"
fake_option_is_set @snapshot-last-save && fail "a held save recorded @snapshot-last-save"

fake_pane work 0 1 /w 102
save_server >/dev/null 2>&1 || fail "the two-pane save failed"
assert_eq "$(written_panes | wc -l | tr -d ' ')" 2
fake_option_is_set @snapshot-last-save || fail "the two-pane save did not record @snapshot-last-save"

# Back down to one pane: the server has saved, so this is the user's layout,
# and it is saved and recorded like any other. The record is put back to 1
# first, so a new value shows this save wrote it.
fake_option -L fake set-option -s @snapshot-last-save 1
FAKE_PANES=''
fake_pane work 0 0 /w 101
save_server >/dev/null 2>&1 || fail "the one-pane save failed"
assert_eq "$(written_panes)" "$(saved_shell work 0 0 /w)"
[ "$(fake_option_value @snapshot-last-save)" != 1 ] || fail "the one-pane save did not record @snapshot-last-save"
