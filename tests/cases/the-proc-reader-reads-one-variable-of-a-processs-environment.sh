#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the /proc reader gives the value of one variable of a process, whole: not a variable whose name ends the same, nor a line of another value that reads like it'

fake_proc 20 7000 '' claude
fake_proc_env 20 "NOTE=a${NL}CLAUDE_CONFIG_DIR=/in/a/value" 'OLD_CLAUDE_CONFIG_DIR=/old' \
  "CLAUDE_CONFIG_DIR=/w/my config=1${NL}two" 'HOME=/h'

expected="/w/my config=1${NL}two"
actual=$(proc_env 20 CLAUDE_CONFIG_DIR)
assert_eq "$actual" "$expected"
