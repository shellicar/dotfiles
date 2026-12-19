# Sourced first by every tmux-snapshot case: the harness, the fake tmux and the
# library, on a machine with nothing running.
#
# A case then says what is live (fake_pane, fake_proc, fake_claude_session),
# what was saved (saved_shell, saved_claude, saved_claude_as), and which of
# tmux's commands may be used (TMUX_ANSWERS).

# The source paths below are from a case, in cases/, since that is the file being
# linted. The variables here are read by the cases, the fake and the library.
# shellcheck disable=SC2034

TESTS=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$TESTS/.." && pwd)
# shellcheck source=../harness.sh
. "$TESTS/harness.sh"
# The fake comes before the library, which reads HOME as it is sourced.
# shellcheck source=../fake-tmux.sh
. "$TESTS/fake-tmux.sh"
guard_path
# shellcheck source=../../home/common/lib/tmux-snapshot.sh
. "$REPO/home/common/lib/tmux-snapshot.sh"

# The fakes that may answer a tmux call, tried in order, such as 'fake_listing
# fake_build'. Each returns 2 for a call that is not its own, and a call none of
# them answers fails the case, so a save that types into a pane or a restore
# that sets an option is caught.
TMUX_ANSWERS=''
tmux_says() {
  local answer
  for answer in $TMUX_ANSWERS; do
    "$answer" "$@" && return 0
    [ $? -eq 2 ] || return 1
  done
  fail "unexpected: tmux $*"
}

# A /proc with no processes in it yet (see fake_proc).
PROC_ROOT=$WORK/proc
mkdir -p "$PROC_ROOT/self" "$HOME" "$WORK/a" "$WORK/b"
: > "$PROC_ROOT/self/stat"

# Out of the repo, which has folders called zsh and bash: a pane's command read
# as its cwd by mistake must not name a folder that exists.
cd "$WORK" || fail "cannot enter $WORK"

# Where the snapshots of the server called fake go. Not made here.
SNAP_DIR=$(snapshot_dir fake)

# Claude session ids.
SESSION_A=04f4ebc0-3717-441f-8297-1ef9301eda42
SESSION_B=753a37ea-0b16-498c-9126-7c1b841d60b5
SESSION_C=25c388cc-3bee-4660-b861-3c8534f8bdd4
