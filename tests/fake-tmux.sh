# Sourced by snapshot-setup.sh, after harness.sh.
#
# A live server described as tables, and the listings tmux would print for
# it. The listing renders whatever -F format it is asked for, the way tmux does,
# so a case cannot pass by answering the one format the library happens to use:
# asked for '#{session_name}' alone on a server with a session called "", it
# prints an empty line, as tmux does.
#
#   FAKE_SESSIONS  one session per line: id <US> name
#   FAKE_WINDOWS   one window per line:  session id <US> window index
#   FAKE_PANES     one pane per line:    session id <US> window index <US> window
#                  name <US> layout <US> pane index <US> cwd <US> command <US> pid
#                  [<US> 1 when it is in copy mode] (its pane id is % and the
#                  pid, which keeps it unique)
#
# A case fills them with fake_session, fake_window and fake_pane.
#
# No sessions means no server, and the listings fail as tmux's do.

FUS=$(printf '\037')
FRS=$(printf '\036')
FAKE_SESSIONS=''
FAKE_WINDOWS=''
FAKE_PANES=''

# Adds a session to the live server unless it has one with that name. FAKE_ID
# becomes its id, the lowest free one for a new session.
fake_session() { # <name>
  local id name n
  while IFS=$FUS read -r id name; do
    [ -n "$id" ] || continue
    [ "$name" = "$1" ] && { FAKE_ID=$id; return 0; }
  done <<EOF
$FAKE_SESSIONS
EOF
  n=0
  while :; do
    FAKE_ID="\$$n"
    case $NL$FAKE_SESSIONS in *"$NL$FAKE_ID$FUS"*) n=$((n + 1)) ;; *) break ;; esac
  done
  FAKE_SESSIONS=${FAKE_SESSIONS:+$FAKE_SESSIONS$NL}$FAKE_ID$FUS$1
}

# Adds a window, and its session, unless the server has them.
fake_window() { # <session> <window index>
  fake_session "$1"
  case $NL$FAKE_WINDOWS$NL in *"$NL$FAKE_ID$FUS$2$NL"*) return 0 ;; esac
  FAKE_WINDOWS=${FAKE_WINDOWS:+$FAKE_WINDOWS$NL}$FAKE_ID$FUS$2
}

# What a pane has when a case does not say. The same for a live pane and a saved
# one, so a saved pane matches the live one it came from.
PANE_WINDOW_NAME=code
PANE_LAYOUT=lay
PANE_COMMAND=zsh

# Adds a live pane, and its window and session unless the server has them.
fake_pane() { # <session> <window index>[:<window name>] <pane index> <cwd> <pid> [command] [copy-mode]
  local in_mode
  case ${7:-} in
    '') in_mode='' ;;
    copy-mode) in_mode=1 ;;
    *) fail "fake_pane: unknown mode: $7" ;;
  esac
  fake_window "$1" "${2%%:*}"
  FAKE_PANES=${FAKE_PANES:+$FAKE_PANES$NL}$(snap_line "$FAKE_ID" "${2%%:*}" "$(window_name "$2")" \
    "$PANE_LAYOUT" "$3" "$4" "${6:-$PANE_COMMAND}" "$5" "$in_mode")
}

window_name() { # <window index>[:<window name>]
  case $1 in *:*) printf '%s' "${1#*:}" ;; *) printf '%s' "$PANE_WINDOW_NAME" ;; esac
}

# Substitutes each #{name} in a format with its value, and each
# #{s/[<US><RS>]/_/:name} with the value with every US and RS in it replaced by
# '_', which is what tmux 3.7c does with that one substitution (tests/tmux).
fake_render() { # <format> [<name> <value>]...
  local out var val ref
  out=$1
  shift
  while [ $# -ge 2 ]; do
    var=$1 val=$2
    shift 2
    while :; do
      case $out in *"#{$var}"*) ;; *) break ;; esac
      out="${out%%"#{$var}"*}$val${out#*"#{$var}"}"
    done
    ref="#{s/[$FUS$FRS]/_/:$var}"
    fake_clean "$val"
    while :; do
      case $out in *"$ref"*) ;; *) break ;; esac
      out="${out%%"$ref"*}$FAKE_CLEAN${out#*"$ref"}"
    done
  done
  printf '%s\n' "$out"
}

