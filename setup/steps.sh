# Runs a setup script's steps so that one failing does not stop the rest.
# Sourced by setup/<os>/setup.sh, never executed.
#
#   step <name> <function>   run one step; a failure is recorded and the
#                            script moves on to the next
#   steps_report             list the steps that failed; returns 1 if any did
#
# A step is a function, and it stops at its own first failure with `|| return`
# after each command. The setup scripts do not use set -e: a function called
# from `if`, as step calls it, runs with set -e switched off for its whole body,
# so set -e could never stop a step and would only stop the script, which is
# what this replaces. Nor set -u: an unset variable ends the whole script, and
# `|| return` cannot catch it. A failed Homebrew step leaves HOMEBREW_PREFIX
# unset for os/macos.env.sh, for one. `.` of a missing file ends it the same
# way, so a step checks the file is there before sourcing it.
#
# A step runs in the setup script's own shell, so what it puts in the
# environment (Homebrew's PATH, PNPM_HOME) is there for the steps after it.
# A step that needs one that failed is still run: it fails with its own error,
# which says what was missing.

STEPS_FAILED=

step() {
  printf '%s==> %s%s\n' "$BOLD" "$1" "$RESET"
  if "$2"; then
    return 0
  fi
  printf '%s%s step failed: %s%s\n' "$RED" "$WARN" "$1" "$RESET" >&2
  STEPS_FAILED="$STEPS_FAILED  $1
"
  return 0
}

steps_report() {
  [ -n "$STEPS_FAILED" ] || return 0
  printf '%s%s these steps failed:%s\n%s' "$RED" "$WARN" "$RESET" "$STEPS_FAILED" >&2
  return 1
}
