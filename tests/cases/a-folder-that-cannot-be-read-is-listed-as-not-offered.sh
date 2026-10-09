#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "a folder the search cannot read is listed as not offered, with what find said, and a folder outside any checkout is listed too"

# Neither is dropped without a word: what space found but cannot offer stays
# on the list, protected, under its own heading.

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

git_says() { fail "nothing here is in a checkout, so git is not asked: git $*"; }

WORK=$(cd "$WORK" && pwd -P)
SCAN_DIR=$WORK/scan
mkdir -p "$SCAN_DIR/locked-away/inner" "$SCAN_DIR/loose/node_modules"
chmod 000 "$SCAN_DIR/locked-away"
trap 'chmod 755 "$SCAN_DIR/locked-away"' EXIT
[ -r "$SCAN_DIR/locked-away" ] && skip "this user can read a folder with no permissions (root?), so nothing is unreadable"
space_cache_dir() { printf '%s\n' "$WORK/cache"; }

KINDS=' nm '
scan_builds
place_rows
open_all_groups

read_row=$(printf '%s' "$ROWT" | awk -F"$TAB" '$3 == "skipread"')
assert_contains "$read_row" "$SCAN_DIR/locked-away"
assert_contains "$read_row" 'Permission denied'
loose_row=$(printf '%s' "$ROWT" | awk -F"$TAB" '$3 == "skipgit"')
assert_contains "$loose_row" "$SCAN_DIR/loose/node_modules"

assert_contains "$ROWS" "${TAB}label${TAB}Not offered"
assert_contains "$ROWS" "${TAB}group${TAB}could not be read"
assert_contains "$ROWS" "${TAB}group${TAB}not in a git checkout"
for r in $(printf '%s' "$ROWT" | awk -F"$TAB" '$2 == "skip" { print $1 }'); do
  has "$r" "$BLOCKED" || fail "row $r is not offered, yet can be ticked"
done
assert_not_contains "$SECT_FREES" 'Not offered'
