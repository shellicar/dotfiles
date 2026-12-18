#!/bin/sh
#
# tmux-snapshot's logic, sourced by home/common/bin/tmux-snapshot, which parses
# the arguments into LABEL, LABEL_SET, ALL and APPLY and calls tmux_snapshot_main;
# and by .local/bin/tmux-snapshot-sweep, which the OS scheduler runs to call
# tmux_snapshot_sweep (see the ── sweep ── section).
#
# A snapshot records, per pane, the session/window/pane identity, the exact
# window layout, the cwd, the foreground command, and an allowlisted launcher
# or else a Claude Code session (when the pane is running one; see ── claude
# sessions ──). No window or pane user option is saved, and restore sets none.
# Restore is plan-then-execute: plan_restore computes every step against the
# live server into PLAN, and the dry run (describe_plan) and --apply
# (execute_plan) both read that same PLAN, so the preview cannot diverge from
# what runs.
#
# SESSION NAMES. A name is the key that matches a snapshot to the live server
# (ids are reassigned every time a server starts), and "" is a name tmux allows.
# So a name is never read as a line on its own: every tmux listing that carries
# one is formatted '#{session_id}<US>#{session_name}', which is never an empty
# line, and $(...) cannot strip it. A session is targeted by its id, looked up
# from the name, never by '=name' or 'name:'.
#
# Every tmux call names its server with -L and its target by id; nothing relies
# on the "current" pane, which follows focus.

# The variables below are read by the command and by the tests, which shellcheck
# cannot see from inside this file.
# shellcheck disable=SC2034

US=$(printf '\037') # field separator; a value can hold one (see clean_format)
RS=$(printf '\036') # ends every pane record, so a value can hold a newline
NL='
'
SNAP_HEADER='tmux-snapshot 2'
# Stays 2 for files whose pane records still hold @title, @colour, @state,
# @role and @status after the launcher: such a file is not marked as old, and
# parse_pane reads past the eighth field only when that field names a Claude
# session, which no such file's does (see the format below).
PARK=999999 # parking index for the throwaway window new-session spawns

# The launchers restore re-runs bare (no args): a pane whose process tree runs
# one of these .mjs scripts is relaunched by basename, since the script
# re-establishes its own per-session state. Everything else restores to a plain
# shell. Kept small so unrelated commands (a stray dev server, swe.mjs with its
# args) are never resurrected. Space-separated.
LAUNCHERS='start-v2.mjs'

# tmux keeps one socket per server here; the socket filename is the label. tmux
# puts it under TMUX_TMPDIR when that is set, so `save -a`, the status view and
# the sweep look where the running servers actually are.
SERVER_DIR=${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)
PROC_ROOT=/proc
# Claude Code's own record of each running interactive session, one
# <pid>.json per process (see ── claude sessions ──).
CLAUDE_SESSIONS=$HOME/.claude/sessions

# Colour only when stdout is a terminal, so piped output stays clean.
if [ -t 1 ]; then
  ESC=$(printf '\033')
  DIM="${ESC}[2m"; BOLD="${ESC}[1m"; RESET="${ESC}[0m"
else
  DIM=''; BOLD=''; RESET=''
fi

# A format that has tmux print a value with each US or RS in it replaced by
# '_', the character tmux itself shows for a control character it cannot
# print. tmux does the replacing, before any separator is added, so a
# separator in the output is always one of ours. Nothing else in a value is
# changed. A cwd saved this way (/a<US>b as /a_b) usually names a directory
# that does not exist, and restore opens that pane in HOME, as for any missing
# cwd. If the '_' name does exist, restore opens the pane there, and runs that
# pane's saved launcher there.
clean_format() { printf '#{s/[%s%s]/_/:%s}' "$US" "$RS" "$1"; }

# The pane fields tmux is asked for on save, in order, as one record ended by
# RS. Every free-text field goes through clean_format; the indexes, the layout
# and the pid are tmux's own and cannot hold either character. pane_pid is for
# launcher detection and is not written to the snapshot.
PANE_FORMAT="$(clean_format session_name)$US#{window_index}$US$(clean_format window_name)$US#{window_layout}$US#{pane_index}$US$(clean_format pane_current_path)$US$(clean_format pane_current_command)$US#{pane_pid}$RS"

note() { printf 'tmux-snapshot: %s\n' "$*" >&2; }

# Ends the command. Only call it from the command's own shell, not inside
# $(...), where it would end the subshell and nothing else.
die() { note "$*"; exit 1; }

# tmux bound to the server being worked on. stdin is closed so a tmux call
# inside a `while read` loop cannot consume the loop's input.
#
# -u because without it, and without a UTF-8 locale (a server started outside
# a login shell, say), tmux 3.7 prints US in a format as '_'. tmux 3.5 prints it
# as '\037' even with -u; has_separator turns that into an error rather than a
# snapshot of garbage.
ts_tmux() { tmux -u -L "$TS_LABEL" "$@" </dev/null; }

# Whether the first line of tmux's output holds US, as every line asked for
# with one must. Empty output passes: it is no server, not a bad one.
# TODO(claude): undecided: whether a tmux that escapes US (3.5) is supported.
# For now it is refused: a save fails and marks @snapshot-error, a restore or
# the status view stops, rather than decoding '\037' back, which a name could
# hold literally.
has_separator() { # <tmux output>
  case ${1%%"$NL"*} in
    '' | *"$US"*) return 0 ;;
  esac
  return 1
}

separator_error() {
  printf 'tmux printed the field separator as something else (%s); this tmux is not supported' "$(tmux -V 2>&1)"
}

# A session name for people to read: "" for the empty name, which otherwise
# prints as nothing at all.
# TODO(claude): undecided: how an empty session name is shown. Shown as "" for
# now, which a session literally named "" (two quote marks) also prints as.
show_name() {
  if [ -z "$1" ]; then printf '""'; else printf '%s' "$1"; fi
}

plural() { # <n> <word>
  if [ "$1" -eq 1 ]; then printf '%s %s' "$1" "$2"; else printf '%s %ss' "$1" "$2"; fi
}

# One line of fields separated by US.
us_line() {
  local IFS
  IFS=$US
  printf '%s\n' "$*"
}

# ── pane records ─────────────────────────────────────────────────────────────
#
# A pane's cwd can hold newlines (session and window names cannot: tmux refuses
# them), so pane data is never read line by line. Each pane is a record: its
# fields separated by US, ended by RS and a newline. Values are kept exactly as
# tmux gives them, nothing escaped.

# One record of fields separated by US.
us_record() {
  local IFS
  IFS=$US
  printf '%s%s\n' "$*" "$RS"
}

# Whether text holding records ends with a whole one. $(...) has already taken
# the newline after the last RS. Empty text holds no records and passes.
records_complete() { # <records>
  case $1 in '' | *"$RS") return 0 ;; esac
  return 1
}

# Calls <function> <record> [args...] for each record, in order. Text after the
# last RS is not a record; the readers that take records in refuse it first.
each_record() { # <records> <function> [args...]
  local _rest _fn _rec
  _rest=$1 _fn=$2
  shift 2
  while :; do
    case $_rest in *"$RS"*) ;; *) break ;; esac
    _rec=${_rest%%"$RS"*}
    _rest=${_rest#*"$RS"}
    _rest=${_rest#"$NL"}
    "$_fn" "$_rec" "$@"
  done
}

count_one() { _count=$((_count + 1)); }
count_records() { # <records>
  local _count
  _count=0
  each_record "$1" count_one
  printf '%s' "$_count"
}

# ── snapshot files ───────────────────────────────────────────────────────────
#
# Each server label has its own directory. Inside it, a double buffer: the new
# snapshot is written to a per-process temp, the current front is copied aside
# to previous.snap when its panes differ from the new one's, then the temp is
# renamed over current.snap. current.snap is never absent or half-written once
# it exists.
#
# The format: the first line is SNAP_HEADER; the second is 'saved ' and the
# save time as local 'YYYY-MM-DD HH:MM' (no zone: reading a file's mtime, or
# formatting a stored epoch, takes different flags on GNU and BSD); then one
# record per pane, as above: fields separated by US in the order parse_pane
# reads them, ended by RS and a newline. Any field may be empty, the last
# (the launcher) included, and a cwd may hold newlines. A US or RS that was in
# a value is saved as '_' (clean_format). A file whose last record has no RS
# was cut short and is refused.
#
# The eighth field is what restore starts in the pane: empty, a launcher's
# basename (a name in LAUNCHERS, so ending in .mjs and holding no space), or
# 'claude <session id>'. Only in that last case do fields follow it: the Claude
# process's argv, one argument per field, for display only.
#
# A version 2 file written before the user options were dropped holds five
# more fields after the launcher (@title, @colour, @state, @role, @status).
# Its eighth field was only ever empty or a launcher, never 'claude ...', so
# parse_pane ignores the fields after it, and those files restore with the
# options unset and no Claude session. Anything new added after the eighth
# field must likewise be keyed on a value of the eighth that old files cannot
# hold, or it reads @title out of such a file.
# The JSON files an earlier version of this command wrote (current.json,
# previous.json, .writing.*.json) are never read, written, renamed or deleted.

snapshot_base() { printf '%s/tmux/snapshot' "${XDG_DATA_HOME:-$HOME/.local/share}"; }
snapshot_dir() { printf '%s/%s' "$(snapshot_base)" "$1"; }

SAVED_PATTERN='saved [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]'

# Whether a file is one this reads: the version line, a saved line, then whole
# records. A refusal names the file and what it found, and nothing else in the
# file is read. Pass quiet to say nothing.
snapshot_accepts() { # <file> [quiet]
  local first second
  first='' second=''
  { IFS= read -r first; IFS= read -r second; } < "$1" 2>/dev/null
  if [ "$first" = "$SNAP_HEADER" ]; then
    # shellcheck disable=SC2254 # the pattern is the point
    case $second in
      $SAVED_PATTERN)
        records_complete "$(sed 1,2d "$1")" && return 0
        [ "${2:-}" = quiet ] && return 1
        note "refusing $1: its last pane record does not end with the record separator (the file is cut short)"
        return 1 ;;
    esac
    [ "${2:-}" = quiet ] && return 1
    note "refusing $1: its second line is '$(printf '%.40s' "$second")'; expected 'saved YYYY-MM-DD HH:MM'"
    return 1
  fi
  [ "${2:-}" = quiet ] && return 1
  case $first in
    'tmux-snapshot '*) note "refusing $1: its version line is '$first'; this reads '$SNAP_HEADER'" ;;
    '') note "refusing $1: no version line (the first line is empty)" ;;
    *) note "refusing $1: no version line (the first line starts '$(printf '%.40s' "$first")')" ;;
  esac
  return 1
}

