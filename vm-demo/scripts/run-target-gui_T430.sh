#!/bin/sh
# Run the installed T430 target disk with a graphical QEMU window (UEFI/OVMF).
# Usage: sh vm-demo/scripts/run-target-gui_T430.sh
set -eu
BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TARGET=${T430_TARGET_DISK:-$BASE/vm/t430-btrfs-2026-12-29.qcow2}
OVMF_CODE=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}
OVMF_VARS_SRC=${OVMF_VARS_SRC:-/usr/share/OVMF/OVMF_VARS_4M.fd}
OVMF_VARS=${OVMF_VARS:-$BASE/vm/ovmf_vars_t430.fd}
[ -f "$TARGET" ] || { echo "target disk not found: $TARGET" >&2; exit 1; }
[ -f "$OVMF_CODE" ] || { echo "OVMF code not found: $OVMF_CODE" >&2; exit 1; }
[ -f "$OVMF_VARS" ] || cp "$OVMF_VARS_SRC" "$OVMF_VARS"
if [ -f "$BASE/vm/t430-gui.pid" ] && kill -0 "$(cat "$BASE/vm/t430-gui.pid")" 2>/dev/null; then
    echo "QEMU is already running (pid $(cat "$BASE/vm/t430-gui.pid"))"
    exit 0
fi
export DISPLAY=${DISPLAY:-:0}
export XAUTHORITY=${XAUTHORITY:-/home/legioner/.Xauthority}
rm -f "$BASE/vm/t430-gui.pid" "$BASE/vm/t430-gui.exit"
nohup sh -c '
    qemu-system-x86_64 \
        -enable-kvm -cpu host -smp 4 -m 3072 \
        -drive "if=pflash,format=raw,readonly=on,file=$1" \
        -drive "if=pflash,format=raw,file=$2" \
        -drive "file=$3,if=virtio,format=qcow2" \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
        -vga std -display gtk \
        -name "Gentoo T430 btrfs" \
        -no-reboot \
        > "$4/vm/t430-gui.log" 2>&1
    echo $? > "$4/vm/t430-gui.exit"
' sh "$OVMF_CODE" "$OVMF_VARS" "$TARGET" "$BASE" >/dev/null 2>&1 &
echo $! > "$BASE/vm/t430-gui.pid"
echo "QEMU started (pid $(cat "$BASE/vm/t430-gui.pid")); disk: $TARGET; log: $BASE/vm/t430-gui.log"
