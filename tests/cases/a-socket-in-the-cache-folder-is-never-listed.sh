#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "a socket directly inside the cache folder is never listed"

# A socket frees no space, and deleting one cuts off whatever program is
# listening on it. Programs do leave them in the cache folder.
#
# The socket is a real one, made by binding to it, beside an ordinary cache
# folder that is listed.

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

WORK=$(cd "$WORK" && pwd -P)
SCAN_DIR=$WORK
C=$WORK/cache
space_cache_dir() { printf '%s\n' "$C"; }
rclone() { :; }
mkdir -p "$C/pip"

command -v python3 > /dev/null 2>&1 || skip "python3 is not installed, and it is what makes the socket here"
# A sandbox can forbid making sockets at all, which says nothing about space.
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$C/ipc.sock" 2> "$WORK/sock.err" ||
  skip "could not make a socket here: $(tail -1 "$WORK/sock.err")"
[ -S "$C/ipc.sock" ] || fail "$C/ipc.sock is not a socket"

KINDS=' cache '
scan_caches

assert_contains "$PATHT" "$C/pip"
assert_not_contains "$PATHT" 'ipc.sock'
assert_not_contains "$ROWT" 'ipc.sock'
