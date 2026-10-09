#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "when docker's disk is not known, its rows stay listed and tickable under a section headed only with docker's own total"

# On macOS docker's rows belong to the disk holding Docker Desktop's disk
# image. Here that image is not where Docker Desktop keeps it, so the disk is
# not known, and nothing about it may be guessed: no disk name, no file.
#
# Docker cannot be reached from the cases, so what a docker scan fills in is
# written here directly.

guard_path
HOME=$WORK/home
mkdir -p "$HOME"
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"
# shellcheck source=../../home/linux/lib/space-os.sh
. "$(os_lib space-os.sh)"
# The macOS file, since it is the one that can find Docker's disk image, or
# fail to.
# shellcheck source=../../home/macos/lib/space-disk.sh
. "$REPO/home/macos/lib/space-disk.sh"
# shellcheck source=../../home/common/bin/space
. "$REPO/home/common/bin/space"
SPACE_TMP=$WORK

assert_eq "$(space_docker_where)" unknown

WORK=$(cd "$WORK" && pwd -P)
SCAN_DIR=$WORK
space_cache_dir() { printf '%s\n' "$WORK/cache"; }
KINDS=' img ctr '
DOCKER_PLACE=$(space_docker_where)
DOCKER_TOTAL_KIB=1048576
DOCKER_IMAGES_KIB=1000000
# id kind group section name items size own detail protected default checkout
ROWT="r1${TAB}img${TAB}img${TAB}-${TAB}alpine${TAB}1${TAB}100${TAB}0${TAB}-${TAB}no${TAB}off${TAB}-$NL"
ROWT="${ROWT}r2${TAB}ctr${TAB}ctr${TAB}-${TAB}web${TAB}1${TAB}5${TAB}5${TAB}idle 3 days${TAB}no${TAB}off${TAB}-$NL"
# reference, image id, unique KiB, shared KiB, row
IMGT="alpine:3${TAB}sha256:a${TAB}100${TAB}10${TAB}r1$NL"
CTRIMG="c2${TAB}sha256:other${TAB}r2$NL"
PATHT="r1${TAB}alpine:3${NL}r2${TAB}c2$NL"

place_rows
open_all_groups

docker_sect=$(row_field r1 4)
assert_eq "$(row_field r2 4)" "$docker_sect"
header=$(printf '%s' "$SECTT" | awk -F"$TAB" -v s="$docker_sect" '$1 == s { print $5 }')
assert_eq "$header" 'Docker · 1.0G used'

# Both rows are on the list and can be ticked.
assert_contains "$ROWS" "r1${TAB}row${TAB}alpine"
assert_contains "$ROWS" "r2${TAB}row${TAB}web"
has r1 "$BLOCKED" && fail "the image row should be tickable"
has r2 "$BLOCKED" && fail "the container row should be tickable"
SELECTED=' r1 r2 '
derive
assert_eq "$PICKED" 2

# Its own frees line, apart from every disk's.
assert_contains "$SECT_FREES" "Docker${TAB}"
docker_frees=$(printf '%s' "$SECT_FREES" | grep "^Docker$TAB")
assert_contains "$docker_frees" '105K'
