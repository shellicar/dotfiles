#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a pane record with no RS at the end of the input is refused, in a file and in a listing'

# The listing is what tmux prints when its output is cut off part way through
# the last record: the record separator never arrives.
fake_session work
cut_short_listing() {
  case "$*" in
    "-u -L fake list-panes -a -F "*)
      printf '%s\n' "$(snap_record work 0 a lay 0 /a sh 101)" \
        "work${FUS}0${FUS}a${FUS}lay${FUS}1${FUS}/b${FUS}sh" ;;
    *) return 2 ;;
  esac
}
TMUX_ANSWERS='cut_short_listing fake_option'

mkdir -p "$SNAP_DIR"

# A file: one whole record, then one whose RS never came. Nothing else to fall
# back to, so there is no snapshot, and the refusal names the file.
printf 'tmux-snapshot 2\nsaved 2026-10-09 12:00\n%s\n%s\n' "$(saved_shell work 0:a 0)" \
  "work${FUS}1${FUS}b${FUS}lay${FUS}0${FUS}/cut" > "$SNAP_DIR/current.snap"
before=$(cksum "$SNAP_DIR/current.snap")
found=$(snapshot_find fake 2>"$WORK/err") && fail "a cut-short file was read: $found"
assert_contains "$(cat "$WORK/err")" "refusing $SNAP_DIR/current.snap: its last pane record does not end with the record separator"
assert_eq "$(cksum "$SNAP_DIR/current.snap")" "$before"

# A listing: the save fails, says why on the server, and writes nothing.
rm "$SNAP_DIR/current.snap"
save_server >/dev/null 2>&1 && fail "a save of a cut-short listing succeeded"
assert_contains "$(fake_option_value @snapshot-error)" 'ended inside a pane record'
[ -e "$SNAP_DIR/current.snap" ] && fail "a snapshot was written from a cut-short listing"
exit 0
