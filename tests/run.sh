#!/bin/sh
# Runs every case in tests/cases. Quiet on success; a failure prints the case
# and why. Exit 1 means a case failed, 64 means the run could not happen.
set -u

TESTS=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$TESTS/.." && pwd)
export TESTS REPO

[ -d "$TESTS/cases" ] || { echo "no cases directory" >&2; exit 64; }

failed=0
ran=0
skipped=0

for case_file in "$TESTS"/cases/*.sh; do
  [ -f "$case_file" ] || continue
  ran=$((ran + 1))
  name=$(basename "$case_file" .sh)

  # Each case gets its own shell and its own directory, so one cannot leak a
  # stubbed answer or a variable into the next.
  work=$(mktemp -d) || { echo "cannot make a working directory" >&2; exit 64; }
  out=$(WORK=$work sh "$case_file" 2>&1)
  status=$?
  # A case whose exit status is 0 can still have failed: most of what it calls
  # runs in a subshell, where fail's exit ends the subshell and nothing else.
  # fail leaves this behind so the failure cannot be swallowed.
  [ -f "$work/failed" ] && status=1
  # A case that could not run here says why, and is neither a pass nor a fail.
  skip=no
  [ "$status" -eq 0 ] && [ -f "$work/skipped" ] && skip=yes
  rm -rf "$work"

  if [ "$skip" = yes ]; then
    skipped=$((skipped + 1))
    printf 'SKIP %s\n' "$name"
    printf '%s\n' "$out" | sed 's/^/  /'
  elif [ "$status" -ne 0 ]; then
    failed=$((failed + 1))
    printf 'FAIL %s\n' "$name"
    printf '%s\n' "$out" | sed 's/^/  /'
  fi
done

[ "$ran" -eq 0 ] && { echo "no cases found" >&2; exit 64; }

if [ "$failed" -ne 0 ]; then
  printf '\ntests: %d of %d FAILED\n' "$failed" "$ran"
  exit 1
fi
# Skipped cases are named above and counted after the passes, so the line
# still starts "tests: N passed" and N is only what ran.
#
# TODO(claude): undecided: how skipped cases show in the verdict line.
# "tests: N passed, M skipped" for now, and nothing extra when none are.
if [ "$skipped" -ne 0 ]; then
  printf 'tests: %d passed, %d skipped\n' "$((ran - skipped))" "$skipped"
else
  printf 'tests: %d passed\n' "$ran"
fi
exit 0
