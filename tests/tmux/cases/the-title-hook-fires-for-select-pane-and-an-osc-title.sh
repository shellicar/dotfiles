#!/bin/sh
# The pane-title-changed window hook in each home/<os>/.tmux.pane-cmd.conf
# loads, and fires both when tmux sets a pane's title (select-pane -T) and when
# a program in the pane writes its own with OSC 2, which is how the shell
# prompt and Claude Code set theirs. The hook's own command is replaced with
# one that records the title, so this shows when the hook fires, not what its
# process lookup finds.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

new_session main edit /work/a
settle

for os in macos linux; do
  tm set-hook -gwu pane-title-changed
  tm source-file "/repo/home/$os/.tmux.pane-cmd.conf" || fail "the $os hook does not load"
  tm show-hooks -gw | grep -q '^pane-title-changed' || fail "the $os hook is not listed by show-hooks -gw"
  ok "the $os hook loads as a global window hook"
done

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
