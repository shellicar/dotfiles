#!/bin/sh
#
# space-os.sh, macOS: what space reads differently on this OS, with the BSD
# tools. Sourced by space, never executed. The Linux file of the same name
# answers the same questions with GNU ones.
#
# Written from the Linux build and the BSD manuals, not run on a Mac when it
# was written.

space_cache_dir() { printf '%s\n' "$HOME/Library/Caches"; }

# A process's start time the way Claude Code reads it to write a worktree lock
# on macOS: ps's lstart, in C locale and UTC, with the padding ps puts around
# it trimmed. Fails when there is no process.
space_start_time() {
  st=$(LC_ALL=C TZ=UTC ps -o lstart= -p "$1" 2>/dev/null) || return 1
  st=$(printf '%s' "$st" | sed 's/^ *//; s/ *$//')
  [ -n "$st" ] || return 1
  printf '%s\n' "$st"
}

# The <start> of a lock line, as an awk regular expression: ps's lstart, such
# as "Wed Oct  7 08:22:42 2026". The day of the month is padded to two places
# with a space.
# shellcheck disable=SC2034  # read by space
SPACE_START_RE='[A-Z][a-z][a-z] [A-Z][a-z][a-z] [ 0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9] [0-9][0-9][0-9][0-9]'

# Every file under the paths read from stdin, one per line, that has more than
# one hard link, one per line: the path it was found under (as given),
# device:inode, link count, KiB used. What it could not read is left unsaid:
# du is asked about the same paths and says it. BSD find cannot name the path a file was
# found under, so each path gets its own find. stat's %b is in 512-byte blocks.
space_links() {
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    find "$p" -type f -links +1 -exec stat -f '%d:%i	%l	%b' {} + 2>/dev/null |
      LC_ALL=C awk -F'\t' -v p="$p" '{ printf "%s\t%s\t%s\t%d\n", p, $1, $2, ($3 + 1) / 2 }'
  done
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
  find "$1" -type f -links 1 -exec stat -f '%b' {} + | LC_ALL=C awk '{ t += $1 } END { printf "%d\n", t / 2 }'
}

# The device number of the filesystem holding each path read from stdin, one
# line per path in order, '?' for one that cannot be read.
space_devs() {
  paths=$(cat)
  devs=$(printf '%s\n' "$paths" | tr '\n' '\0' | xargs -0 stat -f %d 2>/dev/null)
  if [ "$(printf '%s\n' "$devs" | grep -c .)" -eq "$(printf '%s\n' "$paths" | grep -c .)" ]; then
    printf '%s\n' "$devs"; return 0
  fi
  printf '%s\n' "$paths" | while IFS= read -r p; do stat -f %d "$p" 2>/dev/null || echo '?'; done
}

# The type of the filesystem holding the path (apfs, ...): the last field of
# mount's line for the mount point df reports for it.
space_fstype() {
  mp=$(df -P "$1" 2>/dev/null | LC_ALL=C awk 'NR == 2 { print $NF }')
  mount | LC_ALL=C awk -v mp="$mp" '{ i = index($0, " on " mp " ("); if (i) { s = substr($0, i + length(mp) + 6); sub(/[,)].*/, "", s); print s; exit } }'
}
