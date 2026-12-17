# Sourced by the setup cases, after harness.sh. Stands in for the machine a
# setup script changes.
#
# The scripts find the repo from their own path, so each case runs a copy: the
# real setup/ folder, setup.sh, presentation.sh and the OS resolver, under
# $SETUP_TREE. Anything a script would run from elsewhere in the repo, such as
# home/wsl/bin/gpg-bridge-install, is a stand-in the case writes with
# tree_command, so nothing real is installed. HOME is a folder of the case's.
#
# The machine's commands are stand-ins on PATH, written with machine_command.
# Two are given here, and keep what they were asked to change, which is what a
# case reads afterwards:
#   sudo       apt-get install adds each package to $INSTALLED_PACKAGES;
#              apt-get update fails once apt_update_fails is called
#   systemctl  --user enable adds each unit to $ENABLED_UNITS

SETUP_TREE=$WORK/dotfiles
ENABLED_UNITS=$WORK/enabled-units
INSTALLED_PACKAGES=$WORK/installed-packages
APT_UPDATE_FAILS=$WORK/apt-update-fails
HOME=$WORK/home
XDG_CONFIG_HOME=$HOME/.config
export HOME XDG_CONFIG_HOME
mkdir -p "$SETUP_TREE" "$WORK/machine" "$HOME"
: > "$ENABLED_UNITS"
: > "$INSTALLED_PACKAGES"
cp -R "$REPO/setup" "$SETUP_TREE/setup"
cp "$REPO/setup.sh" "$REPO/presentation.sh" "$REPO/resolve-os.sh" "$SETUP_TREE/"

PATH=$WORK/machine:$PATH
export PATH

# <path in the tree> <exit status>: a command in the copied repo that does
# nothing and exits with the status given.
tree_command() {
  mkdir -p "$(dirname "$SETUP_TREE/$1")"
  printf '#!/bin/sh\nexit %s\n' "$2" > "$SETUP_TREE/$1"
  chmod +x "$SETUP_TREE/$1"
}

# <name> <exit status>: the same, for a command on the machine's PATH.
machine_command() {
  printf '#!/bin/sh\nexit %s\n' "$2" > "$WORK/machine/$1"
  chmod +x "$WORK/machine/$1"
}

# The user unit install.sh would have linked, as a file in its place.
linked_unit() {
  mkdir -p "$XDG_CONFIG_HOME/systemd/user"
  : > "$XDG_CONFIG_HOME/systemd/user/$1"
}

apt_update_fails() {
  : > "$APT_UPDATE_FAILS"
}

cat > "$WORK/machine/sudo" <<EOS
#!/bin/sh
case "\$*" in
  'apt-get update') [ ! -e '$APT_UPDATE_FAILS' ] ;;
  'apt-get install -y '*)
    shift 3
    printf '%s\n' "\$@" >> '$INSTALLED_PACKAGES' ;;
  *) exit 0 ;;
esac
EOS
chmod +x "$WORK/machine/sudo"

cat > "$WORK/machine/systemctl" <<EOS
#!/bin/sh
[ "\$1" = --user ] || exit 1
shift
case "\$1" in
  daemon-reload) exit 0 ;;
  enable)
    shift
    for arg in "\$@"; do
      case "\$arg" in -*) ;; *) printf '%s\n' "\$arg" >> '$ENABLED_UNITS' ;; esac
    done ;;
  *) exit 1 ;;
esac
EOS
chmod +x "$WORK/machine/systemctl"
