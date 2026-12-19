#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'of several --project options the last one before -- is saved, as orchestrator-launch takes it, and none of its other arguments'

READER=proc

fake_proc 100 7000 200 -zsh
fake_proc 200 7010 300 /bin/sh /w/bin/orchestrator-launch --project /w/one --continue --project /w/two --model opus -- --project /w/three
fake_proc 300 7020 "" claude
fake_proc_cwd 200 /w

expected='/w/bin/orchestrator-launch --project /w/two'
actual=$(claude_start 300 "$(walk_tree 100)")
assert_eq "$actual" "$expected"
