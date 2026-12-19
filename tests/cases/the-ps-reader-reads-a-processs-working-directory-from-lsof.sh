#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the ps reader gives the folder a process works in, from lsof'

# lsof -Fn prints one field per line, its first character naming the field.
lsof() {
  [ "$*" = '-a -p 620 -d cwd -Fn' ] || fail "unexpected: lsof $*"
  printf '%s\n' p620 fcwd 'n/Users/me/my folder'
}

expected='/Users/me/my folder'
actual=$(ps_cwd 620)
assert_eq "$actual" "$expected"
