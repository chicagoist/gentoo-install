#!/bin/bash
# configure_T430_chroot.sh - apply ThinkPad T430 configuration inside the
# target Gentoo system (run as root in chroot, or via apply_T430_live.sh).
# It is idempotent: it can configure a fresh install or an existing image.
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

[ -f /etc/portage/make.conf ] || die "not inside the target Gentoo system"
[ -d /etc ] || die "no /etc"

PAYLOAD=/root/T430-payload
PROFILE=/root/T430-profile.json
HOSTNAME_VALUE=chicagoist
TZ_VALUE=Europe/Berlin
LOCALE_VALUE=ru_RU.UTF-8
CONSOLE_FONT=ter-v16n
XKB_OPTIONS=grp:rctrl_rshift_toggle

step "T430: hostname, timezone, locale and console"
printf '%s\n' "$HOSTNAME_VALUE" > /etc/hostname
printf 'hostname="%s"\n' "$HOSTNAME_VALUE" > /etc/conf.d/hostname
if ! grep -qE "^[[:space:]]*127\.0\.1\.1[[:space:]]+$HOSTNAME_VALUE\b" /etc/hosts; then
    printf '127.0.1.1 %s\n' "$HOSTNAME_VALUE" >> /etc/hosts
fi
ln -sf "/usr/share/zoneinfo/$TZ_VALUE" /etc/localtime
printf '%s\n' "$TZ_VALUE" > /etc/timezone
grep -q "^$LOCALE_VALUE UTF-8" /etc/locale.gen 2>/dev/null || \
    printf '%s UTF-8\n' "$LOCALE_VALUE" >> /etc/locale.gen
locale-gen >/dev/null 2>&1 || warn "locale-gen failed"
mkdir -p /etc/env.d /etc/modprobe.d /etc/conf.d /etc/dracut.conf.d
cat > /etc/env.d/02locale <<EOF
LANG="$LOCALE_VALUE"
LC_COLLATE="$LOCALE_VALUE"
LC_MESSAGES="$LOCALE_VALUE"
EOF
env-update >/dev/null 2>&1 || warn "env-update failed"

cat > /etc/conf.d/keymaps <<'EOF'
# ThinkPad T430: US console keymap, UTF-8 locale and Cyrillic console font.
keymap="us"
windowkeys="yes"
extended_keymaps=""
EOF
cat > /etc/conf.d/consolefont <<EOF
consolefont="$CONSOLE_FONT"
consoletranslation=""
EOF
mkdir -p /etc/X11/xorg.conf.d
cat > /etc/X11/xorg.conf.d/20-keyboard-T430.conf <<EOF
# ThinkPad T430 X11 keyboard: us, de, ru. Toggle with right Ctrl + right Shift.
Section "InputClass"
    Identifier "T430 keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "us,de,ru"
    Option "XkbOptions" "$XKB_OPTIONS"
EndSection
EOF
mkdir -p /etc/portage/package.use
cp -f "$PAYLOAD/assets/T430_xfce.use" /etc/portage/package.use/T430_xfce 2>/dev/null || true
mkdir -p /usr/share/consolefonts
for f in "$PAYLOAD"/assets/font/*; do
    [ -f "$f" ] && cp -f "$f" /usr/share/consolefonts/
done

step "T430: Portage performance, binhost and @system source policy"
cat > /etc/portage/binrepos.conf/gentoo.conf <<'EOF'
[gentoo]
priority = 1
sync-uri = https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64
location = /var/cache/binhost/gentoo
verify-signature = true
EOF
mkdir -p /etc/portage/binrepos.conf
# Build the versionless @system atom list for --usepkg-exclude.
SYSTEM_EXCLUDES=""
if [ -d /var/db/repos/gentoo/profiles ]; then
    SYSTEM_EXCLUDES=$(emerge --pretend --quiet --usepkg=n --ignore-default-opts @system 2>/dev/null \
        | perl -ne 's/^\[[^]]*\]\s+//; s/\s.*//; s/-[0-9][^-]*(?:-r[0-9]+)?$//; print "$1 " if /^([A-Za-z0-9._+-]+\/[A-Za-z0-9._+-]+)$/' \
        | tr ' ' '\n' | sort -u | sed 's/^/--usepkg-exclude=/' | tr '\n' ' ')