# The save time of an accepted snapshot file, as 'YYYY-MM-DD HH:MM'.
snapshot_saved() { # <file>
  sed -n '2s/^saved //p' "$1"
}

# The snapshot file to read for a label: current.snap, or previous.snap when
# current is missing or refused. Nothing when neither is readable.
snapshot_find() { # <label>
  local dir name
  dir=$(snapshot_dir "$1")
  for name in current.snap previous.snap; do
    [ -f "$dir/$name" ] || continue
    snapshot_accepts "$dir/$name" && { printf '%s' "$dir/$name"; return 0; }
  done
  return 1
}

# Pane records ordered by session name, then numeric window index, then numeric
# pane index. Everything below that reads pane records expects this order.
# sort(1) is line-based, so this is awk with RS as its record separator, which
# POSIX awk allows when it is one character. Stable, so equal keys keep their
# order. The session name is compared as a string even when it looks like a
# number.
sort_panes() {
  LC_ALL=C awk '
    function before(a, b) {
      if (s[a] != s[b]) return s[a] < s[b]
      if (w[a] != w[b]) return w[a] < w[b]
      return p[a] < p[b]
    }
    BEGIN { RS = "\036"; FS = "\037" }
    NR > 1 { sub(/^\n/, "") }
    $0 != "" { n++; rec[n] = $0; s[n] = $1 ""; w[n] = $2 + 0; p[n] = $5 + 0; o[n] = n }
    END {
      for (i = 2; i <= n; i++) {
        k = o[i]
        for (j = i - 1; j > 0 && before(k, o[j]); j--) o[j + 1] = o[j]
        o[j + 1] = k
      }
      for (i = 1; i <= n; i++) printf "%s\036\n", rec[o[i]]
    }'
}

# The pane records of an accepted snapshot file, after its first two lines.
snapshot_panes() { # <file>
  sed 1,2d "$1" | sort_panes
}

# Splits one pane record into P_* variables. A US is added before splitting,
# because splitting drops one empty field at the end, and a Claude argument
# can be empty. A missing field reads as empty. P_CLAUDE_ID and P_CLAUDE_ARGV
# (the arguments, separated by US) are set only for an eighth field of
# 'claude <id>', and P_LAUNCHER is then empty; otherwise fields after the
# eighth are ignored (see the format above). The id is as saved: check it with
# uuid_of before using it.
# Fails for a record with no window index, which no pane has.
parse_pane() { # <record>
  local IFS
  IFS=$US
  set -f
  # shellcheck disable=SC2086 # split on US, on purpose
  set -- $1$US
  set +f
  P_SESSION=${1-} P_WIDX=${2-} P_WNAME=${3-} P_LAYOUT=${4-} P_PIDX=${5-} P_PATH=${6-}
  P_CMD=${7-} P_LAUNCHER=${8-} P_CLAUDE_ID='' P_CLAUDE_ARGV=''
  case $P_LAUNCHER in
    'claude '*)
      P_CLAUDE_ID=${P_LAUNCHER#claude } P_LAUNCHER=''
      shift 8
      P_CLAUDE_ARGV=$*
      ;;
  esac
  [ -n "$P_WIDX" ]
}

# Writes a snapshot. On failure SAVE_ERROR says why and the temp is removed;
# on success SNAP_FILE is the file written.
snapshot_write() { # <label> <save time> <pane records>
  local dir front back draw err
  dir=$(snapshot_dir "$1")
  front=$dir/current.snap
  back=$dir/previous.snap
  draw=$dir/.writing.$$.snap # per process, so concurrent saves never share it
  SAVE_ERROR=''
  if ! err=$(mkdir -p "$dir" 2>&1); then
    SAVE_ERROR="cannot create $dir: $err"
    return 1
  fi
  if ! err=$( (printf '%s\nsaved %s\n%s\n' "$SNAP_HEADER" "$2" "$3" > "$draw") 2>&1 ); then
    rm -f "$draw"
    SAVE_ERROR="cannot write $draw: $err"
    return 1
  fi
  # previous.snap is the last layout that differed from the current one, not
  # the save before this one: the copy is made only when the pane records (all
  # but the version and saved lines) change. So a layout lost by accident, then
  # saved over and over unchanged, stays in previous.snap until the panes change
  # again.
  #
  # TODO(claude): undecided: what happens to a current.snap this does not read
  # (another version, or damaged). For now it is not copied over previous.snap,
  # which keeps the last good previous, and the new save replaces it.
  if [ -f "$front" ] && snapshot_accepts "$front" quiet &&
    [ "$(sed 1,2d "$front")" != "$(sed 1,2d "$draw")" ]; then
    if ! err=$(cp -p "$front" "$back" 2>&1); then
      rm -f "$draw"
      SAVE_ERROR="cannot copy $front to $back: $err"
      return 1
    fi
  fi
  if ! err=$(mv -f "$draw" "$front" 2>&1); then
    rm -f "$draw"
    SAVE_ERROR="cannot rename $draw to $front: $err"
    return 1
  fi
  SNAP_FILE=$front
}

# ── reading a snapshot ───────────────────────────────────────────────────────

# One line per window: session, window index, window name, pane count, in the
# order of the pane records given. The name is the first pane's. Lines, not
# records: tmux refuses a newline in a session or window name.
snapshot_windows() { # <sorted pane records>
  local key prev have n ws wi wn
  prev='' have=0 n=0
  each_record "$1" window_of_pane
  [ "$have" = 1 ] && us_line "$ws" "$wi" "$wn" "$n"
  return 0
}

window_of_pane() { # <record>, for snapshot_windows
  parse_pane "$1" || return 0
  key=$P_SESSION$US$P_WIDX
  if [ "$have" = 1 ] && [ "$key" = "$prev" ]; then
    n=$((n + 1))
    return 0
  fi
  [ "$have" = 1 ] && us_line "$ws" "$wi" "$wn" "$n"
  have=1 prev=$key n=1 ws=$P_SESSION wi=$P_WIDX wn=$P_WNAME
}

# Prints the pane records of one window.
window_panes() { # <sorted pane records> <session> <window index>
  each_record "$1" pane_in_window "$2" "$3"
}

pane_in_window() { # <record> <session> <window index>, for window_panes
  parse_pane "$1" || return 0
  [ "$P_SESSION" = "$2" ] && [ "$P_WIDX" = "$3" ] && printf '%s%s\n' "$1" "$RS"
  return 0
}

count_lines() {
  local line n
  n=0
  while IFS= read -r line; do
    [ -n "$line" ] && n=$((n + 1))
  done <<EOF
$1
EOF
  printf '%s' "$n"
}

