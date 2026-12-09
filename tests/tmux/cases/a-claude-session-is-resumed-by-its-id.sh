#!/bin/sh
# A pane running Claude Code is saved with its session id, read from the
# session file of the process found in the pane, and restore types
# `claude --resume <id>` into the rebuilt pane in its cwd. Claude is a script
# here that writes its session file as Claude Code does, with procStart taken
# from its own /proc/<pid>/stat, and records the arguments it was given. It
# waits on a child rather than exec'ing one, which would replace the argv the
# save reads; being a script, its argv starts with the shell and its path.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

ID_A=04f4ebc0-3717-441f-8297-1ef9301eda42
ID_B=753a37ea-0b16-498c-9126-7c1b841d60b5

# On the login shell's PATH, which /etc/profile resets in each new pane. The
# session id is the one --resume names, or else the one for its cwd's folder.
mkdir -p /usr/local/bin
cat > /usr/local/bin/claude <<EOF
#!/bin/sh
printf '%s\n' "\$*" > "/work/claude-args-\$(basename "\$PWD")"
case \$1 in
  --resume) id=\$2 ;;
  *) case \$PWD in */a) id=$ID_A ;; *) id=$ID_B ;; esac ;;
esac
start=\$(sed 's/.*) //' /proc/\$\$/stat | cut -d' ' -f20)
mkdir -p "\$HOME/.claude/sessions"
printf '{"pid":%s,"sessionId":"%s","procStart":"%s","kind":"interactive","entrypoint":"cli","tmux":"0:@0.%%0"}' \$\$ "\$id" "\$start" > "\$HOME/.claude/sessions/\$\$.json"
sleep 1000
EOF
chmod +x /usr/local/bin/claude

new_session main code /work/a
tm send-keys -t main:0.0 'claude --model opus --continue' Enter
tm split-window -h -t main:0 -c /work/b
tm split-window -h -t main:0 -c /work/c
# A file left by a Claude that has exited, under the pid of the shell in pane
# 2: a pid that is running, but whose start time is not the file's.
pid_c=$(tm display -p -t main:0.2 '#{pane_pid}')
mkdir -p "$HOME/.claude/sessions"
printf '{"pid":%s,"sessionId":"%s","procStart":"1"}' "$pid_c" "$ID_B" > "$HOME/.claude/sessions/$pid_c.json"
tm send-keys -t main:0.1 'claude' Enter
sleep 2

run -L "$L" save || fail "save failed"
grep -q "/work/a  (claude session: $ID_A)" /work/out || fail "pane 0's session was not saved"
grep -q "/work/b  (claude session: $ID_B)" /work/out || fail "pane 1's session was not saved"
grep '/work/c' /work/out | grep -q 'claude session:' && fail "pane 2 (/work/c) was saved with the session in its stale file"
ok "each Claude pane is saved with its own session id, and the stale file is ignored"

tm kill-server
rm -f /work/claude-args-*

run restore-server "$L" || fail "the dry run failed"
grep -q "run: claude --resume $ID_A" /work/out || fail "the dry run does not show the resume"
grep -q 'started with, not passed again: /usr/local/bin/claude --model opus$' /work/out || fail "the dry run does not show the original arguments"
ok "the dry run shows the resume and the arguments it will not pass"

run restore-server "$L" --apply || fail "restore failed"
sleep 2
[ "$(cat /work/claude-args-a 2>/dev/null)" = "--resume $ID_A" ] || fail "pane 0 was not resumed by its id: $(cat /work/claude-args-a 2>&1)"
[ "$(cat /work/claude-args-b 2>/dev/null)" = "--resume $ID_B" ] || fail "pane 1 was not resumed by its id: $(cat /work/claude-args-b 2>&1)"
[ -f /work/claude-args-c ] && fail "the pane whose file was stale ran claude"
ok "restore typed claude --resume <id> into each Claude pane, in its cwd"

echo 'PASS a-claude-session-is-resumed-by-its-id'
