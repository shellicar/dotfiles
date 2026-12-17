#!/bin/sh
# Bootstrap dispatcher. Detects the OS and runs its setup.
# Safe on a bare machine: needs only /bin/sh and the OS base (get-os.sh uses
# uname and grep).
#
# Each setup/<os>/setup.sh is one layer, so running one directly does only
# that layer. The overlay runs even when the base layer failed, the same as a
# step inside a layer (setup/steps.sh), and this exits 1 if either did.

set -u

DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/resolve-os.sh"
os=$("$DIR/get-os.sh")
base=$(resolve_os "$os")

target="$DIR/setup/$base/setup.sh"
if [ ! -x "$target" ]; then
  echo "No setup script for OS: $base ($target)" >&2
  exit 1
fi
status=0
"$target" || status=1

overlay="$DIR/setup/$os/setup.sh"
if [ "$os" != "$base" ] && [ -f "$overlay" ]; then
  "$overlay" || status=1
fi
exit "$status"