# The number of distinct sessions in snapshot_windows output, which keeps a
# session's windows together. The first window always counts, whatever its
# session is called, "" included.
count_sessions() { # <windows>
  local ws wi wn wc prev started n
  started=0 n=0 prev=''
  while IFS=$US read -r ws wi wn wc; do
    [ -n "$wi" ] || continue
    if [ "$started" = 0 ] || [ "$ws" != "$prev" ]; then
      started=1 prev=$ws n=$((n + 1))
    fi
  done <<EOF
$1
EOF
  printf '%s' "$n"
}

# ── the live server ──────────────────────────────────────────────────────────

# '#{session_id}<US>#{session_name}' per session, so no line is empty.
live_sessions() { ts_tmux list-sessions -F "#{session_id}$US#{session_name}" 2>/dev/null; }
live_windows() { ts_tmux list-windows -a -F "#{session_id}$US#{window_index}" 2>/dev/null; }

# The id of the session with this exact name, from live_sessions output.
session_id_of() { # <name> <live sessions>
  local id name
  while IFS=$US read -r id name; do
    [ -n "$id" ] || continue
    [ "$name" = "$1" ] && { printf '%s' "$id"; return 0; }
  done <<EOF
$2
EOF
  return 1
}

window_exists() { # <session id> <window index> <live windows>
  local id idx
  while IFS=$US read -r id idx; do
    [ "$id" = "$1" ] && [ "$idx" = "$2" ] && return 0
  done <<EOF
$3
EOF
  return 1
}

# Whether a server answers on this label. Whether its socket exists says
# nothing: a dead server can leave its socket behind. Session ids are never
# empty, so a server whose only session is called "" still prints something.
server_running() { # <label>
  [ -n "$(tmux -u -L "$1" list-sessions -F '#{session_id}' 2>/dev/null </dev/null)" ]
}

# The labels of the servers whose sockets exist. A missing directory (no server
# ever started) lists none.
server_labels() {
  local f
  for f in "$SERVER_DIR"/* "$SERVER_DIR"/.[!.]* "$SERVER_DIR"/..?*; do
    [ -S "$f" ] && printf '%s\n' "${f##*/}"
  done
  return 0
}

# The labels that have a snapshot directory. Only directories: the base can also
# hold stray files, which are not labels.
snapshot_labels() {
  local d base
  base=$(snapshot_base)
  for d in "$base"/* "$base"/.[!.]* "$base"/..?*; do
    [ -d "$d" ] && printf '%s\n' "${d##*/}"
  done
  return 0
}

# Resolves the server to work on into TS_LABEL. -L names it; otherwise it is the
# one this pane is in, from $TMUX (socket,pid,session; the socket path can hold
# commas, so the fields are cut from the right).
#
# The orphan trap: if this pane's server was orphaned (its socket removed and a
# fresh server started on the same label), -L reaches that other server, and a
# bare command would silently work on the wrong one. $TMUX's pid is our real
# server's; display-message reports the pid the socket resolves to now. A
# mismatch means we are the orphan. An explicit -L is a deliberate target, so it
# is not checked.
resolve_target() {
  local rest socket envpid livepid
  if [ "$LABEL_SET" = 1 ]; then
    TS_LABEL=$LABEL
    return 0
  fi
  [ -n "${TMUX:-}" ] || die 'not inside a tmux server'
  rest=${TMUX%,*}
  envpid=${rest##*,}
  socket=${rest%,*}
  TS_LABEL=${socket##*/}
  livepid=$(ts_tmux display-message -p '#{pid}' 2>/dev/null)
  if [ "$livepid" != "$envpid" ]; then
    if [ -n "$livepid" ]; then livepid="pid $livepid"; else livepid=nothing; fi
    die "this pane belongs to an orphaned '$TS_LABEL' server (pid $envpid); the '$TS_LABEL' socket now points at $livepid. Run from a live pane, or target it explicitly with -L."
  fi
}

# ── launcher detection ───────────────────────────────────────────────────────
#
# A pane's foreground is often a `node <script>` wrapper, so the launcher is a
# descendant: the pane's whole process tree is walked, not one level of
# children, which misses it. A reader supplies three facts per process,
# <reader>_command, <reader>_children and <reader>_claude (see ── claude
# sessions ──), and only the reader is platform-specific. Args are dropped:
# restore re-runs the launcher bare.

# Picks the reader once per save: /proc where there is one, otherwise one ps for
# the whole machine. The probe is /proc itself, not the OS, since what the
# reader needs is those files and a Mac has none of them.
process_reader() {
  if [ -r "$PROC_ROOT/self/stat" ]; then
    READER='proc'
  else
    READER='ps'
    # One ps per save, however many panes. -ww so no command line is cut to a
    # width, which could drop a long launcher path's .mjs. A failing ps leaves
    # what it printed: launchers it missed are not detected.
    # TODO(claude): untested on macOS. On a Mac, check that
    #   ps -axo pid=,ppid=,command= -ww | awk '{ print length }' | sort -n | tail -1
    # shows uncut lines, and that a launcher with a long path is still detected.
    PS_TABLE=$(ps -ww -axo pid=,ppid=,command= 2>/dev/null)
  fi
}

# Linux: read /proc directly, and skip any process with a thread in state D.
# Reading a cmdline takes the target's mmap lock, so it blocks for as long as a
# thread stuck in the kernel holds that lock. ps reads every process's cmdline
# whenever its format includes a command-name field, whatever -p selects, so one
# stuck process anywhere blocks it, which is why Linux does not use ps. stat and
# children take no such lock, so a wedged pane costs its own launcher only.
# Every thread is checked, because /proc/<pid>/stat reports the main thread
# alone and the thread holding the lock can be any of them. Each stat is read
# with the shell's read, not a program per thread, since a Claude has dozens
# of threads. The whole file is read, because a comm can hold a newline; a
# last line with no newline is kept, and no newline is left at the end.
proc_stuck() { # <pid>
  local t stat line state
  for t in "$PROC_ROOT/$1"/task/*; do
    [ -r "$t/stat" ] || continue
    stat='' line=''
    while IFS= read -r line || [ -n "$line" ]; do
      stat=${stat:+$stat$NL}$line
    done 2>/dev/null < "$t/stat"
    # The second field is comm in parens and may itself hold spaces and parens,
    # so the state is read from after the last ')', never by splitting.
    state=${stat##*") "}
    state=${state%% *}
    [ "$state" = D ] && return 0
  done
  return 1
}

# The command on one line: a newline inside an argument becomes a space like
# the NULs between them, since walk_tree's callers read one process per line
# and take its first word as the pid.
proc_command() { # <pid>
  proc_stuck "$1" && return 0
  [ -r "$PROC_ROOT/$1/cmdline" ] || return 0
  tr '\000\n' '  ' < "$PROC_ROOT/$1/cmdline" 2>/dev/null | sed 's/^ *//; s/ *$//'
}

# Each thread's children file, as written: pids each followed by a space, no
# newline at the end, empty for a thread with none. Read with the shell's read
# for the reason given at proc_stuck; a line ended by a newline is printed
# with it, and the last, unended, line as it is.
proc_children() { # <pid>
  local f line
  for f in "$PROC_ROOT/$1"/task/*/children; do
    line=''
    while IFS= read -r line; do
      printf '%s\n' "$line"
    done 2>/dev/null < "$f"
    printf '%s' "$line"
  done
  return 0
}

# ps prints ppid before the command, and a command contains spaces, so the
# first two fields are cut off and the rest kept whole.
ps_command() { # <pid>
  printf '%s\n' "$PS_TABLE" | awk -v p="$1" '
    $1 == p { s = $0; sub(/^[ \t]*[0-9]+[ \t]+[0-9]+[ \t]*/, "", s); print s; exit }'
}

ps_children() { # <pid>
  printf '%s\n' "$PS_TABLE" | awk -v p="$1" '$2 == p { print $1 }'
}

# Each process in the tree under a pid, one per line as '<pid> <command>',
# breadth first. The command is empty for a process whose command could not
# be read.
walk_tree() { # <pid>
  local queue pid seen cmd
  queue=$1 seen=' '
  while :; do
    # shellcheck disable=SC2086 # the queue is pids, split on purpose
    set -- $queue
    [ "$#" -gt 0 ] || break
    pid=$1
    shift
    queue=$*
    case $pid in '' | *[!0-9]*) continue ;; esac
    # A pid cannot be its own ancestor, but never loop on a malformed tree.
    case $seen in *" $pid "*) continue ;; esac
    seen="$seen$pid "
    cmd=$("${READER}_command" "$pid")
    printf '%s %s\n' "$pid" "$cmd"
    queue="$queue $("${READER}_children" "$pid")"
  done
  return 0
}

# The allowlisted launcher in a pane's process tree, or nothing. In each
# command, the first word whose basename ends in .mjs is its script; the first
# script in LAUNCHERS wins.
detect_launcher() { # <pane pid>
  walk_tree "$1" | launcher_in
}

