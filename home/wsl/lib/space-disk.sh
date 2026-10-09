#!/bin/sh
#
# space-disk.sh, WSL: which Windows disk space's rows free space on. Sourced by
# space, never executed. Replaces the Linux file of the same name.
#
# TWO DISKS, AND WINDOWS KNOWS WHERE THEY ARE. The distro's filesystem is an
# ext4.vhdx file on a Windows drive, and Docker Desktop keeps its data in a
# separate docker_data.vhdx, which cannot be seen as a filesystem from inside
# the distro at all. So docker's rows get a section of their own, and both
# headers name the file and the drive, read from Windows: the registry for the
# distro, Docker Desktop's settings for docker. Anything that cannot be read,
# which includes running where Windows interop is blocked, is left out of the
# header rather than guessed.

# Windows paths come back with a carriage return, and cmd.exe warns on stderr
# when started from a Linux folder, so it is started from the C: drive.
space_win_env() {
  (cd /mnt/c 2>/dev/null && cmd.exe /c "echo %$1%" 2>/dev/null) | tr -d '\r'
}

space_docker_where() { printf 'own\n'; }

# Docker Desktop puts its disk in disk\docker_data.vhdx under CustomWslDistroDir
# when that is set, and under its default folder on C: when it is not. Given
# Docker's total in KiB; with none, the header says nothing about use.
space_docker_label() {
  label='Docker disk'
  appdata=$(space_win_env APPDATA)
  case "$appdata" in
    ?:\\*)
      settings="$(wslpath -u "$appdata" 2>/dev/null)/Docker/settings-store.json"
      if [ -f "$settings" ]; then
        dir=$(sed -n 's/.*"CustomWslDistroDir"[^"]*"\([^"]*\)".*/\1/p' "$settings" | head -1)
        case "$dir" in
          ?:*) label="$label · docker_data.vhdx on $(printf '%s' "$dir" | cut -c1-2)" ;;
          '') label="$label · docker_data.vhdx on C:" ;;
        esac
      fi
      ;;
  esac
  if [ -n "${1:-}" ]; then printf '%s · %s used\n' "$label" "$(human "$1")"; else printf '%s\n' "$label"; fi
}

# The distro's own disk is the ext4.vhdx under its BasePath in the registry.
space_disk_name() {
  [ "$1" = / ] || return 0
  name='WSL disk'
  if [ -n "${WSL_DISTRO_NAME:-}" ]; then
    base=$( (cd /mnt/c 2>/dev/null && reg.exe query 'HKCU\Software\Microsoft\Windows\CurrentVersion\Lxss' /s 2>/dev/null) |
      tr -d '\r' | awk -v d="$WSL_DISTRO_NAME" '
        /^HKEY_/ { key = $0; next }
        $1 == "DistributionName" && $3 == d { want = key }
        $1 == "BasePath" { sub(/^[ \t]*BasePath[ \t]+REG_[A-Z_]+[ \t]+/, ""); bp[key] = $0 }
        END { if (want != "") print bp[want] }')
    # A long-path prefix, \\?\, comes before the drive letter.
    base=${base#\\\\\?\\}
    case "$base" in
      ?:*) name="$name · ext4.vhdx on $(printf '%s' "$base" | cut -c1-2)" ;;
    esac
  fi
  printf '%s\n' "$name"
}
