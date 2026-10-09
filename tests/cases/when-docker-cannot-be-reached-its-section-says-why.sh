#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "when docker cannot be reached, its section is still on the list and says why in place of its rows"

# docker here is a stand-in that is installed and does not answer.

guard_path
HOME=$WORK/home
mkdir -p "$HOME"
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"
# shellcheck source=../../home/linux/lib/space-os.sh
. "$(os_lib space-os.sh)"
# The WSL file, which offers docker a section of its own.
# shellcheck source=../../home/wsl/lib/space-disk.sh
. "$REPO/home/wsl/lib/space-disk.sh"
# shellcheck source=../../home/common/bin/space
. "$REPO/home/common/bin/space"

mkdir -p "$WORK/bin"
printf '#!/bin/sh\necho "Cannot connect to the Docker daemon" >&2\nexit 1\n' > "$WORK/bin/docker"
chmod +x "$WORK/bin/docker"
PATH=$WORK/bin:$PATH
space_docker_label() { printf 'Docker disk · %s used\n' "$(human "$1")"; }

WORK=$(cd "$WORK" && pwd -P)
SCAN_DIR=$WORK
space_cache_dir() { printf '%s\n' "$WORK/cache"; }
KINDS=' img ctr '
scan_docker
assert_eq "$DOCKER_DOWN" 'docker is not reachable'

place_rows
open_all_groups

assert_contains "$ROWS" "Lsd${TAB}label${TAB}Docker"
assert_contains "$ROWS" "Nsd${TAB}note${TAB}docker is not reachable"
assert_not_contains "$ROWS" 'stopped containers'
assert_not_contains "$ROWS" "${TAB}images"
screen=$(print_lines)
assert_contains "$screen" 'docker is not reachable'
