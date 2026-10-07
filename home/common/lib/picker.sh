#!/bin/sh
#
# picker.sh: the full-screen list git refresh and space pick from. The
# terminal, the keys, the loop, the frame and what is ticked. Sourced, never
# executed.
#
# WHAT THE CALLER SUPPLIES. The library draws the frame and moves the cursor;
# what is on the list, and how each line reads, is the command's.
#
#   picker_rebuild      sets ROWS, COUNT and PICKED. ROWS is one line per list
#                       line, tab separated, the line's id first. COUNT is how
#                       many lines ROWS has, PICKED how many are ticked.
#   picker_header       prints the lines above the list
#   picker_line P LINE  prints one list line. P is the cursor column, already
#                       coloured; LINE is the line from ROWS.
#   picker_below ROOM   prints what goes under the list, in at most ROOM lines
#   PICKER_KEYS         the key line at the bottom
#   PICKER_CHROME       lines the frame takes besides the list (default 5: a
#                       one-line header, a blank and the count, the key line,
#                       and one spare)
#
# It also needs `has` and the colour variables from git-common.sh, which both
# callers source.
#
# GROUPS are optional and only space uses them so far. A group is a line that
# stands for other lines: ticking it ticks every member that is not blocked,
# and its members are on the list only while it is open. Three variables
# describe them, all set by picker_rebuild except OPENED:
#
#   PICKER_GROUPS   one line per group, "<id><tab> <member> <member> ", with a
#                   newline before the first. Members are listed whether the
#                   group is open or not.
#   PICKER_LABELS   ' <id> <id> ', lines the cursor never stops on
#   OPENED          ' <id> ', the groups that are open; the library keeps it
#
# With none of them set, the cursor stops on every line and right and left do
# nothing, which is how git refresh uses it.
#
# NAMES TESTS STAND IN FOR. The loop calls readkey and stty by those names, and
# a test replaces them with its own functions to script keys and a pane size.

# shellcheck disable=SC2034  # SEEN, OPENED and the escapes are read by callers

E=$(printf '\033')
STRIKE="${E}[9m"; UNSTRIKE="${E}[29m"; INV="${E}[7m"
PICKER_NL='
'
PICKER_TAB=$(printf '\t')

SELECTED=' '
SEEN=' '
BLOCKED=' '
OPENED=' '
PICKER_GROUPS=''
PICKER_LABELS=' '
ROWS=''
COUNT=0
PICKED=0
CUR=1
TOP=1

# ── tick state ──────────────────────────────────────────────────────────────

select_op() { has "$1" "$SELECTED" || SELECTED="$SELECTED$1 "; return 0; }
# Parameter expansion, not sed: nearly every branch name has a slash in it and
# sed would read it as the end of the pattern.
deselect_op() {
  case "$SELECTED" in
    *" $1 "*) SELECTED="${SELECTED%%" $1 "*} ${SELECTED#*" $1 "}" ;;
  esac
  return 0
}
mark_seen() { has "$1" "$SEEN" || SEEN="$SEEN$1 "; return 0; }
block_op() { has "$1" "$BLOCKED" || BLOCKED="$BLOCKED$1 "; return 0; }

# First sight applies the default; after that the choice is yours, and an
# operation that becomes unavailable is masked rather than deselected so it
# comes back the way you left it.
note_default() {
  has "$1" "$SEEN" && return 0
  mark_seen "$1"
  [ "$2" = on ] && select_op "$1"
  return 0
}

# Ticked and not blocked: what will actually run.
picker_ticked() { has "$1" "$SELECTED" && ! has "$1" "$BLOCKED"; }

# ── groups ──────────────────────────────────────────────────────────────────

picker_is_group() {
  case "$PICKER_GROUPS" in *"$PICKER_NL$1$PICKER_TAB"*) return 0 ;; esac
  return 1
}

