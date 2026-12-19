#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a US or RS inside a cwd is saved as _, and the snapshot keeps exactly its panes'

# Two panes. The first has US and RS, two of each, in its cwd, with a newline
# as well; the second is plain. tmux renders the listing from the format the
# library asks for, as it would.
fake_session work
CWD="/w/x${FUS}y${FRS}z${FUS}w${FRS}v${NL}u"
listing_with_separators() {
  case "$*" in
    "-u -L fake list-panes -a -F "*)
      fmt=$7
      fake_render "$fmt" session_name work window_index 0 window_name code window_layout lay \
        pane_index 0 pane_current_path "$CWD" pane_current_command sh pane_pid 101
      fake_render "$fmt" session_name work window_index 0 window_name code window_layout lay \
        pane_index 1 pane_current_path /w pane_current_command sh pane_pid 102 ;;
    *) return 2 ;;
  esac
}
TMUX_ANSWERS='listing_with_separators fake_option'

fake_option "-u" "-L" fake set-option -s @snapshot-error 'an earlier failure'

save_server >/dev/null 2>&1 || fail "the save failed"
fake_option_is_set @snapshot-error && fail "the save left @snapshot-error set"

file=$SNAP_DIR/current.snap
snapshot_accepts "$file" || fail "the file it wrote was refused"
assert_eq "$(written_panes)" \
  "$(snap_record work 0 code lay 0 "/w/x_y_z_w_v${NL}u" '' '' '')
$(snap_record work 0 code lay 1 /w '' '' '')"

panes=$(snapshot_panes "$file")
assert_eq "$(count_records "$panes")" 2
parse_pane "${panes%%"$RS"*}" || fail "the first record did not parse"
assert_eq "$P_PATH" "/w/x_y_z_w_v${NL}u"
assert_eq "$P_START" ''