fi
if [ -z "$SYSTEM_EXCLUDES" ]; then
    warn "@system exclude list is empty"
else
    echo "@system packages excluded from binary: $(printf '%s' "$SYSTEM_EXCLUDES" | wc -w)"
fi
# Kernel built manually and NVIDIA driver built from the local .run distfile.
KERNEL_EXCLUDES="--usepkg-exclude=sys-kernel/gentoo-sources --usepkg-exclude=sys-kernel/gentoo-kernel --usepkg-exclude=sys-kernel/gentoo-kernel-bin --usepkg-exclude=x11-drivers/nvidia-drivers"
EMERGE_OPTS="--getbinpkg --binpkg-respect-use=y --jobs=4 --load-average=4 $KERNEL_EXCLUDES $SYSTEM_EXCLUDES"
python3 - "$EMERGE_OPTS" <<'PY' || true
import sys, re
p='/etc/portage/make.conf'
s=open(p).read()
line='EMERGE_DEFAULT_OPTS="%s"' % sys.argv[1].strip()
if re.search(r'^EMERGE_DEFAULT_OPTS=.*$', s, re.M):
    s=re.sub(r'^EMERGE_DEFAULT_OPTS=.*$', line, s, flags=re.M)
else:
    s += '\n' + line + '\n'
open(p,'w').write(s)
PY
# Fallback if python3 is missing in the target.
if ! grep -q '^EMERGE_DEFAULT_OPTS=.*usepkg-exclude=sys-kernel/gentoo-sources' /etc/portage/make.conf; then
    sed -i '/^EMERGE_DEFAULT_OPTS=/d' /etc/portage/make.conf
    printf '%s\n' "$EMERGE_OPTS" | sed 's/^/EMERGE_DEFAULT_OPTS="/; s/$/"/' >> /etc/portage/make.conf
fi
cat >> /etc/portage/make.conf <<'EOF'

# --- ThinkPad T430 ---
CPU_FLAGS_X86="mmx sse sse2 sse3 ssse3 sse4_1 sse4_2 avx f16c popcnt aes"
VIDEO_CARDS="intel nvidia"
INPUT_DEVICES="libinput"
EOF
# Remove duplicate VIDEO_CARDS/INPUT_DEVICES/CPU_FLAGS_X86 earlier if present.
python3 - <<'PY' || true
p='/etc/portage/make.conf'
s=open(p).read()
parts=s.split('\n# --- ThinkPad T430 ---\n')
head, tail=parts[0], parts[1] if len(parts)>1 else ''
for k in ('CPU_FLAGS_X86=','VIDEO_CARDS=','INPUT_DEVICES='):
    head='\n'.join(l for l in head.splitlines() if not l.startswith(k))
