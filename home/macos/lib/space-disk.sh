#!/bin/sh
#
# space-disk.sh, macOS: which disk space's rows free space on. Sourced by
# space, never executed.
#
# Docker Desktop keeps its data in a disk image, Docker.raw, which is a file on
# an ordinary filesystem, so docker's rows go in the section of whichever
# filesystem holds it. On a Mac with one disk that is the same section as
# everything else.
#
# Written from Docker Desktop's documented layout, not run on a Mac when it was
# written.

# TODO(claude): undecided: where docker's rows go when Docker.raw is not at
# its usual place. The filesystem holding HOME for now, which is a guess.
space_docker_where() {
  raw="$HOME/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw"
  if [ -e "$raw" ]; then printf '%s\n' "$raw"; else printf '%s\n' "$HOME"; fi
}

space_docker_label() { return 1; }

space_disk_name() { return 0; }