# FAKE_CLEAN becomes the value with each US and RS replaced by '_'.
fake_clean() { # <value>
  local rest
  rest=$1 FAKE_CLEAN=''
  while :; do
    case $rest in *["$FUS$FRS"]*) ;; *) break ;; esac
    FAKE_CLEAN=$FAKE_CLEAN${rest%%["$FUS$FRS"]*}_
    rest=${rest#*["$FUS$FRS"]}
  done
  FAKE_CLEAN=$FAKE_CLEAN$rest
}

fake_session_name() { # <id>
  local id name
  while IFS=$FUS read -r id name; do
    [ "$id" = "$1" ] && { printf '%s' "$name"; return 0; }
  done <<EOF
$FAKE_SESSIONS
EOF
  return 1
}

# The answer to list-sessions, list-windows -a or list-panes -a, or 2 when the
# call is something else, so the case can answer it.
#
# US in the output is printed the way tmux 3.7 prints it: as is with -u, as '_'
# without (no UTF-8 locale here). FAKE_TMUX_35=1 prints it as '\037', as tmux
# 3.5 does even with -u. RS is treated the same way (as '\036' for 3.5), which
# was seen only for US; with -u, tmux 3.7c prints RS as is (tests/tmux).
FAKE_TMUX_35=0
fake_listing() { # tmux's arguments
  local out status utf8
  utf8=0
  [ "$1" = -u ] && { utf8=1; shift; }
  out=$(fake_listing_raw "$@")
  status=$?
  [ "$status" -eq 0 ] || return "$status"
  if [ "$FAKE_TMUX_35" = 1 ]; then
    printf '%s\n' "$out" | sed "s/$FUS/\\\\037/g; s/$FRS/\\\\036/g"
  elif [ "$utf8" = 1 ]; then
    printf '%s\n' "$out"
  else
    printf '%s\n' "$out" | sed "s/$FUS/_/g; s/$FRS/_/g"
  fi
}

fake_listing_raw() {
  local all fmt id name idx wname layout pidx path cmd pid
  [ "$1" = -L ] && shift 2
  case $1 in list-sessions | list-windows | list-panes) ;; *) return 2 ;; esac
  if [ -z "$FAKE_SESSIONS" ]; then
    echo "no server running on /tmp/tmux-1000/fake" >&2
    return 1
  fi
  # The arguments are joined into all before the prefix is stripped: bash
  # applies ${*#prefix} to each argument on its own, and dash to the joined one.
  case "$*" in
    "list-sessions -F "*)
      all=$*; fmt=${all#list-sessions -F }
      while IFS=$FUS read -r id name; do
        [ -n "$id" ] || continue
        fake_render "$fmt" session_id "$id" session_name "$name"
      done <<EOF
$FAKE_SESSIONS
EOF
      ;;
    "list-windows -a -F "*)
      all=$*; fmt=${all#list-windows -a -F }
      while IFS=$FUS read -r id idx; do
        [ -n "$id" ] || continue
        fake_render "$fmt" session_id "$id" session_name "$(fake_session_name "$id")" window_index "$idx"
      done <<EOF
$FAKE_WINDOWS
EOF
      ;;
    "list-panes -a -F "*)
      all=$*; fmt=${all#list-panes -a -F }
      while IFS=$FUS read -r id idx wname layout pidx path cmd pid mode; do
        [ -n "$id" ] || continue
        fake_render "$fmt" session_id "$id" session_name "$(fake_session_name "$id")" window_index "$idx" \
          window_name "$wname" window_layout "$layout" pane_index "$pidx" \
          pane_current_path "$path" pane_current_command "$cmd" pane_pid "$pid" pane_id "%$pid" \
          pane_in_mode "${mode:-0}"
      done <<EOF
$FAKE_PANES
EOF
      ;;
    *) return 2 ;;
  esac
}

# Server options, kept in a file because the fake answers in a subshell. Answers
# set-option -s <name> <value> and set-option -su <name>, or returns 2. A global
# session option (-g) is a different table in tmux, and is not answered.
FAKE_OPTIONS=$WORK/tmux-options
: > "$FAKE_OPTIONS"

