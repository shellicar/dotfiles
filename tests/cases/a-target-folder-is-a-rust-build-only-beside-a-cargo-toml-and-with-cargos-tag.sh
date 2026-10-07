#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "a folder named target is a Rust build folder only when a Cargo.toml is beside it and it holds cargo's CACHEDIR.TAG"

# Folders named target turn up in other places: test fixtures, src/target
# inside a crate's source, scratch folders. Deleting one of those deletes
# work, not a build.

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
SCAN_DIR=$WORK/src
mkdir -p "$SCAN_DIR/.git"

crate() {
  mkdir -p "$SCAN_DIR/$1/target"
}

# Cargo's own.
crate real
: > "$SCAN_DIR/real/Cargo.toml"
printf 'Signature: placeholder\n%s\n' '# This file is a cache directory tag created by cargo.' > "$SCAN_DIR/real/target/CACHEDIR.TAG"

# A crate whose target has no tag.
crate untagged
: > "$SCAN_DIR/untagged/Cargo.toml"

# Cargo's tag, but no crate beside it.
crate no-crate
printf 'Signature: placeholder\n%s\n' '# This file is a cache directory tag created by cargo.' > "$SCAN_DIR/no-crate/target/CACHEDIR.TAG"

# A crate, and a tag some other tool wrote.
crate other-tag
: > "$SCAN_DIR/other-tag/Cargo.toml"
printf 'Signature: placeholder\n%s\n' '# This file is a cache directory tag created by another tool.' > "$SCAN_DIR/other-tag/target/CACHEDIR.TAG"

is_cargo_target "$SCAN_DIR/real/target" || fail "cargo's build folder was not taken for one"
for c in untagged no-crate other-tag; do
  is_cargo_target "$SCAN_DIR/$c/target" && fail "$c/target was taken for a cargo build folder"
done

# Found by a scan, only the real one is listed.
git_says() {
  case "$*" in
    "-C $SCAN_DIR rev-parse --show-toplevel --git-dir --git-common-dir")
      printf '%s\n' "$SCAN_DIR" "$SCAN_DIR/.git" "$SCAN_DIR/.git" ;;
    *) fail "the case did not say what git answers for: git $*" ;;
  esac
}
KINDS=' rust '
scan_builds

paths=$(printf '%s' "$PATHT" | cut -f2)
assert_eq "$paths" "$SCAN_DIR/real/target"
rows=$(printf '%s' "$ROWT" | cut -f2,3,5,6)
assert_eq "$rows" "rust${TAB}rustmain$TAB.${TAB}1"
