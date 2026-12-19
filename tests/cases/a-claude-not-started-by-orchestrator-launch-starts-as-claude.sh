#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a Claude with an orchestrator-launch beside it in the pane, one named in an argument above it, and one in its own arguments starts as claude'

READER=proc

# 200 is a launcher with a child of its own, beside the branch that runs the
# Claude (300); 210, above the Claude, is a script given the name as an
# argument.
fake_proc 100 7000 "200 210" -zsh
fake_proc 200 7010 220 /bin/sh /w/bin/orchestrator-launch --project /w/p
fake_proc 220 7011 "" sleep 5
fake_proc 210 7012 300 /bin/sh /w/wrap.sh /w/bin/orchestrator-launch --project /w/p
fake_proc 300 7020 "" claude /w/bin/orchestrator-launch --project /w/p
for p in 200 210 300; do fake_proc_cwd "$p" /w; done

expected=claude
actual=$(claude_start 300 "$(walk_tree 100)")
assert_eq "$actual" "$expected"
