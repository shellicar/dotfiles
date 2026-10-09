#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "rows on different filesystems sit under different disk headers, a tmpfs one is labelled as memory, and no line adds two of them together"

# Freeing memory does not free disk, and freeing one disk does not free
# another, so a figure that adds them answers no question anyone has.
#
# The filesystems are real: the case's own folder, on the disk, and /dev/shm,
# a tmpfs. Both are only read. macOS has no tmpfs, so there the case says so
# and is skipped.

guard_path
HOME=$WORK/home
mkdir -p "$HOME"
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"
# shellcheck source=../../home/linux/lib/space-os.sh
. "$(os_lib space-os.sh)"
# shellcheck source=../../home/linux/lib/space-disk.sh
. "$(os_lib space-disk.sh)"
# shellcheck source=../../home/common/bin/space
. "$REPO/home/common/bin/space"
SPACE_TMP=$WORK

[ "$(space_fstype /dev/shm 2>/dev/null)" = tmpfs ] ||
  skip "no memory-backed filesystem at /dev/shm on this machine, so there is no second kind of filesystem to put a row on"

stty() { [ "$1" = size ] && { echo '30 120'; return 0; }; return 1; }

WORK=$(cd "$WORK" && pwd -P)
[ "$(space_fstype "$WORK")" != tmpfs ] || fail "the case's folder is on a tmpfs, so it cannot stand for a disk: $WORK"

SCAN_DIR=$WORK
mkdir -p "$WORK/cache/on-disk"
space_cache_dir() { printf '%s\n' "$WORK/cache"; }

# Two cache rows, both ticked, each freeing its own figure: 1.0M on the disk
# and 2.0M in memory. Together they would be 3.0M.
KINDS=' cache '
add_row cache cache on-disk 1 1024 1024 - no off
add_path "$RID" "$WORK/cache/on-disk"
DISK_ROW=$RID
add_row cache cache in-memory 1 2048 2048 - no off
add_path "$RID" /dev/shm
MEM_ROW=$RID
SELECTED=" $DISK_ROW $MEM_ROW "

place_rows
open_all_groups

assert_eq "$(printf '%s' "$SECTT" | grep -c .)" 2
disk_sect=$(row_field "$DISK_ROW" 4)
mem_sect=$(row_field "$MEM_ROW" 4)
[ "$disk_sect" != "$mem_sect" ] || fail "both rows are in section $disk_sect"

mem_header=$(printf '%s' "$SECTT" | awk -F"$TAB" -v s="$mem_sect" '$1 == s { print $5 }')
assert_contains "$mem_header" 'memory · tmpfs on /dev/shm'
disk_header=$(printf '%s' "$SECTT" | awk -F"$TAB" -v s="$disk_sect" '$1 == s { print $5 }')
assert_not_contains "$disk_header" 'memory'

assert_contains "$SECT_FREES" "memory at /dev/shm${TAB}2.0M"
assert_contains "$SECT_FREES" "${TAB}1.0M"
assert_eq "$(printf '%s' "$SECT_FREES" | grep -c .)" 2

screen=$(print_lines)
assert_contains "$screen" 'frees on memory at /dev/shm'
assert_contains "$screen" '1.0M'
assert_contains "$screen" '2.0M'
assert_not_contains "$screen" '3.0M'
