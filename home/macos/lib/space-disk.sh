#!/bin/sh
#
# space-disk.sh, macOS: which disk space's rows free space on. Sourced by
# space, never executed.
#
# Docker Desktop keeps its data in a disk image, Docker.raw, which is a file on
# an ordinary filesystem, so docker's rows go in the section of whichever
# filesystem holds it. On a Mac with one disk that is the same section as
# everything else. When the image is not where Docker Desktop keeps it, the
# disk is not known, and space gives docker a section of its own headed only
# with Docker's total rather than guess one.
#
# Written from Docker Desktop's documented layout, not run on a Mac when it was
# written.

# Where docker's rows go: the path of Docker's disk image, or "unknown".
space_docker_where() {
  raw="$HOME/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw"
  if [ -e "$raw" ]; then printf '%s\n' "$raw"; else printf 'unknown\n'; fi
}

space_docker_label() { return 1; }

space_disk_name() { return 0; }
