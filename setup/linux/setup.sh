#!/bin/sh
# Linux bootstrap (Debian/Ubuntu): APT packages -> Homebrew -> declared packages
# -> link configs. Each step runs even when one before it failed, and the
# script exits 1 naming the ones that did; see setup/steps.sh.

DIR=$(cd "$(dirname "$0")" && pwd)
DOTFILES=$(cd "$DIR/../.." && pwd)
# shellcheck source=../../presentation.sh
. "$DOTFILES/presentation.sh"
# shellcheck source=../steps.sh
. "$DOTFILES/setup/steps.sh"

# Installers are downloaded here whole and run from the file, so a download cut
# short is never run as a partial script.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# APT packages, including what Homebrew's installer needs.
apt_packages() {
  sudo apt-get update || return
  packages=$(grep -vE '^[[:space:]]*(#|$)' "$DIR/packages") || return
  # shellcheck disable=SC2086  # one word per package
  sudo apt-get install -y $packages || return
  # ICU for GitVersion: the newest libicuNN this release's archive has.
  found=$(apt-cache search --names-only '^libicu[0-9]+$') || return
  icu=$(printf '%s\n' "$found" | cut -d' ' -f1 | sort -V | tail -n 1)
  if [ -n "$icu" ]; then sudo apt-get install -y "$icu" || return; else echo "No libicuNN package found; GitVersion will not start" >&2; fi
}

# Homebrew, into its default prefix /home/linuxbrew/.linuxbrew.
# NONINTERACTIVE=1 makes the installer run `sudo -n`, which aborts when sudo is
# locked, as it can be again once the apt-get above outlasts sudo's timeout.
# `sudo -v` unlocks it first.
# shellenv is given the shell name so it does not run ps (see os/linux.env.sh).
# It is captured before the eval because `eval "$(…)"` of a brew that is not
# there evals nothing and succeeds.
homebrew() {
  if ! command -v brew >/dev/null 2>&1 && [ ! -x /home/linuxbrew/.linuxbrew/bin/brew ]; then
    sudo -v || return
    curl -fsSL -o "$tmp/homebrew-install.sh" https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh || return
    NONINTERACTIVE=1 /bin/bash "$tmp/homebrew-install.sh" || return
  fi
  shellenv=$(/home/linuxbrew/.linuxbrew/bin/brew shellenv sh) || return
  eval "$shellenv"
}

# Declared dependencies.
brew_bundle() {
  brew bundle --file="$DOTFILES/setup/Brewfile"
}

# pnpm, into the PNPM_HOME that os/linux.env.sh sets. The file is checked
# first because `.` of a missing file ends the whole script, not the step.
pnpm_install() {
  env_file=$DOTFILES/os/linux.env.sh
  [ -f "$env_file" ] || { echo "missing $env_file" >&2; return 1; }
  # shellcheck source=../../os/linux.env.sh
  . "$env_file" || return
  "$DOTFILES/setup/install-pnpm.sh"
}

checks() {
  "$DOTFILES/setup/check-corepack.sh" || return
  "$DOTFILES/setup/check-tmux.sh"
}

# Rust via rustup's own script, which installs to ~/.rustup and ~/.cargo.
# --no-modify-path stops the installer from editing shell rc files (it would
# add `. "$HOME/.cargo/env"`); the dotfiles put ~/.cargo/bin on PATH in
# os/linux.env.sh instead. -y answers its prompts so setup runs unattended.
# The download and the arguments are from
# https://rust-lang.github.io/rustup/installation/other.html.
# Only rustup is checked, so every machine gets the same rustup-managed Rust:
# one from apt is ignored, and rustup's, first on PATH, is the one used.
rustup_install() {
  if ! command -v rustup >/dev/null 2>&1 && [ ! -x "$HOME/.cargo/bin/rustup" ]; then
    curl --proto '=https' --tlsv1.2 -sSf -o "$tmp/rustup-init.sh" https://sh.rustup.rs || return
    sh "$tmp/rustup-init.sh" -y --no-modify-path || return
  fi
}

# GitVersion, both majors. The `gitversion` wrapper picks one per repo from
# that repo's GitVersion.yml, so a machine carrying only one still fails
# wherever the other is wanted.
gitversion_5() { "$DIR/../install-gitversion.sh" 5; }
gitversion_6() { "$DIR/../install-gitversion.sh" 6; }

# Link the configs into $HOME.
link_configs() {
  "$DOTFILES/install.sh"
}

# The directory for bash's HISTFILE, which bash will not create.
bash_history_dir() {
  mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/bash"
}

step 'APT packages' apt_packages
step 'Homebrew' homebrew
step 'Brewfile packages' brew_bundle
step 'pnpm' pnpm_install
step 'checks' checks
step 'Rust' rustup_install
step 'GitVersion 5' gitversion_5
step 'GitVersion 6' gitversion_6
step 'link configs' link_configs
step 'bash history folder' bash_history_dir
steps_report
