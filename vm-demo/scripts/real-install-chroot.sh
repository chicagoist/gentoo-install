#!/bin/bash
# Runs inside chroot /mnt/gentoo. Installs a bootable Gentoo console system
# according to gentoo_profile.json (console, OpenRC, GRUB BIOS).
set -u

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export TERM=linux

step() { echo; echo "### $*"; }
die()  { echo "ERROR: $*"; exit 1; }

step "Checking profile files and base configuration"
[ -f /etc/portage/make.conf ] || die "not running in the target Gentoo system"

step "Freeing disk space: removing old swapfile and failed build files"
if [ -f /swapfile ]; then
    echo "Removing old /swapfile"
    rm -f /swapfile || die "cannot remove old swapfile"
fi
rm -rf /var/tmp/portage/* 2>/dev/null || true

# Console target: use the profile defaults, without X or elogind USE flags.
# GRUB for BIOS (MBR) target, as selected in the profile.
if ! grep -q '^GRUB_PLATFORMS=' /etc/portage/make.conf; then
    echo 'GRUB_PLATFORMS="pc"' >> /etc/portage/make.conf
fi
# Use binary packages where they match the USE flags; build the rest from source.
sed -i 's|^EMERGE_DEFAULT_OPTS=.*|EMERGE_DEFAULT_OPTS="--getbinpkg --binpkg-respect-use=y --jobs=2 --load-average=4"|' /etc/portage/make.conf
grep -q '^EMERGE_DEFAULT_OPTS=' /etc/portage/make.conf || \
    echo 'EMERGE_DEFAULT_OPTS="--getbinpkg --binpkg-respect-use=y --jobs=2 --load-average=4"' >> /etc/portage/make.conf

# Generate an initramfs with installkernel/dracut.
mkdir -p /etc/portage/package.use
echo "sys-kernel/installkernel dracut" > /etc/portage/package.use/installkernel
echo "Kernel/initramfs package.use:"; cat /etc/portage/package.use/installkernel

step "Syncing the Portage tree (emerge-webrsync)"
# Only reuse a tree that finished syncing in an earlier run.
if [ -f /var/db/repos/gentoo/profiles/profiles.desc ] && [ -f /var/db/repos/gentoo/.sync-complete ]; then
    echo "Portage tree already present; skipping webrsync."
else
    rm -rf /var/db/repos/gentoo
    if ! emerge-webrsync; then
        echo "WARN: emerge-webrsync failed, trying emerge --sync"
        emerge --sync || die "Portage tree sync failed"
    fi
    touch /var/db/repos/gentoo/.sync-complete
fi

step "Configuring the Gentoo binary host (/etc/portage/binrepos.conf/gentoo.conf)"
BINHOST_URI="https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64"
mkdir -p /etc/portage/binrepos.conf
if [ ! -f /etc/portage/binrepos.conf/gentoo.conf ] || ! grep -qF "sync-uri = $BINHOST_URI" /etc/portage/binrepos.conf/gentoo.conf; then
    cat > /etc/portage/binrepos.conf/gentoo.conf <<EOF
[gentoo]
priority = 1
sync-uri = $BINHOST_URI
location = /var/cache/binhost/gentoo
verify-signature = true
EOF
    echo "Wrote /etc/portage/binrepos.conf/gentoo.conf"
else
    echo "binrepos.conf already points to $BINHOST_URI"
fi
cat /etc/portage/binrepos.conf/gentoo.conf

step "Selecting the console (base) OpenRC profile"
PROFILES=$(eselect profile list | sed -n 's/^ *\[[0-9]*\] *\(default\/linux\/amd64\/[^ ]*\) .*/\1/p')
# Base 23.0 profile is merged-usr (matches this stage3), console, OpenRC.
PROFILE=$(printf '%s\n' "$PROFILES" | grep -E '/amd64/[0-9.]+$' | grep -vE 'split-usr|systemd|desktop|gnome|plasma|musl|hardened|no-multilib|selinux' | tail -n 1)
if [ -z "$PROFILE" ]; then
    echo "Available profiles:"
    printf '%s\n' "$PROFILES"
    die "cannot find the merged-usr amd64 console OpenRC profile"
