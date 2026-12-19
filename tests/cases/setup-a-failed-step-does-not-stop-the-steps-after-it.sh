#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-setup.sh
. "$TESTS/fake-setup.sh"

describe 'setup: a step that fails does not stop the steps after it'

# The case that was found on a machine: the gpg bridge came up but the card did
# not answer, and the layer stopped there, so the tmux autosave timer after it
# was never enabled and nothing said so.

linked_unit gpg-bridge.service
machine_command apt-cache 1
tree_command home/wsl/bin/gpg-bridge-install 1

"$SETUP_TREE/setup/wsl/setup.sh" >/dev/null 2>&1

expected='tmux-snapshot-sweep.timer
claude-tooling-mount.service'
actual=$(cat "$ENABLED_UNITS")
assert_eq "$actual" "$expected"
