#!/bin/sh
# Copied to /etc/local.d/demo-verify.start on the installed target.
# Prints the applied profile values and powers the VM off.
exec > /dev/ttyS0 2>&1

echo
echo "######################################################################"
echo "# INSTALLED GENTOO - PROFILE VERIFICATION"
echo "######################################################################"
echo "--- OS release ---"
head -3 /etc/os-release
echo "--- hostname ---"
hostname
cat /etc/hostname
cat /etc/conf.d/hostname
echo "--- timezone ---"
cat /etc/timezone
readlink /etc/localtime
date -u
echo "--- locale ---"
locale 2>/dev/null | head -4
grep -v '^#' /etc/locale.gen
echo "--- keymap ---"
cat /etc/conf.d/keymaps
echo "--- make.conf (profile block) ---"
tail -5 /etc/portage/make.conf
echo "--- swapfile ---"
swapon --show
ls -lh /swapfile
free -m | head -2
echo "--- fstab ---"
cat /etc/fstab
echo "--- partition and filesystem ---"
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL /dev/vda
echo "--- root mount ---"
grep -E ' / | /proc | /sys | /dev ' /proc/mounts | head -6
echo "--- runlevel services installed by installer ---"
ls /etc/runlevels/boot 2>/dev/null | tr '\n' ' '; echo
echo "######################################################################"
echo "# INSTALLED PHASE DONE"
echo "######################################################################"
sync
poweroff -f