open(p,'w').write(head+'\n# --- ThinkPad T430 ---\n'+tail)
PY
# The old "XFCE not installed" marker is obsolete: minimal XFCE is installed by
# install_desktop_T430.sh together with USE flags from package.use/T430_xfce.
rm -f /etc/portage/make.conf.T430_xfce
mkdir -p /etc/portage/package.unmask /etc/portage/package.accept_keywords /etc/portage/package.license
cat > /etc/portage/package.unmask/T430_nvidia_390.conf <<'EOF'
# NVIDIA 390.157 is the last driver for NVS 5400M (Fermi/Kepler legacy).
x11-drivers/nvidia-drivers:0/390
=x11-drivers/nvidia-drivers-390.157
EOF
cat > /etc/portage/package.accept_keywords/T430_nvidia_390.conf <<'EOF'
=x11-drivers/nvidia-drivers-390.157
EOF
# gentoo-sources 6.1 is masked and ~amd64 in current trees. T430 needs 6.1
# for nvidia-drivers 390.157. The kernel is FROZEN at 6.1.196: do not upgrade.
# Upstream version 6.1.196 may carry an ebuild revision (6.1.196-rN), so use
# the ~ atom for that exact upstream version (any -rN is still 6.1.196).
KERNEL_VERSION=6.1.196
KERNEL_ATOM="~sys-kernel/gentoo-sources-$KERNEL_VERSION"
mkdir -p /etc/portage/package.unmask /etc/portage/package.accept_keywords /etc/portage/package.mask
cat > /etc/portage/package.unmask/T430_kernel_6_1.conf <<EOF
# gentoo-sources 6.1 is masked in current trees; T430 needs it for NVIDIA 390.
$KERNEL_ATOM
EOF
cat > /etc/portage/package.accept_keywords/T430_kernel_6_1.conf <<EOF
$KERNEL_ATOM
EOF
cat > /etc/portage/package.mask/T430_kernel_6_1_pin.conf <<EOF
# T430: kernel is frozen at $KERNEL_VERSION. Do not upgrade to another version.
>=sys-kernel/gentoo-sources-6.1.197
<sys-kernel/gentoo-sources-$KERNEL_VERSION
EOF
cat > /etc/portage/package.license/T430_nvidia_390.conf <<'EOF'
x11-drivers/nvidia-drivers NVIDIA-r2
EOF
cat > /etc/portage/package.license/T430_linux_firmware <<'EOF'
# Generic firmware tree: redistribute license must be accepted explicitly.
sys-kernel/linux-firmware linux-fw-redistributable
EOF
# Console-only driver: no X integration, no nvidia-settings/gtk tools.
cat > /etc/portage/package.use/T430_nvidia_console <<'EOF'
x11-drivers/nvidia-drivers -X -tools
EOF
# Use local .run distfile for the NVIDIA ebuild.
DISTDIR=$(sed -n 's/^DISTDIR="\(.*\)"$/\1/p' /etc/portage/make.conf | tail -n1)
[ -n "$DISTDIR" ] || DISTDIR=/var/cache/distfiles
mkdir -p "$DISTDIR"
if [ -f "$PAYLOAD/assets/NVIDIA-Linux-x86_64-390.157.run" ]; then
    cp -f "$PAYLOAD/assets/NVIDIA-Linux-x86_64-390.157.run" "$DISTDIR/NVIDIA-Linux-x86_64-390.157.run"
    echo "NVIDIA distfile ready: $DISTDIR/NVIDIA-Linux-x86_64-390.157.run"
fi

step "T430: firmware and kernel 6.1 payload"
mkdir -p /lib/firmware/brcm
if [ -d "$PAYLOAD/assets/firmware" ]; then
    cp -a "$PAYLOAD/assets/firmware/." /lib/firmware/
fi
if [ -d "$PAYLOAD/modules" ]; then
    rm -rf /lib/modules/6.1.159-nvidia-legacy-390xx-390.157
    mkdir -p /lib/modules/6.1.159-nvidia-legacy-390xx-390.157
    cp -a "$PAYLOAD/modules/." /lib/modules/6.1.159-nvidia-legacy-390xx-390.157/
fi
KVER=""
for k in "$PAYLOAD"/vmlinuz-*; do
    [ -f "$k" ] || continue
    KVER=$(basename "$k" | sed 's/^vmlinuz-//')
    cp -f "$k" "/boot/vmlinuz-$KVER"
    [ -f "$PAYLOAD/config-$KVER" ] && cp -f "$PAYLOAD/config-$KVER" "/boot/config-$KVER"
    [ -f "$PAYLOAD/System.map-$KVER" ] && cp -f "$PAYLOAD/System.map-$KVER" "/boot/System.map-$KVER"
    break