# The group's members as MEMBERS, space delimited with a space either side.
picker_members() {
  MEMBERS=${PICKER_GROUPS#*"$PICKER_NL$1$PICKER_TAB"}
  MEMBERS=${MEMBERS%%"$PICKER_NL"*}
  return 0
}

# The group a line belongs to as PARENT, or empty.
picker_parent() {
  PARENT=''
  picker_rest=${PICKER_GROUPS#"$PICKER_NL"}
  while [ -n "$picker_rest" ]; do
    picker_gl=${picker_rest%%"$PICKER_NL"*}
    case "$picker_rest" in *"$PICKER_NL"*) picker_rest=${picker_rest#*"$PICKER_NL"} ;; *) picker_rest='' ;; esac
    case "${picker_gl#*"$PICKER_TAB"}" in
      *" $1 "*) PARENT=${picker_gl%%"$PICKER_TAB"*}; return 0 ;;
    esac
  done
  return 0
}

# How a group's box reads, as GSTATE: on when every member that can be ticked
# is, some when only part of them are, off when none are, and skip when it has
# members and none of them can be ticked.
picker_group_state() {
  picker_members "$1"
  picker_tk=0; picker_td=0; picker_mc=0
  for m in $MEMBERS; do
    picker_mc=$((picker_mc + 1))
    has "$m" "$BLOCKED" && continue
    picker_tk=$((picker_tk + 1))
    has "$m" "$SELECTED" && picker_td=$((picker_td + 1))
  done
  if [ "$picker_tk" -eq 0 ]; then
    GSTATE=off
    [ "$picker_mc" -gt 0 ] && GSTATE=skip
  elif [ "$picker_td" -eq "$picker_tk" ]; then GSTATE=on
  elif [ "$picker_td" -eq 0 ]; then GSTATE=off
  else GSTATE=some
  fi
  return 0
}

# Every member that can be ticked is ticked, so untick them all; otherwise tick
# them all. A blocked member is left as it was.
picker_toggle_group() {
  picker_group_state "$1"
  [ "$GSTATE" = skip ] && return 0
  for m in $MEMBERS; do
    has "$m" "$BLOCKED" && continue
    if [ "$GSTATE" = on ]; then deselect_op "$m"; else select_op "$m"; fi
  done
  return 0
}

# ── the cursor ──────────────────────────────────────────────────────────────

picker_id_at() { printf '%s' "$ROWS" | awk -F"$PICKER_TAB" -v k="$1" 'NR==k{print $1; exit}'; }
picker_index_of() { printf '%s' "$ROWS" | awk -F"$PICKER_TAB" -v id="$1" '$1==id{print NR; exit}'; }

picker_stops_at() {
  [ "$PICKER_LABELS" = ' ' ] && return 0
  ! has "$(picker_id_at "$1")" "$PICKER_LABELS"
}

# One step up (-1) or down (1), past any line the cursor does not stop on. At
# the end of the list it stays where it is.
picker_move() {
  k=$((CUR + $1))
  while [ "$k" -ge 1 ] && [ "$k" -le "$COUNT" ]; do
    picker_stops_at "$k" && { CUR=$k; return 0; }
    k=$((k + $1))
  done
  return 0
}

toggle_current() {
  op=$(printf '%s' "$ROWS" | awk -F"$PICKER_TAB" -v k="$CUR" 'NR==k{print $1; exit}')
  [ -z "$op" ] && return 0
  has "$op" "$PICKER_LABELS" && return 0
  picker_is_group "$op" && { picker_toggle_group "$op"; return 0; }
  has "$op" "$BLOCKED" && return 0
  if has "$op" "$SELECTED"; then deselect_op "$op"; else select_op "$op"; fi
  return 0
}

picker_open_current() {
  [ -z "$PICKER_GROUPS" ] && return 0
  op=$(picker_id_at "$CUR")
  picker_is_group "$op" && ! has "$op" "$OPENED" && OPENED="$OPENED$op "
  return 0
}

# On a group, close it. On a line inside one, go to the group and close it.
picker_close_current() {
  [ -z "$PICKER_GROUPS" ] && return 0
  op=$(picker_id_at "$CUR")
  if ! picker_is_group "$op"; then
    picker_parent "$op"
    [ -z "$PARENT" ] && return 0
    op=$PARENT
    CUR=$(picker_index_of "$op")
  fi
  case "$OPENED" in
    *" $op "*) OPENED="${OPENED%%" $op "*} ${OPENED#*" $op "}" ;;
  esac
  return 0
}

