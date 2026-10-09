#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "a worktree lock says whose it is only when the whole line is one Claude Code writes, for this worktree, and the process it names is checked"

# Claude Code locks a worktree with one of
#   claude <agent|session> <name> (pid <pid> start <start>)
#   claude <agent|session> <name> (pid <pid>)
# Anything else, or a lock for another worktree's name, says nothing about
# who holds it. The row is protected whatever the text says; the text is
# there to read.
#
# The process is a child of this case, so its start time is real and it can
# be seen from inside a sandbox that hides every other process.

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

sleep 60 > /dev/null 2>&1 &
LIVE=$!
trap 'kill "$LIVE" 2> /dev/null' EXIT
START=$(space_start_time "$LIVE") || fail "no start time for the case's own child, pid $LIVE"

# A process that has ended, and reaped, so nothing of it is left in /proc.
sleep 60 > /dev/null 2>&1 &
DEAD=$!
kill "$DEAD"
wait "$DEAD" 2> /dev/null
# A start in this OS's form that is not the live child's: its last four
# digits changed (ticks on Linux, the year on macOS).
OTHER_START=$(printf '%s' "$START" | sed 's/[0-9][0-9][0-9][0-9]$/1999/')
[ "$OTHER_START" != "$START" ] || OTHER_START=$(printf '%s' "$START" | sed 's/[0-9][0-9][0-9][0-9]$/2001/')
DEAD_START=$OTHER_START

WT=agent-a1b2c3

# Both forms and both kinds are read.
assert_eq "$(lock_parse "claude agent $WT (pid $LIVE start $START)")" "start$TAB$LIVE$TAB$START$TAB$WT"
assert_eq "$(lock_parse "claude session $WT (pid $LIVE start $START)")" "start$TAB$LIVE$TAB$START$TAB$WT"
assert_eq "$(lock_parse "claude agent $WT (pid $LIVE)")" "nostart$TAB$LIVE$TAB-$TAB$WT"
assert_eq "$(lock_parse "claude session $WT (pid $LIVE)")" "nostart$TAB$LIVE$TAB-$TAB$WT"

detail() { DETAIL=$(lock_detail "$1" "$WT"); }

# With a start: the process is checked by its start time.
for kind in agent session; do
  detail "locked: claude $kind $WT (pid $LIVE start $START)"
  assert_eq "$DETAIL" 'locked, session running'
done
detail "locked: claude agent $WT (pid $LIVE start $OTHER_START)"
assert_eq "$DETAIL" 'locked, session ended'
detail "locked: claude agent $WT (pid $DEAD start $DEAD_START)"
assert_eq "$DETAIL" 'locked, session ended'
detail "locked: claude agent $WT (pid 999999999 start $DEAD_START)"
assert_eq "$DETAIL" 'locked, session ended'

# Without one: a live pid may be someone else's by now, a dead one is not.
for kind in agent session; do
  detail "locked: claude $kind $WT (pid $LIVE)"
  assert_eq "$DETAIL" 'locked, owner unknown'
  detail "locked: claude $kind $WT (pid $DEAD)"
  assert_eq "$DETAIL" 'locked, session ended'
done

# Anything else is not believed, though the process it names is running.
for reason in \
  "locked: note claude agent $WT (pid $LIVE start $START)" \
  "locked: claude agent $WT (pid $LIVE start $START) note" \
  "locked: claude agent $WT (pid $LIVE) note" \
  "locked: xclaude agent $WT (pid $LIVE start $START)" \
  "locked: claude worker $WT (pid $LIVE start $START)" \
  "locked: claude agent $WT (pid $LIVE start 12ab)" \
  "locked: claude agent $WT (pid $LIVE start )" \
  "locked: claude agent $WT (pid x$LIVE start $START)" \
  "locked: anything" \
  "locked"; do
  assert_eq "$(lock_parse "${reason#locked: }")" none
  detail "$reason"
  assert_eq "$reason: $DETAIL" "$reason: locked, owner unknown"
done

# A lock line for another worktree's name is read, and not believed.
detail "locked: claude agent agent-other (pid $LIVE start $START)"
assert_eq "$DETAIL" 'locked, owner unknown'
