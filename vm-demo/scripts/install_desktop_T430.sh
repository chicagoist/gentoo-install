#!/bin/bash
# install_desktop_T430.sh - install the minimal modern XFCE desktop and
# system helpers for ThinkPad T430 (run as root inside the target system).
# Idempotent: configures USE flags, services, sudo, zram swap and microcode.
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

step "T430 desktop: USE flags, licenses and package list"
mkdir -p /etc/portage/package.use /etc/portage/package.license
cat > /etc/portage/package.use/T430_xfce <<'EOF'
# Minimal XFCE + modern desktop packages for ThinkPad T430 (VM: VIDEO_CARDS=intel).
x11-base/xorg-server elogind udev xorg
# X: installs xinitrc.d/80-dbus and enables X11 dbus autolaunch for XFCE sessions.
sys-apps/dbus X
media-libs/mesa X llvm opengl proprietary-codecs sysprof vulkan wayland zstd -debug -lm-sensors -opencl -test -unwind -vaapi -valgrind
x11-libs/libdrm -doc -test -tools -udev -valgrind
x11-drivers/xf86-input-libinput
x11-libs/gtk+ X
x11-libs/gtk+:3 X
x11-libs/cairo X
media-libs/freetype harfbuzz
media-libs/libglvnd X
sys-auth/pambase elogind
sys-auth/elogind acl pam -policykit -audit -cgroup-hybrid -debug -doc -selinux -test
xfce-base/libxfce4windowing X
xfce-base/xfce4-session X -elogind -policykit -xscreensaver
xfce-base/xfwm4 X
xfce-base/xfce4-panel X -dbusmenu -introspection
xfce-base/xfdesktop X -wayland -libnotify
xfce-base/xfce4-settings X
xfce-base/xfce4-appfinder X
xfce-base/libxfce4ui X
xfce-base/exo X
xfce-base/garcon X
x11-terms/xfce4-terminal X
# NetworkManager + applet (Wi-Fi: wpa_supplicant/iw; no ModemManager/PPP/Bluetooth)
net-misc/networkmanager elogind policykit dhcpcd wifi wext tools -modemmanager -ppp -bluetooth -audit -teamd -ovs -iptables -nftables -nbft -psl -resolvconf -syslog -selinux -systemd -vala -gtk-doc -debug -test -ofono -connection-sharing -clat
gnome-extra/nm-applet -appindicator -modemmanager -teamd -selinux
net-wireless/wpa_supplicant dbus
# Polkit, udisks, gvfs and sudo
sys-auth/polkit elogind -systemd -examples -pam -selinux
sys-fs/udisks elogind -systemd -lvm -smart -debug
gnome-base/gvfs udisks udev elogind -gcr -keyring -gnome-online-accounts -archive -afp -bluray -cdda -fuse -gphoto2 -ios -mtp -nfs -onedrive -policykit -samba -sftp -systemd -zeroconf -http
app-admin/sudo -sendmail
# Home firewall (UFW, IPv6; no examples)
net-firewall/ufw ipv6 -examples
# Thunar: udisks + volman; no trash plugin/exif/libnotify/pcre
xfce-base/thunar udisks -exif -introspection -libnotify -pcre -trash-panel-plugin
xfce-base/thunar-volman -libnotify
xfce-base/tumbler jpeg -curl -epub -ffmpeg -gstreamer -gtk-doc -odf -pdf -raw
x11-themes/elementary-xfce-icon-theme
# Power management and screensaver
xfce-base/xfce4-power-manager X policykit -wayland
sys-power/upower elogind -systemd
xfce-extra/xfce4-screensaver X elogind -systemd -wayland -pam
# Audio: PulseAudio only (PipeWire is not installed to avoid a duplicate stack)
xfce-extra/xfce4-pulseaudio-plugin -keybinder -libcanberra -libnotify
media-sound/pulseaudio-daemon X dbus glib elogind -alsa-plugin -systemd -valgrind bluetooth -equalizer -fftw -gstreamer -jack -lirc -aptx -ldac -ofono-headset -oss -sox -ssl -tcpd -webrtc-aec -zeroconf -system-wide
media-libs/libpulse X dbus glib -systemd -valgrind -gtk -selinux
# Sound mixer, keyboard layout widget, Bluetooth manager and Ubuntu fonts
media-sound/pavucontrol -sound
# pavucontrol -> gtkmm:4 -> cairomm[X=] must match cairo[X].
dev-cpp/cairomm X
xfce-extra/xfce4-xkb-plugin -libnotify
net-wireless/bluez -systemd -cups
net-wireless/blueman policykit pulseaudio nls -network -selinux
app-crypt/gcr gtk
sys-firmware/intel-microcode initramfs
x11-drivers/nvidia-drivers -X
# LightDM starts the XFCE session; the session bus is started first.
x11-misc/lightdm X elogind gtk -qt6 -introspection -vala -audit -non-root -systemd
x11-misc/lightdm-gtk-greeter -appindicator
# Generic firmware tree for Wi-Fi, Bluetooth and GPU (kernel embeds T430 files).
sys-kernel/linux-firmware -initramfs -dist-kernel -saveconfig
EOF
cat > /etc/portage/package.license/T430_intel_microcode <<'EOF'
sys-firmware/intel-microcode intel-ucode
media-fonts/ubuntu-font-family UbuntuFontLicense-1.0
sys-kernel/linux-firmware linux-fw-redistributable
EOF

