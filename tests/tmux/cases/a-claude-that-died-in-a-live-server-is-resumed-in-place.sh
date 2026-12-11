#!/bin/sh
# On a server that is still running, restore resumes a pane whose Claude Code
# has died, typing `claude --resume <id>` into the pane at its shell, and
# reports a pane still running its saved session as ok, typing nothing there.
# Claude is the same kind of stand-in script as in
# a-claude-session-is-resumed-by-its-id.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

ID_A=04f4ebc0-3717-441f-8297-1ef9301eda42
ID_B=753a37ea-0b16-498c-9126-7c1b841d60b5

# Each run appends its arguments, so a second run in a pane shows up.
mkdir -p /usr/local/bin
cat > /usr/local/bin/claude <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "/work/claude-args-\$(basename "\$PWD")"
case \$1 in
  --resume) id=\$2 ;;
  *) case \$PWD in */a) id=$ID_A ;; *) id=$ID_B ;; esac ;;
esac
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
sleep 2
run -L "$L" save || fail "save failed"
[ "$(grep -c 'claude session:' /work/out)" = 2 ] || fail "both Claude panes were not saved"
ok "both Claude panes are saved"

# Pane 1's Claude dies; tmux and the pane's shell live on.
tm send-keys -t main:0.1 C-c
sleep 1
rm -f /work/claude-args-*

run restore-server "$L" || fail "the dry run failed"
grep -q "pane 0: ok: claude session $ID_A already running" /work/out || fail "the dry run does not report pane 0 as ok"
grep -q "pane 1: resume: claude --resume $ID_B" /work/out || fail "the dry run does not plan to resume pane 1"
ok "the dry run reports pane 0 ok and plans to resume pane 1"

run restore-server "$L" --apply || fail "restore failed"
sleep 2
[ "$(cat /work/claude-args-b 2>/dev/null)" = "--resume $ID_B" ] || fail "pane 1 was not resumed by its id: $(cat /work/claude-args-b 2>&1)"
[ -f /work/claude-args-a ] && fail "pane 0, still running its session, was typed into: $(cat /work/claude-args-a)"
grep -q "pane main:0.0: ok: claude session $ID_A already running" /work/out || fail "the restore does not report pane 0 as ok"
ok "restore resumed only the pane whose Claude died, and reported the other ok"

echo 'PASS a-claude-that-died-in-a-live-server-is-resumed-in-place'