launcher_in() { # walk_tree output on stdin
  (
    set -f
    while IFS=' ' read -r _ cmd; do
      script=''
      for word in $cmd; do
        case ${word##*/} in *.mjs) script=${word##*/}; break ;; esac
      done
      [ -n "$script" ] || continue
      case " $LAUNCHERS " in *" $script "*) printf '%s' "$script"; exit 0 ;; esac
    done
  )
}

# ── claude sessions ──────────────────────────────────────────────────────────
#
# A pane running Claude Code is restored with `claude --resume <id>`, by the
# session's full id: several sessions often share a folder, so --continue
# would pick the wrong one. The id comes from Claude Code's own file,
# CLAUDE_SESSIONS/<pid>.json, which is undocumented and may change shape. It
# is one line of JSON with no trailing newline, rewritten in place when the
# session changes (/clear gives a new sessionId for the same pid), so it is
# read at every save. Files of exited processes stay behind, and pids are
# reused, so a file counts only when its procStart equals the start time
# (field 22) in /proc/<pid>/stat. Its tmux field names no server, and pane ids
# repeat across servers, so the pane is matched by process tree, never by it.
#
# Only an interactive Claude is a session: its file has "entrypoint":"cli". A
# `claude -p` run writes one too, with kind "interactive" but entrypoint
# "sdk-cli", so kind cannot tell them apart.
#
# A file that is missing, unreadable, stale, without the cli entrypoint, or
# without a UUID for sessionId gives no session; it never fails a save. Only
# `claude --resume <id>` is typed back. The argv is saved for display
# (claude_shown_args), since the options it was started with may be stale
# (/model overrides --model).

# The text as a lowercase UUID, which is how Claude Code writes ids, or fails
# when it is not one. Used before an id is saved and again before it is
# typed: the snapshot file is text anyone can edit, and what is typed into a
# pane is run. grep tests each line on its own, so text holding a newline is
# refused first; otherwise a valid first line would carry the rest through.
uuid_of() { # <text>
  case $1 in *"$NL"*) return 1 ;; esac
  printf '%s\n' "$1" | tr '[:upper:]' '[:lower:]' |
    grep -Ex '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
}

# The first value of "<key>" in a flat JSON file, when it is a string with no
# quote or backslash in it, or a bare number; otherwise nothing. Escaped
# quotes inside a string value cannot form '"key":', so a key named inside
# another value is not matched.
json_value() { # <key> <file>
  awk -v key="$1" '
    match($0, "\"" key "\"[ \t]*:[ \t]*(\"[^\"\\\\]*\"|[0-9]+)") {
      v = substr($0, RSTART, RLENGTH)
      sub(/^[^:]*:[ \t]*/, "", v)
      gsub(/"/, "", v)
      print v
      exit
    }' "$2" 2>/dev/null
}

# Field 22 of /proc/<pid>/stat, the process's start time in clock ticks since
# boot, which is what Claude Code writes as procStart. Read after the last
# ') ', as proc_stuck reads the state, so a comm holding spaces cannot shift
# it; the field after that is field 3. The file is read as proc_stuck reads
# one.
proc_start_time() { # <pid>
  local IFS stat line
  stat='' line=''
  while IFS= read -r line || [ -n "$line" ]; do
    stat=${stat:+$stat$NL}$line
  done 2>/dev/null < "$PROC_ROOT/$1/stat"
  IFS=' '
  set -f
  # shellcheck disable=SC2086 # split on spaces, on purpose
  set -- ${stat##*") "}
  set +f
  [ "$#" -ge 20 ] && printf '%s' "${20}"
  return 0
}

# '<US>' and each argument of a process, NUL-separated in cmdline, with any US
# or RS in an argument replaced by '_' as clean_format does. Nothing for a
# process proc_stuck skips.
proc_argv() { # <pid>
  local argv
  proc_stuck "$1" && return 0
  [ -r "$PROC_ROOT/$1/cmdline" ] || return 0
  # The NUL ending the last argument becomes a US, so $(...) has no newline to
  # take off the end; the US is taken off after.
  argv=$(tr '\036\037' '__' < "$PROC_ROOT/$1/cmdline" 2>/dev/null | tr '\000' '\037')
  [ -n "$argv" ] || return 0
  printf '%s%s' "$US" "${argv%"$US"}"
}

# 'claude <id>', then the argv fields, for an interactive Claude process whose
# session file is live; fails for any other process, claude -p included.
proc_claude() { # <pid>
  local file start id
  file=$CLAUDE_SESSIONS/$1.json
  [ -r "$file" ] || return 1
  start=$(proc_start_time "$1")
  [ -n "$start" ] && [ "$(json_value procStart "$file")" = "$start" ] || return 1
  [ "$(json_value entrypoint "$file")" = cli ] || return 1
  id=$(uuid_of "$(json_value sessionId "$file")") || return 1
  printf 'claude %s' "$id"
  proc_argv "$1"
}

# TODO(claude): undecided: no Claude session is saved on the Mac. It has no
# /proc, so there is no start time to tell a live session file from one left
# by an exited process whose pid was reused, and ps cannot give the argv with
# its arguments kept whole.
ps_claude() { # <pid>
  return 1
}

# The first interactive Claude process in a pane's tree, breadth first, as
# proc_claude prints it, or nothing. Breadth first so the Claude the pane is
# running wins over any started under it. A claude -p is not a session, and
# the walk goes on past it, so a pane whose script runs one saves none.
claude_in() { # walk_tree output on stdin
  local pid cmd
  while IFS=' ' read -r pid cmd; do
    "${READER}_claude" "$pid" && return 0
  done
  return 0
}

# A word as the shell would need it typed: bare when it holds only characters
# no shell treats specially, otherwise in single quotes.
shell_quote() { # <word>
  local rest out
  case $1 in
    '' | *[!A-Za-z0-9_./=:@%+,-]*) ;;
    *) printf '%s' "$1"; return 0 ;;
  esac
  rest=$1 out=''
  while :; do
    case $rest in *"'"*) ;; *) break ;; esac
    out="$out${rest%%"'"*}'\\''"
    rest=${rest#*"'"}
  done
  printf "'%s'" "$out$rest"
}

# The arguments a Claude session was started with, quoted for reading, without
# the program and without what picks the session: --continue, -c, --resume and
# -r (with the id after them, when the next argument is not an option),
# --resume=<id>, and --session-id with its id. Restore picks the session by id
# instead. Nothing when nothing is left.
claude_shown_args() { # <argv, separated by US>
  local IFS out
  IFS=$US
  set -f
  # shellcheck disable=SC2086 # split on US, on purpose
  set -- $1$US
  set +f
  unset IFS
  [ "$#" -gt 0 ] && shift
  out=''
  while [ "$#" -gt 0 ]; do
    case $1 in
      --continue | -c | --resume=* | --session-id=*) ;;
      --resume | -r)
        if [ "$#" -ge 2 ]; then
          case $2 in -*) ;; *) shift ;; esac
        fi
        ;;
      --session-id) [ "$#" -ge 2 ] && shift ;;
      *) out="$out $(shell_quote "$1")" ;;
    esac
    shift
  done
  printf '%s' "${out# }"
}

# ── save ─────────────────────────────────────────────────────────────────────

# Turns list-panes records into pane records, detecting each pane's launcher.
panes_from_rows() { # <list-panes records>
  each_record "$1" pane_from_row
}

pane_from_row() { # <list-panes record>, for panes_from_rows
  local IFS tree program
  IFS=$US
  set -f
  # shellcheck disable=SC2086 # split on US, on purpose
  set -- $1
  set +f
  unset IFS
  [ -n "${2-}" ] || return 0
  # Fields 1-7 as in PANE_FORMAT, then the pid. A launcher and a Claude session
  # are exclusive, and the launcher wins. program may hold US (the argv
  # fields after 'claude <id>'), which us_record keeps as separators.
  tree=$(walk_tree "${8-}")
  program=$(printf '%s\n' "$tree" | launcher_in)
  [ -n "$program" ] || program=$(printf '%s\n' "$tree" | claude_in)
  us_record "${1-}" "$2" "${3-}" "${4-}" "${5-}" "${6-}" "${7-}" "$program"
}

# A readable tree of what was captured: session, window, panes, each pane with
# its process and cwd.
summarize() { # <sorted pane records>
  local windows ws wi wn wc prev started
  windows=$(snapshot_windows "$1")
  started=0 prev=''
  while IFS=$US read -r ws wi wn wc; do
    [ -n "$wi" ] || continue
    if [ "$started" = 0 ] || [ "$ws" != "$prev" ]; then
      started=1 prev=$ws
      printf '%s\n' "$(show_name "$ws")"
    fi
    printf '  %s  %s  (%s)\n' "$wi" "$wn" "$(plural "$wc" pane)"
    each_record "$(window_panes "$1" "$ws" "$wi")" summarize_pane
  done <<EOF
$windows
EOF
}