DESKTOP_PKGS="
x11-base/xorg-server x11-apps/xinit x11-apps/xauth
x11-drivers/xf86-input-libinput sys-apps/dbus
x11-misc/lightdm x11-misc/lightdm-gtk-greeter
xfce-base/xfce4-session xfce-base/xfwm4 xfce-base/xfce4-panel
xfce-base/xfce4-settings xfce-base/xfce4-appfinder xfce-base/xfdesktop
xfce-base/thunar x11-terms/xfce4-terminal
net-misc/networkmanager gnome-extra/nm-applet
net-wireless/wpa_supplicant net-wireless/iw
sys-auth/polkit xfce-base/xfce4-polkit
net-misc/chrony media-sound/alsa-utils
media-sound/pulseaudio-daemon xfce-extra/xfce4-pulseaudio-plugin
media-sound/pavucontrol xfce-extra/xfce4-xkb-plugin
net-wireless/bluez net-wireless/blueman
media-fonts/ubuntu-font-family x11-apps/xrandr
xfce-base/xfce4-power-manager sys-power/upower xfce-extra/xfce4-battery-plugin
xfce-extra/xfce4-screensaver
sys-fs/udisks gnome-base/gvfs
xfce-base/thunar-volman xfce-base/tumbler
x11-themes/elementary-xfce-icon-theme
app-admin/sudo sys-firmware/intel-microcode sys-kernel/linux-firmware
sys-block/zram-init app-misc/fastfetch
app-admin/sysklogd app-portage/gentoolkit
net-misc/openssh net-firewall/ufw
dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake
dev-util/pkgconf dev-debug/strace sys-process/lsof
"

step "T430 desktop: emerge minimal desktop and helpers"
# Old unused bin-kernel and old XFCE marker files are not needed.
emerge --deselect sys-kernel/gentoo-kernel-bin >/dev/null 2>&1 || true
rm -f /etc/portage/make.conf.T430_xfce
# shellcheck disable=SC2086
check_atoms $DESKTOP_PKGS || die "invalid package atoms in DESKTOP_PKGS"
# shellcheck disable=SC2086
emerge --getbinpkg --binpkg-respect-use=y $DESKTOP_PKGS
rc=$?
[ "$rc" -eq 0 ] || die "emerge failed with rc=$rc"

