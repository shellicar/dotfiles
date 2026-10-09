#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "a locked worktree that git lists by a path through a symlink is still found locked, and its rows protected"

# git lists a worktree by the path it was made with. Made through a symlink,
# that path is not the one rev-parse gives, which is the physical one, and a
# lookup by the path as written finds no lock and offers the worktree's
# folders for deletion.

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

WORK=$(cd "$WORK" && pwd -P)
SCAN_DIR=$WORK/scan
S=$SCAN_DIR
mkdir -p "$S/tower/.git/worktrees/agent-one" "$S/real/tower--agent-one/node_modules"
printf 'gitdir: %s\n' "$S/tower/.git/worktrees/agent-one" > "$S/real/tower--agent-one/.git"
# The worktree was made through this link, so git lists it by it.
ln -s "$S/real" "$WORK/via"

git_says() {
  case "$*" in
    "-C $S/real/tower--agent-one rev-parse --show-toplevel --git-dir --git-common-dir")
      printf '%s\n' "$S/real/tower--agent-one" "$S/tower/.git/worktrees/agent-one" "$S/tower/.git" ;;
    "worktree list --porcelain")
      printf 'worktree %s\nHEAD 0000000\nbranch refs/heads/main\n\n' "$S/tower"
      printf 'worktree %s\nHEAD 0000000\nbranch refs/heads/agent-one\nlocked claude agent agent-one (pid 999999999)\n\n' "$WORK/via/tower--agent-one" ;;
    *) fail "the case did not say what git answers for: git $*" ;;
  esac
}

KINDS=' nm '
scan_builds

row=$(printf '%s' "$ROWT" | awk -F"$TAB" '$2 == "nm"')
[ -n "$row" ] || fail "the worktree's node_modules is not listed"
assert_eq "$(printf '%s' "$row" | cut -f9,10)" "locked, session ended${TAB}yes"
