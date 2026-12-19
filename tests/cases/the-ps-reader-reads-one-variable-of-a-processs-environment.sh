#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'the ps reader gives the value of one variable of a process, spaces included, not an argument that reads like it'

# ps -E on a Mac prints the environment after the command, all separated by
# spaces. The table process_reader reads has the command alone.
COMMAND='claude -p set CLAUDE_CONFIG_DIR=/in/an/argument'
ps() {
  case "$*" in
    '-ww -axo pid=,ppid=,command=') printf '  620   510 %s\n' "$COMMAND" ;;
    '-E -ww -p 620 -o command=') printf '%s %s\n' "$COMMAND" "$ENVIRONMENT" ;;
    *) fail "unexpected: ps $*" ;;
  esac
}
PROC_ROOT=$WORK/no-proc
process_reader

ENVIRONMENT='OLD_CLAUDE_CONFIG_DIR=/old CLAUDE_CONFIG_DIR=/Users/me/my config HOME=/Users/me'
expected='/Users/me/my config'
actual=$(ps_env 620 CLAUDE_CONFIG_DIR)
assert_eq "$actual" "$expected"