# ── the frame ───────────────────────────────────────────────────────────────

# A line's box as BOX: [x] green, [ ] dim, [~] for a group with some of it
# ticked, [-] dim for what cannot be ticked. The dim of [-] is left open, for
# the rest of a protected line; the caller resets it.
picker_box() {
  case "$1" in
    on)   BOX="${GREEN}[x]${RESET}" ;;
    some) BOX='[~]' ;;
    skip) BOX="${DIM}[-]" ;;
    *)    BOX="${DIM}[ ]${RESET}" ;;
  esac
  return 0
}

# Leaves height and width set, for picker_line to use.
picker_draw() {
  size=$(stty size 2>/dev/null) || size='24 80'
  height=${size%% *}
  width=${size##* }
  case "$height" in ''|*[!0-9]*) height=24 ;; esac
  case "$width" in ''|*[!0-9]*) width=80 ;; esac
  # The frame never runs past the bottom of the pane, or the terminal scrolls
  # and takes the header and the cursor row off the top. The list and what is
  # below it share what the header and footer leave. The list comes first: it
  # is what you act on.
  budget=$((height - ${PICKER_CHROME:-5}))
  avail=$COUNT
  [ "$avail" -gt "$budget" ] && avail=$budget
  # A pane too short for the header, one row and the footer still gets one row,
  # so there the frame is taller than the pane.
  [ "$avail" -lt 1 ] && avail=1
  # What is below the list gets what is left, and cuts itself to fit.
  room=$((budget - avail))

  [ "$CUR" -lt "$TOP" ] && TOP=$CUR
  [ "$CUR" -ge $((TOP + avail)) ] && TOP=$((CUR - avail + 1))
  [ "$TOP" -lt 1 ] && TOP=1

  printf '%b[?2026h%b[H%b[2J' "$E" "$E" "$E"
  picker_header

  i=0
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    i=$((i + 1))
    [ "$i" -lt "$TOP" ] && continue
    [ "$i" -ge $((TOP + avail)) ] && continue
    if [ "$i" -eq "$CUR" ]; then point="$INV>$RESET"; else point=' '; fi
    picker_line "$point" "$line"
  done <<EOF
$ROWS
EOF

  picker_below "$room"

  last=$((TOP + avail - 1))
  [ "$last" -gt "$COUNT" ] && last=$COUNT
  printf '\n%b%s selected   showing %s-%s of %s%b\n' \
    "$DIM" "$PICKED" "$TOP" "$last" "$COUNT" "$RESET"
  printf '%b%s%b' "$DIM" "$PICKER_KEYS" "$RESET"
  printf '%b[?2026l' "$E"
}

# ── keys and the loop ───────────────────────────────────────────────────────

readkey() {
  k=$(dd bs=1 count=1 2>/dev/null)
  if [ "$k" = "$E" ]; then
    k=$(dd bs=1 count=1 2>/dev/null)
    [ "$k" = '[' ] || { KEY=other; return 0; }
    k=$(dd bs=1 count=1 2>/dev/null)
    case "$k" in A) KEY=up ;; B) KEY=down ;; C) KEY=right ;; D) KEY=left ;; *) KEY=other ;; esac
    return 0
  fi
  # Nothing read is the read timing out, which the picker's terminal settings
  # make it do several times a second so a resize is noticed between keys.
  # Enter reads as nothing too, since $() drops the newline, and it does
  # nothing either way.
  case "$k" in
    '')  KEY=none ;;
    ' ') KEY=space ;;
    q|Q) KEY=quit ;;
    r|R) KEY=run ;;
    j|J) KEY=down ;;
    k|K) KEY=up ;;
    l|L) KEY=right ;;
    h|H) KEY=left ;;
    *)   KEY=other ;;
  esac
  return 0
}

