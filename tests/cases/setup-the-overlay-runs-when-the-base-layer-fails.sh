#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-setup.sh
. "$TESTS/fake-setup.sh"

describe 'setup.sh: the WSL layer runs when the Linux layer under it failed, and setup exits 1'

# The layers stand in for themselves: what is under test is the dispatcher.
printf '#!/bin/sh\necho wsl\n' > "$SETUP_TREE/get-os.sh"
chmod +x "$SETUP_TREE/get-os.sh"
tree_command setup/linux/setup.sh 1
printf '#!/bin/sh\n: > "%s"\n' "$WORK/overlay-ran" > "$SETUP_TREE/setup/wsl/setup.sh"

"$SETUP_TREE/setup.sh" >/dev/null 2>&1
status=$?

assert_eq "$status" 1
expected='the WSL layer ran'
if [ -f "$WORK/overlay-ran" ]; then actual='the WSL layer ran'; else actual='the WSL layer did not run'; fi
assert_eq "$actual" "$expected"
