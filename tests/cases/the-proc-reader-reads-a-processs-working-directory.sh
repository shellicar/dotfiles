#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the /proc reader gives the folder a process works in'

fake_proc 20 7000 '' sh
fake_proc_cwd 20 '/w/my folder'

expected='/w/my folder'
actual=$(proc_cwd 20)
assert_eq "$actual" "$expected"
