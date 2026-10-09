#!/bin/sh
# Tests what `pnpm store prune` removes once a project's node_modules is
# deleted: the store files whose only other hard links were inside that
# node_modules go, and a store file still linked from another project stays.
#
# Two projects share one store. p1 depends on pkg-a and pkg-shared, p2 on
# pkg-shared only. Both packages are local tarballs made here, installed with
# --offline, so no network is needed. p1's node_modules is deleted, the store
# is pruned, and the store files are checked.
#
# Needs pnpm on PATH. A missing pnpm is an error, exit 64, never a skip.
# Exit 0 when the behaviour holds, 1 when it does not; the verdict is the one
# line on stdout, and the evidence goes to stderr only when the behaviour does
# not hold or cannot be tested. ./test.sh does not run it.
#
# It touches only the folder it makes with mktemp: the store (--store-dir on
# every pnpm call), HOME, the XDG folders and TMPDIR all point inside it, and
# it is removed at the end.
set -u

command -v pnpm >/dev/null 2>&1 || { echo "pnpm is not installed; this test needs it" >&2; exit 64; }

ROOT=$(mktemp -d "${TMPDIR:-/tmp}/pnpm-prune.XXXXXX") || { echo "cannot make a working directory" >&2; exit 64; }
trap 'rm -rf "$ROOT"' EXIT

for v in $(env | sed -n 's/^\([Nn][Pp][Mm]_[Cc][Oo][Nn][Ff][Ii][Gg]_[^=]*\)=.*/\1/p; s/^\([Pp][Nn][Pp][Mm]_[Cc][Oo][Nn][Ff][Ii][Gg]_[^=]*\)=.*/\1/p'); do
  unset "$v"
done
mkdir -p "$ROOT/home" "$ROOT/config" "$ROOT/cache" "$ROOT/data" "$ROOT/state" "$ROOT/tmp" "$ROOT/src" "$ROOT/p1" "$ROOT/p2"
HOME="$ROOT/home" XDG_CONFIG_HOME="$ROOT/config" XDG_CACHE_HOME="$ROOT/cache"
XDG_DATA_HOME="$ROOT/data" XDG_STATE_HOME="$ROOT/state" TMPDIR="$ROOT/tmp"
export HOME XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME TMPDIR
STORE="$ROOT/store"

VERSION=$(cd "$ROOT" && pnpm --version 2>/dev/null) || VERSION=unknown

# The evidence (link counts, store paths, prune output) is kept and printed
# only when the behaviour does not hold or cannot be tested, the way
# tests/sync/run.sh is quiet on success. The verdict is always printed.
EVIDENCE="$ROOT/evidence"
: > "$EVIDENCE"
say() { printf '%s\n' "$*" >> "$EVIDENCE"; }
verdict() { # <exit status> <line>
  [ "$1" -eq 0 ] || sed 's/^/  /' "$EVIDENCE" >&2
  printf 'pnpm %s: %s\n' "$VERSION" "$2"
  exit "$1"
}
# ls rather than stat, whose flags differ between GNU and BSD. The paths are
# the store's and the test's own, with nothing unusual in their names.
# shellcheck disable=SC2012
links() { ls -ld "$1" | awk '{print $2}'; }
# shellcheck disable=SC2012
inode() { ls -id "$1" | awk '{print $1}'; }

# Each package's files hold content unique to it, so no store file is shared
# between the two packages.
for p in a shared; do
  mkdir -p "$ROOT/src/$p/package"
  printf '{"name":"pkg-%s","version":"1.0.0"}\n' "$p" > "$ROOT/src/$p/package/package.json"
  printf 'module.exports = "content only pkg-%s has";\n' "$p" > "$ROOT/src/$p/package/index.js"
  tar -czf "$ROOT/src/pkg-$p.tgz" -C "$ROOT/src/$p" package
done
printf '{"name":"p1","version":"1.0.0","dependencies":{"pkg-a":"file:../src/pkg-a.tgz","pkg-shared":"file:../src/pkg-shared.tgz"}}\n' > "$ROOT/p1/package.json"
printf '{"name":"p2","version":"1.0.0","dependencies":{"pkg-shared":"file:../src/pkg-shared.tgz"}}\n' > "$ROOT/p2/package.json"

for p in p1 p2; do
  out=$(cd "$ROOT/$p" && pnpm install --offline --store-dir "$STORE" 2>&1) || {
    say "$out"
    verdict 1 "cannot test: pnpm install failed in $p"
  }
  case "$out" in
    *"Content-addressable store is at: $STORE/"*) ;;
    *) say "$out"; verdict 1 "cannot test: pnpm install in $p did not report the temp store" ;;
  esac
done

# Every installed file must be a hard link to a file in the store. The store
# path of each is recorded, since node_modules is gone when they are checked.
record() { # <package dir in node_modules> <list file>
  : > "$2"
  for f in "$1"/*; do
    [ -f "$f" ] || continue
    n=$(links "$f")
    s=$(find "$STORE" -type f -inum "$(inode "$f")" | head -n 1)
    if [ "$n" -le 1 ] || [ -z "$s" ]; then
      say "$f: $n link(s), store file with the same inode: ${s:-none}"
      verdict 1 "cannot test: pnpm copied or cloned $f instead of hard linking it into the store"
    fi
    say "before: $f: $n links, store file $s"
    printf '%s\n' "$s" >> "$2"
  done
  [ -s "$2" ] || verdict 1 "cannot test: no installed files found in $1"
}
record "$(echo "$ROOT"/p1/node_modules/.pnpm/pkg-a@*/node_modules/pkg-a)" "$ROOT/only-p1"
record "$(echo "$ROOT"/p2/node_modules/.pnpm/pkg-shared@*/node_modules/pkg-shared)" "$ROOT/shared"

rm -rf "$ROOT/p1/node_modules"
while read -r s; do say "after deleting p1/node_modules: $s: $(links "$s") link(s)"; done < "$ROOT/only-p1"
while read -r s; do say "after deleting p1/node_modules: $s: $(links "$s") link(s)"; done < "$ROOT/shared"

out=$(cd "$ROOT" && pnpm store prune --store-dir "$STORE" 2>&1) || {
  say "$out"
  verdict 1 "cannot test: pnpm store prune failed"
}
say "prune: $out"

kept="" gone=""
while read -r s; do
  if [ -e "$s" ]; then say "after prune: $s: present"; kept="$kept $s"; else say "after prune: $s: removed"; fi
done < "$ROOT/only-p1"
while read -r s; do
  if [ -e "$s" ]; then say "after prune: $s: present"; else say "after prune: $s: removed"; gone="$gone $s"; fi
done < "$ROOT/shared"

if [ -n "$kept" ] && [ -n "$gone" ]; then
  verdict 1 "does not hold: prune kept store files only the deleted node_modules linked, and removed store files the kept project still links"
elif [ -n "$kept" ]; then
  verdict 1 "does not hold: prune kept store files only the deleted node_modules linked"
elif [ -n "$gone" ]; then
  verdict 1 "does not hold: prune removed store files the kept project still links"
fi
verdict 0 "holds: prune removed the store files only the deleted node_modules linked, and kept those the other project still links"