step "T430 desktop: sudo for wheel"
mkdir -p /etc/sudoers.d
cat > /etc/sudoers.d/10-wheel <<'EOF'
%wheel ALL=(ALL:ALL) ALL
EOF
chmod 0440 /etc/sudoers.d/10-wheel
if id user >/dev/null 2>&1; then
    ADD_GROUPS=""
    for g in wheel audio cdrom video usb input plugdev bluetooth; do
        grep -q "^$g:" /etc/group && ADD_GROUPS="${ADD_GROUPS:+$ADD_GROUPS,}$g"
    done
    [ -n "$ADD_GROUPS" ] && usermod -aG "$ADD_GROUPS" user 2>&1 || true
fi

step "T430 desktop: SSH on port 44 and home firewall (UFW)"
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/10-T430.conf <<'EOF'
Port 44
PasswordAuthentication yes
PermitRootLogin no
EOF
if [ -f /etc/ssh/sshd_config ] && ! grep -q '^Include /etc/ssh/sshd_config.d' /etc/ssh/sshd_config; then
    sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config
fi
ssh-keygen -A >/dev/null 2>&1 || true
if id user >/dev/null 2>&1; then
    install -d -m 0700 -o user -g user /home/user/.ssh 2>/dev/null || mkdir -p /home/user/.ssh
    [ -f /home/user/.ssh/authorized_keys ] || install -m 0600 -o user -g user /dev/null /home/user/.ssh/authorized_keys 2>/dev/null || true
fi
[ -x /etc/init.d/sshd ] && rc-update add sshd default >/dev/null 2>&1 || true

# Home firewall: deny incoming, allow outgoing (browser, mail, torrents,
# messengers, Zoom, etc.); allow only SSH on port 44.
if command -v ufw >/dev/null 2>&1; then
    ufw default deny incoming >/dev/null 2>&1 || true
    ufw default allow outgoing >/dev/null 2>&1 || true
    ufw allow 44/tcp >/dev/null 2>&1 || true
    ufw logging low >/dev/null 2>&1 || true
    ufw --force enable >/dev/null 2>&1 || true
fi
if [ -f /etc/ufw/ufw.conf ]; then
    sed -i 's/^ENABLED=.*/ENABLED=yes/' /etc/ufw/ufw.conf
fi
# In a chroot ufw cannot apply rules; save the SSH rule directly if needed.
if [ -f /etc/ufw/user.rules ] && ! grep -q -- '--dport 44 -j ACCEPT' /etc/ufw/user.rules; then
    sed -i '/^### END RULES ###/i ### tuple ### allow tcp 44 0.0.0.0/0 any 0.0.0.0/0 in\n-A ufw-user-input -p tcp --dport 44 -j ACCEPT' /etc/ufw/user.rules
fi
if [ -f /etc/ufw/user6.rules ] && ! grep -q -- '--dport 44 -j ACCEPT' /etc/ufw/user6.rules; then
    sed -i '/^### END RULES ###/i ### tuple ### allow tcp 44 ::/0 any ::/0 in\n-A ufw6-user-input -p tcp --dport 44 -j ACCEPT' /etc/ufw/user6.rules
fi
[ -x /etc/init.d/ufw ] && rc-update add ufw boot >/dev/null 2>&1 || true

step "T430 desktop: panel, widgets, Ubuntu fonts and Vim wallpaper"
ASSET_DIR=""
for d in /root/T430-payload/assets /root/assets/T430 /assets/T430 "$(dirname "$0")/../assets/T430"; do
    if [ -f "$d/xfce4-panel.xml" ] && [ -f "$d/vim-cheatsheet.png" ]; then
        ASSET_DIR="$d"
        break
    fi
done

# Prefer Ubuntu and Ubuntu Mono everywhere (XFCE, terminal, GTK apps).
mkdir -p /etc/fonts
cat > /etc/fonts/local.conf <<'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <alias><family>sans-serif</family><prefer><family>Ubuntu</family></prefer></alias>
  <alias><family>serif</family><prefer><family>Ubuntu</family></prefer></alias>
  <alias><family>monospace</family><prefer><family>Ubuntu Mono</family></prefer></alias>
