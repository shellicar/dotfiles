#!/bin/sh
# The pane-title-changed window hook in .tmux.conf fires both when tmux sets a
# pane's title (select-pane -T) and when a program in the pane writes its own
# with OSC 2, which is how the shell prompt and Claude Code set theirs. The
# hook's own command is replaced with one that records the title, so this
# shows when the hook fires, not what its ps pipeline finds.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

new_session main edit /work/a
settle

# The hook exactly as .tmux.conf sets it, braces and all.
sed -n '/^set-hook -gw pane-title-changed {/,/^}/p' /repo/home/common/.tmux.conf > /work/hook.conf
[ -s /work/hook.conf ] || fail "no pane-title-changed hook in .tmux.conf"
tm source-file /work/hook.conf || fail "the hook does not load"
tm show-hooks -gw | grep -q '^pane-title-changed' || fail "the hook is not listed by show-hooks -gw"
ok "the hook loads as a global window hook"

tm set-hook -gw pane-title-changed 'set -pF @fired "#{pane_title}"'
fired() { tm show -pqv -t main:0 @fired; }

tm select-pane -t main:0 -T 'set by select-pane'
sleep 1
[ "$(fired)" = 'set by select-pane' ] || fail "the hook did not fire for select-pane -T: @fired=[$(fired)]"
ok "it fires for select-pane -T"

tm send-keys -t main:0 "printf '\\033]2;set by osc\\033\\\\'" Enter
sleep 1
[ "$(tm display -p -t main:0 '#{pane_title}')" = 'set by osc' ] || fail "the OSC 2 write did not set the title: $(tm display -p -t main:0 '#{pane_title}')"
[ "$(fired)" = 'set by osc' ] || fail "the hook did not fire for an OSC 2 write: @fired=[$(fired)]"
ok "it fires for an OSC 2 write from inside the pane"

echo 'PASS the-title-hook-fires-for-select-pane-and-an-osc-title'
