#!/bin/sh
# A version 2 snapshot whose records carry five more fields after the launcher
# (@title, @colour, @state, @role, @status, as saves once wrote them) restores
# the layout as saved, and sets none of the five.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

US=$(printf '\037')
RS=$(printf '\036')

new_session main edit /work/a
tm split-window -h -t main:0 -c /work/b
tm new-window -d -t main:3 -n logs -c /work/c
tm split-window -v -t main:3 -c /work/a
settle
before=$(state)

run -L "$L" save || fail "save failed"
# The file rewritten as a version 2 one: each record's first six fields, the
# foreground command, an empty launcher, and the five fields. The last pane's
# five are empty, so its record ends in six US, the shape most saved records
# had. The pane before it has the five set and @status empty, so its record
# ends in one US. The rest have the five set, a newline in @status.
old=$SNAP/old.snap
{
  echo 'tmux-snapshot 2'
  sed -n 2p "$SNAP/current.snap"
  sed 1,2d "$SNAP/current.snap" | awk -v RS="$RS" -F "$US" -v us="$US" '
    { sub(/^\n/, "") }
    $0 != "" { n++; rec[n] = $1 us $2 us $3 us $4 us $5 us $6 us "sh" us }
    END {
      for (i = 1; i <= n; i++) {
        if (i == n) { printf "%s%s%s%s%s%s\036\n", rec[i], us, us, us, us, us; continue }
        st = (i == n - 1) ? "" : "tail\n-f"
        printf "%s%sBuild logs%scolour33%sbusy%swatcher%s%s\036\n", rec[i], us, us, us, us, us, st
      }
    }'
} > "$old"
mv "$old" "$SNAP/current.snap"
fields=$(sed 1,2d "$SNAP/current.snap" | awk -v RS="$RS" -F "$US" '{ sub(/^\n/, "") } NF { print NF }' | sort -u)
[ "$fields" = 13 ] || fail "the rewritten records do not all have 13 fields: $fields"
grep -q "${US}${US}${US}${US}${US}${US}${RS}\$" "$SNAP/current.snap" ||
  fail "no rewritten record ends in an empty launcher and five empty options"
grep -q "[^${US}]${US}${RS}\$" "$SNAP/current.snap" ||
  fail "no rewritten record ends in only an empty @status"
ok "the snapshot holds 13-field records, one ending in six empty fields and one in an empty @status"

tm kill-server
run restore-server "$L" --apply || fail "restore of the old format failed"
settle
same_state "$before" "the rebuilt server matches the saved one"

for w in main:0 main:3; do
  [ -z "$(tm display -p -t "$w" '#{@title}#{@colour}#{@state}')" ] || fail "a window option was set on $w"
  for p in 0 1; do
    [ -z "$(tm display -p -t "$w.$p" '#{@role}#{@status}')" ] || fail "a pane option was set on $w.$p"
  done
done
ok "none of the five options was set"
tm list-windows -a -F '#{window_index}' | grep -qx 999999 && fail "a parked window was left behind"
ok "no parked window left"

echo 'PASS a-snapshot-with-the-old-user-option-fields-restores-without-them'