</fontconfig>
EOF
command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true

mkdir -p /usr/share/backgrounds/T430
if [ -n "$ASSET_DIR" ]; then
    cp -f "$ASSET_DIR/vim-cheatsheet.png" /usr/share/backgrounds/T430/vim-cheatsheet.png
    chmod 0644 /usr/share/backgrounds/T430/vim-cheatsheet.png
    if [ -f "$ASSET_DIR/vim-cheatsheet-ru.png" ]; then
        cp -f "$ASSET_DIR/vim-cheatsheet-ru.png" /usr/share/backgrounds/T430/vim-cheatsheet-ru.png
        chmod 0644 /usr/share/backgrounds/T430/vim-cheatsheet-ru.png
    fi
    cp -f "$ASSET_DIR/set-wallpaper_T430.sh" /usr/local/bin/T430-set-wallpaper
    chmod 0755 /usr/local/bin/T430-set-wallpaper
else
    warn "T430 wallpaper/panel assets not found; panel and wallpaper are not configured"
fi

mkdir -p /etc/fastfetch
if [ -n "$ASSET_DIR" ] && [ -f "$ASSET_DIR/fastfetch.jsonc" ]; then
    cp -f "$ASSET_DIR/fastfetch.jsonc" /etc/fastfetch/config.jsonc
    chmod 0644 /etc/fastfetch/config.jsonc
else
    warn "fastfetch config asset not found"
fi

mkdir -p /etc/xdg/autostart
cat > /etc/xdg/autostart/T430-wallpaper.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=T430 Vim wallpaper
Comment=Set the Vim cheat sheet as the XFCE desktop wallpaper
Exec=/usr/local/bin/T430-set-wallpaper
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

if id user >/dev/null 2>&1; then
    XDG_DIR=/home/user/.config/xfce4/xfconf/xfce-perchannel-xml
    mkdir -p "$XDG_DIR"
    if [ -n "$ASSET_DIR" ]; then
        cp -f "$ASSET_DIR/xfce4-panel.xml" "$XDG_DIR/xfce4-panel.xml"
        cp -f "$ASSET_DIR/xfce4-desktop.xml" "$XDG_DIR/xfce4-desktop.xml"
        cp -f "$ASSET_DIR/xsettings.xml" "$XDG_DIR/xsettings.xml"
    else
        warn "panel XML asset is missing"
    fi
    chown -R user:user /home/user/.config
fi
# Bluetooth manager and network applet are started by XFCE autostart from
# /etc/xdg/autostart (nm-applet, blueman-applet) and appear in the systray.
if [ -x /usr/bin/nm-applet ] || [ -x /usr/local/bin/nm-applet ]; then :; else warn "nm-applet binary not found"; fi
if [ -x /usr/bin/blueman-applet ] || [ -x /usr/local/bin/blueman-applet ]; then :; else warn "blueman-applet binary not found"; fi

step "T430 desktop: zram swap instead of swapfile/partition"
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
rm -f /etc/local.d/10-T430-resume.start 2>/dev/null || true
if [ -x /etc/init.d/zram-init ]; then
    # The zram-init post-install message and upstream use the default runlevel.
    rc-update add zram-init default >/dev/null 2>&1 || true
    rc-update del zram-init boot >/dev/null 2>&1 || true
fi
rc-update del swap boot >/dev/null 2>&1 || true

step "T430 desktop: LightDM with XFCE session"
mkdir -p /etc/lightdm
cat > /etc/lightdm/lightdm.conf <<'EOF'
# T430: LightDM greeter starts the XFCE session with the session D-Bus.
[LightDM]
# NVIDIA 390 (real T430): if LightDM fails to start X, this value must be false.
logind-check-graphical=false
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
# Gentoo has no lightdm-session: use the packaged wrapper /etc/lightdm/Xsession.
session-wrapper=/etc/lightdm/Xsession
EOF
cat > /etc/conf.d/display-manager <<'EOF'
# Display manager service (OpenRC, gui-libs/display-manager-init).
DISPLAYMANAGER="lightdm"
EOF
# The startx fallback also launches the session bus (fixes the old
# 'xfce4-session: Failed to register: Timeout was reached' error).
if id user >/dev/null 2>&1; then
    cat > /home/user/.xinitrc <<'EOF'