done
if [ -z "$KVER" ]; then
    KVER=$(ls /boot/vmlinuz-* 2>/dev/null | head -n1 | sed 's|.*/vmlinuz-||')
fi
if [ -n "$KVER" ]; then
    # Free space: remove the old distribution kernel files.
    rm -f /boot/vmlinuz-6.18* /boot/initramfs-6.18* /boot/config-6.18* /boot/System.map-6.18*
    rm -rf /lib/modules/6.18*
    mkdir -p /etc/dracut.conf.d
    # zram swap is used instead of disk swap/hibernate: drop old resume config.
    rm -f /etc/dracut.conf.d/10-resume.conf
    # Without i18n_vars dracut prints: i18n_vars not set!
    cat > /etc/dracut.conf.d/10-T430-i18n.conf <<'EOF'
# T430: keymap and console font variables for the dracut 10i18n module.
i18n_vars="/etc/conf.d/keymaps:keymap,windowkeys,extended_keymaps /etc/conf.d/consolefont:consolefont,consoletranslation"
EOF
    if [ -f "$PAYLOAD/initramfs-$KVER.img" ] && [ ! -s "/boot/initramfs-$KVER.img" ]; then
        cp -f "$PAYLOAD/initramfs-$KVER.img" "/boot/initramfs-$KVER.img"
    fi
    if command -v dracut >/dev/null 2>&1; then
        depmod "$KVER" 2>/dev/null || warn "depmod failed"
        dracut --force "/boot/initramfs-$KVER.img" "$KVER" || {
            warn "dracut failed; trying host initramfs"
            [ -f "$PAYLOAD/initramfs-$KVER.img" ] && cp -f "$PAYLOAD/initramfs-$KVER.img" "/boot/initramfs-$KVER.img"
        }
    fi
    ls -lh "/boot/vmlinuz-$KVER" "/boot/initramfs-$KVER.img" 2>/dev/null
fi
# Firmware copies for runtime loading as well as built-in firmware.
cp -f /lib/firmware/iwlwifi-6000g2a-6.ucode /lib/firmware/ 2>/dev/null || true
cp -f /lib/firmware/brcm/BCM20702A1-0a5c-21e6.hcd /lib/firmware/brcm/ 2>/dev/null || true

step "T430: NVIDIA, fan control, suspend and hibernate configuration"
cp -f "$PAYLOAD/assets/10-thinkpad-fan.conf" /etc/modprobe.d/thinkpad.conf 2>/dev/null || \
    echo 'options thinkpad_acpi fan_control=1' > /etc/modprobe.d/thinkpad.conf
cp -f "$PAYLOAD/assets/10-nouveau-blacklist.conf" /etc/modprobe.d/T430-nouveau.conf 2>/dev/null || {
    echo 'blacklist nouveau' > /etc/modprobe.d/T430-nouveau.conf
    echo 'options nouveau modeset=0' >> /etc/modprobe.d/T430-nouveau.conf
}
cat > /etc/modprobe.d/T430-nvidia.conf <<'EOF'
# NVIDIA NVS 5400M with nvidia-drivers 390.157; Intel HD 4000 stays primary.
options nvidia NVreg_EnableMSI=1
EOF
cp -f "$PAYLOAD/assets/thinkfan.conf" /etc/thinkfan.conf 2>/dev/null || true
mkdir -p /etc/elogind
cat > /etc/elogind/sleep.conf <<'EOF'
[Sleep]
SuspendMode=deep
EOF
mkdir -p /etc/local.d
cat > /etc/local.d/10-T430-performance.start <<'EOF'
#!/bin/sh
# T430: performance CPU governor by default.
for g in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
    [ -w "$g" ] && echo performance > "$g"
