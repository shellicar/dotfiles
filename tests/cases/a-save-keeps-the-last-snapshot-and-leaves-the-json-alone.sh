#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a save of changed panes moves current.snap to previous.snap, writes the new one, and never touches the JSON files'

TMUX_ANSWERS='fake_listing fake_option'

mkdir -p "$SNAP_DIR"
printf '{"old":1}\n' > "$SNAP_DIR/current.json"
printf '{"old":0}\n' > "$SNAP_DIR/previous.json"
printf '{"half' > "$SNAP_DIR/.writing.42.json"
json_before=$(cksum "$SNAP_DIR/current.json" "$SNAP_DIR/previous.json" "$SNAP_DIR/.writing.42.json")

FAKE_SESSIONS="\$0$FUS
\$1${FUS}a:b"
fake_pane a:b 2:two 0 /b 102 sh
fake_pane '' 0:one 0 /a 101 sh
out=$(save_server 2>/dev/null) || fail "first save failed"
first=$(cat "$SNAP_DIR/current.snap")

# The summary names the "" session so it can be seen, and each pane's cwd.
assert_contains "$out" "\"\"${NL}  0  one  (1 pane)${NL}       0  /a$NL"

# The save time once, on its own line; then the panes sorted, the "" session
# first, every field where it belongs, the empty ones at the end included.
case $(sed -n 2p "$SNAP_DIR/current.snap") in
  'saved '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' '[0-9][0-9]:[0-9][0-9]) ;;
  *) fail "the second line is not the save time: $(sed -n 2p "$SNAP_DIR/current.snap")" ;;
esac
assert_eq "$(written_panes)" \
  "$(snap_record '' 0 one lay 0 /a '' '' '')
$(snap_record a:b 2 two lay 0 /b '' '' '')"

fake_pane '' 0:one 1 /c 103 sh
save_server >/dev/null 2>&1 || fail "second save failed"
assert_eq "$(cat "$SNAP_DIR/previous.snap")" "$first"
assert_eq "$(written_panes | wc -l | tr -d ' ')" 3

assert_eq "$(cksum "$SNAP_DIR/current.json" "$SNAP_DIR/previous.json" "$SNAP_DIR/.writing.42.json")" "$json_before"
files=''
for f in "$SNAP_DIR"/* "$SNAP_DIR"/.[!.]*; do [ -e "$f" ] && files="$files${f##*/} "; done
assert_eq "$files" 'current.json current.snap previous.json previous.snap .writing.42.json '