if command -v dbus-launch >/dev/null 2>&1; then
    exec dbus-launch --exit-with-session startxfce4
fi
exec startxfce4
EOF
    chown user:user /home/user/.xinitrc 2>/dev/null || true
fi

step "T430 desktop: services"
for pair in "dbus default" "elogind boot" "display-manager default" "NetworkManager default" "bluetooth default" "chronyd default" "sysklogd default" "thinkfan default" "local default"; do
    set -- $pair
    if [ -x "/etc/init.d/$1" ]; then
        rc-update add "$1" "$2" >/dev/null 2>&1 || true
    else
        warn "init script not found: $1"
    fi
done
# Newer sys-auth/polkit has no OpenRC init script: polkitd is D-Bus activated.
if [ -x /etc/init.d/polkitd ]; then
    rc-update add polkitd default >/dev/null 2>&1 || true
elif [ -x /usr/lib/polkit-1/polkitd ]; then
    echo "polkitd is D-Bus activated (no OpenRC init script)"
else
    warn "polkitd binary not found"
fi
# NetworkManager replaces dhcpcd for wired and wireless connections.
rc-update del dhcpcd default >/dev/null 2>&1 || true

step "T430 desktop: intel-microcode and GRUB"
# sys-firmware/intel-microcode[initramfs] creates /boot/intel-uc.img.
# GRUB 2 detects that file name automatically in grub-mkconfig.
if command -v grub-mkconfig >/dev/null 2>&1 && [ -f /boot/grub/grub.cfg ]; then
    grub-mkconfig -o /boot/grub/grub.cfg >/tmp/t430-grub.log 2>&1 || warn "grub-mkconfig failed"
    grep -q 'intel-uc.img' /boot/grub/grub.cfg && echo "GRUB: intel-uc.img found" || warn "intel-uc.img is not in grub.cfg"
fi

step "T430 desktop: summary"
command -v thunar; command -v nmcli; command -v nm-applet; command -v sudo
command -v pavucontrol; command -v blueman-applet; command -v bluetoothctl
command -v fastfetch; command -v lightdm; command -v lightdm-gtk-greeter
ls -l /etc/lightdm/lightdm.conf /etc/conf.d/display-manager 2>/dev/null || warn "LightDM config missing"
ls -l /etc/X11/xinit/xinitrc.d/80-dbus 2>/dev/null || warn "80-dbus missing: rebuild sys-apps/dbus with USE=X"
ls -l /etc/dracut.conf.d/10-T430-i18n.conf 2>/dev/null || warn "dracut i18n_vars config missing"
command -v eclean-dist >/dev/null 2>&1 || warn "eclean-dist missing (app-portage/gentoolkit)"
ls -lh /usr/share/backgrounds/T430/vim-cheatsheet*.png 2>/dev/null || warn "wallpaper not found"
ls -lh /boot/intel-uc.img 2>/dev/null || warn "/boot/intel-uc.img not found"
rc-update show 2>/dev/null | grep -E 'dbus|elogind|polkitd|display-manager|NetworkManager|bluetooth|chronyd|thinkfan|zram-init|dhcpcd' || true
grep -nE 'swap' /etc/fstab || true
rm -rf /var/cache/binhost/gentoo/* /var/tmp/portage/* 2>/dev/null || true
sync
echo "Next: eselect news read; dispatch-conf; eclean-dist --deep; add SSH key; btrfs snapshots; do NOT update kernel 6.1.196"
echo "T430_DESKTOP_INSTALL_OK"