done
exit 0
EOF
chmod 0755 /etc/local.d/10-T430-performance.start
# Kernel command line for GRUB: deep suspend and conservative resume defaults.
if [ -f /etc/default/grub ]; then
    if grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub; then
        grep -q 'mem_sleep_default=deep' /etc/default/grub || \
            sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"$/GRUB_CMDLINE_LINUX_DEFAULT="\1 mem_sleep_default=deep"/' /etc/default/grub
    elif grep -q '^#GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub; then
        sed -i 's|^#GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT="mem_sleep_default=deep"|' /etc/default/grub
    else
        echo 'GRUB_CMDLINE_LINUX_DEFAULT="mem_sleep_default=deep"' >> /etc/default/grub
    fi
fi

step "T430: base development tools (git, vim, gdb, cmake, pkgconf, strace, lsof)"
if ! command -v git >/dev/null 2>&1 || ! command -v vim >/dev/null 2>&1 || \
   ! command -v gdb >/dev/null 2>&1 || ! command -v cmake >/dev/null 2>&1 || \
   ! command -v pkg-config >/dev/null 2>&1 || ! command -v strace >/dev/null 2>&1 || \
   ! command -v lsof >/dev/null 2>&1; then
    echo "Installing development tools from binhost ..."
    if check_atoms dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
        dev-util/pkgconf dev-debug/strace sys-process/lsof; then
        emerge --noreplace --getbinpkg --binpkg-respect-use=y \
            dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
            dev-util/pkgconf dev-debug/strace sys-process/lsof || warn "development tools install failed"
    fi
fi

step "T430: packages required for font, fan control and zram"
if ! command -v setfont >/dev/null 2>&1; then
    warn "setfont not found (kbd package)"
fi
if [ ! -f /usr/share/consolefonts/ter-v16n.psf.gz ] && [ ! -f /usr/share/consolefonts/ter-v16n.psf ]; then
    echo "Installing media-fonts/terminus-font from binhost ..."
    emerge --noreplace --getbinpkg --binpkg-respect-use=y media-fonts/terminus-font || warn "terminus-font install failed"
fi
if [ ! -x /usr/sbin/thinkfan ] && [ ! -x /usr/bin/thinkfan ]; then
    echo "Installing app-laptop/thinkfan from binhost ..."
    emerge --noreplace --getbinpkg --binpkg-respect-use=y app-laptop/thinkfan || warn "thinkfan install failed"
fi
if [ ! -x /etc/init.d/zram-init ]; then
    echo "Installing sys-block/zram-init from binhost ..."
    emerge --noreplace --getbinpkg --binpkg-respect-use=y sys-block/zram-init || warn "zram-init install failed"
fi

step "T430: user user (temporary password gentoo; change with passwd)"
if ! id user >/dev/null 2>&1; then
    GROUPS=""
    for g in wheel audio video plugdev cdrom usb input bluetooth; do
        grep -q "^$g:" /etc/group && GROUPS="${GROUPS:+$GROUPS,}$g"
    done
    if [ -n "$GROUPS" ]; then
        useradd -m -s /bin/bash -G "$GROUPS" user || warn "useradd user failed"
    else
        useradd -m -s /bin/bash user || warn "useradd user failed"
    fi
    SALT=$(od -An -tx1 -N6 /dev/urandom 2>/dev/null | tr -d ' \n')
    [ -n "$SALT" ] || SALT=t430salt
    HASH=$(printf '%s' gentoo | openssl passwd -6 -salt "$SALT" -stdin 2>/dev/null)
    case "$HASH" in \$6\$*) usermod -p "$HASH" user ;; esac
fi
cat > /home/user/.xinitrc <<'EOF'
# startx fallback: start the session bus before XFCE (LightDM is the default).
if command -v dbus-launch >/dev/null 2>&1; then
    exec dbus-launch --exit-with-session startxfce4
fi
exec startxfce4
EOF
if id user >/dev/null 2>&1; then chown user:user /home/user/.xinitrc 2>/dev/null || true; fi

step "T430: zram swap instead of swapfile"
# Remove the old 1 GiB swapfile and its fstab entry; swap is created in RAM.
if [ -f /swapfile ]; then
    swapoff /swapfile 2>/dev/null || true
    rm -f /swapfile
