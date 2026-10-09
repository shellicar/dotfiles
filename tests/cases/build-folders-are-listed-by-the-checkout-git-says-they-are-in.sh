#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "Rust build folders and node_modules are offered one row per checkout, a linked worktree named after its repository and itself, and a folder outside any checkout is listed as not offered, with why"

# Installed tools carry node_modules of their own, outside any checkout, and
# deleting those breaks the tool. git says which checkout a folder is in, and
# is asked once per checkout, however many folders it holds.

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

# A main checkout with two node_modules and a Rust build folder.
mkdir -p "$S/tower/.git/worktrees/agent-one" "$S/tower/node_modules" "$S/tower/packages/ui/node_modules" "$S/tower/target"
: > "$S/tower/Cargo.toml"
printf '%s\n' '# This file is a cache directory tag created by cargo.' > "$S/tower/target/CACHEDIR.TAG"

# A worktree of it, with two node_modules.
mkdir -p "$S/tower--agent-one/node_modules" "$S/tower--agent-one/packages/ui/node_modules"
printf 'gitdir: %s\n' "$S/tower/.git/worktrees/agent-one" > "$S/tower--agent-one/.git"

# A folder with a .git that git does not take for a checkout.
mkdir -p "$S/broken/.git" "$S/broken/node_modules"

# A folder under no .git at all.
mkdir -p "$S/loose/node_modules"

git_says() {
  case "$*" in
    "-C $S/tower rev-parse --show-toplevel --git-dir --git-common-dir")
      printf '%s\n' "$S/tower" "$S/tower/.git" "$S/tower/.git" ;;
    "-C $S/tower--agent-one rev-parse --show-toplevel --git-dir --git-common-dir")
      printf '%s\n' "$S/tower--agent-one" "$S/tower/.git/worktrees/agent-one" "$S/tower/.git" ;;
    "-C $S/broken rev-parse --show-toplevel --git-dir --git-common-dir")
      printf 'fatal: not a git repository\n' >&2; return 128 ;;
    "worktree list --porcelain")
      printf 'worktree %s\nHEAD 0000000\nbranch refs/heads/main\n\n' "$S/tower"
      printf 'worktree %s\nHEAD 0000000\nbranch refs/heads/agent-one\n\n' "$S/tower--agent-one" ;;
    *) fail "the case did not say what git answers for: git $*" ;;
  esac
}

KINDS=' rust nm '
scan_builds

# kind, group, name, items, detail, protected, checkout
rows=$(printf '%s' "$ROWT" | cut -f2,3,5,6,9,10,12 | sort)
expected=$(printf '%s\n' \
  "nm${TAB}nmmain${TAB}tower${TAB}2${TAB}-${TAB}no${TAB}-" \
  "nm${TAB}nmwt${TAB}tower  agent-one${TAB}2${TAB}-${TAB}no${TAB}$S/tower--agent-one" \
  "rust${TAB}rustmain${TAB}tower${TAB}1${TAB}-${TAB}no${TAB}-" \
  "skip${TAB}skipgit${TAB}$S/broken/node_modules${TAB}1${TAB}git: fatal: not a git repository${TAB}yes${TAB}-" \
  "skip${TAB}skipgit${TAB}$S/loose/node_modules${TAB}1${TAB}no .git in it or in any folder above it${TAB}yes${TAB}-" | sort)
assert_eq "$rows" "$expected"

# Outside a checkout they are listed, protected, with what git said, and
# nothing of them is ever removed.
assert_not_contains "$PATHT" "$S/broken/"
assert_not_contains "$PATHT" "$S/loose/"
assert_contains "$PATHT" "$S/tower--agent-one/packages/ui/node_modules"

# Once per checkout.
for co in tower tower--agent-one broken; do
  n=$(grep -cxF -- "-C $S/$co rev-parse --show-toplevel --git-dir --git-common-dir" "$GIT_LOG")
  assert_eq "$co asked $n times" "$co asked 1 times"
done