fake_option() { # tmux's arguments
  [ "$1" = -u ] && shift
  [ "$1" = -L ] && shift 2
  case "$1 $2" in
    'set-option -s') [ $# -eq 4 ] || return 2 ;;
    'set-option -su') [ $# -eq 3 ] || return 2 ;;
    *) return 2 ;;
  esac
  [ -n "$FAKE_SESSIONS" ] || { echo "no server running on /tmp/tmux-1000/fake" >&2; return 1; }
  grep -v "^$3$FUS" "$FAKE_OPTIONS" > "$FAKE_OPTIONS.new"
  [ "$2" = -s ] && printf '%s\n' "$3$FUS$4" >> "$FAKE_OPTIONS.new"
  mv "$FAKE_OPTIONS.new" "$FAKE_OPTIONS"
}

# The value of a server option, or nothing when it is unset.
fake_option_value() { # <name>
  grep "^$1$FUS" "$FAKE_OPTIONS" | cut -d "$FUS" -f 2-
}

fake_option_is_set() { # <name>
  grep -q "^$1$FUS" "$FAKE_OPTIONS"
}

# Answers the sweep's one read, `display-message -p '<format>'`, and returns 2
# for anything else so a case can chain it after fake_listing/fake_option. A
# server with no sessions is a dead socket: it fails as tmux does (exit 1, which
# the sweep reads as skip). #{start_time} renders from FAKE_START_TIME and
# #{@snapshot-last-save} from the options file, so a save's record round-trips
# into the next read.
FAKE_START_TIME='1000000000'
fake_display() { # tmux's arguments
  local fmt
  [ "$1" = -u ] && shift
  [ "$1" = -L ] && shift 2
  case "$1 $2" in 'display-message -p') [ $# -eq 3 ] || return 2 ;; *) return 2 ;; esac
  [ -n "$FAKE_SESSIONS" ] || { echo "no server running on /tmp/tmux-1000/fake" >&2; return 1; }
  fmt=$3
  fake_render "$fmt" start_time "$FAKE_START_TIME" @snapshot-last-save "$(fake_option_value @snapshot-last-save)"
}

# Fields separated by US, one line: what a plan step or a status row is.
snap_line() {
  local IFS
  IFS=$FUS
  printf '%s\n' "$*"
}

# What a save writes for a pane, by what the pane was running: a plain shell, or
# a Claude Code session (with the arguments after `claude`). A case uses these
# for the snapshot it restores and for the one it expects.
saved_shell() { # <session> <window index>[:<window name>] <pane index> [cwd]
  saved_pane "$1" "$2" "$3" "${4:-/}" '' '' ''
}

saved_claude() { # <session> <window index>[:<window name>] <pane index> <cwd> <session id> [argument...]
  saved_claude_as claude '' "$@"
}

# The same for a Claude with another start, such as an orchestrator-launch, or
# with a config folder of its own.
saved_claude_as() { # <start> <config folder> <saved_claude's arguments...>
  local start config session window pane cwd id
  start=$1 config=$2 session=$3 window=$4 pane=$5 cwd=$6 id=$7
  shift 7
  saved_pane "$session" "$window" "$pane" "$cwd" "$start" "$id" "$config" claude "$@"
}

# The order of a saved pane's fields, for the three above.
saved_pane() { # <session> <window index>[:<window name>] <pane index> <cwd> <field for what it ran...>
  local session window pane cwd
  session=$1 window=$2 pane=$3 cwd=$4
  shift 4
  snap_record "$session" "${window%%:*}" "$(window_name "$window")" "$PANE_LAYOUT" "$pane" "$cwd" "$@"
}

# A pane record from its fields as the file holds them, ended by RS and a
# newline. Only a case about the file format calls it directly.
snap_record() { # <field...>
  local IFS
  IFS=$FUS
  printf '%s%s\n' "$*" "$FRS"
}

# A snapshot file in the format: the version line, the saved line, the panes.
snap_file() { # <file> <pane records>
  mkdir -p "${1%/*}"
  printf 'tmux-snapshot 3\nsaved 2026-10-09 12:00\n%s\n' "$2" > "$1"
}

# The same as version 2 was written. Its records are snap_record's, with the
# first six fields, the foreground command, then a launcher or 'claude <session
# id>' and the arguments, or in the older form @title, @colour, @state, @role
# and @status.
snap_file_v2() { # <file> <version 2 pane records>
  mkdir -p "${1%/*}"
  printf 'tmux-snapshot 2\nsaved 2026-10-09 12:00\n%s\n' "$2" > "$1"
}

