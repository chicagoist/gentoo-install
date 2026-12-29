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
mount -t ext4 /dev/vdb1 "$MNT" || { echo MOUNT_FAIL; exit 1; }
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
