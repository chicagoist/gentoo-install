#!/bin/sh
# Prepare the interactive VM image: autologin root on tty1 and start the
# questions in the QEMU window. Reuses the stage3 rootfs built earlier.
set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
ROOT="$BASE/rootfs"
VM="$BASE/vm"
ROOT_DIR=$(CDPATH= cd -- "$BASE/.." && pwd)
if [ -z "${PROJECT_SRC:-}" ]; then
    if [ -d "$ROOT_DIR/tools/gentoo-install-skills/scripts" ]; then
        PROJECT_SRC="$ROOT_DIR/tools/gentoo-install-skills"
    else
        PROJECT_SRC="$ROOT_DIR/gentoo-install-skills"
    fi
fi
WIKI_SRC=${WIKI_SRC:-$ROOT_DIR/gentoo_wiki_pl_md}

test -d "$ROOT/etc" || { echo "rootfs is missing; run scripts/prepare-rootfs.sh first" >&2; exit 1; }

echo "==> Updating project files in rootfs"
mkdir -p "$ROOT/root/project"
rm -rf "$ROOT/root/project/scripts" "$ROOT/root/project/skills" "$ROOT/root/project/tests"
cp -a "$PROJECT_SRC/scripts" "$PROJECT_SRC/skills" "$PROJECT_SRC/tests" "$PROJECT_SRC/README.md" "$ROOT/root/project/"
rm -rf "$ROOT/root/project/scripts/local"
if [ ! -d "$ROOT/root/project/gentoo_wiki_pl_md" ]; then
    cp -a "$WIKI_SRC" "$ROOT/root/project/gentoo_wiki_pl_md"
fi
rm -f "$ROOT/root/project/system_info.json" "$ROOT/root/project/gentoo_profile.json" "$ROOT/root/project/install.log" "$ROOT/root/project/real-install.log"
cp "$BASE/scripts/install_from_profile.pl" "$ROOT/root/install_from_profile.pl"
chmod +x "$ROOT/root/install_from_profile.pl"
rm -f "$ROOT/root/verify-target.sh" "$ROOT/root/answers.txt" "$ROOT/root/run-live.sh"

echo "==> Configuring autologin on tty1 (graphical console); no serial getty"
sed -i 's|^c1:.*|c1:12345:respawn:/sbin/agetty --autologin root --noclear 38400 tty1 linux|' "$ROOT/etc/inittab"
sed -i '/^s0:/d' "$ROOT/etc/inittab"
grep -E '^(c1|s0):' "$ROOT/etc/inittab"

echo "==> Installing login profile and interactive scenario"
cp "$BASE/scripts/bash_profile.txt" "$ROOT/root/.bash_profile"
cp "$BASE/scripts/start-interactive.sh" "$ROOT/root/start-interactive.sh"
cp "$BASE/scripts/continue-real-install.sh" "$ROOT/root/continue-real-install.sh"
cp "$BASE/scripts/real-install-chroot.sh" "$ROOT/root/real-install-chroot.sh"
chmod 0644 "$ROOT/root/.bash_profile"
chmod 0755 "$ROOT/root/start-interactive.sh" "$ROOT/root/continue-real-install.sh" "$ROOT/root/real-install-chroot.sh"
printf 'gentoo-live\n' > "$ROOT/etc/hostname"
printf 'hostname="gentoo-live"\n' > "$ROOT/etc/conf.d/hostname"
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > "$ROOT/etc/resolv.conf"

echo "==> Rebuilding live image (8 GiB) and fresh target disk"
# 8 GiB: the live system needs space for emerge-webrsync and live tools.
rm -f "$VM/base.img" "$VM/base.qcow2" "$VM/base.raw" "$VM/target.qcow2"
fakeroot sh -c "chown -R 0:0 '$ROOT' && mke2fs -q -F -t ext4 -L gentoo-live -d '$ROOT' '$VM/base.raw' 8G"
qemu-img convert -f raw -O qcow2 -c "$VM/base.raw" "$VM/base.qcow2"
rm -f "$VM/base.raw"
qemu-img create -f qcow2 "$VM/target.qcow2" 7G >/dev/null
ls -lh "$VM/base.qcow2" "$VM/target.qcow2"
