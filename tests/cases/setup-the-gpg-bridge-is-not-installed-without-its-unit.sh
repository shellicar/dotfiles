#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# shellcheck source=../fake-setup.sh
. "$TESTS/fake-setup.sh"

describe 'setup: the gpg bridge is not installed when gpg-bridge.service is not linked'

# The WSL layer runs even when the linux layer's install.sh failed. The
# installer masks the local gpg-agent before enabling the bridge, so run
# without its unit it would leave the machine with neither agent.

machine_command apt-cache 1
mkdir -p "$SETUP_TREE/home/wsl/bin"
printf '#!/bin/sh\n: > "%s"\n' "$WORK/bridge-installed" > "$SETUP_TREE/home/wsl/bin/gpg-bridge-install"
chmod +x "$SETUP_TREE/home/wsl/bin/gpg-bridge-install"

"$SETUP_TREE/setup/wsl/setup.sh" >/dev/null 2>&1

expected='the bridge was not installed'
if [ -e "$WORK/bridge-installed" ]; then actual='the bridge was installed'; else actual='the bridge was not installed'; fi
assert_eq "$actual" "$expected"
