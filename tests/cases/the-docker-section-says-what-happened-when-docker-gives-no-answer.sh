#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "the Docker section is always on the list, and when docker gives no answer it says what happened instead of rows"

# Three ways docker gives no answer: the command is not there, it is there and
# prints an error, or this OS's file does not offer docker at all. Each time
# the section stays, headed with only what is known, and says what happened in
# docker's own words or space's plain ones.

guard_path
HOME=$WORK/home
mkdir -p "$HOME"
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"
# shellcheck source=../../home/linux/lib/space-os.sh
. "$(os_lib space-os.sh)"
# The WSL file, which offers docker a disk of its own.
# shellcheck source=../../home/wsl/lib/space-disk.sh
. "$REPO/home/wsl/lib/space-disk.sh"
# shellcheck source=../../home/common/bin/space
. "$REPO/home/common/bin/space"
SPACE_TMP=$WORK

# Windows cannot be asked from here, so the disk's name is the WSL file's bare
# one; what docker uses is not known, so the header says nothing about it.
space_win_env() { :; }

WORK=$(cd "$WORK" && pwd -P)
SCAN_DIR=$WORK
space_cache_dir() { printf '%s\n' "$WORK/cache"; }
KINDS=' img ctr '

fresh() {
  ROWT='' PATHT='' NOTES='' IMGT='' CTRIMG='' SECTT='' OPENED=' ' DERIVED=no
  DOCKER_PLACE='' DOCKER_DOWN='' DOCKER_TOTAL_KIB='' DOCKER_IMAGES_KIB=''
}

# The command is not there: a PATH holding everything this machine's does,
# but docker.
fresh
mkdir -p "$WORK/nodocker"
oldpath=$PATH
IFS=:
for d in $PATH; do
  for t in "$d"/*; do
    n=${t##*/}
    [ "$n" = docker ] || [ -e "$WORK/nodocker/$n" ] || ln -s "$t" "$WORK/nodocker/$n" 2> /dev/null
  done
done
unset IFS
# shellcheck disable=SC2123  # the search path is what is being replaced
PATH=$WORK/nodocker
command -v docker > /dev/null 2>&1 && fail "docker is still on the PATH made without it"
scan_docker
PATH=$oldpath
place_rows
open_all_groups
assert_contains "$ROWS" "Lsd${TAB}label${TAB}Docker disk$NL"
assert_contains "$ROWS" "${TAB}note${TAB}\`docker\` command not found"
assert_not_contains "$ROWS" 'stopped containers'
assert_not_contains "$ROWS" "${TAB}images${TAB}"
assert_not_contains "$SECT_FREES" Docker

# It is there and prints an error, which is shown as docker printed it.
fresh
mkdir -p "$WORK/bin"
printf '#!/bin/sh\necho "Cannot connect to the Docker daemon at unix:///var/run/docker.sock" >&2\nexit 1\n' > "$WORK/bin/docker"
chmod +x "$WORK/bin/docker"
PATH=$WORK/bin:$PATH
scan_docker
place_rows
open_all_groups
assert_contains "$ROWS" "${TAB}note${TAB}docker info failed: Cannot connect to the Docker daemon at unix:///var/run/docker.sock"
screen=$(print_lines)
assert_contains "$screen" 'Cannot connect to the Docker daemon'

# An OS whose file does not offer docker.
fresh
space_docker_where() { return 1; }
scan_docker
place_rows
open_all_groups
assert_contains "$ROWS" "Lsd${TAB}label${TAB}Docker$NL"
assert_contains "$ROWS" "${TAB}note${TAB}docker is not supported on this OS yet"
