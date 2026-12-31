#!/bin/bash
# real-install-chroot_T430.sh - full T430 installation inside chroot /mnt/gentoo.
# OpenRC system with kernel 6.1, NVIDIA 390.157, firmware, thinkfan, zram swap,
# performance tuning and minimal XFCE with NetworkManager, audio and power tools.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export TERM=linux
step() { echo; echo "### $*"; }
warn() { echo "WARN: $*"; }
die()  { echo "ERROR: $*"; exit 1; }

# Fail fast if a hardcoded package atom is missing or moved to another
# category in the current Portage tree (for example when upstream moves a package to a new category).
check_atoms() {
    REPO=/var/db/repos/gentoo
    [ -d "$REPO" ] || { warn "Portage tree not found; atom check skipped"; return 0; }
    local bad="" a c p alt
    for a in "$@"; do
        case "$a" in *'*'*|'$'*) continue ;; esac
        a="${a##*[<>=~]}"
        c="${a%%/*}"; p="${a#*/}"
        p="${p%%:*}"
        while printf '%s' "$p" | grep -qE -- '-[0-9][^-]*$'; do
            p=$(printf '%s' "$p" | sed -E 's/-[0-9][^-]*$//')
        done
        [ -d "$REPO/$c/$p" ] && continue
        bad="$bad $a"
        alt=$(find "$REPO" -maxdepth 2 -type d -name "$p" 2>/dev/null | sed "s|^$REPO/||" | tr '\n' ' ')
        if [ -n "$alt" ]; then
            echo "ERROR: package atom '$a' is not found. Correct atom: $alt" >&2
        else
            echo "ERROR: package atom '$a' is not found in the Portage tree" >&2
        fi
    done
    if [ -n "$bad" ]; then
        echo "ERROR: invalid package atoms:$bad" >&2
        return 1
    fi
    echo "Package atoms OK ($# checked)"
}

[ -f /etc/portage/make.conf ] || die "not running in target Gentoo chroot"
[ -d /root/T430-payload/assets ] || die "T430 payload assets are missing"
[ -f /root/configure_T430_chroot.sh ] || die "configure_T430_chroot.sh is missing"

# First pass: configs, binhost, @system exclusions, firmware, user and services.
bash /root/configure_T430_chroot.sh || die "T430 configure failed"
source /etc/profile 2>/dev/null || true

step "T430: sync Portage tree"
if [ -f /var/db/repos/gentoo/profiles/profiles.desc ] && [ -f /var/db/repos/gentoo/.sync-complete ]; then
    echo "Portage tree already present; skipping webrsync."
else
    [ -d /var/db/repos/gentoo ] || mkdir -p /var/db/repos/gentoo
    emerge-webrsync || emerge --sync || die "Portage tree sync failed"
    touch /var/db/repos/gentoo/.sync-complete
fi

step "T430: selecting console OpenRC profile"
PROFILE=$(eselect profile list | sed -n 's/^ *\[[0-9]*\] *\(default\/linux\/amd64\/[0-9.]*\) .*/\1/p' | tail -n1)
[ -n "$PROFILE" ] || die "cannot find base amd64 OpenRC profile"
eselect profile set "$PROFILE" || die "eselect profile set failed"
env-update || die "env-update failed"
source /etc/profile

step "T430: configuring @system source / binary policy"
# Re-run now that the Portage tree exists, to regenerate the @system list.
bash /root/configure_T430_chroot.sh >/tmp/t430-configure-second.log 2>&1 || warn "second configure pass had warnings"
grep -E 'EMERGE_DEFAULT_OPTS' /etc/portage/make.conf | head -2
# Keep only one EMERGE_DEFAULT_OPTS line and make sure it has exclusions.
EMERGE_OPTS=$(grep '^EMERGE_DEFAULT_OPTS=' /etc/portage/make.conf | tail -n1 | sed 's/^EMERGE_DEFAULT_OPTS="//; s/"$//')
[ -n "$EMERGE_OPTS" ] || EMERGE_OPTS="--getbinpkg --binpkg-respect-use=y --jobs=4 --load-average=4"
sed -i '/^EMERGE_DEFAULT_OPTS=/d' /etc/portage/make.conf
printf 'EMERGE_DEFAULT_OPTS="%s"\n' "$EMERGE_OPTS" >> /etc/portage/make.conf

