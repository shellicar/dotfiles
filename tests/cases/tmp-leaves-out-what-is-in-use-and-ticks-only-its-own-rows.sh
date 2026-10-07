#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "/tmp never lists tmux's sockets, X's sockets or pnpm's lock folders, starts with its rows ticked, and leaves Claude temp's rows unticked"

# tmux-<uid> and .X11-unix hold the sockets of running servers, and pnpm
# takes its locks in pnpm-store-operation-locks-*. Claude temp is where
# running sessions keep their work.
#
# /tmp here is a folder of the case's own.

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
space_cache_dir() { printf '%s\n' "$WORK/cache"; }
ME=$(id -u)

mkdir -p "$TMP_ROOT/tmux-$ME" "$TMP_ROOT/.X11-unix" "$TMP_ROOT/pnpm-store-operation-locks-$ME" \
  "$TMP_ROOT/build-output" "$TMP_ROOT/claude-$ME/project-one" "$TMP_ROOT/claude-$ME/project-two"
: > "$TMP_ROOT/notes.txt"

KINDS=' tmp '
scan_tmp
place_rows
derive

# kind, name
rows=$(printf '%s' "$ROWT" | awk -F"$TAB" '$1 != "" { print $2 FS $5 }' | sort)
expected=$(printf '%s\n' \
  "ctmp${TAB}project-one" \
  "ctmp${TAB}project-two" \
  "tmp${TAB}build-output" \
  "tmp${TAB}notes.txt" | sort)
assert_eq "$rows" "$expected"

assert_not_contains "$PATHT" "tmux-"
assert_not_contains "$PATHT" ".X11-unix"
assert_not_contains "$PATHT" "pnpm-store-operation-locks-"

while IFS="$TAB" read -r id kind _; do
  [ -n "$id" ] || continue
  case "$kind" in
    tmp) has "$id" "$SELECTED" || fail "the /tmp row $id is not ticked" ;;
    ctmp) has "$id" "$SELECTED" && fail "the Claude temp row $id is ticked" ;;
  esac
done <<EOF
$ROWT
EOF
assert_eq "$PICKED" 2