fi
if [ -f /etc/fstab ]; then
    sed -i '/^[^#].*swap[[:space:]]/d; /^\/swapfile[[:space:]]/d' /etc/fstab
fi
cat > /etc/conf.d/zram-init <<'EOF'
# T430: swap in RAM via zram (created at boot, no disk swapfile/partition).
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
# 50% of RAM, clamped to 1024..8192 MB.
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
EOF
rc-update del swap boot >/dev/null 2>&1 || true
# zram-init post-install message: add it to the default runlevel.
rc-update add zram-init default >/dev/null 2>&1 || true
rc-update del zram-init boot >/dev/null 2>&1 || true

step "T430: OpenRC services"
for pair in "keymaps boot" "hostname boot" "consolefont boot" "dbus default" "elogind boot" "local default" "thinkfan default"; do
    set -- $pair
    svc=$1; runlevel=$2
    [ -x "/etc/init.d/$svc" ] && rc-update add "$svc" "$runlevel" >/dev/null 2>&1 || true
done
# dhcpcd is installed by stage3 but NetworkManager now owns the network.
# install_desktop_T430.sh enables NetworkManager, dbus, elogind, polkitd, chronyd.
rc-update del dhcpcd default >/dev/null 2>&1 || true
sed -i 's|^#\?rc_autostart_user=.*|rc_autostart_user="NO"|' /etc/rc.conf 2>/dev/null || true

step "T430: GRUB configuration"
if [ -n "$KVER" ] && command -v grub-mkconfig >/dev/null 2>&1; then
    grub-mkconfig -o /boot/grub/grub.cfg || warn "grub-mkconfig failed"
    grep -n "vmlinuz-$KVER" /boot/grub/grub.cfg | head -3 || warn "new kernel entry not found in grub.cfg"
fi

cat > /etc/T430-release <<EOF
model=ThinkPad T430
hostname=$HOSTNAME_VALUE
locale=$LOCALE_VALUE
kernel=$KVER
nvidia=390.157
xkb=us,de,ru
xkb_options=$XKB_OPTIONS
console_font=$CONSOLE_FONT
swap=zram
bluetooth=bluez+blueman
fonts=ubuntu-font-family
panel=ready-xfce4-panel-pavucontrol+blueman+nm-applet+xkb+battery+clock
display_manager=lightdm
zram_runlevel=default
wallpaper=/usr/share/backgrounds/T430/vim-cheatsheet.png
binhost=https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64
EOF

step "T430: checking Portage policy and NVIDIA atom"
if emerge --pretend --quiet @system >/tmp/t430-emerge-check.log 2>&1; then
    echo "Portage @system check OK (exclusions valid)"
else
    warn "Portage @system check failed"
    tail -n 5 /tmp/t430-emerge-check.log
fi
if emerge --pretend --quiet --usepkg=n --ignore-default-opts =x11-drivers/nvidia-drivers-390.157 >/tmp/t430-nvidia-check.log 2>&1; then
    echo "NVIDIA 390.157 atom is visible"
else
    warn "NVIDIA 390.157 atom check failed"
    grep -n 'nvidia-drivers' /var/db/repos/gentoo/profiles/package.mask 2>/dev/null | tail -n 5
    tail -n 12 /tmp/t430-nvidia-check.log
fi

step "T430 configuration summary"
cat /etc/T430-release
echo "--- locale"; locale 2>/dev/null | head -3 || true
echo "--- make.conf"; tail -n 20 /etc/portage/make.conf
echo "--- fstab"; cat /etc/fstab
echo "--- enabled services"; rc-update show 2>/dev/null | grep -E 'keymaps|hostname|zram-init|consolefont|thinkfan|local|dbus|elogind|polkitd|display-manager|NetworkManager|bluetooth|chronyd' || true
sync
echo "T430_CONFIGURE_OK"
