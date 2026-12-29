#!/bin/sh
# run-T430.sh - boot the existing live base.qcow2 with the existing target disk
# and apply the T430 configuration automatically. Run the HTTP payload server first:
#   python3 vm-demo/scripts/serve_T430_payload.py
set -eu
BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$BASE"
TARGET=${T430_TARGET_DISK:-$BASE/vm/target-console-installed-2026-12-29.qcow2}
[ -f "$TARGET" ] || { echo "target disk not found: $TARGET" >&2; exit 1; }
rm -f "$BASE/vm/t430-qemu.pid" "$BASE/vm/t430-qemu.exit"
nohup sh -c '
    qemu-system-x86_64 \
        -enable-kvm -cpu host -smp 4 -m 3072 \
        -kernel /boot/vmlinuz-6.1.0-16-amd64 \
        -initrd /boot/initrd.img-6.1.0-16-amd64 \
        -append "root=/dev/vda rw rootfstype=ext4 console=tty0 console=ttyS0,115200" \
        -drive "file=$1/vm/base.qcow2,if=virtio,format=qcow2" \
        -drive "file=$2,if=virtio,format=qcow2" \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
        -vga std -display none \
        -serial "file:$1/vm/t430-serial.log" \
        -name "Gentoo T430 build" \
        -monitor "unix:$1/vm/t430-monitor.sock,server=on,wait=off" \
        -no-reboot \
        > "$1/vm/t430-qemu.log" 2>&1
    echo $? > "$1/vm/t430-qemu.exit"
' sh "$BASE" "$TARGET" &
echo $! > "$BASE/vm/t430-qemu.pid"
echo "QEMU started (pid $(cat "$BASE/vm/t430-qemu.pid")); serial log: $BASE/vm/t430-serial.log"
