#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "a hard-linked file counts toward FREES only when every link to it is in what is ticked"

# Deleting one link to a file frees nothing while another link keeps it. A
# FREES that counted it would promise space that never comes back.
#
# Three cache folders, measured for real:
#   a  alone (its own), pair (also in b), leak (also outside every row)
#   b  pair (also in a), solo (its own)
#   c  twin1 and twin2, two links to one file, both inside c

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
mkdir -p "$TMP_ROOT"
C=$WORK/cache
space_cache_dir() { printf '%s\n' "$C"; }
rclone() { :; }

mkdir -p "$C/a" "$C/b" "$C/c" "$WORK/outside"
# Sizes in whole 4K blocks, so du's figure for each is exact.
head -c 4096 /dev/zero > "$C/a/alone"
head -c 8192 /dev/zero > "$C/a/pair"
ln "$C/a/pair" "$C/b/pair"
head -c 16384 /dev/zero > "$C/a/leak"
ln "$C/a/leak" "$WORK/outside/leak"
head -c 32768 /dev/zero > "$C/b/solo"
head -c 65536 /dev/zero > "$C/c/twin1"
ln "$C/c/twin1" "$C/c/twin2"

kib() { du -sk "$1" | cut -f1; }
PAIR=$(kib "$C/a/pair")
LEAK=$(kib "$C/a/leak")
# What each row holds of its own: its folder and its unlinked files, and for c
# the twins' one file. du counts a file once however many of its links it meets.
OWN_A=$(($(kib "$C/a") - PAIR - LEAK))
OWN_B=$(($(kib "$C/b") - PAIR))
OWN_C=$(kib "$C/c")

KINDS=' cache '
scan_caches
measure
place_rows

row_id() { printf '%s' "$ROWT" | awk -F"$TAB" -v n="$1" '$5 == n { print $1 }'; }
A=$(row_id a)
B=$(row_id b)
CC=$(row_id c)

# SIZE counts a file once however many of its links a row holds.
assert_eq "$(row_field "$CC" 7)" "$OWN_C"

# What the disk's line says ticked rows free.
frees_with() {
  SELECTED=" $* "
  derive
  FREES_NOW=$(printf '%s' "$SECT_FREES" | cut -f2)
}

# a alone: neither the pair, held by b, nor the leak, held from outside.
frees_with "$A"
assert_eq "$FREES_NOW" "$(human "$OWN_A")"

# a and b: the pair now goes too, the leak still does not.
frees_with "$A" "$B"
assert_eq "$FREES_NOW" "$(human $((OWN_A + PAIR + OWN_B)))"

# b alone: only its own.
frees_with "$B"
assert_eq "$FREES_NOW" "$(human "$OWN_B")"

# c: both links are in it, so the file goes, once.
frees_with "$CC"
assert_eq "$FREES_NOW" "$(human "$OWN_C")"

# Every row ticked: still not the leak.
frees_with "$A" "$B" "$CC"
assert_eq "$FREES_NOW" "$(human $((OWN_A + PAIR + OWN_B + OWN_C)))"
