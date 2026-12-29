#!/bin/sh
# Start the interactive QEMU VM with a visible GTK window on the desktop.
set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$BASE"

rm -f "$BASE/vm/interactive-monitor.sock"
export DISPLAY=${DISPLAY:-:0}
export XAUTHORITY=${XAUTHORITY:-/home/legioner/.Xauthority}

rm -f "$BASE/vm/interactive-qemu.exit"
nohup sh -c '
    qemu-system-x86_64 \
        -enable-kvm -cpu host -smp 4 -m 4096 \
        -kernel /boot/vmlinuz-6.1.0-16-amd64 \
        -initrd /boot/initrd.img-6.1.0-16-amd64 \
        -append "root=/dev/vda rw rootfstype=ext4 console=tty0" \
        -drive "file="$1"/vm/base.qcow2,if=virtio,format=qcow2" \
        -drive "file="$1"/vm/target.qcow2,if=virtio,format=qcow2" \
        -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
        -vga std -display sdl \
        -name "Gentoo install skills - interactive" \
        -monitor "unix:"$1"/vm/interactive-monitor.sock,server=on,wait=off" \
        -serial none -no-reboot \
        > "$1/vm/interactive-qemu.log" 2>&1
    echo $? > "$1/vm/interactive-qemu.exit"
' sh "$BASE" &
echo $! > "$BASE/vm/interactive-qemu.pid"
echo "QEMU started (pid $(cat "$BASE/vm/interactive-qemu.pid")); window title: Gentoo install skills - interactive"
