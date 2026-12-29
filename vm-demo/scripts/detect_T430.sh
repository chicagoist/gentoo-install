#!/bin/sh
# detect_T430.sh - wrapper around the Perl T430 detector.
# Pass --allow-vm when building the QEMU image, never on real hardware.
set -eu
BASE=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
exec perl "$BASE/gentoo-install-skills/scripts/detect_T430.pl" \
    --info "$BASE/system_T430_info.json" "$@"
