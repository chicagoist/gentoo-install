#!/bin/bash
# Runs in the live VM after the demo profile is saved. Shows the next-steps
# plan, mounts the target disk and runs the real installation in a chroot.
set -u

MNT=/mnt/gentoo
LOG=/root/project/real-install.log
exec > >(tee -a "$LOG") 2>&1

step() { echo; echo "======================================================================"; echo "### $*"; echo "======================================================================"; }
die()  { echo; echo "ERROR: $*"; echo "Log: $LOG"; exit 1; }

clear
step "Gentoo real installation: plan for the next steps (console)"
cat <<'EOF'
 1. Mount the installed target /dev/vdb1 on /mnt/gentoo.
 2. Bind-mount /dev, /proc, /sys, /run and copy DNS settings for the chroot.
 3. Sync Portage (emerge-webrsync) and select the console OpenRC profile
    (default/linux/amd64/23.0).
 4. Update @world for the console profile (no X/elogind desktop flags).
 5. Emerge gentoo-kernel-bin, GRUB (BIOS) and dhcpcd.
 6. Keep console keymap (us), locale (ru_RU.UTF-8), hostname and timezone
    (Europe/Berlin) from the profile.
 7. Create the console user: the script asks for a LOGIN NAME, then for the
    PASSWORD twice (root keeps password gentoo). Enable OpenRC services:
    dhcpcd, keymaps, hostname, swap.
 8. Create a swapfile up to 1 GiB (limited because the target disk is small).
 9. Install GRUB to /dev/vdb and write /boot/grub/grub.cfg.
10. Unmount the target, sync and power off the live VM.
11. Boot the target disk alone: Gentoo -> GRUB -> console login
    (root/gentoo, gentoo/gentoo).

This is the console variant: Xorg, LightDM and Xfce are NOT installed.
Heavy optional apps from the profile (firefox, chromium, libreoffice,
rust, llvm, qtwebengine, webkit-gtk) are NOT installed.
They are large; install them later with emerge if needed.

All output is written to /root/project/real-install.log.
EOF
echo
printf 'Installing in 20 seconds. Press Enter to start now, or Ctrl-C to cancel. '
rc=0
read -r -t 20 _x || rc=$?
if [ "$rc" -ge 128 ] && [ "$rc" -ne 142 ]; then
    echo
    echo "Cancelled. You are back in the shell."
    exit 0
fi
echo

[ -s /root/project/gentoo_profile.json ] || die "profile /root/project/gentoo_profile.json not found"
[ -b /dev/vdb1 ] || die "target partition /dev/vdb1 not found"

step "Waiting for network access"
# Stop dhcpcd: it can rewrite resolv.conf and break DNS in the live VM.
rc-service dhcpcd stop >/dev/null 2>&1 || true
ok=0
for _i in $(seq 1 30); do
    if perl -MIO::Socket::INET -e '$s=IO::Socket::INET->new(PeerHost=>"www.gentoo.org",PeerPort=>443,Proto=>"tcp",Timeout=>5); exit($s?0:1)'; then
        ok=1; break
    fi
    printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf
    sleep 1
done
[ "$ok" = 1 ] || die "no network access to www.gentoo.org"
echo "Network OK."

step "Checking target disk size (grow partition and filesystem if needed)"
DISK=/dev/vdb
PART=/dev/vdb1
DISK_SECTORS=$(blockdev --getsz "$DISK" 2>/dev/null || echo 0)
PART_START=$(cat /sys/class/block/vdb1/start 2>/dev/null || echo 0)
PART_SIZE=$(cat /sys/class/block/vdb1/size 2>/dev/null || echo 0)
if [ "$DISK_SECTORS" -gt 0 ] && [ "$PART_SIZE" -gt 0 ]; then
    PART_END=$((PART_START + PART_SIZE))
    echo "Disk sectors: $DISK_SECTORS; partition ends at: $PART_END"
    if [ "$PART_END" -lt $((DISK_SECTORS - 2048)) ]; then
        echo "Growing /dev/vdb1 to fill the disk..."
        echo ', +' | sfdisk --force --no-reread -N 1 "$DISK" || die "sfdisk grow failed"
        partx -u "$DISK" 2>/dev/null || true
        blockdev --rereadpt "$DISK" 2>/dev/null || true
        sleep 2
        e2fsck -fy "$PART" >/tmp/e2fsck-grow.log 2>&1 || true
        resize2fs "$PART" || die "resize2fs failed"
    else
        echo "Partition already uses the full disk."
    fi
fi

step "Mounting target /dev/vdb1 on $MNT"
if mountpoint -q "$MNT"; then
    umount -R "$MNT" || die "cannot unmount old $MNT"
fi
mkdir -p "$MNT"
mount -t ext4 /dev/vdb1 "$MNT" || die "cannot mount /dev/vdb1"
cp -L /etc/resolv.conf "$MNT/etc/resolv.conf"
for d in dev proc sys run; do
    mount --rbind "/$d" "$MNT/$d" || die "cannot bind-mount /$d"
done
cp /root/real-install-chroot.sh "$MNT/root/real-install-chroot.sh" || die "cannot copy chroot script"
chmod 0755 "$MNT/root/real-install-chroot.sh"
cp /root/project/install.log "$MNT/root/install-from-profile.log" 2>/dev/null || true
cp /root/project/gentoo_profile.json "$MNT/root/gentoo_profile.json" 2>/dev/null || true

step "Running real installation in chroot"
chroot "$MNT" /bin/bash /root/real-install-chroot.sh
rc=$?
if [ "$rc" -ne 0 ]; then
    cp "$LOG" "$MNT/root/real-install.log" 2>/dev/null || true
    echo
    echo "REAL INSTALL FAILED (exit code $rc). Target is still mounted at $MNT."
    echo "Target is left mounted for inspection. Check $LOG and the messages above."
    echo "Shell commands: chroot $MNT /bin/bash ; umount -R $MNT"
    exit 1
fi

cp "$LOG" "$MNT/root/real-install.log" 2>/dev/null || true
sync
step "Unmounting target and syncing"
umount -R "$MNT" || die "cannot unmount $MNT"
sync
echo "REAL INSTALL COMPLETE"
echo "Target /dev/vdb1 is ready: Gentoo console, kernel, GRUB, dhcpcd."
echo "Login: root / gentoo, or the console user and password you entered."
echo "Next boot: start QEMU with target.qcow2 only (no live base.img)."
echo
echo "Powering off the live VM in 10 seconds. Press Enter to power off now."
read -r -t 10 _x || true
sync
/sbin/openrc-shutdown -p now || poweroff -f