# The pane records of the snapshot the last save wrote.
written_panes() { sed 1,2d "$SNAP_DIR/current.snap"; }

# Snapshots go under the case's own directory, never the real one, and so do
# Claude Code's session files, which the library finds under HOME.
XDG_DATA_HOME=$WORK/data
HOME=$WORK/home
export XDG_DATA_HOME HOME

# The building half of a restore, on a server described by a file: answers
# new-window, split-window, select-layout and send-keys, and returns 2 for
# anything else. Each pane gets the cwd it was created with when that
# directory exists, and HOME otherwise, as tmux does; what is typed into it
# collects in a file of its own, Enter as a newline. Keys can also be sent to
# a pane of FAKE_PANES, by its pane id, and such a pane can be respawned
# (respawn-pane -k -c [command...]): what was typed into it is gone, as its
# shell is, and the folder and the command it was respawned with are kept.
# With no command it runs what tmux runs then, the pane's own start command
# (FAKE_START_COMMANDS) or, for a pane opened with none, what a new window
# gets. A pid in FAKE_RESPAWN_FAILS makes its respawn fail, as tmux's can.
# display-message -p -t <pane> renders #{default-shell} and #{default-command}
# from FAKE_DEFAULT_SHELL and FAKE_DEFAULT_COMMAND.
FAKE_BUILT=$WORK/built-panes # one line per pane: pane number <US> cwd
FAKE_TYPED=$WORK/typed       # one file per pane number
FAKE_RESPAWNED=$WORK/respawned # per pid: <pid> the folder, <pid>.ran the command
FAKE_RESPAWN_FAILS=''
FAKE_START_COMMANDS='' # one line per pane opened with a command: pid <US> command
FAKE_DEFAULT_SHELL=/bin/zsh
FAKE_DEFAULT_COMMAND=''
: > "$FAKE_BUILT"
mkdir -p "$FAKE_TYPED" "$FAKE_RESPAWNED"

fake_build() { # tmux's arguments
  local cmd path target text n ran
  [ "$1" = -u ] && shift
  [ "$1" = -L ] && shift 2
  cmd=$1
  shift
  case $cmd in
    new-window | split-window | select-layout | send-keys | respawn-pane | display-message) ;;
    *) return 2 ;;
  esac
  path='' target=''
  # Options end at the first argument that is not one, as with getopt: what
  # follows is the command, the keys or the layout, even if it starts with -.
  while [ $# -gt 0 ]; do
    case $1 in
      -c) path=$2; shift ;;
      -t) target=$2; shift ;;
      -n | -F) shift ;;
      -*) ;;
      *) break ;;
    esac
    shift
  done
  text=${1-}
  case $cmd in
    display-message)
      [ $# -eq 1 ] && [ -n "$target" ] || return 2
      fake_render "$1" default-shell "$FAKE_DEFAULT_SHELL" default-command "$FAKE_DEFAULT_COMMAND"
      ;;
    new-window | split-window)
      [ -d "$path" ] || path=$HOME
      n=$(($(wc -l < "$FAKE_BUILT") + 1))
      printf '%s%s%s\n' "$n" "$FUS" "$path" >> "$FAKE_BUILT"
      : > "$FAKE_TYPED/$n"
      if [ "$cmd" = new-window ]; then printf '@%s%s%%%s\n' "$n" "$FUS" "$n"; else printf '%%%s\n' "$n"; fi
      ;;
    respawn-pane)
      n=${target#%}
      printf '%s\n' "$FAKE_PANES" | cut -d "$FUS" -f 8 | grep -qx "$n" ||
        { echo "can't find pane: $target" >&2; return 1; }
      case " $FAKE_RESPAWN_FAILS " in *" $n "*) echo "respawn failed: $target" >&2; return 1 ;; esac
      [ -d "$path" ] || path=$HOME
      ran=$*
      if [ -z "$ran" ]; then
        ran=$(printf '%s\n' "$FAKE_START_COMMANDS" | grep "^$n$FUS" | cut -d "$FUS" -f 2-)
      fi
      if [ -z "$ran" ] && [ -n "$FAKE_DEFAULT_COMMAND" ]; then
        ran="$FAKE_DEFAULT_SHELL -c $FAKE_DEFAULT_COMMAND"
      fi
      [ -n "$ran" ] || ran="-${FAKE_DEFAULT_SHELL##*/}"
      printf '%s' "$path" > "$FAKE_RESPAWNED/$n"
      printf '%s' "$ran" > "$FAKE_RESPAWNED/$n.ran"
      : > "$FAKE_TYPED/$n"
      ;;
    send-keys)
      n=${target#%}
      if [ ! -f "$FAKE_TYPED/$n" ]; then
        printf '%s\n' "$FAKE_PANES" | cut -d "$FUS" -f 8 | grep -qx "$n" ||
          { echo "can't find pane: $target" >&2; return 1; }
        : > "$FAKE_TYPED/$n"
      fi
      if [ "$text" = Enter ]; then printf '\n' >> "$FAKE_TYPED/$n"; else printf '%s' "$text" >> "$FAKE_TYPED/$n"; fi
      ;;
  esac
  return 0
}