step "T430: updating @system and @world (system compiled, rest binary)"
emerge -vuDN @world || die "@world update failed"
# The old bin-kernel is not used (kernel 6.1 is built manually).
emerge --deselect sys-kernel/gentoo-kernel-bin >/dev/null 2>&1 || true
HELPERS="app-laptop/thinkfan media-fonts/terminus-font sys-block/zram-init sys-kernel/linux-firmware sys-boot/grub net-misc/dhcpcd sys-fs/dosfstools sys-kernel/dracut dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake dev-util/pkgconf dev-debug/strace sys-process/lsof"
if grep -qE '[[:space:]]btrfs[[:space:]]' /etc/fstab 2>/dev/null; then
    HELPERS="$HELPERS sys-fs/btrfs-progs"
fi
# Accept the firmware license here too: do not rely on an earlier configure pass.
mkdir -p /etc/portage/package.license
if ! grep -qs '^sys-kernel/linux-firmware[[:space:]]' /etc/portage/package.license/*; then
    printf 'sys-kernel/linux-firmware linux-fw-redistributable\n' > /etc/portage/package.license/T430_linux_firmware
fi
# shellcheck disable=SC2086
check_atoms $HELPERS || die "invalid package atoms in HELPERS"
# shellcheck disable=SC2086
emerge --noreplace --getbinpkg --binpkg-respect-use=y $HELPERS || warn "some helper packages failed"

step "T430: kernel 6.1.196 sources (frozen version) and manual build"
KERNEL_VERSION=6.1.196
# Use ~ to accept an ebuild revision (-r1) of the same upstream 6.1.196.
emerge --noreplace "~sys-kernel/gentoo-sources-$KERNEL_VERSION" || die "cannot install gentoo-sources-$KERNEL_VERSION"
KSRC=$(ls -d /usr/src/linux-$KERNEL_VERSION* 2>/dev/null | sort -V | tail -n1)
[ -n "$KSRC" ] || die "kernel source directory not found"
ln -sfn "$KSRC" /usr/src/linux
cd /usr/src/linux || die "cannot enter $KSRC"
cp /root/T430-payload/assets/kernel.config .config || die "cannot copy kernel config"
# Embed all T430 firmware files directly in the kernel.
scripts/config --set-str EXTRA_FIRMWARE "iwlwifi-6000g2a-6.ucode brcm/BCM20702A1-0a5c-21e6.hcd regulatory.db regulatory.db.p7s"
scripts/config --set-str EXTRA_FIRMWARE_DIR "/lib/firmware"
scripts/config --disable DEBUG_INFO
scripts/config --disable DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT
scripts/config --disable DEBUG_INFO_DWARF4
scripts/config --disable DEBUG_INFO_DWARF5
scripts/config --disable DEBUG_INFO_NONE
scripts/config --enable DEBUG_INFO_NONE
scripts/config --enable CPU_FREQ_DEFAULT_GOV_PERFORMANCE
scripts/config --disable CPU_FREQ_DEFAULT_GOV_SCHEDUTIL
scripts/config --enable HIBERNATION
scripts/config --enable SUSPEND
make olddefconfig || die "make olddefconfig failed"
make -j4 bzImage modules || die "kernel build failed"
make modules_install || die "make modules_install failed"
KVER=$(make -s kernelrelease)
cp arch/x86/boot/bzImage "/boot/vmlinuz-$KVER" || die "cannot install kernel image"
cp .config "/boot/config-$KVER"
cp System.map "/boot/System.map-$KVER"
depmod "$KVER" || warn "depmod failed"
mkdir -p /etc/dracut.conf.d
# zram swap is used; no disk resume/hibernate config.
rm -f /etc/dracut.conf.d/10-resume.conf
# Without i18n_vars dracut prints: i18n_vars not set!
cat > /etc/dracut.conf.d/10-T430-i18n.conf <<'EOF'
# T430: keymap and console font variables for the dracut 10i18n module.
i18n_vars="/etc/conf.d/keymaps:keymap,windowkeys,extended_keymaps /etc/conf.d/consolefont:consolefont,consoletranslation"
EOF
dracut --force "/boot/initramfs-$KVER.img" "$KVER" || die "dracut failed"

step "T430: NVIDIA 390.157 from local distfile"
mkdir -p /var/cache/distfiles
cp /root/T430-payload/assets/NVIDIA-Linux-x86_64-390.157.run /var/cache/distfiles/ 2>/dev/null || warn "NVIDIA distfile already missing in payload"
# Console build: -X; when XFCE is installed, change USE flags as prepared.
mkdir -p /etc/portage/package.use
echo 'x11-drivers/nvidia-drivers -X -tools' > /etc/portage/package.use/T430_nvidia_console
emerge --noreplace =x11-drivers/nvidia-drivers-390.157 || die "nvidia-drivers 390.157 install failed"
# Keep kernel sources for future NVIDIA upgrades; /usr/src/linux points to them.

step "T430: minimal desktop and helpers"
[ -f /root/install_desktop_T430.sh ] || die "install_desktop_T430.sh is missing"
bash /root/install_desktop_T430.sh || die "install_desktop_T430.sh failed"

step "T430: GRUB UEFI (zram swap, no hibernation)"
# Suspend to RAM stays enabled; hibernate/resume is removed with disk swap.
if [ -f /etc/default/grub ]; then
    if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub; then
        grep -q 'mem_sleep_default=deep' /etc/default/grub || \
            sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"$/GRUB_CMDLINE_LINUX_DEFAULT="\1 mem_sleep_default=deep"/' /etc/default/grub
    elif grep -q '^#GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub; then
        sed -i 's|^#GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT="mem_sleep_default=deep"|' /etc/default/grub
    else
        echo 'GRUB_CMDLINE_LINUX_DEFAULT="mem_sleep_default=deep"' >> /etc/default/grub
    fi
    sed -i 's/[[:space:]]*resume=UUID=[^" ]*//g' /etc/default/grub 2>/dev/null || true
