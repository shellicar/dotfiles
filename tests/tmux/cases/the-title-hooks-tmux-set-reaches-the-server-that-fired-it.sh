#!/bin/sh
# The pane-title-changed hook calls a bare `tmux set` from inside run-shell.
# On a server that is not on the default socket, that call has to reach the
# server that fired the hook, not the default one. The hook is the real one
# from home/linux/.tmux.pane-cmd.conf with only its process lookup replaced by
# fixed values, since the container's /proc and BusyBox are not what the
# hook runs against for real.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

new_session main edit /work/a
settle

# Everything from the start of the command up to the first `tmux set` is the
# lookup; it becomes "the shell is in the foreground and is called claude".
sed 's/p=#{pane_pid};.*\[ -n "$c" \] && tmux set -p -t /p=#{pane_pid}; g=$p; c=claude; [ -n "$c" ] \&\& tmux set -p -t /' \
  /repo/home/linux/.tmux.pane-cmd.conf > /work/hook.conf
grep -qF 'g=$p; c=claude; [ -n "$c" ] && tmux set -p -t "#{pane_id}" @pane-cmd "$c"' /work/hook.conf || { sed 's/^/    /' /work/hook.conf; fail "the lookup was not replaced"; }
# Only the run-shell line: the file's comment mentions /proc too.
grep '^ *run-shell ' /work/hook.conf | grep -q '/proc' && fail "the replaced hook still reads /proc"
grep -qF 'tmux set -pu -t "#{pane_id}" @pane-state' /work/hook.conf || fail "the replaced hook lost its @pane-state unset"
tm source-file /work/hook.conf || fail "the replaced hook does not load"
ok "the hook loads with its lookup replaced"

tm set -p -t main:0 @pane-state '!'
tm select-pane -t main:0 -T 'a new title'
sleep 1

[ "$(tm show -pqv -t main:0 @pane-cmd)" = claude ] || fail "the hook's tmux set did not reach this server: @pane-cmd=[$(tm show -pqv -t main:0 @pane-cmd)]"
ok "the hook set @pane-cmd on the server that fired it"
[ -z "$(tm show -pqv -t main:0 @pane-state)" ] || fail "the hook's tmux set -pu did not reach this server: @pane-state=[$(tm show -pqv -t main:0 @pane-state)]"
ok "the hook unset @pane-state on the server that fired it"
tmux -L default has-session 2>/dev/null && fail "a server is running on the default socket"
ok "no server is running on the default socket"

echo 'PASS the-title-hooks-tmux-set-reaches-the-server-that-fired-it'