# What the pane of FAKE_PANES with this pid runs since it was respawned, its
# arguments joined by spaces, or nothing when it was not respawned.
fake_respawned_ran() { # <pid>
  cat "$FAKE_RESPAWNED/$1.ran" 2>/dev/null
  return 0
}

# The folder the pane of FAKE_PANES with this pid was respawned in, or
# nothing when it was not.
fake_respawned_in() { # <pid>
  cat "$FAKE_RESPAWNED/$1" 2>/dev/null
  return 0
}

# What was typed into the pane of FAKE_PANES with this pid.
fake_typed_into() { # <pid>
  cat "$FAKE_TYPED/$1" 2>/dev/null
  return 0
}

# What was typed into the pane that was built in <cwd>.
fake_typed_in() { # <cwd>
  local n path
  while IFS=$FUS read -r n path; do
    [ "$path" = "$1" ] && { cat "$FAKE_TYPED/$n"; return 0; }
  done < "$FAKE_BUILT"
  printf 'no pane was built in %s' "$1"
}

# A process in a fake /proc under PROC_ROOT, laid out as Linux lays it out: one
# thread, its stat with the start time as field 22, its children, and its
# cmdline NUL-separated.
fake_proc() { # <pid> <start time> <children> <argv...>
  local pid start children arg
  pid=$1 start=$2 children=$3
  shift 3
  mkdir -p "$PROC_ROOT/$pid/task/$pid"
  printf '%s (%s) S 1 1 1 0 -1 0 0 0 0 0 0 0 0 0 20 0 1 0 %s 0 0\n' "$pid" "${1##*/}" "$start" > "$PROC_ROOT/$pid/stat"
  cp "$PROC_ROOT/$pid/stat" "$PROC_ROOT/$pid/task/$pid/stat"
  printf '%s' "$children" > "$PROC_ROOT/$pid/task/$pid/children"
  : > "$PROC_ROOT/$pid/cmdline"
  for arg in "$@"; do printf '%s\000' "$arg" >> "$PROC_ROOT/$pid/cmdline"; done
}

# The environment a process of fake_proc was started with, NUL-separated.
fake_proc_env() { # <pid> <NAME=value>...
  local pid entry
  pid=$1
  shift
  : > "$PROC_ROOT/$pid/environ"
  for entry in "$@"; do printf '%s\000' "$entry" >> "$PROC_ROOT/$pid/environ"; done
}

# The working directory of a process of fake_proc: a link, as Linux has it,
# naming the folder whether or not it exists.
fake_proc_cwd() { # <pid> <folder>
  ln -s "$2" "$PROC_ROOT/$1/cwd"
}

# Claude Code's session file for a pid, shaped as it writes one: one line, no
# trailing newline, procStart as a string. The entrypoint is cli for an
# interactive Claude, the default, and sdk-cli for a `claude -p` run. It goes
# in the Claude's config folder, ~/.claude unless one is named.
fake_claude_session() { # <pid> <session id> <procStart> [entrypoint] [config folder]
  local config
  config=${5:-$HOME/.claude}
  mkdir -p "$config/sessions"
  printf '{"pid":%s,"sessionId":"%s","cwd":"/w","startedAt":1796709137579,"procStart":"%s","version":"2.1.339","kind":"interactive","entrypoint":"%s","tmux":"1:@3.%%5","name":"w-1","status":"idle"}' \
    "$1" "$2" "$3" "${4:-cli}" > "$config/sessions/$1.json"
}

# What the command line would have set.
LABEL=fake LABEL_SET=1 ALL=0 APPLY=0 TS_LABEL=fake
