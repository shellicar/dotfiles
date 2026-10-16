#!/bin/sh
# The status bar and choose-tree formats in .tmux.conf read the pane options
# @pane-cmd and @pane-state. With @pane-cmd set to claude, the command slot
# shows the session name from the pane title; with it unset, the test falls
# back to pane_current_command. @pane-state takes the glyph slot while set,
# and the prompt's glyph from the title shows otherwise. The options are set
# by hand here; what sets them is not part of this case.
set -u
# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /case/lib.sh

# A tmux client counts as UTF-8 only when the first of LC_ALL, LC_CTYPE and LANG
# that is set names UTF-8 (or it is given -u); otherwise what it prints has every
# non-ASCII character replaced with _. The values compared here are emoji and …,
# so LC_ALL, the one checked first, is set.
export LC_ALL=C.UTF-8

new_session main edit /work/a
settle

# The format pieces and the window status format exactly as .tmux.conf sets them.
grep -E '^set -g @(ws|ct)-|^setw -g window-status-format ' /repo/home/common/.tmux.conf > /work/formats.conf
grep -q '^setw -g window-status-format ' /work/formats.conf || fail "no window-status-format line in .tmux.conf"
tm source-file /work/formats.conf || fail "the format lines do not load"

P=main:0
status() { tm display-message -p -t "$P" "$(tm show -gwv window-status-format)"; }
tree_window() { tm display-message -p -t "$P" '#{E:@ct-window-fmt}'; }
tree_pane() { tm display-message -p -t "$P" '#{E:@ct-pane-fmt}'; }
piece() { tm display-message -p -t "$P" "#{E:$1}"; }
starts() { # <text> <prefix> <what>
  case $1 in "$2"*) ;; *) fail "$3 does not start with [$2]: [$1]" ;; esac
}
contains() { # <text> <part> <what>
  case $1 in *"$2"*) ;; *) fail "$3 does not contain [$2]: [$1]" ;; esac
}

current=$(tm display -p -t "$P" '#{pane_current_command}')

# A Claude Code pane, titled "<glyph> <session name>".
tm select-pane -t "$P" -T '✳ a session name that runs long'

[ "$(piece @ws-cmd)" = "$current" ] || fail "with @pane-cmd unset, @ws-cmd is [$(piece @ws-cmd)], not pane_current_command [$current]"
[ "$(piece @ct-cmd)" = "$current" ] || fail "with @pane-cmd unset, @ct-cmd is [$(piece @ct-cmd)], not pane_current_command [$current]"
ok "with @pane-cmd unset, both show pane_current_command: $current"

tm set -p -t "$P" @pane-cmd claude
[ "$(piece @ws-cmd)" = 'a session name t…' ] || fail "with @pane-cmd=claude, @ws-cmd is [$(piece @ws-cmd)]"
[ "$(piece @ct-cmd)" = 'a session name that runs long' ] || fail "with @pane-cmd=claude, @ct-cmd is [$(piece @ct-cmd)]"
contains "$(status)" 'a session name t…' "the status format"
contains "$(tree_window)" 'a session name that runs long' "the tree window row"
contains "$(tree_pane)" 'a session name that runs long' "the tree pane row"
ok "with @pane-cmd=claude, the bar shows the cut name and the tree the whole one: $(status)"

# A Claude title is not one of the prompt's glyphs, so the slot is empty.
[ -z "$(piece @ws-glyph)" ] || fail "a Claude pane with no @pane-state has a glyph: [$(piece @ws-glyph)]"
starts "$(status)" '#[fg=colour81]' "the status format with no @pane-state"
ok "with no @pane-state, a Claude pane has no glyph: $(status)"

tm set -p -t "$P" @pane-state '⚠️'
[ "$(piece @ws-glyph)" = '⚠️ ' ] || fail "with @pane-state set, @ws-glyph is [$(piece @ws-glyph)]"
starts "$(status)" '⚠️ ' "the status format"
starts "$(tree_window)" '⚠️ ' "the tree window row"
starts "$(tree_pane)" '⚠️ ' "the tree pane row"
ok "@pane-state takes the glyph slot: $(status) / $(tree_window) / $(tree_pane)"

tm set -p -t "$P" @pane-cmd sh
[ "$(piece @ws-cmd)" = "$current" ] || fail "with @pane-cmd=sh, @ws-cmd is [$(piece @ws-cmd)], not pane_current_command [$current]"
[ "$(piece @ct-cmd)" = "$current" ] || fail "with @pane-cmd=sh, @ct-cmd is [$(piece @ct-cmd)], not pane_current_command [$current]"
ok "with @pane-cmd set to something else, both show pane_current_command: $current"

# A shell pane, titled by the prompt "<glyph> <folder>".
tm set -pu -t "$P" @pane-cmd
tm select-pane -t "$P" -T '✅ dotfiles'
starts "$(status)" '⚠️ ' "the status format of a shell pane with @pane-state set"
ok "@pane-state shows in place of the prompt's glyph while set: $(status)"

tm set -pu -t "$P" @pane-state
[ "$(piece @ws-glyph)" = '✅ ' ] || fail "with @pane-state unset, @ws-glyph is [$(piece @ws-glyph)]"
starts "$(status)" '✅ #[fg=colour81]dotfiles' "the status format"
starts "$(tree_window)" '✅ #[fg=colour81]dotfiles' "the tree window row"
starts "$(tree_pane)" '✅ ' "the tree pane row"
contains "$(status)" ":#[fg=colour250]$current" "the status format"
ok "with @pane-state unset, the prompt's glyph is back: $(status) / $(tree_window) / $(tree_pane)"

echo 'PASS the-bar-and-tree-show-a-panes-own-command-and-state'
