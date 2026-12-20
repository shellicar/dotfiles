#!/bin/sh
# User-private bins — prepended LAST so they take precedence over Homebrew etc.
# load.sh sources this at the very end of the env phase; its position is the rule.

# Move $1 to the front of PATH, dropping any existing copy, so this file
# running twice (.zshenv, then .zprofile after path_helper) leaves one entry.
path_prepend() {
  [ -d "$1" ] || return 0
  _new=; _rest=$PATH
  while [ -n "$_rest" ]; do
    case "$_rest" in
      *:*) _seg=${_rest%%:*}; _rest=${_rest#*:} ;;
      *)   _seg=$_rest; _rest= ;;
    esac
    [ "$_seg" = "$1" ] || _new=${_new:+$_new:}$_seg
  done
  PATH="$1${_new:+:$_new}"
  unset _new _rest _seg
}

# Homebrew, ahead of the system dirs path_helper puts first. Guarded because an
# unset prefix would otherwise prepend "/bin", which exists.
path_prepend "${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/sbin}"
path_prepend "${HOMEBREW_PREFIX:+$HOMEBREW_PREFIX/bin}"

# Go: go/bin is GOPATH/bin, where `go install` drops tools. Listed first so the
# user bins below take precedence over it.
path_prepend "$HOME/go/bin"

path_prepend "$HOME/bin"
path_prepend "$HOME/.local/bin"
path_prepend "$HOME/repos/shellicar/skills/scripts"
path_prepend "$HOME/repos/shellicar/skills-v2/scripts"
path_prepend "$PNPM_BIN"

# TEMPORARY (2026-11-05): /usr/local/bin first, so `claude` resolves to the
# root-owned shim /usr/local/bin/claude (runs each session in claude.slice) instead of the
# installer's ~/.local/bin/claude. Only `claude` changes: nothing else in /usr/local/bin has
# an earlier copy on PATH. Guarded on the shim so it is a no-op elsewhere (on macOS
# /usr/local/bin is Intel Homebrew's). The proper placement is #64's to decide.
if [ -x /usr/local/bin/claude ]; then path_prepend /usr/local/bin; fi
export PATH
