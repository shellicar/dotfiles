#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a US or RS inside a variable of a process is read as _'

fake_proc 20 7000 '' claude
fake_proc_env 20 "CLAUDE_CONFIG_DIR=/w/x${FUS}y${FRS}z"

expected=/w/x_y_z
actual=$(proc_env 20 CLAUDE_CONFIG_DIR)
assert_eq "$actual" "$expected"