fi
echo "Selected profile: $PROFILE"
eselect profile set "$PROFILE" || die "eselect profile set failed"
env-update || die "env-update failed"
# shellcheck disable=SC1091
source /etc/profile

step "Updating @world for the console profile"
emerge -vuDN --getbinpkg --binpkg-respect-use=y @world || die "@world update failed"

step "Installing kernel, GRUB and network packages (console only)"
emerge -vu --getbinpkg --binpkg-respect-use=y \
    sys-kernel/gentoo-kernel-bin \
    sys-boot/grub \
    net-misc/dhcpcd \
    sys-kernel/dracut \
    dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
    dev-util/pkgconf dev-debug/strace sys-process/lsof \
    || die "package installation failed"
echo "Cleaning Portage build files to free disk space..."
rm -rf /var/tmp/portage/* 2>/dev/null || true

step "Creating the console user"
echo "This step asks for two different things:"
echo "  1) LOGIN NAME (username) - the name you type at the login prompt."
echo "  2) PASSWORD - asked twice after the login name."

NEW_USER=""
while :; do
    echo
echo "Step 1 of 2: enter the LOGIN NAME (username) only. Do NOT type a password here."
    printf 'LOGIN NAME (example: user): '
    NEW_USER=""
    IFS= read -r NEW_USER || true
    if [ -z "$NEW_USER" ]; then
        echo "No login name was entered. Please type a name and press Enter."
        continue
    fi
    if ! printf '%s' "$NEW_USER" | grep -Eq '^[a-z_][a-z0-9_-]{0,31}$'; then
        echo "Invalid login name '$NEW_USER'. Use lowercase letters, digits, '_' or '-', starting with a letter or '_'. Example: user"
        continue
    fi
    echo "Login name read: '$NEW_USER'"
    printf 'Is this login name correct? [Y/n]: '
    CONF=""
    IFS= read -r CONF || CONF="n"
    case "$CONF" in
        ""|y|Y|yes|YES) break ;;
        *) echo "OK, enter the login name again." ;;
    esac
done

echo
echo "Step 2 of 2: enter the PASSWORD for user '$NEW_USER'."
echo "The password is hidden while you type it. Type the SAME password twice."
P1=""; P2=""
while :; do
    P1=""
    printf 'PASSWORD for %s: ' "$NEW_USER"
    IFS= read -r -s P1 || true
    echo
    if [ -z "$P1" ]; then
        echo "Empty password is not allowed. Try again."
        continue
    fi
    P2=""
    printf 'REPEAT PASSWORD for %s: ' "$NEW_USER"
    IFS= read -r -s P2 || true
    echo
    if [ "$P1" != "$P2" ]; then
        echo "Passwords do not match. Try again."
        continue
    fi
    break
done
echo "Password accepted for user '$NEW_USER' (it is not shown)."

USER_GROUPS=""
for g in wheel audio video plugdev cdrom usb; do
    if grep -q "^$g:" /etc/group; then
        USER_GROUPS="${USER_GROUPS:+$USER_GROUPS,}$g"
    fi
done
if ! id "$NEW_USER" >/dev/null 2>&1; then
    if [ -n "$USER_GROUPS" ]; then
        useradd -m -s /bin/bash -G "$USER_GROUPS" "$NEW_USER" || die "useradd failed"
    else
        useradd -m -s /bin/bash "$NEW_USER" || die "useradd failed"
    fi
fi
# Set passwords directly with a SHA-512 hash (PAM pwquality rejects weak
# passwords in chpasswd non-interactively).
SALT=$(od -An -tx1 -N6 /dev/urandom 2>/dev/null | tr -d ' \n')
[ -n "$SALT" ] || SALT=gentoosalt
USER_HASH=$(printf '%s' "$P1" | openssl passwd -6 -salt "$SALT" -stdin 2>/dev/null)
case "$USER_HASH" in
    \$6\$*) ;;
    *) die "cannot hash password for $NEW_USER" ;;
 esac
usermod -p "$USER_HASH" "$NEW_USER" || die "cannot set password for $NEW_USER"
DEMO_HASH='$6$gentoosalt$YJ3s7nKii3f6infBlNm2/DDOpc/BMqZpmSBoDXaMvmo28zF8gsgSRuv9gChVzsD.t1M4IeNN3SvKWiLKPLr7t.'
usermod -p "$DEMO_HASH" root || die "cannot set root password"
echo "Console user created: LOGIN NAME '$NEW_USER', groups: ${USER_GROUPS:-none}."
echo "Login with LOGIN NAME '$NEW_USER' and the PASSWORD you entered."
echo "Root login is root with password gentoo."

step "Enabling OpenRC services"
rc-update add dhcpcd default || true
rc-update add keymaps boot || true
rc-update add hostname boot || true
rc-update add swap boot || true
# Console only: no elogind/XDG_RUNTIME_DIR, so disable OpenRC user services.
sed -i 's|^#\\?rc_autostart_user=.*|rc_autostart_user="NO"|' /etc/rc.conf
grep -q '^rc_autostart_user=' /etc/rc.conf || echo 'rc_autostart_user="NO"' >> /etc/rc.conf

step "Creating a swapfile (limited for the small target disk)"
AVAIL_MB=$(df -Pm / | awk 'NR==2 {print $4}')
SWAP_MB=0
if [ "${AVAIL_MB:-0}" -ge 1800 ]; then
    SWAP_MB=1024
elif [ "${AVAIL_MB:-0}" -ge 900 ]; then
    SWAP_MB=512
elif [ "${AVAIL_MB:-0}" -ge 400 ]; then
    SWAP_MB=256
fi
if [ "$SWAP_MB" -gt 0 ]; then
    echo "Free space: ${AVAIL_MB} MiB; creating ${SWAP_MB} MiB swapfile"
    dd if=/dev/zero of=/swapfile bs=1M count="$SWAP_MB" status=none || die "swapfile creation failed"
    chmod 0600 /swapfile
    mkswap /swapfile || die "mkswap failed"
    grep -q '^/swapfile' /etc/fstab || echo -e "/swapfile\tnone\tswap\tsw\t0\t0" >> /etc/fstab
else
    echo "WARN: only ${AVAIL_MB:-0} MiB free; skipping swapfile"
    sed -i '/^\/swapfile/d' /etc/fstab
fi

step "Checking kernel and initramfs in /boot"
ls -lh /boot
KVER=$(basename "$(ls /boot/vmlinuz-* 2>/dev/null | head -n 1)" 2>/dev/null | sed 's/^vmlinuz-//')
if [ -z "$KVER" ]; then
    die "no /boot/vmlinuz-* found after installing gentoo-kernel-bin"
fi
echo "Kernel version: $KVER"
if ! ls /boot/initramfs-"$KVER"* >/dev/null 2>&1; then
    echo "WARN: no initramfs found; generating with dracut"
    dracut --force /boot/initramfs-"$KVER".img "$KVER" || die "dracut failed"
fi

step "Installing GRUB for BIOS on /dev/vdb"
grub-install --target=i386-pc /dev/vdb || die "grub-install failed"
grub-mkconfig -o /boot/grub/grub.cfg || die "grub-mkconfig failed"
grep -q 'vmlinuz' /boot/grub/grub.cfg || die "GRUB menu has no kernel entry"

step "Checking final configuration"
echo "--- /etc/fstab"; cat /etc/fstab
echo "--- /etc/hostname"; cat /etc/hostname
echo "--- make.conf tail"; tail -n 12 /etc/portage/make.conf
echo "--- enabled services"; rc-update show | grep -E 'dhcpcd|keymaps|hostname|swap' || true
echo "--- disk usage"; df -h /
sync
echo
echo "REAL_INSTALL_OK"
