#!/bin/sh
#
# space-os.sh, Linux and WSL: what space reads differently on this OS. Sourced
# by space, never executed. The macOS file of the same name answers the same
# questions with BSD tools.

# The user cache folder, whose folders are the cache rows.
space_cache_dir() { printf '%s\n' "$HOME/.cache"; }

# A process's start time the way Claude Code reads it to write a worktree lock:
# field 22 of /proc/<pid>/stat, in clock ticks since boot. The command name in
# field 2 can hold spaces and parentheses, so fields are counted from after its
# closing parenthesis, where field 3 starts. Fails when there is no process.
space_start_time() {
  stat_line=$(cat "/proc/$1/stat" 2>/dev/null) || return 1
  [ -n "$stat_line" ] || return 1
  # shellcheck disable=SC2086  # split into fields on purpose
  set -- ${stat_line##*) }
  [ $# -ge 20 ] || return 1
  shift 19
  printf '%s\n' "$1"
}

# The <start> of a lock line, as an awk regular expression: digits.
# shellcheck disable=SC2034  # read by space
SPACE_START_RE='[0-9]+'

# Every file under the paths read from stdin, one per line, that has more than
# one hard link, one per line: the path it was found under (as given),
# device:inode, link count, KiB used. What it could not read is left unsaid:
# du is asked about the same paths and says it.
space_links() {
  tr '\n' '\0' | xargs -0 sh -c 'find "$@" -type f -links +1 -printf "%H\t%D:%i\t%n\t%k\n" 2>/dev/null' find
  return 0
}

# KiB used under each path read from stdin, one per line, counting every hard
# link: "KiB<tab>path". What du could not read it says on stderr.
space_sizes() {
  tr '\n' '\0' | xargs -0 du -skl
  return 0
}

# KiB used by the files under the path that have no other hard link. What find
# could not read it says on stderr.
space_single_kib() {
  find "$1" -type f -links 1 -printf '%k\n' | LC_ALL=C awk '{ t += $1 } END { print t + 0 }'
}

# The device number of the filesystem holding each path read from stdin, one
# line per path in order, '?' for one that cannot be read.
space_devs() {
  paths=$(cat)
  devs=$(printf '%s\n' "$paths" | tr '\n' '\0' | xargs -0 stat -c %d 2>/dev/null)
  if [ "$(printf '%s\n' "$devs" | grep -c .)" -eq "$(printf '%s\n' "$paths" | grep -c .)" ]; then
    printf '%s\n' "$devs"; return 0
  fi
  printf '%s\n' "$paths" | while IFS= read -r p; do stat -c %d "$p" 2>/dev/null || echo '?'; done
}

# The type of the filesystem holding the path, as the kernel names it (ext2/ext3,
# tmpfs, ...).
space_fstype() { stat -f -c %T "$1" 2>/dev/null; }
