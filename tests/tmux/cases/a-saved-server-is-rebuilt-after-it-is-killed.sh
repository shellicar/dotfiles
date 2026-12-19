#!/bin/sh
# save, kill the server, restore --apply: the same sessions, window indexes and
# names, pane counts, cwds and layouts. The user options set on the server are
# neither saved nor set again.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

new_session main edit /work/a
tm split-window -h -t main:0 -c /work/b
tm split-window -v -t main:0.1 -c /work/c
tm new-window -d -t main:3 -n logs -c /work/b
tm split-window -v -t main:3 -c /work/a
tm set-option -w -t main:3 @title 'Build logs'
tm set-option -w -t main:3 @colour colour33
tm set-option -w -t main:3 @state busy
tm set-option -p -t main:3.1 @role watcher
tm set-option -p -t main:3.1 @status 'tail -f'
new_session other notes /work/c
tm new-window -d -t other:5 -n spare -c /work/a
settle
before=$(state)

run -L "$L" save || fail "save failed"
[ -f "$SNAP/current.snap" ] || fail "no current.snap"
[ "$(sed -n 1p "$SNAP/current.snap")" = 'tmux-snapshot 3' ] || fail "the first line is not the version line"
sed -n 2p "$SNAP/current.snap" | grep -Eqx 'saved [0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}' ||
  fail "the second line is not the save time: $(sed -n 2p "$SNAP/current.snap")"
[ "$(grep -c '^saved ' "$SNAP/current.snap")" = 1 ] || fail "the save time is written more than once"
ok "saved with the version line, then the save time once: $(sed -n 2p "$SNAP/current.snap")"
# No pane runs a Claude, so every record ends in three empty fields, and the
# restore below reads them with this container's own sh. The user options set
# above are not in the file.
US=$(printf '\037')
RS=$(printf '\036')
fields=$(sed 1,2d "$SNAP/current.snap" | awk -v RS="$RS" -F "$US" '{ sub(/^\n/, "") } NF { print NF }' | sort -u)
[ "$fields" = 9 ] || fail "the pane records do not all have 9 fields: $fields"
grep -q "${US}${US}${US}${RS}\$" "$SNAP/current.snap" || fail "no pane record ends in three empty fields"
ok "every pane record has 9 fields, the last three empty"
grep -Eq 'Build logs|colour33|busy|watcher|tail -f' "$SNAP/current.snap" &&
  fail "a user option's value was saved"
ok "no user option's value was saved"

tm kill-server
run restore-server "$L" --apply || fail "restore failed"
settle
same_state "$before" "the rebuilt server matches the saved one"
[ -z "$(tm display -p -t main:3 '#{@title}#{@colour}#{@state}')" ] || fail "a window option was set"
[ -z "$(tm display -p -t main:3.1 '#{@role}#{@status}')" ] || fail "a pane option was set"
ok "no user option was set"

# The parked window new-session made is gone.
tm list-windows -a -F '#{window_index}' | grep -qx 999999 && fail "a parked window was left behind"
ok "no parked window left"

echo 'PASS a-saved-server-is-rebuilt-after-it-is-killed'
