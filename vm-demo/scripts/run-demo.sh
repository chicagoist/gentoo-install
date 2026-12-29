#!/bin/sh
# Build the live image, run the automated QEMU demo (live + installed), and
# extract the generated artifacts from the live root image.
set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$BASE"
mkdir -p artifacts vm

echo "==> Preparing rootfs and images"
sh scripts/prepare-rootfs.sh

rm -f artifacts/transcript-live.txt artifacts/transcript-installed.txt \
      artifacts/system_info.json artifacts/gentoo_profile.json artifacts/install.log

echo
echo "==> PHASE 1: live Gentoo VM (serial log -> artifacts/transcript-live.txt)"
timeout 600 qemu-system-x86_64 \
    -enable-kvm -cpu host -smp 4 -m 4096 \
    -kernel /boot/vmlinuz-6.1.0-16-amd64 \
    -initrd /boot/initrd.img-6.1.0-16-amd64 \
    -append "root=/dev/vda rw rootfstype=ext4 console=ttyS0,115200 loglevel=4" \
    -drive "file=$BASE/vm/base.img,if=virtio,format=raw" \
    -drive "file=$BASE/vm/target.qcow2,if=virtio,format=qcow2" \
    -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
    -display none -monitor none -no-reboot \
    -serial "file:$BASE/artifacts/transcript-live.txt"
echo "Live VM exited with status $?"

echo "==> Extracting generated files from the live image"
debugfs -R "cat /root/project/system_info.json" vm/base.img > artifacts/system_info.json 2>/dev/null
debugfs -R "cat /root/project/gentoo_profile.json" vm/base.img > artifacts/gentoo_profile.json 2>/dev/null
debugfs -R "cat /root/project/install.log" vm/base.img > artifacts/install.log 2>/dev/null
test -s artifacts/system_info.json && echo "  system_info.json OK"
test -s artifacts/gentoo_profile.json && echo "  gentoo_profile.json OK"
test -s artifacts/install.log && echo "  install.log OK"

echo
echo "==> PHASE 2: boot the installed target disk (serial log -> artifacts/transcript-installed.txt)"
timeout 180 qemu-system-x86_64 \
    -enable-kvm -cpu host -smp 4 -m 2048 \
    -kernel /boot/vmlinuz-6.1.0-16-amd64 \
    -initrd /boot/initrd.img-6.1.0-16-amd64 \
    -append "root=/dev/vda1 rw rootfstype=ext4 console=ttyS0,115200 loglevel=4" \
    -drive "file=$BASE/vm/target.qcow2,if=virtio,format=qcow2" \
    -display none -monitor none -no-reboot \
    -serial "file:$BASE/artifacts/transcript-installed.txt"
echo "Installed VM exited with status $?"

echo
echo "==> Artifacts"
ls -lh artifacts
echo "Run complete."
