#!/bin/sh
#
# space-disk.sh, Linux: which disk space's rows free space on, where that is
# more than the filesystem a row sits on. Sourced by space, never executed. WSL
# and macOS have their own file of this name.
#
# DOCKER IS REFUSED HERE. Docker on Linux keeps its data under its own root
# directory, which can be anywhere and is usually readable only by root, and
# none of that could be tried where space was written. So the docker kinds are
# not offered on Linux rather than placed on a guessed disk.

# Where docker's rows go: "own" for a disk of their own that this file can
# name, a path for the section of the filesystem holding Docker's disk image,
# or "unknown" when that disk cannot be found. Fails when docker is not
# supported.
space_docker_where() { return 1; }

# The header of docker's own section, given Docker's total in KiB.
space_docker_label() { return 1; }

# A name for the disk mounted at the path, when it is more than its mount
# point. Empty here: on Linux the mount point and its type say what it is.
space_disk_name() { return 0; }
