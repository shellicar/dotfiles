#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'with one orchestrator-launch above another, a Claude is saved with the one nearest it'

READER=proc

fake_proc 100 7000 200 -zsh
fake_proc 200 7010 210 /bin/sh /w/bin/orchestrator-launch --project /w/outer
fake_proc 210 7011 300 /bin/sh /w/bin/orchestrator-launch --project /w/inner
fake_proc 300 7020 "" claude
for p in 200 210; do fake_proc_cwd "$p" /w; done

expected='/w/bin/orchestrator-launch --project /w/inner'
actual=$(claude_start 300 "$(walk_tree 100)")
assert_eq "$actual" "$expected"
