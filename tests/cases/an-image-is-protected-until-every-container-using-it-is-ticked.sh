#!/bin/sh
set -u
TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"

describe "an image is protected while a container that stays uses it, and its FREES runs from unique to unique plus shared"

# Docker cannot be reached from the cases, so the tables a docker scan fills
# are written here directly: two namespace rows, three images, and two
# stopped containers, one holding an image of each namespace.

guard_path
# shellcheck source=../../home/common/lib/git-common.sh
. "$REPO/home/common/lib/git-common.sh"
# shellcheck source=../../home/linux/lib/space-os.sh
. "$(os_lib space-os.sh)"
# shellcheck source=../../home/linux/lib/space-disk.sh
. "$(os_lib space-disk.sh)"
# shellcheck source=../../home/common/bin/space
. "$REPO/home/common/bin/space"
SPACE_TMP=$WORK

# derive keeps each row's figures in variables named after it.
figure() { eval "printf '%s' \"\$$1\""; }

KINDS=' img ctr '
DOCKER_PLACE=own
DOCKER_IMAGES_KIB=999
# id kind group section name items size own detail protected default checkout
ROWT="r1${TAB}img${TAB}img${TAB}sd${TAB}alpine${TAB}1${TAB}100${TAB}0${TAB}-${TAB}no${TAB}off${TAB}-$NL"
ROWT="${ROWT}r2${TAB}img${TAB}img${TAB}sd${TAB}acme${TAB}2${TAB}300${TAB}0${TAB}-${TAB}no${TAB}off${TAB}-$NL"
ROWT="${ROWT}r3${TAB}ctr${TAB}ctr${TAB}sd${TAB}web${TAB}1${TAB}5${TAB}5${TAB}idle 3 days${TAB}no${TAB}off${TAB}-$NL"
ROWT="${ROWT}r4${TAB}ctr${TAB}ctr${TAB}sd${TAB}db${TAB}1${TAB}7${TAB}7${TAB}idle 3 days${TAB}no${TAB}off${TAB}-$NL"
# reference, image id, unique KiB, shared KiB, row
IMGT="alpine:3${TAB}sha256:a${TAB}100${TAB}10${TAB}r1$NL"
IMGT="${IMGT}acme/web:1${TAB}sha256:w${TAB}200${TAB}20${TAB}r2$NL"
IMGT="${IMGT}acme/db:1${TAB}sha256:d${TAB}100${TAB}40${TAB}r2$NL"
# container, image id, row
CTRIMG="c3${TAB}sha256:a${TAB}r3$NL"
CTRIMG="${CTRIMG}c4${TAB}sha256:w${TAB}r4$NL"
SECTT="sd$TAB-$TAB-${TAB}0${TAB}Docker disk${TAB}Docker disk$NL"
PLACES="_docker${TAB}sd$NL"
PATHT="r1${TAB}alpine:3${NL}r2${TAB}acme/web:1${NL}r2${TAB}acme/db:1${NL}r3${TAB}c3${NL}r4${TAB}c4$NL"

# Nothing ticked: alpine's only image is held, so the row is protected; acme
# has one of two held, so it stays tickable and says so.
derive
has r1 "$BLOCKED" || fail "alpine should be protected while its container stays"
has r2 "$BLOCKED" && fail "acme should be tickable with one of its two images free"
assert_eq "$(figure D_r1)" 'in use by a container'
assert_eq "$(figure D_r2)" '1 of 2 in use'

# acme ticked: only the free image counts, low its unique, high plus shared.
SELECTED=' r2 '
derive
assert_eq "$(figure L_r2)" 100
assert_eq "$(figure H_r2)" 140
build_removal
assert_eq "$(printf '%s' "$REMOVAL" | cut -f3)" 'acme/db:1'

# Its container ticked too: the held image is freed, and removed after the
# containers.
SELECTED=' r2 r4 '
derive
assert_eq "$(figure L_r2)" 300
assert_eq "$(figure H_r2)" 360
build_removal
assert_eq "$(printf '%s' "$REMOVAL" | cut -f1,3 | tr "$TAB$NL" ': ')" 'rmc:c4 rmi:acme/web:1 rmi:acme/db:1 '

# Ticking alpine's container lifts alpine's protection; a group tick then
# takes the image.
SELECTED=' r3 '
derive
has r1 "$BLOCKED" && fail "alpine should be free once its container is ticked"
picker_toggle_group gsdimg
derive
has r1 "$SELECTED" || fail "the images group tick should take alpine now"
assert_eq "$(figure L_r1)" 100
assert_eq "$(figure H_r1)" 110

# An image tagged in two namespaces frees space only when both rows are
# ticked, and counts once; each row says it is shared.
IMGT="${IMGT}alpine:edge${TAB}sha256:w${TAB}200${TAB}20${TAB}r1$NL"
PATHT="${PATHT}r1${TAB}alpine:edge$NL"
SELECTED=' r2 r4 '
derive
assert_eq "$(figure L_r2)" 100
assert_contains "$(figure D_r2)" '1 also tagged in another namespace'
assert_contains "$(figure D_r1)" '1 also tagged in another namespace'
SELECTED=' r1 r2 r3 r4 '
derive
# The shared image counts once, under the row of its first tag (acme's).
assert_eq "$(figure L_r1)" 100
assert_eq "$(figure L_r2)" 300

# Every number column is as wide as its widest value, ranges included.
OPENED=' '
column_widths
text_width "$(range_text 100 220)"
[ "$WF" -ge "$TW" ] || fail "FREES is $WF wide, narrower than a range of $TW"
