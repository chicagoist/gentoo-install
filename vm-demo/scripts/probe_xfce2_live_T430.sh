#!/bin/bash
# probe_xfce2_live_T430.sh - test minimal XFCE USE flags and emerge plan.
set -u
MNT=/mnt/gentoo
step() { echo; echo "### $*"; }
step "network"
ping -c 1 -W 3 10.0.2.2 >/dev/null 2>&1 && echo "gateway OK" || echo "gateway FAIL"
mkdir -p "$MNT"
mount -t ext4 /dev/vdb1 "$MNT" || { echo "MOUNT_FAIL"; poweroff -f; }
cp /etc/resolv.conf "$MNT/etc/resolv.conf"
for d in dev proc sys run; do mount --rbind "/$d" "$MNT/$d"; done
chroot "$MNT" /bin/bash -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export TERM=linux
echo "--- udev stuff:"
ls /var/db/pkg/sys-apps | grep -i -E "udev|systemd|dbus" || true
ls /var/db/pkg/virtual | grep -i -E "udev|dbus" || true
ls /etc/init.d | grep -i -E "udev|dbus" || true
ls /var/db/pkg/sys-fs | grep -i udev || true
echo "--- payload sizes:"
du -sh /root/T430-payload/* 2>/dev/null | sort -h | tail -10

cat > /etc/portage/package.use/T430_xfce <<EOF
# Minimal XFCE for ThinkPad T430 (test install).
x11-base/xorg-server glamor udev
x11-drivers/xf86-video-intel sna
x11-drivers/xf86-input-libinput
x11-libs/gtk+ X
x11-libs/gtk+:3 X
x11-libs/cairo X
xfce-base/xfce4-session X
xfce-base/xfwm4 X
xfce-base/xfce4-panel X
xfce-base/xfce4-settings X
xfce-base/xfce4-appfinder X
xfce-base/libxfce4ui X
xfce-base/exo X
xfce-base/garcon X
x11-terms/xfce4-terminal X
EOF

emerge -pv --getbinpkg --binpkg-respect-use=y \
  x11-base/xorg-server x11-apps/xinit x11-apps/xauth \
  x11-drivers/xf86-input-libinput x11-drivers/xf86-video-intel \
  sys-apps/dbus \
  xfce-base/xfce4-session xfce-base/xfwm4 xfce-base/xfce4-panel \
  xfce-base/xfce4-settings xfce-base/xfce4-appfinder \
  x11-terms/xfce4-terminal \
  > /tmp/xfce-probe2.log 2>&1
rc=$?
echo "emerge pretend rc=$rc"
tail -n 20 /tmp/xfce-probe2.log
echo "--- binary count: $(grep -c "\[binary" /tmp/xfce-probe2.log)"
echo "--- source(ebuild) count: $(grep -c "\[ebuild" /tmp/xfce-probe2.log)"
echo "--- non-binary packages:"
grep -E "\[ebuild" /tmp/xfce-probe2.log | head -50
echo "--- errors/blocked:"
grep -n -E "blocked|ERROR|REQUIRED_USE|unmet|USE flag" /tmp/xfce-probe2.log | head -30
echo "--- totals:"
grep -E "Total:|Size of downloads|Size of" /tmp/xfce-probe2.log | tail -5
sync
'
rc=$?
umount -R "$MNT" || true
sync
echo "PROBE2_DONE rc=$rc"
poweroff -f
