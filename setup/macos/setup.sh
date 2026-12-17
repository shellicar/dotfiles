#!/bin/sh
# macOS bootstrap: Homebrew -> declared packages -> link configs. Each step runs
# even when one before it failed, and the script exits 1 naming the ones that
# did; see setup/steps.sh.

DIR=$(cd "$(dirname "$0")" && pwd)
DOTFILES=$(cd "$DIR/../.." && pwd)
# shellcheck source=../../presentation.sh
. "$DOTFILES/presentation.sh"
# shellcheck source=../steps.sh
. "$DOTFILES/setup/steps.sh"

# Installers are downloaded here whole and run from the file, so a failed or
# cut-short download is never run: `bash -c "$(curl …)"` runs an empty string
# as success when curl fails.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Homebrew. Its installer also pulls in the Xcode Command Line Tools (git,
# compilers), which breaks the no-git / no-brew chicken-and-egg.
# NONINTERACTIVE=1 makes the installer run `sudo -n`, which aborts when sudo is
# locked. `sudo -v` unlocks it first.
# shellenv is captured before the eval because `eval "$(…)"` of a brew that is
# not there evals nothing and succeeds.
homebrew() {
  if ! command -v brew >/dev/null 2>&1; then
    sudo -v || return
    curl -fsSL -o "$tmp/homebrew-install.sh" https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh || return
    NONINTERACTIVE=1 /bin/bash "$tmp/homebrew-install.sh" || return
  fi
  shellenv=$(/opt/homebrew/bin/brew shellenv) || return
  eval "$shellenv"
}

# Declared dependencies.
brew_bundle() {
  brewfile=$(cat "$DOTFILES/setup/Brewfile" "$DIR/Brewfile") || return
  printf '%s\n' "$brewfile" | brew bundle --file=-
}

# pnpm, into the PNPM_HOME that os/macos.env.sh sets. The file is checked
# first because `.` of a missing file ends the whole script, not the step.
pnpm_install() {
  env_file=$DOTFILES/os/macos.env.sh
  [ -f "$env_file" ] || { echo "missing $env_file" >&2; return 1; }
  # shellcheck source=../../os/macos.env.sh
  . "$env_file" || return
  "$DOTFILES/setup/install-pnpm.sh"
}

checks() {
  "$DOTFILES/setup/check-corepack.sh" || return
  "$DOTFILES/setup/check-tmux.sh"
}

# Node toolchain. Pick a Node version to taste:
# fnm install --lts
# fnm default <version>

# GitVersion, both majors. The `gitversion` wrapper picks one per repo from
# that repo's GitVersion.yml, so a machine carrying only one still fails
# wherever the other is wanted.
gitversion_5() { "$DIR/../install-gitversion.sh" 5; }
gitversion_6() { "$DIR/../install-gitversion.sh" 6; }

# Link the configs into $HOME.
link_configs() {
  "$DOTFILES/install.sh"
}

# Autosave every tmux server's layout on a timer, replacing the old in-tmux
# watcher. The LaunchAgent is linked into ~/Library/LaunchAgents by install.sh
# in the step before. bootout first so a re-run reloads a changed plist.
# NOT TESTED HERE (no macOS in this environment); see the plist's header for
# the checks to run on a Mac.
tmux_autosave() {
  agent="$HOME/Library/LaunchAgents/com.shellicar.tmux-snapshot-sweep.plist"
  # Fails when the agent is not loaded, as on a first run.
  launchctl bootout "gui/$(id -u)" "$agent" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$agent"
}

step 'Homebrew' homebrew
step 'Brewfile packages' brew_bundle
step 'pnpm' pnpm_install
step 'checks' checks
step 'GitVersion 5' gitversion_5
step 'GitVersion 6' gitversion_6
step 'link configs' link_configs
step 'tmux autosave agent' tmux_autosave
steps_report
