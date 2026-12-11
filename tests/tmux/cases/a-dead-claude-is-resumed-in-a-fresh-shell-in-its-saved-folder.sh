#!/bin/sh
# On a server that is still running, a pane whose Claude Code has died is
# respawned with a fresh shell in the saved folder, and `claude --resume <id>`
# is typed into that shell: a line half typed at the old prompt is dropped,
# not run; a shell that moved away does not take the resume with it; and
# Claude runs as the new shell's child, so the pane is left at a shell when
# it exits. A pane in copy mode is skipped, and the restore carries on.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

ID_A=04f4ebc0-3717-441f-8297-1ef9301eda42
ID_B=753a37ea-0b16-498c-9126-7c1b841d60b5
ID_C=25c388cc-3bee-4660-b861-3c8534f8bdd4

# The stand-in records, per run, its folder and arguments, and its own pid and
# its parent's, under the name of the folder its session belongs to.
mkdir -p /usr/local/bin /work/d
cat > /usr/local/bin/claude <<EOF
#!/bin/sh
case \$1 in
  --resume) id=\$2 ;;
  *) case \$PWD in */a) id=$ID_A ;; */b) id=$ID_B ;; *) id=$ID_C ;; esac ;;
esac
case \$id in $ID_A) name=a ;; $ID_B) name=b ;; *) name=c ;; esac
printf '%s %s\n' "\$PWD" "\$*" >> "/work/claude-runs-\$name"
printf '%s %s\n' "\$\$" "\$PPID" > "/work/claude-pid-\$name"
start=\$(sed 's/.*) //' /proc/\$\$/stat | cut -d' ' -f20)
mkdir -p "\$HOME/.claude/sessions"
printf '{"pid":%s,"sessionId":"%s","procStart":"%s","kind":"interactive","entrypoint":"cli"}' \$\$ "\$id" "\$start" > "\$HOME/.claude/sessions/\$\$.json"
sleep 1000
EOF
chmod +x /usr/local/bin/claude

new_session main code /work/a
tm send-keys -t main:0.0 'claude' Enter
tm split-window -h -t main:0 -c /work/b
tm send-keys -t main:0.1 'claude' Enter
tm split-window -h -t main:0 -c /work/c
tm send-keys -t main:0.2 'claude' Enter
sleep 2
run -L "$L" save || fail "save failed"
[ "$(grep -c 'claude session:' /work/out)" = 3 ] || fail "the three Claude panes were not saved"
ok "the three Claude panes are saved"

# Each Claude dies, and each pane's shell lives on. Then pane 0's shell moves
# to /tmp, pane 1 gets a line half typed at its prompt, and pane 2 goes into
# copy mode.
for p in 0 1 2; do tm send-keys -t "main:0.$p" C-c; done
sleep 1
rm -f /work/claude-runs-* /work/claude-pid-*
tm send-keys -t main:0.0 'cd /tmp' Enter
tm send-keys -t main:0.1 'touch /work/PARTIAL_LINE_RAN; : '
tm copy-mode -t main:0.2
sleep 1

run restore-server "$L" || fail "the dry run failed"
grep -q 'pane 2: skip claude: the pane is in copy mode' /work/out || fail "the dry run does not skip the pane in copy mode"
ok "the dry run skips the pane in copy mode"

run restore-server "$L" --apply || fail "restore failed"
sleep 2
grep -q "pane main:0.2: skip claude: the pane is in copy mode" /work/out || fail "the restore does not say it skipped the pane in copy mode"
[ -f /work/claude-runs-c ] && fail "the pane in copy mode was resumed: $(cat /work/claude-runs-c)"
ok "the pane in copy mode is skipped"

[ "$(cat /work/claude-runs-a 2>/dev/null)" = "/work/a --resume $ID_A" ] || fail "pane 0 was not resumed in its saved folder: $(cat /work/claude-runs-a 2>&1)"
ok "the pane whose shell moved to /tmp is resumed in its saved folder"

[ -f /work/PARTIAL_LINE_RAN ] && fail "the line half typed at pane 1's old prompt ran"
[ "$(cat /work/claude-runs-b 2>/dev/null)" = "/work/b --resume $ID_B" ] || fail "pane 1 was not resumed by its id: $(cat /work/claude-runs-b 2>&1)"
ok "the line half typed at pane 1's prompt is dropped, and pane 1 is resumed in the same run as the skip"

pane_pid=$(tm display -p -t main:0.1 '#{pane_pid}')
parent=$(cut -d' ' -f2 /work/claude-pid-b)
[ "$parent" = "$pane_pid" ] || fail "claude's parent is $parent, not the pane's shell $pane_pid"
ok "claude runs as the child of the pane's shell"

# By id: were the pane to close, the next one would take its index.
pane_id=$(tm display -p -t main:0.1 '#{pane_id}')
tm send-keys -t "$pane_id" C-c
sleep 1
state=$(tm display -p -t "$pane_id" '#{pane_dead} #{pane_current_command}' 2>&1)
[ "$state" = '0 sh' ] || fail "after claude exited, pane 1 is not live at a shell: '$state'"
ok "after claude exits, the pane is still there at a shell"

echo 'PASS a-dead-claude-is-resumed-in-a-fresh-shell-in-its-saved-folder'