# After a rebuild the cursor may sit past the end, or on a line it does not
# stop on, when a group above it closed.
picker_settle() {
  [ "$CUR" -gt "$COUNT" ] && CUR=$COUNT
  [ "$CUR" -lt 1 ] && CUR=1
  [ "$PICKER_LABELS" = ' ' ] && return 0
  picker_stops_at "$CUR" && return 0
  here=$CUR
  picker_move 1
  [ "$CUR" -eq "$here" ] && picker_move -1
  return 0
}

# Draws, reads a key, acts on it, and draws again, until you run or quit.
# Leaves VERDICT set to run or quit.
#
# A resize redraws at the new size without waiting for a key. The trap only
# notes it: a trap runs once the command the shell is waiting on returns, and
# dd ignores the signal, so readkey's read is what has to come back. It does,
# because the picker's terminal settings make a read with nothing to read time
# out (stty min 0 time 2). A timeout with no resize redraws nothing.
picker_loop() {
  RESIZED=no
  trap 'RESIZED=yes' WINCH
  VERDICT=quit
  while :; do
    picker_rebuild
    picker_settle
    RESIZED=no
    picker_draw
    while :; do
      readkey
      [ "$KEY" = none ] && [ "$RESIZED" = no ] && continue
      break
    done
    case "$KEY" in
      up)    picker_move -1 ;;
      down)  picker_move 1 ;;
      space) toggle_current ;;
      right) picker_open_current ;;
      left)  picker_close_current ;;
      run)   VERDICT=run; break ;;
      quit)  VERDICT=quit; break ;;
    esac
  done
  trap - WINCH
}

# ── the terminal ────────────────────────────────────────────────────────────

picker_restore() { stty "$PICKER_SAVED" 2>/dev/null; printf '%b[?2026l%b[?7h%b[?25h%b[?1049l' "$E" "$E" "$E" "$E"; }

# Raw keys, the alternate screen, no cursor and no line wrap, with every way
# out putting the terminal back.
#
# Every signal that would otherwise kill this is trapped, because a process
# killed by one never reaches the shell's exit path and so never runs the EXIT
# trap. What is left behind is a terminal still in raw mode with the alternate
# screen up: no echo and no line editing. QUIT is the reachable one, since stty
# -icanon -echo leaves ISIG on and ctrl-\ still fires from inside the picker.
#
# Each exits as well as restoring. Restoring alone lets the loop carry on
# against a terminal that is no longer in raw mode.
picker_open() {
  PICKER_SAVED=$(stty -g)
  trap 'picker_restore; exit 129' HUP
  trap 'picker_restore; exit 130' INT
  trap 'picker_restore; exit 131' QUIT
  trap 'picker_restore; exit 143' TERM
  trap 'picker_restore' EXIT

  # min 0 time 2: a read with nothing to read gives up after 0.2s, so
  # picker_loop can notice a resize between keys.
  stty -icanon -echo min 0 time 2
  # Line wrap off while the picker is up, so a line wider than the terminal is
  # cut at the edge instead of taking a second row, which would throw out the
  # line count the frame is sized by. picker_restore turns it back on.
  printf '%b[?1049h%b[?25l%b[?7l' "$E" "$E" "$E"
}

# Puts the terminal back and drops the traps, so a ctrl-c from here on ends the
# command the ordinary way.
picker_close() {
  picker_restore
  trap - EXIT HUP INT QUIT TERM
}
