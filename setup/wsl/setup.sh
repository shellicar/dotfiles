#!/bin/sh
# WSL layer on top of the Linux setup. Each step runs even when one before it
# failed, and the script exits 1 naming the ones that did; see setup/steps.sh.

DIR=$(cd "$(dirname "$0")" && pwd)
DOTFILES=$(cd "$DIR/../.." && pwd)
# shellcheck source=../../presentation.sh
. "$DOTFILES/presentation.sh"
# shellcheck source=../steps.sh
. "$DOTFILES/setup/steps.sh"

# APT packages only WSL needs.
apt_packages() {
  sudo apt-get update || return
  packages=$(grep -vE '^[[:space:]]*(#|$)' "$DIR/packages") || return
  # shellcheck disable=SC2086  # one word per package
  sudo apt-get install -y $packages || return
  # wslu where this release's archive has it (24.04 does, 26.04 does not):
  # 24.04's xdg-open needs its wslview to open links in Windows.
  if apt-cache show wslu >/dev/null 2>&1; then sudo apt-get install -y wslu || return; fi
}

# Reach the card held by the Windows gpg-agent. Fails when the card does not
# answer, as it does with the key out of its dock.
# gpg-bridge.service is linked into $HOME by install.sh, in the linux layer,
# and this runs even when that failed. The installer masks the local gpg-agent
# before it enables the bridge, so without the unit it would leave neither
# agent; hence the check before it.
gpg_bridge() {
  unit=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/gpg-bridge.service
  [ -e "$unit" ] || { echo "$unit is not linked: run install.sh first" >&2; return 1; }
  "$DOTFILES/home/wsl/bin/gpg-bridge-install" --apply
}

# Autosave every tmux server's layout on a timer, replacing the old in-tmux
# watcher. The units are linked into ~/.config/systemd/user by install.sh (run
# by the linux layer before this). Enabling the timer is all that is needed: it
# runs the oneshot service, which runs .local/bin/tmux-snapshot-sweep. They are
# user units: `systemctl --user status tmux-snapshot-sweep.timer`.
tmux_autosave() {
  systemctl --user daemon-reload || return
  systemctl --user enable --now tmux-snapshot-sweep.timer
}

# Mount the disk every distro shares for Claude tooling, now and each time the
# distro starts. The unit is linked by install.sh, as the timer above is, and
# skips itself on a machine that has no such disk.
claude_tooling_disk() {
  systemctl --user daemon-reload || return
  systemctl --user enable --now claude-tooling-mount.service
}

step 'APT packages for WSL' apt_packages
step 'gpg bridge to Windows' gpg_bridge
step 'tmux autosave timer' tmux_autosave
step 'shared Claude tooling disk' claude_tooling_disk
steps_report
