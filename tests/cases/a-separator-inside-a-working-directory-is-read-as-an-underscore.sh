#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a US or RS inside the folder a process works in is read as _'

fake_proc 20 7000 '' sh
fake_proc_cwd 20 "/w/x${FUS}y${FRS}z"

expected=/w/x_y_z
actual=$(proc_cwd 20)
assert_eq "$actual" "$expected"
