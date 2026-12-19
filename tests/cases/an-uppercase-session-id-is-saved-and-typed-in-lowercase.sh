#!/bin/sh
set -u
# shellcheck source=../snapshot-setup.sh
. "$(dirname "$0")/../snapshot-setup.sh"

describe 'an uppercase Claude session id is saved, and typed, in lowercase'

TMUX_ANSWERS='fake_listing fake_option fake_build'

UPPER=04F4EBC0-3717-441F-8297-1EF9301EDA42
LOWER=04f4ebc0-3717-441f-8297-1ef9301eda42
fake_pane main 0 0 /a 100
fake_pane main 0 1 /b 110

# Claude Code writes ids in lowercase; an id in uppercase, in its file or in a
# snapshot, is kept to that one form.
fake_proc 100 7000 200 -zsh
fake_proc 200 7100 '' claude
fake_claude_session 200 "$UPPER" 7100
fake_proc 110 7000 '' -zsh
save_server >/dev/null 2>&1 || fail "the save failed"

expected=$(
  saved_claude main 0 0 /a "$LOWER"
  saved_shell main 0 1 /b
)
actual=$(written_panes)
assert_eq "$actual" "$expected"

# The window is closed, so the restore builds it.
FAKE_WINDOWS='' FAKE_PANES=''
panes=$(
  saved_claude main 0 0 "$WORK/a" "$UPPER"
  saved_shell main 0 1 "$WORK/b"
)
plan_for_server "$panes" || fail "the plan failed"
execute_plan "$panes" >/dev/null || fail "the restore failed"

expected="claude --resume $LOWER$NL|"
actual="$(fake_typed_in "$WORK/a"; printf '|')"
assert_eq "$actual" "$expected"
