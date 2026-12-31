#!/bin/sh
# prepare-interactive_T430.sh - rebuild the EXISTING live image base.qcow2
# with the T430 scripts. It does NOT create or delete target disks.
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

echo "==> Updating project files in rootfs (T430)"
mkdir -p "$ROOT/root/project"
rm -rf "$ROOT/root/project/scripts" "$ROOT/root/project/skills" "$ROOT/root/project/tests"
cp -a "$PROJECT_SRC/scripts" "$PROJECT_SRC/skills" "$PROJECT_SRC/tests" "$PROJECT_SRC/README.md" "$ROOT/root/project/"
rm -rf "$ROOT/root/project/scripts/local"
[ -d "$ROOT/root/project/gentoo_wiki_pl_md" ] || cp -a "$WIKI_SRC" "$ROOT/root/project/gentoo_wiki_pl_md"
cp "$ROOT_DIR/system_T430_info.json" "$ROOT/root/project/system_T430_info.json"
cp "$ROOT_DIR/vmdemo-profile_T430.json" "$ROOT/root/project/gentoo_profile_T430.json"

echo "==> Installing T430 scripts into live rootfs"
cp "$BASE/scripts/apply_T430_live.sh" "$ROOT/root/apply_T430_live.sh"
cp "$BASE/scripts/configure_T430_chroot.sh" "$ROOT/root/configure_T430_chroot.sh"
cp "$BASE/scripts/install_desktop_T430.sh" "$ROOT/root/install_desktop_T430.sh"
cp "$BASE/scripts/install_xfce_vm_T430.sh" "$ROOT/root/install_xfce_vm_T430.sh"
cp "$BASE/scripts/install_from_profile_T430.pl" "$ROOT/root/install_from_profile_T430.pl"
cp "$BASE/scripts/real-install-chroot_T430.sh" "$ROOT/root/real-install-chroot_T430.sh"
cp "$BASE/scripts/bash_profile_T430.txt" "$ROOT/root/.bash_profile"
cp "$ROOT_DIR/vmdemo-profile_T430.json" "$ROOT/root/vmdemo-profile_T430.json"
if [ -d "$ROOT_DIR/assets/T430" ]; then
    mkdir -p "$ROOT/assets"
    rm -rf "$ROOT/assets/T430"
    cp -a "$ROOT_DIR/assets/T430" "$ROOT/assets/"
fi
chmod 0755 "$ROOT/root/apply_T430_live.sh" "$ROOT/root/configure_T430_chroot.sh" \
    "$ROOT/root/install_desktop_T430.sh" "$ROOT/root/install_xfce_vm_T430.sh" \
    "$ROOT/root/install_from_profile_T430.pl" "$ROOT/root/real-install-chroot_T430.sh"
chmod 0644 "$ROOT/root/.bash_profile"

echo "==> Configuring serial autologin for the T430 build"
sed -i 's|^c1:.*|c1:12345:respawn:/sbin/agetty --noclear 38400 tty1 linux|' "$ROOT/etc/inittab"
sed -i '/^s0:/d' "$ROOT/etc/inittab"
printf 's0:12345:respawn:/sbin/agetty --autologin root --noclear 115200 ttyS0 vt100\n' >> "$ROOT/etc/inittab"
printf 'gentoo-live\n' > "$ROOT/etc/hostname"
printf 'hostname="gentoo-live"\n' > "$ROOT/etc/conf.d/hostname"
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > "$ROOT/etc/resolv.conf"

echo "==> Rebuilding existing live image base.qcow2 (8 GiB)"
# 8 GiB: the live system needs space for emerge-webrsync and live tools.
rm -f "$VM/base.img" "$VM/base.raw"
fakeroot sh -c "chown -R 0:0 '$ROOT' && mke2fs -q -F -t ext4 -L gentoo-live -d '$ROOT' '$VM/base.raw' 8G"
qemu-img convert -f raw -O qcow2 -c "$VM/base.raw" "$VM/base.qcow2.new"
rm -f "$VM/base.raw"
mv "$VM/base.qcow2.new" "$VM/base.qcow2"
ls -lh "$VM/base.qcow2"
echo "Target disks were not modified or recreated."