summarize_pane() { # <record>, for summarize
  parse_pane "$1" || return 0
  if [ -n "$P_LAUNCHER" ]; then
    printf '       %s  %-15s %s  (launcher: %s)\n' "$P_PIDX" "$P_CMD" "$P_PATH" "$P_LAUNCHER"
  elif [ -n "$P_CLAUDE_ID" ]; then
    printf '       %s  %-15s %s  (claude session: %s)\n' "$P_PIDX" "$P_CMD" "$P_PATH" "$P_CLAUDE_ID"
    describe_claude_args '          '
  else
    printf '       %s  %-15s %s\n' "$P_PIDX" "$P_CMD" "$P_PATH"
  fi
  return 0
}

# Records a failed save on the server it was for, where the status bar shows it
# and `tmux show -sv @snapshot-error` prints it. A server option (-s), not a
# global session option (-g).
save_failed() { # <message>
  note "save failed: $1"
  ts_tmux set-option -s @snapshot-error "$1" 2>/dev/null
  return 1
}

save_server() {
  local raw panes
  # A stale socket (file present, server dead) makes list-panes fail; a live
  # server always has a pane, so no output means no server.
  raw=$(ts_tmux list-panes -a -F "$PANE_FORMAT" 2>/dev/null)
  if [ -z "$raw" ]; then
    note "no server running on '$TS_LABEL', nothing to save"
    return 0
  fi

  has_separator "$raw" || { save_failed "$(separator_error)"; return 1; }
  records_complete "$raw" || { save_failed "tmux's pane listing ended inside a pane record"; return 1; }

  # A lone pane in a server that has never saved is an empty server just
  # started, or a new server after a crash. Saving it would overwrite the last
  # good snapshot with nothing worth restoring. Not a failure: @snapshot-error is
  # left as it is. Once a server has saved, a lone pane is the layout the user
  # chose and is saved like any other; holding it stopped autosave until a
  # second pane opened, and the status bar then showed a false SNAPSHOT STALE.
  # The status bar's staleness gate mirrors this predicate.
  if [ "$(count_records "$raw")" -eq 1 ] &&
    [ -z "$(ts_tmux display-message -p '#{@snapshot-last-save}' 2>/dev/null)" ]; then
    note "server '$TS_LABEL' has a single pane and has never saved (fresh/empty), not saving"
    return 0
  fi

  note "saving server '$TS_LABEL'"
  process_reader
  panes=$(panes_from_rows "$raw" | sort_panes)
  snapshot_write "$TS_LABEL" "$(date '+%Y-%m-%d %H:%M')" "$panes" || { save_failed "$SAVE_ERROR"; return 1; }
  ts_tmux set-option -su @snapshot-error 2>/dev/null
  summarize "$panes"
  note "wrote $(count_records "$panes") panes to $SNAP_FILE"
  # The epoch of this save, kept as a server option so it survives the scheduler
  # being stopped and restarted. The sweep's throttle reads it to decide whether
  # a server is due, and the status bar reads it to show staleness. Set last, and
  # only on a save that actually wrote, so an unset value means "never saved".
  ts_tmux set-option -s @snapshot-last-save "$(date +%s)" 2>/dev/null
}

cmd_save() {
  local servers label failed
  if [ "$ALL" = 1 ]; then
    [ "$LABEL_SET" = 1 ] && die 'cannot combine -a with -L'
    servers=$(server_labels)
    [ -n "$servers" ] || die 'no tmux servers found'
    failed=0
    # TODO(claude): undecided: whether one server's failed save stops -a. For
    # now the others are still saved and the command exits 1 at the end.
    while IFS= read -r label; do
      [ -n "$label" ] || continue
      TS_LABEL=$label
      save_server || failed=1
    done <<EOF
$servers
EOF
    return "$failed"
  fi
  resolve_target
  save_server
}

# ── sweep ──────────────────────────────────────────────────────────────────────
#
# The sweep is what the OS scheduler runs, every INTERVAL. It is stateless: it
# looks at the live servers and the record each carries, decides which are due,
# and saves them. Nothing persists between runs but the @snapshot-last-save each
# save writes, so a run that dies costs one tick and the next run self-heals.
# The scheduler (home/wsl/.config/systemd/user, home/macos LaunchAgent) is what
# respawns it; the sweep carries no supervision of its own.
#
# INTERVAL and GRACE are the sweep command's (.local/bin/tmux-snapshot-sweep),
# passed in, so that command is their single source of truth.

# Whether a server is due to be saved, from epoch seconds alone. Pure, so the
# gate is tested without a clock.
#   first-save hold: a server younger than INTERVAL has nothing worth saving yet.
#   throttle: a save newer than INTERVAL - GRACE means not due. The grace absorbs
#     a save's duration and the timer's jitter, so a tick one interval after the
#     last save still saves (now - last is a hair under INTERVAL, not over it);
#     without it the cadence would halve. An unset or unreadable last-save is due.
sweep_should_save() { # <now> <start_time> <last_save> <interval> <grace>
  local now start last interval grace
  now=$1 start=$2 last=$3 interval=$4 grace=$5
  [ "$((now - start))" -ge "$interval" ] || return 1
  case $last in
    '' | *[!0-9]*) return 0 ;;
  esac
  [ "$((now - last))" -ge "$((interval - grace))" ]
}

# Reads one server's start_time and @snapshot-last-save in a single call, and
# saves it when both gates pass. A dead or stale socket makes tmux exit non-zero
# (it says "no server running" and starts nothing), so it is skipped. Both
# values are integers, so they are read space-separated, away from US and the
# 3.5 escaping has_separator guards against.
sweep_server() { # <label> <now> <interval> <grace>
  local now interval grace out start last
  TS_LABEL=$1 now=$2 interval=$3 grace=$4
  out=$(ts_tmux display-message -p '#{start_time} #{@snapshot-last-save}' 2>/dev/null) || return 0
  start=${out%% *}
  last=${out#* }
  # A non-numeric start_time means tmux answered something unexpected; leave the
  # server alone rather than treat garbage as an age.
  # TODO(claude): undecided: how a non-numeric start_time is treated. Skipped for
  # now (a non-numeric last-save counts as never-saved, which sweep_should_save
  # already treats as due).
  case $start in '' | *[!0-9]*) return 0 ;; esac
  sweep_should_save "$now" "$start" "$last" "$interval" "$grace" || return 0
  save_server >/dev/null 2>&1 || true
}

# Runs a function in the background and kills it after <seconds>, so one wedged
# server cannot stall the sweep. timeout(1) is not on stock macOS, so this is the
# POSIX stand-in: a backgrounded job and a sleeper that kills it. Functions (and
# the faked tmux in tests) survive the subshell; a child process would not.
sweep_watchdog() { # <seconds> <function> [args...]
  local secs pid killer
  secs=$1
  shift
  "$@" &
  pid=$!
  ( sleep "$secs"; kill "$pid" 2>/dev/null ) &
  killer=$!
  wait "$pid" 2>/dev/null
  kill "$killer" 2>/dev/null
  wait "$killer" 2>/dev/null
  return 0
}

tmux_snapshot_sweep() { # <interval> <grace> <save timeout>
  local interval grace timeout label
  interval=$1 grace=$2 timeout=$3
  # TODO(claude): undecided: whether the watchdog wraps the whole per-server step
  # (read, gates, save) or only the save. The whole step for now: an alive but
  # wedged server hangs the display-message read first, and that would stall the
  # sweep as surely as a wedged save. #71 names only the save.
  server_labels | while IFS= read -r label; do
    [ -n "$label" ] || continue
    # now is read per server, not once before the loop: a run of wedged servers
    # spends a watchdog timeout each, and a stale now would eat the throttle's
    # grace and skip a later server sitting at the one-interval boundary.
    sweep_watchdog "$timeout" sweep_server "$label" "$(date +%s)" "$interval" "$grace"
  done
}

# ── restore ──────────────────────────────────────────────────────────────────
#
# PLAN is one step per line, fields separated by US, the first naming the step:
#
#   create-session  name
#   create-window   session name, window index, window name, pane count
#   skip-window     session name, window index
#
# Sessions first, then the windows to create, then the windows that exist. A
# session in the snapshot that exists on the server is not created; a window
# whose session exists and has that index is skipped.
#
# A window that exists is not rebuilt, but each of its saved panes with a
# Claude session gets one more step, placed after its skip-window by
# plan_claude_panes, so a Claude that died while tmux survived is resumed in
# place (resume_in_pane, which checks the pane again before acting). Each
# starts session name, window index, pane index:
#
#   resume-pane     ..., saved id, live pane id
#   ok-pane         ..., saved id
#   differs-pane    ..., saved id, running id
#   skip-pane       ..., why
#
# The status view plans only the windows, so its restore column does not
# count these.

