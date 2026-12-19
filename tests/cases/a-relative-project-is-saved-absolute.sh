#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a relative script and --project of orchestrator-launch are saved from the folder the launcher runs in, quoted for the shell'

READER=proc

# The pane and Claude are each in a folder other than the launcher's.
fake_proc 100 7000 200 -zsh
fake_proc 200 7010 300 /bin/sh bin/orchestrator-launch --project "../it's/projects/p"
fake_proc 300 7020 "" claude
fake_proc_cwd 100 /pane
fake_proc_cwd 200 "/w/my tool"
fake_proc_cwd 300 /claude

expected="'/w/my tool/bin/orchestrator-launch' --project '/w/my tool/../it'\\''s/projects/p'"
actual=$(claude_start 300 "$(walk_tree 100)")
assert_eq "$actual" "$expected"
