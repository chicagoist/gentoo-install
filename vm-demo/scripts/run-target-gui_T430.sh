#!/bin/sh
# Run the installed T430 target disk with a graphical QEMU window.
# Usage: sh vm-demo/scripts/run-target-gui_T430.sh
set -eu
BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TARGET=${T430_TARGET_DISK:-$BASE/vm/target-console-installed-2026-12-29.qcow2}
[ -f "$TARGET" ] || { echo "target disk not found: $TARGET" >&2; exit 1; }
if [ -f "$BASE/vm/t430-gui.pid" ] && kill -0 "$(cat "$BASE/vm/t430-gui.pid")" 2>/dev/null; then
    echo "QEMU is already running (pid $(cat "$BASE/vm/t430-gui.pid"))"
    exit 0
fi
nohup qemu-system-x86_64 \
    -enable-kvm -cpu host -smp 4 -m 3072 \
    -drive "file=$TARGET,if=virtio,format=qcow2" \
    -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
    -vga std -display gtk \
    -name "Gentoo T430" \
    -no-reboot \
    > "$BASE/vm/t430-gui.log" 2>&1 &
echo $! > "$BASE/vm/t430-gui.pid"
echo "QEMU started (pid $(cat "$BASE/vm/t430-gui.pid")); log: $BASE/vm/t430-gui.log"