plan_restore() { # <sorted pane records> <live sessions> <live windows>
  local windows ws wi wn wc prev started sid sessions creates skips
  windows=$(snapshot_windows "$1")
  started=0 prev='' sid='' sessions='' creates='' skips=''
  while IFS=$US read -r ws wi wn wc; do
    [ -n "$wi" ] || continue
    # The first window starts a session whatever its name, "" included.
    if [ "$started" = 0 ] || [ "$ws" != "$prev" ]; then
      started=1 prev=$ws
      sid=$(session_id_of "$ws" "$2") || sessions=$sessions$(us_line create-session "$ws")$NL
    fi
    if [ -n "$sid" ] && window_exists "$sid" "$wi" "$3"; then
      skips=$skips$(us_line skip-window "$ws" "$wi")$NL
    else
      creates=$creates$(us_line create-window "$ws" "$wi" "$wn" "$wc")$NL
    fi
  done <<EOF
$windows
EOF
  PLAN=$sessions$creates$skips
}

# Fails, saying why, when tmux's listings cannot be read. It returns rather
# than dies because the status view calls it inside $(...).
plan_for_server() { # <sorted pane records>
  local sessions windows
  sessions=$(live_sessions)
  windows=$(live_windows)
  if ! { has_separator "$sessions" && has_separator "$windows"; }; then
    note "$(separator_error)"
    return 1
  fi
  plan_restore "$1" "$sessions" "$windows"
}

# One line per live pane: session id, window index, pane index, pane id, pane
# pid, whether it is in a mode (1 for copy mode), foreground command (cleaned,
# as it is free text, and last so a reader's final variable takes it whole).
live_panes() {
  ts_tmux list-panes -a -F "#{session_id}$US#{window_index}$US#{pane_index}$US#{pane_id}$US#{pane_pid}$US#{pane_in_mode}$US$(clean_format pane_current_command)" 2>/dev/null
}

# The shells a pane can be idle at. A pane is idle when tmux reports one of
# these as its foreground command and the pane's own process has no
# children. The name is needed as well as the children: a pane started on a
# program (vim, say) has no children either.
IDLE_SHELLS='sh bash zsh dash fish ksh ash'

# The pid of a live, interactive Claude anywhere on the machine whose session
# is <id>, found through the session files; fails when there is none.
claude_running_pid() { # <id>
  local f pid found
  for f in "$CLAUDE_SESSIONS"/*.json; do
    [ -f "$f" ] || continue
    pid=${f##*/}
    pid=${pid%.json}
    case $pid in '' | *[!0-9]*) continue ;; esac
    found=$("${READER}_claude" "$pid") || continue
    found=${found#claude }
    [ "${found%%"$US"*}" = "$1" ] && { printf '%s' "$pid"; return 0; }
  done
  return 1
}

# Why a live pane cannot take a resume, or nothing when it is idle at a shell.
# Read at plan time and again just before acting, since the pane can change
# in between. A pane in copy mode does not pass keys to its shell.
pane_not_idle() { # <pane pid> <in mode> <foreground command>
  [ "$2" = 1 ] && { printf 'the pane is in copy mode'; return 0; }
  case " $IDLE_SHELLS " in
    *" $3 "*) ;;
    *) printf 'the pane is busy: not at a shell'; return 0 ;;
  esac
  [ -n "$("${READER}_children" "$1")" ] && printf 'the pane is busy: its shell is running something'
  return 0
}

# The step for one saved pane of a window that exists, for plan_claude_panes,
# which sets sid, ws, wi and live. A pane without a Claude session gets none,
# so a launcher in an existing window is left alone.
plan_claude_pane() { # <record>
  local id lsid lwi lpi lpane lpid lmode lcmd running other why
  parse_pane "$1" || return 0
  [ -n "$P_CLAUDE_ID" ] || return 0
  if ! id=$(uuid_of "$P_CLAUDE_ID"); then
    us_line skip-pane "$ws" "$wi" "$P_PIDX" 'the saved session id is not a UUID'
    return 0
  fi
  lpane=''
  while IFS=$US read -r lsid lwi lpi lpane lpid lmode lcmd; do
    [ "$lsid" = "$sid" ] && [ "$lwi" = "$wi" ] && [ "$lpi" = "$P_PIDX" ] && break
    lpane=''
  done <<EOF
$live
EOF
  if [ -z "$lpane" ]; then
    us_line skip-pane "$ws" "$wi" "$P_PIDX" 'no such pane on the server'
    return 0
  fi
  running=$(walk_tree "$lpid" | claude_in)
  if [ -n "$running" ]; then
    running=${running#claude }
    running=${running%%"$US"*}
    if [ "$running" = "$id" ]; then
      us_line ok-pane "$ws" "$wi" "$P_PIDX" "$id"
    else
      us_line differs-pane "$ws" "$wi" "$P_PIDX" "$id" "$running"
    fi
    return 0
  fi
  why=$(pane_not_idle "$lpid" "$lmode" "$lcmd")
  if [ -n "$why" ]; then
    us_line skip-pane "$ws" "$wi" "$P_PIDX" "$why"
    return 0
  fi
  if other=$(claude_running_pid "$id"); then
    us_line skip-pane "$ws" "$wi" "$P_PIDX" "already running elsewhere (pid $other)"
    return 0
  fi
  us_line resume-pane "$ws" "$wi" "$P_PIDX" "$id" "$lpane"
}

# Puts each existing window's pane steps after its skip-window in PLAN (see
# the top of this section). It reads the live panes and their process trees,
# so only a restore calls it, after plan_for_server.
plan_claude_panes() { # <sorted pane records>
  local live sessions plan line action ws wi rest sid
  live=$(live_panes)
  sessions=$(live_sessions)
  has_separator "$live" || { note "$(separator_error)"; return 1; }
  process_reader
  plan=''
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    plan=$plan$line$NL
    IFS=$US read -r action ws wi rest <<EOF
$line
EOF
    [ "$action" = skip-window ] || continue
    sid=$(session_id_of "$ws" "$sessions") || continue
    rest=$(each_record "$(window_panes "$1" "$ws" "$wi")" plan_claude_pane)
    [ -n "$rest" ] && plan=$plan$rest$NL
  done <<EOF
$PLAN
EOF
  PLAN=$plan
}

plan_count() { # <step name>
  local action rest n
  n=0
  while IFS=$US read -r action rest; do
    [ "$action" = "$1" ] && n=$((n + 1))
  done <<EOF
$PLAN
EOF
  printf '%s' "$n"
}

describe_pane() { # <record>, for describe_plan
  local program id
  parse_pane "$1" || return 0
  program=$P_LAUNCHER id=''
  if [ -n "$P_CLAUDE_ID" ] && id=$(uuid_of "$P_CLAUDE_ID"); then
    program="claude --resume $id"
  fi
  if [ -e "$P_PATH" ]; then
    printf '    pane %s: cwd=%s\n' "$P_PIDX" "$P_PATH"
  else
    printf '    pane %s: cwd=%s%s (missing, opens in ~)%s\n' "$P_PIDX" "$P_PATH" "$DIM" "$RESET"
  fi
  if [ -n "$P_CLAUDE_ID" ] && [ -z "$id" ]; then
    printf '      %sskip claude: the saved session id is not a UUID%s\n' "$DIM" "$RESET"
  elif [ -z "$program" ]; then
    :
  elif [ -e "$P_PATH" ]; then
    printf '      %srun:%s %s%s%s\n' "$DIM" "$RESET" "$BOLD" "$program" "$RESET"
  else
    printf '      %sskip %s: dir missing%s\n' "$DIM" "$program" "$RESET"
  fi
  describe_claude_args '      '
  return 0
}

# The arguments the pane's Claude session was started with, when any are left
# to show; for describe_pane and the restore.
describe_claude_args() { # <indent>
  local shown
  [ -n "$P_CLAUDE_ID" ] || return 0
  shown=$(claude_shown_args "$P_CLAUDE_ARGV")
  [ -n "$shown" ] || return 0
  printf '%s%sstarted with, not passed again:%s %s\n' "$1" "$DIM" "$RESET" "$shown"
}

# The record of one saved pane, without its RS, as parse_pane takes it; or
# nothing.
pane_record() { # <sorted pane records> <session> <window index> <pane index>
  each_record "$(window_panes "$1" "$2" "$3")" pane_of_index "$4"
}

pane_of_index() { # <record> <pane index>, for pane_record
  parse_pane "$1" || return 0
  [ "$P_PIDX" = "$2" ] && printf '%s' "$1"
  return 0
}

# What a pane step other than resume-pane says, for the dry run and the
# restore alike. A session that differs is marked so it stands out.
pane_step_text() { # <action> <saved id> <detail>
  case $1 in
    ok-pane) printf 'ok: claude session %s already running' "$2" ;;
    differs-pane) printf '%sDIFFERS: saved claude session %s, running %s%s' "$BOLD" "$2" "$3" "$RESET" ;;
    skip-pane) printf '%sskip claude: %s%s' "$DIM" "$2" "$RESET" ;;
  esac
}

