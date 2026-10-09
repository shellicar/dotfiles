#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "on macOS a lock's start is ps's lstart, and only that form is believed"

# Claude Code on macOS writes the start as LC_ALL=C TZ=UTC ps -o lstart=. The
# Mac is not here, so ps is a stand-in printing that format, padding and all,
# for one pid. This checks the macOS file's reading and matching, not what a
# real Mac's ps prints.

guard_path
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"
# shellcheck source=../../home/macos/lib/space-os.sh
. "$REPO/home/macos/lib/space-os.sh"
# shellcheck source=../../home/macos/lib/space-disk.sh
. "$REPO/home/macos/lib/space-disk.sh"
# shellcheck source=../../home/common/bin/space
. "$REPO/home/common/bin/space"
SPACE_TMP=$WORK

LIVE=4242
ps() {
  [ "$*" = "-o lstart= -p $LIVE" ] || return 1
  printf 'Wed Oct  7 08:22:42 2026   \n'
}
WT=agent-a1b2c3

assert_eq "$(space_start_time "$LIVE")" 'Wed Oct  7 08:22:42 2026'
space_start_time 4343 && fail "a pid ps does not know has a start time"

detail() { DETAIL=$(lock_detail "$1" "$WT"); }

detail "locked: claude agent $WT (pid $LIVE start Wed Oct  7 08:22:42 2026)"
assert_eq "$DETAIL" 'locked, session running'
detail "locked: claude session $WT (pid $LIVE start Wed Oct  7 08:22:43 2026)"
assert_eq "$DETAIL" 'locked, session ended'
detail "locked: claude agent $WT (pid 4343 start Wed Oct  7 08:22:42 2026)"
assert_eq "$DETAIL" 'locked, session ended'

# The Linux form is not the macOS form.
detail "locked: claude agent $WT (pid $LIVE start 43344398)"
assert_eq "$DETAIL" 'locked, owner unknown'
detail "locked: claude agent $WT (pid $LIVE start Wed Oct 7 2026)"
assert_eq "$DETAIL" 'locked, owner unknown'
