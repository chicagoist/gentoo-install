#!/bin/sh
# Build the Gentoo live root image for the QEMU demo.
# Runs as a normal user: stage3 is unpacked and packed with fakeroot + mke2fs -d.
set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
ROOT="$BASE/rootfs"
CACHE="$BASE/cache"
VM="$BASE/vm"
ROOT_DIR=$(CDPATH= cd -- "$BASE/.." && pwd)
STAGE3=${STAGE3:-$CACHE/stage3-amd64-openrc-20261227T170109Z.tar.xz}
KERNEL_MODULES=${KERNEL_MODULES:-/lib/modules/6.1.0-16-amd64}
if [ -z "${PROJECT_SRC:-}" ]; then
    if [ -d "$ROOT_DIR/tools/gentoo-install-skills/scripts" ]; then
        PROJECT_SRC="$ROOT_DIR/tools/gentoo-install-skills"
    else
        PROJECT_SRC="$ROOT_DIR/gentoo-install-skills"
    fi
fi
WIKI_SRC=${WIKI_SRC:-$ROOT_DIR/gentoo_wiki_pl_md}

echo "==> Extracting stage3"
rm -rf "$ROOT"
mkdir -p "$ROOT"
fakeroot sh -c "tar -xJpf '$STAGE3' -C '$ROOT'"

echo "==> Wiring the automated demo into the serial console"
sed -i 's|^#s0:12345:respawn:.*|s0:12345:once:/root/run-live.sh|' "$ROOT/etc/inittab"
grep '^s0:' "$ROOT/etc/inittab"

echo "==> Setting live hostname and DNS for user-mode networking"
printf 'gentoo-live\n' > "$ROOT/etc/hostname"
printf 'hostname="gentoo-live"\n' > "$ROOT/etc/conf.d/hostname"
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > "$ROOT/etc/resolv.conf"
sed -i 's/^127\.0\.1\.1.*//' "$ROOT/etc/hosts"
printf '127.0.1.1 gentoo-live\n' >> "$ROOT/etc/hosts"

echo "==> Copying host kernel modules (for virtio_net inside the VM)"
mkdir -p "$ROOT/lib/modules"
cp -a "$KERNEL_MODULES" "$ROOT/lib/modules/"

echo "==> Copying project, local wiki and install script"
mkdir -p "$ROOT/root/project"
cp -a "$PROJECT_SRC/skills" "$PROJECT_SRC/scripts" "$PROJECT_SRC/tests" "$PROJECT_SRC/README.md" "$ROOT/root/project/"
rm -rf "$ROOT/root/project/scripts/local"
cp -a "$WIKI_SRC" "$ROOT/root/project/gentoo_wiki_pl_md"
cp "$BASE/scripts/install_from_profile.pl" "$ROOT/root/install_from_profile.pl"
chmod +x "$ROOT/root/install_from_profile.pl"

echo "==> Copying stage3 tarball for the target install"
cp "$STAGE3" "$ROOT/root/$(basename "$STAGE3")"

echo "==> Adding the automated demo scripts"
cp "$BASE/scripts/answers.txt" "$ROOT/root/answers.txt"
cp "$BASE/scripts/run-live.sh" "$ROOT/root/run-live.sh"
cp "$BASE/scripts/verify-target.sh" "$ROOT/root/verify-target.sh"
chmod +x "$ROOT/root/run-live.sh" "$ROOT/root/verify-target.sh"

echo "==> Building ext4 live image (fakeroot, mke2fs -d)"
mkdir -p "$VM"
rm -f "$VM/base.img"
fakeroot sh -c "chown -R 0:0 '$ROOT' && mke2fs -q -F -t ext4 -L gentoo-live -d '$ROOT' '$VM/base.img' 8G"
ls -lh "$VM/base.img"

echo "==> Creating empty 8 GiB target disk"
rm -f "$VM/target.qcow2"
qemu-img create -f qcow2 "$VM/target.qcow2" 8G
echo "Done."
