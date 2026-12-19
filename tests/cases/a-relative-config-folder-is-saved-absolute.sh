#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'a relative CLAUDE_CONFIG_DIR is saved from the folder the Claude runs in, with the session id from its file there'

READER=proc
fake_proc 300 7020 '' claude
fake_proc_cwd 300 "$WORK/w"
fake_proc_env 300 CLAUDE_CONFIG_DIR=my/config
fake_claude_session 300 "$SESSION_A" 7020 cli "$WORK/w/my/config"

expected=$(snap_line "$SESSION_A" "$WORK/w/my/config" claude)
actual=$(proc_claude 300)
assert_eq "$actual" "$expected"