# The pane steps' counts for the summary line, or nothing when there are none.
# The dry run counts the plan. After --apply, RESUMED and RESUME_SKIPPED are
# what execute_plan did with the resume-pane steps, since one can be skipped
# when it comes to act (cwd gone, pane changed, tmux refusing).
pane_summary() { # [applied]
  local r o d k
  r=$(plan_count resume-pane) o=$(plan_count ok-pane) d=$(plan_count differs-pane) k=$(plan_count skip-pane)
  [ "$((r + o + d + k))" -gt 0 ] || return 0
  if [ "${1:-}" = applied ]; then
    printf '; claude panes in existing windows: %s resumed, %s ok, %s differ, %s skipped' \
      "$RESUMED" "$o" "$d" "$((k + RESUME_SKIPPED))"
  else
    printf '; claude panes in existing windows: %s to resume, %s ok, %s differ, %s skipped' "$r" "$o" "$d" "$k"
  fi
}

describe_plan() { # <sorted pane records>
  local action a b c d e
  while IFS=$US read -r action a b c d e; do
    case $action in
      create-session)
        printf 'create session: %s\n' "$(show_name "$a")" ;;
      create-window)
        printf 'create window: %s%s:%s%s "%s" (%s)\n' "$BOLD" "$(show_name "$a")" "$b" "$RESET" "$c" "$(plural "$d" pane)"
        each_record "$(window_panes "$1" "$a" "$b")" describe_pane
        ;;
      skip-window)
        printf '%sskip window: %s:%s (exists)%s\n' "$DIM" "$(show_name "$a")" "$b" "$RESET" ;;
      resume-pane)
        parse_pane "$(pane_record "$1" "$a" "$b" "$c")"
        if [ -e "$P_PATH" ]; then
          printf '    pane %s: %sresume:%s %sclaude --resume %s%s\n' "$c" "$DIM" "$RESET" "$BOLD" "$d" "$RESET"
        else
          printf '    pane %s: %sskip claude --resume %s: dir missing%s\n' "$c" "$DIM" "$d" "$RESET"
        fi
        describe_claude_args '      '
        ;;
      ok-pane | differs-pane | skip-pane)
        printf '    pane %s: %s\n' "$c" "$(pane_step_text "$action" "$d" "$e")" ;;
    esac
  done <<EOF
$PLAN
EOF
}

# Runs a tmux command and ends the restore when it fails. tmux's own message
# has already gone to stderr.
must() {
  ts_tmux "$@" && return 0
  die "restore stopped: tmux $1 failed"
}

# One pane of a window being created, for execute_plan, whose sid, wid, pane,
# first and launches it reads and sets. A launch is a record of the pane id,
# the cwd, what to type, and for a Claude session the lines to print once it
# is typed or skipped.
build_pane() { # <record>
  local id
  parse_pane "$1" || return 0
  if [ "$first" = 1 ]; then
    out=$(ts_tmux new-window -t "$sid:$b" -n "$c" -c "$P_PATH" -P -F "#{window_id}$US#{pane_id}") ||
      die "restore stopped: cannot create window $(show_name "$a"):$b"
    wid=${out%%"$US"*}
    pane=${out#*"$US"}
    first=0
  else
    pane=$(ts_tmux split-window -f -t "$wid" -c "$P_PATH" -P -F '#{pane_id}') ||
      die "restore stopped: cannot add pane $P_PIDX to window $(show_name "$a"):$b"
  fi
  must select-layout -t "$wid" "$P_LAYOUT"
  if [ -n "$P_LAUNCHER" ]; then
    launches="$launches$(us_record "$pane" "$P_PATH" "$P_LAUNCHER" '')$NL"
  elif [ -n "$P_CLAUDE_ID" ]; then
    if id=$(uuid_of "$P_CLAUDE_ID"); then
      launches="$launches$(us_record "$pane" "$P_PATH" "claude --resume $id" \
        "pane $(show_name "$a"):$b.$P_PIDX$US$(describe_claude_args '  ')")$NL"
    else
      printf 'pane %s:%s.%s: skip claude: the saved session id is not a UUID\n' "$(show_name "$a")" "$b" "$P_PIDX"
    fi
  fi
  return 0
}

# Only where the saved cwd still exists: a missing one put the pane in HOME,
# and starting the launcher there is worse than leaving a plain shell.
run_launcher() { # <pane id <US> cwd <US> text <US> where <US> started with>
  local IFS pane path text where shown
  IFS=$US
  set -f
  # shellcheck disable=SC2086 # split on US, on purpose
  set -- $1$US
  set +f
  unset IFS
  pane=$1 path=$2 text=$3 where=${4-} shown=${5-}
  if [ ! -e "$path" ]; then
    [ -n "$where" ] && printf '%s: skip %s: dir missing\n' "$where" "$text"
    [ -n "$shown" ] && printf '%s\n' "$shown"
    return 0
  fi
  must send-keys -t "$pane" -l "$text"
  must send-keys -t "$pane" Enter
  [ -n "$where" ] && printf '%s: ran %s\n' "$where" "$text"
  [ -n "$shown" ] && printf '%s\n' "$shown"
  return 0
}

execute_plan() { # <sorted pane records>
  local live action a b c d e out sid park parks wid pane first launches resumes
  live=$(live_sessions)
  parks='' launches='' resumes='' RESUMED=0 RESUME_SKIPPED=0

  # Every target below is an id. '=' followed by an empty session name is
  # tmux's mouse target, and a name may hold ':' or '.'.
  while IFS=$US read -r action a b c d e; do
    case $action in
      create-session)
        # Created detached. The window new-session spawns is parked out of the
        # way of the saved indexes, and killed once the session has its real
        # windows: killing it sooner would take the session with it and fire
        # session-closed.
        out=$(ts_tmux new-session -d -s "$a" -x 270 -y 85 -P -F "#{session_id}$US#{window_id}") ||
          die "restore stopped: cannot create session $(show_name "$a")"
        sid=${out%%"$US"*}
        park=${out#*"$US"}
        must move-window -s "$park" -t "$sid:$PARK"
        live="$live$NL$sid$US$a"
        parks="$parks $park"
        ;;
      create-window)
        sid=$(session_id_of "$a" "$live") || die "restore stopped: no session $(show_name "$a") for window $b"
        first=1
        # The first pane comes from new-window, the rest from split-window, and
        # the saved layout is re-applied after every one. Applying it once at
        # the end cannot work: each unguided split halves the room the panes
        # already have, so they shrink until a split has nowhere to go.
        # Re-applying spreads what exists over the whole window each time; tmux
        # drops the cells it has no pane for yet, and only refuses the reverse.
        #
        # -f splits the whole window. Without it tmux splits the active pane,
        # which the re-applied layout can have put in a one-row cell, and a
        # one-row pane cannot be split. -f also always adds the new pane last,
        # so pane N is created with saved pane N's cwd. Panes are created even
        # when their cwd is gone (tmux falls back to HOME), so the pane count
        # matches the layout.
        each_record "$(window_panes "$1" "$a" "$b")" build_pane
        ;;
      resume-pane)
        parse_pane "$(pane_record "$1" "$a" "$b" "$c")"
        resumes="$resumes$(us_record "$e" "$P_PATH" "$d" \
          "pane $(show_name "$a"):$b.$c$US$(describe_claude_args '  ')")$NL"
        ;;
      ok-pane | differs-pane | skip-pane)
        printf 'pane %s:%s.%s: %s\n' "$(show_name "$a")" "$b" "$c" "$(pane_step_text "$action" "$d" "$e")" ;;
    esac
  done <<EOF
$PLAN
EOF

  # The parks go first, so nothing after them, which may fail, can leave one
  # behind.
  for park in $parks; do
    ts_tmux kill-window -t "$park" 2>/dev/null
  done

  # Launchers and Claude sessions start once the layout is built. Records,
  # since a cwd can hold a newline.
  each_record "$launches" run_launcher
  if [ -n "$resumes" ]; then
    process_reader
    live=$(live_panes)
    each_record "$resumes" resume_in_pane
  fi
  return 0
}

