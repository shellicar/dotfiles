#!/bin/sh
# A Claude started by orchestrator-launch, in a config folder of its own, is
# saved with the launcher's absolute path and project, though both were given
# relative to a folder the pane has since left, and restore types the launcher
# back with the session id. The environment, the working directory and the argv
# are read from this container's own /proc, and the path holds a space, so its
# quoting goes through a real shell. The launcher and Claude are stand-ins.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

ID=04f4ebc0-3717-441f-8297-1ef9301eda42
mkdir -p '/work/my tool/bin' /work/projects/p /usr/local/bin

# As the real launcher does: --project is its own, the rest is claude's, which
# runs in the project with an environment of its own.
cat > '/work/my tool/bin/orchestrator-launch' <<'EOF2'
#!/bin/sh
[ "$1" = --project ] || exit 64
project=$2
shift 2
(cd -- "$project" && exec env -i "PATH=$PATH" "HOME=$HOME" CLAUDE_CONFIG_DIR=/work/config claude "$@")
EOF2
cat > /usr/local/bin/claude <<EOF2
#!/bin/sh
printf '%s|%s|%s\n' "\$PWD" "\${CLAUDE_CONFIG_DIR-}" "\$*" >> /work/claude-runs
start=\$(sed 's/.*) //' /proc/\$\$/stat | cut -d' ' -f20)
mkdir -p "\$CLAUDE_CONFIG_DIR/sessions"
printf '{"pid":%s,"sessionId":"$ID","procStart":"%s","kind":"interactive","entrypoint":"cli"}' \$\$ "\$start" > "\$CLAUDE_CONFIG_DIR/sessions/\$\$.json"
sleep 1000
EOF2
chmod +x '/work/my tool/bin/orchestrator-launch' /usr/local/bin/claude

new_session main code /work/a
tm split-window -h -t main:0 -c /work/b
tm send-keys -t main:0.0 "cd '/work/my tool'" Enter
tm send-keys -t main:0.0 'bin/orchestrator-launch --project ../projects/p --continue' Enter
sleep 2
[ "$(cat /work/claude-runs 2>&1)" = '/work/projects/p|/work/config|--continue' ] ||
  fail "the stand-in Claude is not running as set up: $(cat /work/claude-runs 2>&1)"

run -L "$L" save || fail "save failed"
US=$(printf '\037')
start="'/work/my tool/bin/orchestrator-launch' --project '/work/my tool/../projects/p'"
grep -qF "$US$start$US$ID$US/work/config$US" "$SNAP/current.snap" ||
  fail "the launcher, its project, the session id and the config folder were not saved: $(tr '\036\037' '\n|' < "$SNAP/current.snap")"
ok "saved with the launcher, its project, the session id and the config folder"

tm kill-server
rm -f /work/claude-runs
run restore-server "$L" || fail "the dry run failed"
grep -qF "run: $start --resume $ID" /work/out || fail "the dry run does not show the launcher"
ok "the dry run shows the launcher with the session id"

run restore-server "$L" --apply || fail "restore failed"
sleep 2
[ "$(cat /work/claude-runs 2>&1)" = "/work/projects/p|/work/config|--resume $ID" ] ||
  fail "the session was not resumed in its project and config folder: $(cat /work/claude-runs 2>&1)"
ok "restore resumed the session through the launcher, in its project and config folder"

echo 'PASS an-orchestrator-is-resumed-by-its-launcher'
