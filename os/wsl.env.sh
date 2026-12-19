#!/bin/sh
# WSL environment. WSL is Debian/Ubuntu underneath, so it shares the linux
# environment (pnpm, the CA bundle, ...). Add WSL-only bits below.
[ -f "$DOTFILES/os/linux.env.sh" ] && . "$DOTFILES/os/linux.env.sh"

# BROWSER is left unset: xdg-open opens links in the Windows browser itself.
# See xdg-utils in setup/wsl/packages.
