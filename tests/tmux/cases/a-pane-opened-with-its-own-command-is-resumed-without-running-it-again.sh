#!/bin/sh
# A pane opened with a command of its own, whose Claude has died, is resumed
# in a fresh login shell in its saved folder, as a new window gets one: the
# pane's own command is not run again, as respawn-pane run without a command
# would.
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
# Pane 1 is opened with a command of its own, which leaves a login shell.
tm split-window -h -t main:0 -c /work/d "sh -c 'echo RERAN >> /work/reran; exec sh -l'"
sleep 1
tm send-keys -t main:0.1 'claude' Enter
sleep 2
run -L "$L" save || fail "save failed"
grep -q "/work/d  (claude session: $ID_C)" /work/out || fail "pane 1's session was not saved"
ok "the pane opened with its own command is saved with its session"

tm send-keys -t main:0.1 C-c
sleep 1
rm -f /work/claude-runs-* /work/claude-pid-*
tm send-keys -t main:0.1 'cd /tmp' Enter
sleep 1

run restore-server "$L" --apply || fail "restore failed"
sleep 2
[ "$(wc -l < /work/reran)" = 1 ] || fail "the pane's own command ran again: $(wc -l < /work/reran) runs"
ok "the pane's own command is not run again"
[ "$(cat /work/claude-runs-c 2>/dev/null)" = "/work/d --resume $ID_C" ] || fail "the pane was not resumed in its saved folder: $(cat /work/claude-runs-c 2>&1)"
ok "the pane is resumed in its saved folder"

pane_pid=$(tm display -p -t main:0.1 '#{pane_pid}')
parent=$(cut -d' ' -f2 /work/claude-pid-c)
[ "$parent" = "$pane_pid" ] || fail "claude's parent is $parent, not the pane's shell $pane_pid"
ok "claude runs as the child of the pane's shell"

# By id: were the pane to close, the next one would take its index.
pane_id=$(tm display -p -t main:0.1 '#{pane_id}')
tm send-keys -t "$pane_id" C-c
sleep 1
state=$(tm display -p -t "$pane_id" '#{pane_dead} #{pane_current_command}' 2>&1)
[ "$state" = '0 sh' ] || fail "after claude exited, the pane is not live at a shell: '$state'"
ok "after claude exits, the pane is still there at a shell"

echo 'PASS a-pane-opened-with-its-own-command-is-resumed-without-running-it-again'
