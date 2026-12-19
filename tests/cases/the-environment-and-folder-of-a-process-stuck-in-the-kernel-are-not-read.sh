#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the /proc reader gives no environment and no working directory for a process with a thread in state D'

fake_proc 20 7000 '' claude
fake_proc_env 20 'CLAUDE_CONFIG_DIR=/w/config'
fake_proc_cwd 20 /w
before="$(proc_env 20 CLAUDE_CONFIG_DIR)|$(proc_cwd 20)"
[ "$before" = '/w/config|/w' ] || fail "precondition: both are read while nothing is stuck: $before"

# A second thread goes into D.
mkdir -p "$PROC_ROOT/20/task/21"
printf '21 (claude) D 1 1 1\n' > "$PROC_ROOT/20/task/21/stat"

expected='|'
actual="$(proc_env 20 CLAUDE_CONFIG_DIR)|$(proc_cwd 20)"
assert_eq "$actual" "$expected"
