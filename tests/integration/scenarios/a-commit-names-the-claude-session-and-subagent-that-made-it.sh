#!/bin/sh
# The commit-msg hook adds Claude-Session, and Claude-Agent for a subagent, only
# in a repository that opts in, and leaves the rest of the message alone.
set -eu

# The path exists only inside the container, where run.sh mounts it.
# shellcheck source=../lib.sh
. /scenario/lib.sh

new_repo
git config core.hooksPath /repo/home/common/.config/git/hooks
git config claude.sessionTrailer true

# trailers_are <what> <expected, on one line>
trailers_are() {
  got=$(git log -1 --format='%(trailers:separator=%x2C)')
  [ "$got" = "$2" ] || fail "$1: expected [$2], got [$got]"
  printf '  ok   %s\n' "$1"
}

export CLAUDE_CODE_SESSION_ID=s1
git commit -q --allow-empty -m main
trailers_are 'the main session' 'Claude-Session: s1'

CLAUDE_AGENT_ID=a1 git commit -q --allow-empty -m subagent
trailers_are 'a subagent' 'Claude-Session: s1,Claude-Agent: a1'

CLAUDE_CODE_SESSION_ID=s2 CLAUDE_AGENT_ID=b2 git commit -q --amend --no-edit --allow-empty
trailers_are "another session's subagent amending it" 'Claude-Session: s2,Claude-Agent: b2'

git commit -q --amend --no-edit --allow-empty
trailers_are 'the main session amending it' 'Claude-Session: s1'

CLAUDE_AGENT_ID=a1 git commit -q --allow-empty -m 'typed

Claude-Session: made-up
Claude-Agent: made-up'
trailers_are 'lines Claude typed itself' 'Claude-Session: s1,Claude-Agent: a1'

CLAUDE_AGENT_ID=a1 git commit -q --allow-empty -m 'made up, and not at the end

Claude-Session: made-up
Claude-Session: https://claude.ai/code/session_made-up
claude-session:  made-up
Claude-Agent: made-up

Claude-Session: is what this sentence is about.

Co-Authored-By: Claude <c@c>'
trailers_are 'made-up lines above the other trailers' 'Co-Authored-By: Claude <c@c>,Claude-Session: s1,Claude-Agent: a1'
[ "$(git log -1 --format=%B | grep -c made-up)" = 0 ] || fail 'a made-up ID was left in the message'
git log -1 --format=%B | grep -q 'what this sentence is about' || fail 'a sentence was removed'
printf '  ok   no made-up ID is left, and the sentence is\n'

CLAUDE_CODE_SESSION_ID=s2 CLAUDE_AGENT_ID=b2 GIT_SEQUENCE_EDITOR='sed -i s/^pick/reword/' GIT_EDITOR=true \
  git rebase -q -i --keep-empty HEAD~1
trailers_are 'another subagent rewording it in a rebase' 'Co-Authored-By: Claude <c@c>,Claude-Session: s2,Claude-Agent: b2'

CLAUDE_AGENT_ID='not an id' git commit -q --allow-empty -m bad
trailers_are 'an agent ID that is not hex' 'Claude-Session: s1'

CLAUDE_AGENT_ID=a1 git commit -q --allow-empty -m 'kept

Reviewed-by: someone'
trailers_are 'a message with a trailer of its own' 'Reviewed-by: someone,Claude-Session: s1,Claude-Agent: a1'

if CLAUDE_AGENT_ID=a1 git commit -q --allow-empty -m '' 2>/dev/null; then fail 'an empty message was committed'; fi
printf '  ok   an empty message still stops the commit\n'

git config claude.sessionTrailer false
CLAUDE_AGENT_ID=a1 git commit -q --allow-empty -m untagged
trailers_are 'a repository that does not opt in' ''

git config claude.sessionTrailer true
unset CLAUDE_CODE_SESSION_ID
CLAUDE_AGENT_ID=a1 git commit -q --allow-empty -m person
trailers_are 'a commit made outside Claude Code' ''

echo "PASS a-commit-names-the-claude-session-and-subagent-that-made-it"