fi
mkdir -p /efi
grep -q ' /efi ' /proc/mounts || mount /efi || warn "cannot mount /efi"
grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=gentoo --removable || die "grub-install UEFI failed"
grub-mkconfig -o /boot/grub/grub.cfg || die "grub-mkconfig failed"
grep -q "vmlinuz-$KVER" /boot/grub/grub.cfg || die "new kernel missing in grub.cfg"

step "T430: final configuration pass"
bash /root/configure_T430_chroot.sh || warn "final configure pass had warnings"
echo "--- enabled services"; rc-update show | grep -E 'keymaps|hostname|zram-init|consolefont|thinkfan|local|dbus|elogind|polkitd|display-manager|NetworkManager|chronyd' || true
echo "--- swap"; swapon --show 2>/dev/null || true; grep -n swap /etc/fstab || true
echo "--- kernel"; ls -lh /boot/vmlinuz-* /boot/initramfs-*.img
echo "--- disk"; df -h /
echo "--- next steps (after first login)"
echo "1. eselect news read"
echo "2. dispatch-conf"
echo "3. eclean-dist --deep   (disk cleanup, keep some binpackages)"
echo "4. SSH keys: ssh-keygen -t ed25519; ssh-copy-id -p 44 user@<T430-IP>"
echo "5. btrfs snapshots: btrfs subvolume snapshot -r / /.snapshots/$(date +%F)"
echo "6. T430 kernel 6.1.196 is pinned: do NOT update it to another version"
sync
echo "T430_REAL_INSTALL_OK"
