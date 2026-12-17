#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-setup.sh
. "$TESTS/fake-setup.sh"

describe 'setup: a layer whose step failed exits 1, and names that step and no other'

# Run unattended, the steps scroll by, so the end of the output is where a
# failure has to be.

linked_unit gpg-bridge.service
machine_command apt-cache 1
tree_command home/wsl/bin/gpg-bridge-install 1

err=$("$SETUP_TREE/setup/wsl/setup.sh" 2>&1 >/dev/null)
status=$?

assert_eq "$status" 1
expected='  gpg bridge to Windows'
actual=$(printf '%s\n' "$err" | sed -n '/these steps failed:/,$p' | sed 1d)
assert_eq "$actual" "$expected"
