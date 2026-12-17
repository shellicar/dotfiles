#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-setup.sh
. "$TESTS/fake-setup.sh"

describe 'setup: a step stops at its first failing command'

# Only the step stops, not the script. Installing from a package list that
# could not be refreshed is what each step's `|| return` is there to prevent.

linked_unit gpg-bridge.service
machine_command apt-cache 1
tree_command home/wsl/bin/gpg-bridge-install 0
apt_update_fails

"$SETUP_TREE/setup/wsl/setup.sh" >/dev/null 2>&1

expected=''
actual=$(cat "$INSTALLED_PACKAGES")
assert_eq "$actual" "$expected"
