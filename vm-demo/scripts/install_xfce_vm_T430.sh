#!/bin/bash
# install_xfce_vm_T430.sh - install the minimal modern XFCE desktop set into
# the existing T430 target disk from the live VM (mounted at /dev/vdb1).
# Includes NetworkManager, audio, power tools, udisks/polkit, Thunar extras,
# sudo, microcode and zram swap (no swapfile). Run as root in the live T430
# image with the target disk attached as /dev/vdb.
set -u
MNT=/mnt/gentoo
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
DESKTOP_SCRIPT="$SCRIPT_DIR/install_desktop_T430.sh"
echo "### minimal desktop install start $(date)"
[ -f "$DESKTOP_SCRIPT" ] || { echo "missing $DESKTOP_SCRIPT"; exit 1; }
mkdir -p "$MNT"
# UEFI GPT T430 disks have /dev/vdb1 = ESP and /dev/vdb2 = root.
ROOT_PART=/dev/vdb1
[ -b /dev/vdb2 ] && ROOT_PART=/dev/vdb2
FSTYPE=$(blkid -s TYPE -o value "$ROOT_PART" 2>/dev/null || true)
if [ "$FSTYPE" = btrfs ]; then
    O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
    mount -t btrfs -o "subvol=@,$O" "$ROOT_PART" "$MNT" || { echo MOUNT_FAIL; exit 1; }
    for pair in @home:home @snapshots:.snapshots @var_log:var/log; do
        mkdir -p "$MNT/${pair#*:}"
        mount -t btrfs -o "subvol=${pair%%:*},$O" "$ROOT_PART" "$MNT/${pair#*:}" || { echo MOUNT_FAIL_SUBVOL; umount -R "$MNT"; exit 1; }
    done
else
    mount -t ext4 "$ROOT_PART" "$MNT" || { echo MOUNT_FAIL; exit 1; }
fi
if [ "$ROOT_PART" = /dev/vdb2 ] && blkid -s TYPE -o value /dev/vdb1 2>/dev/null | grep -q vfat; then
    mkdir -p "$MNT/efi"
    mount -t vfat /dev/vdb1 "$MNT/efi" || true
fi
cp /etc/resolv.conf "$MNT/etc/resolv.conf"
for d in dev proc sys run; do mount --rbind "/$d" "$MNT/$d"; done

# VM-specific video setup (Intel/modesetting; real T430 keeps intel+nvidia).
sed -i 's/^VIDEO_CARDS=.*/VIDEO_CARDS="intel"/' "$MNT/etc/portage/make.conf"
mkdir -p "$MNT/etc/portage/env"
cat > "$MNT/etc/portage/env/T430-mesa.conf" <<'EOF'
VIDEO_CARDS="intel nouveau radeon radeonsi"
EOF
cat > "$MNT/etc/portage/env/T430-libdrm.conf" <<'EOF'
VIDEO_CARDS="amdgpu intel nouveau radeon"
EOF
cat > "$MNT/etc/portage/package.env" <<'EOF'
media-libs/mesa T430-mesa.conf
x11-libs/libdrm T430-libdrm.conf
EOF
cp -f "$DESKTOP_SCRIPT" "$MNT/root/install_desktop_T430.sh"
chmod 0755 "$MNT/root/install_desktop_T430.sh"
# Panel XML, wallpaper and font assets must be available inside the target.
ASSETS_SRC=""
for d in "$SCRIPT_DIR/../../assets/T430" /assets/T430 /root/assets/T430; do
    [ -f "$d/xfce4-panel.xml" ] && ASSETS_SRC="$d" && break
done
if [ -n "$ASSETS_SRC" ]; then
    mkdir -p "$MNT/root/assets/T430"
    cp -a "$ASSETS_SRC/." "$MNT/root/assets/T430/"
else
    echo "WARN: T430 assets not found; panel and wallpaper are not configured"
fi

chroot "$MNT" /bin/bash -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export TERM=linux
# Free old payload/cache copies before downloading and building packages.
rm -rf /root/T430-payload /var/cache/binhost/gentoo/* 2>/dev/null || true
bash /root/install_desktop_T430.sh
RC=$?
if [ $RC -eq 0 ]; then
    mkdir -p /etc/X11/xorg.conf.d
    cat > /etc/X11/xorg.conf.d/20-video-T430.conf <<EOF2
Section "Device"
    Identifier "modesetting"
    Driver "modesetting"
EndSection
EOF2
fi
sync
exit $RC
'
rc=$?
umount -R "$MNT" || true
sync
echo "### minimal desktop install done rc=$rc"
exit $rc
