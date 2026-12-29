#!/bin/bash
# apply_T430_live.sh - runs in the live VM, mounts the existing target disk
# and applies the T430 configuration in chroot. No disk is created or resized.
set -u
MNT=/mnt/gentoo
LOG=/root/project/apply_T430.log
exec > >(tee -a "$LOG") 2>&1

step() { echo; echo "======================================================================"; echo "### $*"; echo "======================================================================"; }
die()  { echo "ERROR: $*"; echo "Log: $LOG"; exit 1; }

step "T430: preparing network in live VM"
printf 'nameserver 10.0.2.3\n' > /etc/resolv.conf
rc=0
read -r -t 10 _x || rc=$?
for i in $(seq 1 30); do
    if perl -MIO::Socket::INET -e '$s=IO::Socket::INET->new(PeerHost=>"10.0.2.2",PeerPort=>8000,Proto=>"tcp",Timeout=>3); exit($s?0:1)'; then
        break
    fi
    sleep 1
done

step "T430: downloading kernel/modules/nvidia/firmware payload"
PAYLOAD_URL=http://10.0.2.2:8000/t430-payload.tar.gz
curl -fL --retry 5 -o /tmp/t430-payload.tar.gz "$PAYLOAD_URL" || die "cannot download $PAYLOAD_URL"
ls -lh /tmp/t430-payload.tar.gz
rm -rf /tmp/t430-payload
tar -xzf /tmp/t430-payload.tar.gz -C /tmp || die "cannot extract payload"

step "T430: mounting existing target /dev/vdb1"
[ -b /dev/vdb1 ] || die "/dev/vdb1 not found"
if mountpoint -q "$MNT"; then umount -R "$MNT" || die "cannot unmount old $MNT"; fi
mkdir -p "$MNT"
mount -t ext4 /dev/vdb1 "$MNT" || die "cannot mount /dev/vdb1"
cp -L /etc/resolv.conf "$MNT/etc/resolv.conf"
for d in dev proc sys run; do
    mount --rbind "/$d" "$MNT/$d" || die "cannot bind-mount /$d"
done

step "T430: copying payload and scripts into target"
rm -rf "$MNT/root/T430-payload"
cp -a /tmp/t430-payload "$MNT/root/T430-payload" || die "cannot copy payload"
cp /root/configure_T430_chroot.sh "$MNT/root/configure_T430_chroot.sh" || die "cannot copy configure script"
chmod 0755 "$MNT/root/configure_T430_chroot.sh"
[ -f /root/project/gentoo_profile_T430.json ] && cp /root/project/gentoo_profile_T430.json "$MNT/root/T430-profile.json"

step "T430: running chroot configuration"
chroot "$MNT" /bin/bash /root/configure_T430_chroot.sh
rc=$?
if [ "$rc" -ne 0 ]; then
    echo "T430 configuration FAILED (exit $rc); target stays mounted at $MNT"
    exit 1
fi

sync
step "T430: unmounting and powering off"
umount -R "$MNT" || die "cannot unmount $MNT"
sync
echo "T430_APPLY_COMPLETE"
echo "Powering off in 5 seconds."
read -r -t 5 _x || true
sync
/sbin/openrc-shutdown -p now || poweroff -f