# Replaces a pane's process with what tmux runs in a new window, in <cwd>:
# the session's default-command through default-shell -c when it is set,
# otherwise default-shell as a login shell. respawn-pane given no command
# re-runs the pane's own start command, which can be anything the pane was
# opened with (a Claude, say), so the shell is always named. tmux marks a new
# window's login shell with a leading '-' in argv0, which respawn-pane cannot
# set; -l asks every shell in IDLE_SHELLS for the same. The formats read the
# options as the pane's session sees them, its own value or the global one.
respawn_shell() { # <pane id> <cwd>
  local opts shell command
  opts=$(ts_tmux display-message -p -t "$1" "#{default-shell}$US#{default-command}") || return 1
  shell=${opts%%"$US"*} command=${opts#*"$US"}
  [ -n "$shell" ] || return 1
  if [ -n "$command" ]; then
    ts_tmux respawn-pane -k -t "$1" -c "$2" "$shell" -c "$command"
  else
    ts_tmux respawn-pane -k -t "$1" -c "$2" "$shell" -l
  fi
}

# A resume-pane step, carried out: the pane is checked again, its shell is
# replaced by a fresh one in the saved cwd (respawn_shell), and
# `claude --resume <id>` is typed into that. The old shell may have a
# half-typed line, a read waiting, or a vi mode on; a fresh shell's prompt is
# known to be empty. Claude is typed, not passed to respawn-pane, so it runs
# as the interactive shell's child: under a non-interactive parent there is
# no job control, and Ctrl-Z wedges the pane. Any failure skips this pane,
# saying why, and the restore goes on. The record is pane id, cwd, session
# id, where (for messages), and the started-with line.
resume_in_pane() { # <record>, for execute_plan, which sets live
  local IFS pane path id where shown lsid lwi lpi lpane lpid lmode lcmd why
  IFS=$US
  set -f
  # shellcheck disable=SC2086 # split on US, on purpose
  set -- $1$US
  set +f
  unset IFS
  pane=$1 path=$2 id=$3 where=$4 shown=${5-}
  if [ ! -e "$path" ]; then
    why='dir missing'
  else
    lpane=''
    while IFS=$US read -r lsid lwi lpi lpane lpid lmode lcmd; do
      [ "$lpane" = "$pane" ] && break
      lpane=''
    done <<EOF
$live
EOF
    if [ -z "$lpane" ]; then
      why='the pane is gone'
    else
      why=$(pane_not_idle "$lpid" "$lmode" "$lcmd")
    fi
  fi
  if [ -z "$why" ] && ! respawn_shell "$pane" "$path"; then
    why='tmux could not respawn the pane'
  fi
  if [ -z "$why" ] && ! { ts_tmux send-keys -t "$pane" -l "claude --resume $id" && ts_tmux send-keys -t "$pane" Enter; }; then
    why='tmux could not type into the pane'
  fi
  if [ -n "$why" ]; then
    printf '%s: skip claude --resume %s: %s\n' "$where" "$id" "$why"
    RESUME_SKIPPED=$((RESUME_SKIPPED + 1))
  else
    printf '%s: ran claude --resume %s\n' "$where" "$id"
    RESUMED=$((RESUMED + 1))
  fi
  [ -n "$shown" ] && printf '%s\n' "$shown"
  return 0
}

cmd_restore() {
  local file panes
  [ "$ALL" = 1 ] && die '-a is not supported for restore (single server only)'
  resolve_target
  note "restoring server '$TS_LABEL'"
  file=$(snapshot_find "$TS_LABEL") || die "no snapshot for '$TS_LABEL' in $(snapshot_dir "$TS_LABEL")"
  panes=$(snapshot_panes "$file")
  plan_for_server "$panes" || exit 1
  plan_claude_panes "$panes" || exit 1

  if [ "$APPLY" != 1 ]; then
    printf 'DRY RUN: no changes will be made (pass --apply to commit)\n'
    describe_plan "$panes"
    note "would create $(plan_count create-session) session(s), $(plan_count create-window) window(s); skip $(plan_count skip-window) existing$(pane_summary)"
    return 0
  fi

  execute_plan "$panes"
  note "restore complete from $file: created $(plan_count create-window) window(s), skipped $(plan_count skip-window)$(pane_summary applied)"
}

# ── status ───────────────────────────────────────────────────────────────────
#
# The bare command answers "what can I restore, and would it do anything?". The
# rows are the union of the labels holding a snapshot and the servers running
# now: a running server with no snapshot is one nothing is protecting, and a
# snapshot with no server is one waiting to be restored. The restore column
# comes from plan_restore, so it cannot promise work restore would not do.

MONTHS='Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'

# The save time as precisely as helps: the clock for today, the date for
# anything older, the year once it is not this one. Takes 'YYYY-MM-DD HH:MM'.
when() { # <saved> [today as YYYY-MM-DD]
  local d t y m day today
  case $1 in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' '[0-9][0-9]:[0-9][0-9]) ;;
    *) printf '?'; return 0 ;;
  esac
  today=${2:-$(date +%Y-%m-%d)}
  d=${1%% *} t=${1#* }
  [ "$d" = "$today" ] && { printf 'today %s' "$t"; return 0; }
  y=${d%%-*}
  m=${d#*-} m=${m%-*}
  day=${d##*-} day=${day#0}
  case $m in 0[1-9] | 1[0-2]) ;; *) printf '?'; return 0 ;; esac
  # shellcheck disable=SC2086 # the month names, split on purpose
  set -- $MONTHS
  shift $((${m#0} - 1))
  if [ "$y" = "${today%%-*}" ]; then
    printf '%s %s %s' "$day" "$1" "$t"
  else
    printf '%s %s %s' "$day" "$1" "$y"
  fi
}

# One US-separated row per label: label, saved, sessions, windows, panes,
# server, restore.
status_rows() {
  local label labels running file panes windows saved todo n
  labels=$( { snapshot_labels; server_labels; } | LC_ALL=C sort -u)
  while IFS= read -r label; do
    [ -n "$label" ] || continue
    TS_LABEL=$label
    running=-
    server_running "$label" && running=running
    if ! file=$(snapshot_find "$label"); then
      # Neither a snapshot nor a server is a leftover directory, not a row.
      [ "$running" = running ] && us_line "$label" - - - - running 'no snapshot'
      continue
    fi
    panes=$(snapshot_panes "$file")
    windows=$(snapshot_windows "$panes")
    if [ "$running" = running ]; then
      plan_for_server "$panes" || return 1
    else
      plan_restore "$panes" '' ''
    fi
    todo=''
    n=$(plan_count create-session)
    [ "$n" -gt 0 ] && todo=$(plural "$n" session)
    n=$(plan_count create-window)
    [ "$n" -gt 0 ] && todo="${todo:+$todo, }$(plural "$n" window)"
    saved=$(when "$(snapshot_saved "$file")")
    us_line "$label" "$saved" "$(count_sessions "$windows")" "$(count_lines "$windows")" \
      "$(count_records "$panes")" "$running" "${todo:-up to date}"
  done <<EOF
$labels
EOF
}

# Columns sized to their contents, counts right-aligned so they read as numbers.
# The header is dimmed after padding, since escape codes are not printed width.
render_table() { # <rows>
  { us_line label saved sessions windows panes server restore; printf '%s\n' "$1"; } |
    awk -F "$US" -v dim="$DIM" -v reset="$RESET" '
      {
        for (i = 1; i <= NF; i++) { cell[NR, i] = $i; if (length($i) > w[i]) w[i] = length($i) }
        if (NF > nf) nf = NF
        n = NR
      }
      END {
        for (r = 1; r <= n; r++) {
          line = ""
          for (i = 1; i <= nf; i++) {
            c = cell[r, i]
            pad = ""
            for (k = length(c); k < w[i]; k++) pad = pad " "
            if (i >= 3 && i <= 5) c = pad c; else c = c pad
            line = line (i > 1 ? "  " : "") c
          }
          sub(/ +$/, "", line)
          if (r == 1) line = dim line reset
          print line
        }
      }'
}

usage_lines() {
  printf '%s\n' \
    'usage: tmux-snapshot [-L label | -a] save' \
    '       tmux-snapshot [-L label] restore [--apply]' \
    '       tmux-snapshot restore-server <label> [--apply]'
}

cmd_status() {
  local rows
  # A failed row is said on stderr; nothing is printed as if it were the
  # whole picture.
  rows=$(status_rows) || return 1
  if [ -n "$rows" ]; then
    render_table "$rows"
    printf '\n'
  else
    printf 'no snapshots, no servers running\n\n'
  fi
  usage_lines
}

# ── entry ────────────────────────────────────────────────────────────────────

tmux_snapshot_main() { # <status|save|restore|restore-server> [label]
  case $1 in
    status) cmd_status ;;
    save) cmd_save ;;
    restore) cmd_restore ;;
    restore-server)
      # The label as a positional, for running from outside the target server:
      # the save, kill, restore cycle cannot be driven from inside the server
      # it kills.
      [ "$#" -ge 2 ] || die 'restore-server requires a label (e.g. restore-server weaver)'
      [ "$ALL" = 1 ] && die '-a is not supported for restore-server (single server only)'
      LABEL=$2 LABEL_SET=1
      cmd_restore
      ;;
    *) return 2 ;;
  esac
}
