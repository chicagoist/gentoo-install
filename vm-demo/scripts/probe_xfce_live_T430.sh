#!/bin/bash
# probe_xfce_live_T430.sh - live VM probe for minimal XFCE install on T430 target.
set -u
MNT=/mnt/gentoo
step() { echo; echo "### $*"; }
step "network"
ip -o link || true
ping -c 1 -W 3 10.0.2.2 >/dev/null 2>&1 && echo "gateway OK" || echo "gateway FAIL"
step "mount target"
mkdir -p "$MNT"
mount -t ext4 /dev/vdb1 "$MNT" || { echo "MOUNT_FAIL"; poweroff -f; }
cp /etc/resolv.conf "$MNT/etc/resolv.conf"
for d in dev proc sys run; do mount --rbind "/$d" "$MNT/$d"; done
step "chroot probe"
chroot "$MNT" /bin/bash -c '
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export TERM=linux
echo "--- date: $(date)"
echo "--- df:"; df -h /
echo "--- big dirs:"; du -sh /root/T430-payload /var/cache/binhost /var/db/repos/gentoo /usr /var 2>/dev/null
echo "--- payload:"; ls -lh /root/T430-payload | head -20
echo "--- binhost cache:"; find /var/cache/binhost -type f | head -10; du -sh /var/cache/binhost 2>/dev/null
echo "--- installed sys-fs:"; ls /var/db/pkg/sys-fs 2>/dev/null
echo "--- installed x11-base:"; ls /var/db/pkg/x11-base 2>/dev/null
echo "--- installed xfce-base:"; ls /var/db/pkg/xfce-base 2>/dev/null
echo "--- make.conf:"; cat /etc/portage/make.conf
echo "--- package.use:"; for f in /etc/portage/package.use/*; do echo "== $f"; cat "$f"; done
echo "--- USE:"; emerge --info 2>/dev/null | grep -E "^(USE|VIDEO_CARDS|INPUT_DEVICES|PORTAGE_BINHOST)="
echo "--- emerge pretend:"
emerge -pv --getbinpkg --binpkg-respect-use=y \
  x11-base/xorg-server x11-apps/xinit x11-drivers/xf86-input-libinput \
  x11-drivers/xf86-video-intel \
  xfce-base/xfce4-session xfce-base/xfwm4 xfce-base/xfce4-panel \
  xfce-base/xfce4-settings x11-terms/xfce4-terminal \
  > /tmp/xfce-probe.log 2>&1
rc=$?
echo "emerge pretend rc=$rc"
tail -n 12 /tmp/xfce-probe.log
echo "--- binary count: $(grep -c "\[binary" /tmp/xfce-probe.log)"
echo "--- source(ebuild) count: $(grep -c "\[ebuild" /tmp/xfce-probe.log)"
echo "--- non-binary packages:"
grep -E "\[ebuild" /tmp/xfce-probe.log | head -40
echo "--- blocked/errors:"
grep -n -E "blocked|ERROR|requires|USE" /tmp/xfce-probe.log | head -30
echo "--- size info:"
grep -E "Total:|Size of downloads|Space" /tmp/xfce-probe.log
sync
'
rc=$?
step "unmount"
umount -R "$MNT" || true
sync
echo "PROBE_DONE rc=$rc"
poweroff -f
