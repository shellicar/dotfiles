#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "the cache folder rclone names as its own is protected: it cannot be ticked, and ticking the caches group skips it"

# azure-files-sync keeps its bisync state in rclone's cache folder.
#
# rclone is a stand-in that says where its cache folder is.

guard_path
HOME=$WORK/home
mkdir -p "$HOME"
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"
# shellcheck source=../../home/linux/lib/space-os.sh
. "$REPO/home/linux/lib/space-os.sh"
# shellcheck source=../../home/linux/lib/space-disk.sh
. "$REPO/home/linux/lib/space-disk.sh"
# shellcheck source=../../home/common/bin/space
. "$REPO/home/common/bin/space"

WORK=$(cd "$WORK" && pwd -P)
SCAN_DIR=$WORK
TMP_ROOT=$WORK/tmp
C=$WORK/cache
space_cache_dir() { printf '%s\n' "$C"; }
rclone() {
  [ "$1 $2" = 'config paths' ] || return 1
  printf 'Config file: %s\n' "$HOME/.config/rclone/rclone.conf"
  printf 'Cache dir:   %s\n' "$C/rclone"
  printf 'Temp dir:    %s\n' "$WORK/tmp"
}
mkdir -p "$C/rclone" "$C/pip"

KINDS=' cache '
scan_caches
place_rows
derive

row_id() { printf '%s' "$ROWT" | awk -F"$TAB" -v n="$1" '$5 == n { print $1 }'; }
RC=$(row_id rclone)
PIP=$(row_id pip)

assert_eq "$(row_field "$RC" 9)" 'azure-files-sync state'
assert_eq "$(row_field "$RC" 10)" yes
assert_eq "$(row_field "$PIP" 10)" no
has "$RC" "$BLOCKED" || fail "rclone's cache row is not blocked"
has "$PIP" "$BLOCKED" && fail "pip's cache row is blocked"

# Ticking the group ticks pip and not rclone.
group=$(printf '%s' "$ROWS" | awk -F"$TAB" '$2 == "group" { print $1 }')
CUR=$(picker_index_of "$group")
toggle_current
derive
has "$PIP" "$SELECTED" || fail "ticking the group did not tick pip"
has "$RC" "$SELECTED" && fail "ticking the group ticked rclone's cache"

# The row itself does not tick.
OPENED=" $group "
derive
CUR=$(picker_index_of "$RC")
toggle_current
derive
has "$RC" "$SELECTED" && fail "rclone's cache row was ticked"

# And its line is a protected one, with its reason.
line=$(printf '%s' "$ROWS" | awk -F"$TAB" -v id="$RC" '$1 == id')
assert_contains "$line" "${TAB}skip${TAB}azure-files-sync state"
