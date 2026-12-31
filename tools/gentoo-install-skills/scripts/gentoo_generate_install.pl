#!/usr/bin/env perl
# gentoo_generate_install.pl - generate a complete, profile-driven Gentoo
# installation bundle (scripts, XFCE panel/font/wallpaper configs, README)
# from a validated gentoo_profile.json.
#
# The generated bundle targets the same minimal, optimized design as the T430
# reference: OpenRC, GRUB (UEFI or BIOS), ext4/btrfs/xfs, zram or swapfile,
# binary-heavy @world with source @system, NetworkManager + nm-applet,
# PulseAudio + pavucontrol, BlueZ + Blueman, minimal XFCE with a ready panel,
# Ubuntu fonts and an English Vim cheat-sheet wallpaper.
#
# Core Perl modules only. It writes files into --out; it does not format disks
# or run emerge.
use strict;
use warnings;
use Getopt::Long qw(GetOptions);
use JSON::PP ();
use File::Basename qw(dirname);
use File::Spec;
use File::Path qw(make_path remove_tree);
use File::Copy qw(copy);

our $VERSION = '1.0.0';

my %opt = (
    profile     => 'gentoo_profile.json',
    system_info => '',
    out         => 'gentoo-install-bundle',
    username    => 'user',
    password    => 'gentoo',
    kernel_config => '',
    wallpaper   => '',
    force       => 0,
    help        => 0,
);
GetOptions(
    'profile=s'       => \$opt{profile},
    'system-info=s'   => \$opt{system_info},
    'out=s'           => \$opt{out},
    'username=s'      => \$opt{username},
    'password=s'      => \$opt{password},
    'kernel-config=s' => \$opt{kernel_config},
    'wallpaper=s'     => \$opt{wallpaper},
    'force'           => \$opt{force},
    'help|h'          => \$opt{help},
) or die "Bad option. Use --help.\n";

if ($opt{help}) {
    print <<"HELP";
gentoo_generate_install.pl $VERSION - generate a Gentoo install bundle.

  --profile FILE       validated gentoo_profile.json (default: gentoo_profile.json)
  --system-info FILE   optional system_info.json to include in the bundle
  --out DIR            output directory (default: gentoo-install-bundle)
  --username NAME      initial desktop user (default: user)
  --password PASS      temporary password for the user/root (default: gentoo)
  --kernel-config FILE copy a kernel .config into assets/ (manual kernel)
  --wallpaper FILE     custom desktop wallpaper (default: bundled Vim sheet)
  --force              replace an existing output directory
  -h, --help           print this help and exit
HELP
    exit 0;
}

sub die_msg { print STDERR "ERROR: $_[0]\n"; exit 1; }
sub shq {
    my ($s) = @_;
    $s = '' unless defined $s;
    $s =~ s/'/'\\''/g;
    return "'$s'";
}
sub read_json {
    my ($path) = @_;
    open(my $fh, '<:raw', $path) or die_msg("cannot read $path: $!");
    local $/;
    my $raw = <$fh>;
    close $fh;
    my $data = eval { JSON::PP->new->utf8(1)->decode($raw) };
    die_msg("invalid JSON in $path: " . ($@ || 'decode error')) if $@;
    return $data;
}
sub write_file {
    my ($path, $content, $mode) = @_;
    my $dir = dirname($path);
    make_path($dir) unless -d $dir;
    open(my $fh, '>:raw', $path) or die_msg("cannot write $path: $!");
    print $fh $content;
    close $fh;
    chmod($mode, $path) if defined $mode;
}
sub render {
    my ($text, $vars) = @_;
    $text =~ s/@@([A-Z0-9_]+)@@/exists $vars->{$1} ? $vars->{$1} : "@@$1@@" /ge;
    return $text;
}

my $p = read_json($opt{profile});
die_msg("profile must be a JSON object") unless ref $p eq 'HASH';
my $t = $p->{target};
die_msg("profile has no target section") unless ref $t eq 'HASH';
my $fs = ref $t->{filesystem} eq 'HASH' ? $t->{filesystem} : {};
my $pk = ref $p->{packages} eq 'HASH' ? $p->{packages} : {};
my $desk = ref $p->{desktop} eq 'HASH' ? $p->{desktop} : {};
my $perf = ref $p->{performance} eq 'HASH' ? $p->{performance} : {};
my $port = ref $p->{portage} eq 'HASH' ? $p->{portage} : {};
my $loc = ref $p->{locale} eq 'HASH' ? $p->{locale} : {};
my $kb = ref $p->{keyboard} eq 'HASH' ? $p->{keyboard} : {};

my $disk = $t->{target_disk} // '/dev/sda';
die_msg("target.target_disk is empty") unless length $disk;
die_msg("target_disk must be a whole disk path like /dev/sda")
    unless $disk =~ m{^/dev/(?:vd[a-z]+|sd[a-z]+|hd[a-z]+|nvme\d+n\d+|mmcblk\d+)$};
my $boot_mode = $t->{boot_mode} // 'uefi';
die_msg("boot_mode must be uefi or bios") unless $boot_mode =~ /^(?:uefi|bios)$/;
my $root_fs = $fs->{root} // 'ext4';
die_msg("filesystem.root must be ext4, btrfs or xfs") unless $root_fs =~ /^(?:ext4|btrfs|xfs)$/;
my $swap = $fs->{swap} // 'zram';
die_msg("filesystem.swap must be zram, swapfile, partition or none")
    unless $swap =~ /^(?:zram|swapfile|partition|none)$/;
my $swap_gb = $fs->{swap_size_gb} // 0;
die_msg("swap_size_gb must be > 0 for swapfile/partition")
    if $swap =~ /^(?:swapfile|partition)$/ && $swap_gb !~ /^\d+$/;
my $init = $t->{init_system} // $port->{init_system} // 'openrc';
die_msg("generated scripts currently target OpenRC; adapt the skill for systemd")
    unless $init eq 'openrc';
my $bootloader = $t->{bootloader} // 'grub';
die_msg("generated scripts currently target GRUB; adapt the skill for $bootloader")
    unless $bootloader eq 'grub';

my $hostname = $t->{hostname} // 'gentoo';
my $timezone = $t->{timezone} // 'UTC';
my $arch = $t->{gentoo_arch} // $port->{arch} // 'amd64';
my $lang = $loc->{lang} // 'en_US.UTF-8';
my @locales = @{ $loc->{locales} || [$lang] };
my $locale_lines = join('', map { "$_ UTF-8\n" } @locales);
my $console_keymap = $kb->{console_keymap} // 'us';
my $console_font = $kb->{console_font} // 'default';
my $x11_layout = $kb->{x11_layout} // 'us';
my $x11_variant = $kb->{x11_variant} // '';
my $x11_options = $kb->{x11_options} // '';
my $makeopts = $perf->{makeopts} // $port->{makeopts} // '-j4';
$makeopts =~ s/[^A-Za-z0-9_=+.-]//g;
my $emerge_jobs = $perf->{emerge_jobs} // 4;
$emerge_jobs = 4 unless $emerge_jobs =~ /^\d+$/;
my $video_cards = ref $perf->{video_cards} eq 'ARRAY' ? join(' ', @{ $perf->{video_cards} }) : '';
my $cpu_flags = ref $perf->{cpu_flags_x86} eq 'ARRAY' ? join(' ', @{ $perf->{cpu_flags_x86} }) : '';
my $global_use = ref $port->{suggested_global_use_flags} eq 'ARRAY'
    ? join(' ', @{ $port->{suggested_global_use_flags} }) : '';
my $desktop_env = $desk->{environment} // 'console';
my $is_xfce = $desktop_env eq 'xfce' ? 1 : 0;
my $kernel_build = ref $t->{kernel} eq 'HASH' ? ($t->{kernel}{build} // 'binary') : 'binary';
my $kernel_package = $pk->{kernel_package} // ($kernel_build eq 'binary' ? 'sys-kernel/gentoo-kernel-bin' : $kernel_build eq 'source' ? 'sys-kernel/gentoo-kernel' : 'sys-kernel/gentoo-sources');
my @firmware = ref $pk->{firmware_packages} eq 'ARRAY' ? @{ $pk->{firmware_packages} } : ();
my @meta_packages = ref $desk->{meta_packages} eq 'ARRAY' ? @{ $desk->{meta_packages} } : ();
my @extra_install = ref $pk->{extra_install} eq 'ARRAY' ? @{ $pk->{extra_install} } : ();
my $bin_conf = ref $pk->{binary_source} eq 'HASH' && ref $pk->{binary_source}{binrepos_conf} eq 'HASH'
    ? $pk->{binary_source}{binrepos_conf} : {};
my $use_binpkg = ref $pk->{binary_source} eq 'HASH' && $pk->{binary_source}{use_binpkg} ? 1 : 0;
my $bin_uri = $bin_conf->{'sync-uri'} // 'https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64';
my $bin_location = $bin_conf->{location} // '/var/cache/binhost/gentoo';
my $bin_verify = $bin_conf->{'verify-signature'} ? 'true' : 'false';
my $btrfs_opts = 'noatime,compress=zstd:3,ssd,discard=async,space_cache=v2';
my $form_factor = $t->{form_factor} // 'desktop';

# ThinkPad-specific packages (from system_info): fan control is the only
# ThinkPad-only package needed for T430-class hardware. Legacy tp_smapi,
# tpacpi-bat and tpb are obsolete/incompatible with Ivy Bridge and later.
my $sysinfo = {};
if (defined $opt{system_info} && length $opt{system_info}) {
    -f $opt{system_info} or die_msg("system_info not found: $opt{system_info}");
    $sysinfo = read_json($opt{system_info});
}
my $mobo = ref $sysinfo->{motherboard} eq 'HASH' ? $sysinfo->{motherboard} : {};
my $thinkpad_text = join(' ', map { defined $_ ? $_ : '' }
    @$mobo{qw(product_version product_name board_name sys_vendor chassis_vendor)});
my $is_thinkpad = $thinkpad_text =~ /ThinkPad/i ? 1 : 0;
my @thinkpad_pkgs = $is_thinkpad ? ('app-laptop/thinkfan') : ();

# Validate a few generated-script invariants early.
die_msg("timezone $timezone not found on this host") unless -f "/usr/share/zoneinfo/$timezone";
die_msg(q{username must match ^[a-z_][a-z0-9_-]*$}) unless $opt{username} =~ /^[a-z_][a-z0-9_-]*$/;

my $out = $opt{out};
if (-e $out) {
    if (!$opt{force}) {
        die_msg("output directory $out already exists (use --force to replace it)");
    }
    remove_tree($out) or die_msg("cannot remove $out: $!");
}
make_path($out, "$out/scripts", "$out/assets");

# ---------------------------------------------------------------------------
# Assets: panel, fonts, wallpaper, desktop settings
# ---------------------------------------------------------------------------
my $panel_xml = <<'XML';
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configversion" type="uint" value="1"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <value type="int" value="2"/>
    <property name="panel-1" type="empty">
      <property name="mode" type="uint" value="0"/>
      <property name="position" type="string" value="p=6;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="size" type="uint" value="32"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="autohide-behavior" type="uint" value="0"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
        <value type="int" value="6"/>
        <value type="int" value="7"/>
        <value type="int" value="8"/>
        <value type="int" value="9"/>
        <value type="int" value="10"/>
      </property>
    </property>
    <property name="panel-2" type="empty">
      <property name="autohide-behavior" type="uint" value="1"/>
      <property name="position" type="string" value="p=10;x=0;y=0"/>
      <property name="length" type="uint" value="1"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="48"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="11"/>
        <value type="int" value="12"/>
        <value type="int" value="13"/>
        <value type="int" value="14"/>
        <value type="int" value="15"/>
        <value type="int" value="16"/>
        <value type="int" value="17"/>
        <value type="int" value="18"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="applicationsmenu">
      <property name="show-button-title" type="bool" value="true"/>
      <property name="button-icon" type="string" value="xfce4-panel-menu"/>
    </property>
    <property name="plugin-2" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-terminal.desktop"/>
      </property>
    </property>
    <property name="plugin-4" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-5" type="string" value="systray">
      <property name="show-frame" type="bool" value="false"/>
      <property name="square-icons" type="bool" value="true"/>
    </property>
    <property name="plugin-6" type="string" value="pulseaudio"/>
    <property name="plugin-7" type="string" value="xkb"/>
    <property name="plugin-8" type="string" value="battery"/>
    <property name="plugin-9" type="string" value="clock">
      <property name="digital-format" type="string" value="%H:%M"/>
    </property>
    <property name="plugin-10" type="string" value="showdesktop"/>
    <property name="plugin-11" type="string" value="showdesktop"/>
    <property name="plugin-12" type="string" value="separator"/>
    <property name="plugin-13" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-terminal-emulator.desktop"/>
      </property>
    </property>
    <property name="plugin-14" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-file-manager.desktop"/>
      </property>
    </property>
    <property name="plugin-15" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-web-browser.desktop"/>
      </property>
    </property>
    <property name="plugin-16" type="string" value="launcher">
      <property name="items" type="array">
        <value type="string" value="xfce4-appfinder.desktop"/>
      </property>
    </property>
    <property name="plugin-17" type="string" value="separator"/>
    <property name="plugin-18" type="string" value="directorymenu"/>
  </property>
</channel>
XML
write_file("$out/assets/xfce4-panel.xml", $panel_xml, 0644);

my $xsettings_xml = <<'XML';
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="Ubuntu 10"/>
    <property name="MonospaceFontName" type="string" value="Ubuntu Mono 10"/>
  </property>
</channel>
XML
write_file("$out/assets/xsettings.xml", $xsettings_xml, 0644);

my $default_wallpaper = '/usr/share/backgrounds/gentoo/vim-cheatsheet.png';
my @monitors = qw(LVDS-1 eDP-1 Virtual-1 VGA-1 HDMI-1 DP-1 0);
my $desktop_xml = qq{<?xml version="1.0" encoding="UTF-8"?>\n<channel name="xfce4-desktop" version="1.0">\n  <property name="backdrop" type="empty">\n    <property name="screen0" type="empty">\n};
for my $m (@monitors) {
    $desktop_xml .= <<"XML";
      <property name="monitor$m" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="3"/>
          <property name="last-image" type="string" value="$default_wallpaper"/>
        </property>
      </property>
XML
}
$desktop_xml .= "    </property>\n  </property>\n  <property name=\"desktop-icons\" type=\"empty\">\n    <property name=\"style\" type=\"int\" value=\"0\"/>\n  </property>\n</channel>\n";
write_file("$out/assets/xfce4-desktop.xml", $desktop_xml, 0644);

my $fonts_conf = <<'XML';
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <alias><family>sans-serif</family><prefer><family>Ubuntu</family></prefer></alias>
  <alias><family>serif</family><prefer><family>Ubuntu</family></prefer></alias>
  <alias><family>monospace</family><prefer><family>Ubuntu Mono</family></prefer></alias>
</fontconfig>
XML
write_file("$out/assets/ubuntu-fonts.conf", $fonts_conf, 0644);

# Locate the bundled Vim cheat-sheet/script from the repository, or use --wallpaper.
my $script_dir = File::Spec->rel2abs(dirname(__FILE__));
my $repo_root = File::Spec->rel2abs(File::Spec->catdir($script_dir, '..', '..', '..'));
my @wall_candidates = ($opt{wallpaper}, "$script_dir/../assets/T430/vim-cheatsheet.png", "$repo_root/assets/T430/vim-cheatsheet.png");
my $wallpaper_src = '';
for my $c (@wall_candidates) {
    next unless defined $c && length $c;
    if (-f $c) { $wallpaper_src = $c; last; }
}
if ($wallpaper_src) {
    copy($wallpaper_src, "$out/assets/vim-cheatsheet.png") or die_msg("cannot copy wallpaper: $!");
    chmod(0644, "$out/assets/vim-cheatsheet.png");
}
my @ru_wall_candidates = (
    ($wallpaper_src ? File::Spec->catfile(dirname($wallpaper_src), 'vim-cheatsheet-ru.png') : ()),
    "$script_dir/../assets/T430/vim-cheatsheet-ru.png",
    "$repo_root/assets/T430/vim-cheatsheet-ru.png",
);
for my $c (@ru_wall_candidates) {
    next unless defined $c && length $c;
    if (-f $c) {
        copy($c, "$out/assets/vim-cheatsheet-ru.png") or die_msg("cannot copy Russian wallpaper: $!");
        chmod(0644, "$out/assets/vim-cheatsheet-ru.png");
        last;
    }
}
my @ff_candidates = (
    "$script_dir/../assets/T430/fastfetch.jsonc",
    "$repo_root/assets/T430/fastfetch.jsonc",
);
for my $c (@ff_candidates) {
    if (-f $c) {
        copy($c, "$out/assets/fastfetch.jsonc") or die_msg("cannot copy fastfetch config: $!");
        chmod(0644, "$out/assets/fastfetch.jsonc");
        last;
    }
}
if (defined $opt{kernel_config} && length $opt{kernel_config}) {
    -f $opt{kernel_config} or die_msg("kernel config not found: $opt{kernel_config}");
    copy($opt{kernel_config}, "$out/assets/kernel.config") or die_msg("cannot copy kernel config: $!");
    chmod(0644, "$out/assets/kernel.config");
}
my $set_wallpaper = <<'SH';
#!/bin/sh
# gentoo-set-wallpaper [en|ru]
# With no argument: keep the user's current wallpaper if it exists and is
# readable; otherwise set the English default.
MODE="${1:-auto}"
case "$MODE" in
    ru|RU) WP=/usr/share/backgrounds/gentoo/vim-cheatsheet-ru.png; FORCE=1 ;;
    en|EN) WP=/usr/share/backgrounds/gentoo/vim-cheatsheet.png; FORCE=1 ;;
    *)     WP=/usr/share/backgrounds/gentoo/vim-cheatsheet.png; FORCE=0 ;;
esac
[ -r "$WP" ] || exit 0
set_prop() {
    path=$1; type=$2; value=$3
    if xfconf-query -c xfce4-desktop -p "$path" >/dev/null 2>&1; then
        xfconf-query -c xfce4-desktop -p "$path" -s "$value" >/dev/null 2>&1 || true
    else
        xfconf-query -c xfce4-desktop -p "$path" -n -t "$type" -s "$value" >/dev/null 2>&1 || true
    fi
}
MONITORS=""
for _i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    command -v xrandr >/dev/null 2>&1 && MONITORS=$(xrandr --query 2>/dev/null | awk '/ connected/{print $1}')
    [ -n "$MONITORS" ] && break
    sleep 0.5
done
apply_one() {
    base=$1
    if [ "$FORCE" = 1 ]; then
        set_prop "$base/last-image" string "$WP"
        set_prop "$base/image-style" int 3
        set_prop "$base/color-style" int 0
        return
    fi
    cur=$(xfconf-query -c xfce4-desktop -p "$base/last-image" 2>/dev/null || true)
    if [ -z "$cur" ] || [ ! -r "$cur" ]; then
        set_prop "$base/last-image" string "$WP"
        set_prop "$base/image-style" int 3
        set_prop "$base/color-style" int 0
    fi
}
for m in $MONITORS; do
    apply_one "/backdrop/screen0/monitor${m}/workspace0"
done
for p in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep '/last-image$'); do
    apply_one "${p%/last-image}"
done
exit 0
SH
write_file("$out/assets/set-wallpaper.sh", $set_wallpaper, 0755);

# ---------------------------------------------------------------------------
# 01-partition-format.sh
# ---------------------------------------------------------------------------
my $stage1 = <<'SH';
#!/bin/bash
# Stage 1: partition and format the target disk, extract stage3 and write
# the minimal portable configuration. Run as root from the Gentoo live media.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
step() { echo; echo "### $*"; }
warn() { echo "WARN: $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

DISK=@@DISK_Q@@
BOOT_MODE=@@BOOT_MODE_Q@@
ROOT_FS=@@ROOT_FS_Q@@
SWAP_MODE=@@SWAP_Q@@
SWAP_GB=@@SWAP_GB@@
HOSTNAME=@@HOSTNAME_Q@@
TIMEZONE=@@TIMEZONE_Q@@
LOCALE=@@LOCALE_Q@@
LOCALES_LINES=@@LOCALES_Q@@
CONSOLE_KEYMAP=@@KEYMAP_Q@@
CONSOLE_FONT=@@FONT_Q@@
X11_LAYOUT=@@X11_LAYOUT_Q@@
X11_VARIANT=@@X11_VARIANT_Q@@
X11_OPTIONS=@@X11_OPTIONS_Q@@
MAKEOPTS=@@MAKEOPTS_Q@@
CPU_FLAGS_X86=@@CPU_FLAGS_Q@@
VIDEO_CARDS=@@VIDEO_CARDS_Q@@
GLOBAL_USE=@@GLOBAL_USE_Q@@
BTRFS_OPTS=@@BTRFS_OPTS_Q@@
BINPKG_USE=@@BINPKG_USE@@
BIN_URI=@@BIN_URI_Q@@
BIN_LOCATION=@@BIN_LOCQ@@
BIN_VERIFY=@@BIN_VERIFY@@
MNT=/mnt/gentoo
BUNDLE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

[ "$(id -u)" -eq 0 ] || die "run as root"
[ "${CONFIRM_WIPE:-}" = "YES" ] || die "Set CONFIRM_WIPE=YES to allow full disk wipe of $DISK"
[ -b "$DISK" ] || die "target disk $DISK does not exist"
if grep -q "^$DISK" /proc/mounts; then die "$DISK or a partition is mounted"; fi
STAGE3="${1:-}"
if [ -z "$STAGE3" ]; then
    STAGE3=$(ls /root/stage3-@@ARCH_LC@@-openrc-*.tar.xz 2>/dev/null | tail -n1)
fi
[ -n "$STAGE3" ] && [ -f "$STAGE3" ] || die "stage3 tarball not found (pass it as the first argument)"
for tool in sfdisk mkfs.vfat blkid; do command -v "$tool" >/dev/null 2>&1 || die "missing command: $tool"; done
if [ "$ROOT_FS" = btrfs ]; then command -v mkfs.btrfs >/dev/null 2>&1 || die "install sys-fs/btrfs-progs"; fi
if [ "$ROOT_FS" = xfs ]; then command -v mkfs.xfs >/dev/null 2>&1 || die "install sys-fs/xfsprogs"; fi

step "Partitioning $DISK ($BOOT_MODE/$ROOT_FS, swap=$SWAP_MODE)"
TOTAL=$(blockdev --getsz "$DISK") || die "cannot read disk size"
LAST=$((TOTAL - 2048))
[ "$LAST" -gt 1000000 ] || die "disk is too small"
ESP_SECTORS=1048576
if [ "$BOOT_MODE" = uefi ]; then ESP_START=2048; ROOT_START=$((ESP_START + ESP_SECTORS)); else ESP_START=0; ROOT_START=2048; fi
if [ "$SWAP_MODE" = partition ]; then
    SWAP_SECTORS=$((SWAP_GB * 2097152))
    SWAP_START=$((LAST - SWAP_SECTORS + 1))
    ROOT_END=$((SWAP_START - 1))
else
    SWAP_SECTORS=0; SWAP_START=0; ROOT_END=$LAST
fi
ROOT_SECTORS=$((ROOT_END - ROOT_START + 1))
[ "$ROOT_SECTORS" -gt 1000000 ] || die "not enough space for the root filesystem"
case "$DISK" in *nvme*|*mmcblk*|*loop*) SFX=p ;; *) SFX= ;; esac

dd if=/dev/zero of="$DISK" bs=1M count=4 conv=fsync status=none || die "cannot wipe $DISK"
if [ "$BOOT_MODE" = uefi ]; then
    {
        echo "label: gpt"
        echo "start=$ESP_START, size=$ESP_SECTORS, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name=\"ESP\""
        echo "start=$ROOT_START, size=$ROOT_SECTORS, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name=\"gentoo-root\""
        if [ "$SWAP_MODE" = partition ]; then
            echo "start=$SWAP_START, size=$SWAP_SECTORS, type=0657FD6D-A4AB-43C4-84E5-0933C84B4F4F, name=\"swap\""
        fi
    } | sfdisk --wipe always "$DISK" || die "sfdisk failed"
    ESP_PART="${DISK}${SFX}1"; ROOT_PART="${DISK}${SFX}2"
    [ "$SWAP_MODE" = partition ] && SWAP_PART="${DISK}${SFX}3"
else
    {
        echo "label: dos"
        echo "start=$ROOT_START, size=$ROOT_SECTORS, type=83"
        if [ "$SWAP_MODE" = partition ]; then
            echo "start=$SWAP_START, size=$SWAP_SECTORS, type=82"
        fi
    } | sfdisk --wipe always "$DISK" || die "sfdisk failed"
    ROOT_PART="${DISK}${SFX}1"
    [ "$SWAP_MODE" = partition ] && SWAP_PART="${DISK}${SFX}2"
    ESP_PART=""
fi
partx -u "$DISK" 2>/dev/null || true
for _i in $(seq 1 20); do [ -b "$ROOT_PART" ] && break; sleep 0.5; done
[ -b "$ROOT_PART" ] || die "root partition did not appear: $ROOT_PART"

step "Formatting filesystems"
if [ "$BOOT_MODE" = uefi ]; then mkfs.vfat -F 32 -n ESP "$ESP_PART" || die "mkfs.vfat failed"; fi
case "$ROOT_FS" in
    ext4) mkfs.ext4 -F -q -L gentoo-root "$ROOT_PART" || die "mkfs.ext4 failed" ;;
    btrfs) mkfs.btrfs -f -L gentoo-root "$ROOT_PART" || die "mkfs.btrfs failed" ;;
    xfs) mkfs.xfs -f -L gentoo-root "$ROOT_PART" || die "mkfs.xfs failed" ;;
esac
if [ "$SWAP_MODE" = partition ]; then mkswap -L swap "$SWAP_PART" || die "mkswap failed"; fi

step "Mounting target and creating subvolumes"
mkdir -p "$MNT"
if [ "$ROOT_FS" = btrfs ]; then
    mount -t btrfs "$ROOT_PART" "$MNT" || die "cannot mount $ROOT_PART"
    for sv in @ @home @snapshots @var_log; do btrfs subvolume create "$MNT/$sv" || die "cannot create $sv"; done
    btrfs subvolume set-default "$MNT/@" || die "cannot set default subvolume"
    umount "$MNT" || die "cannot unmount temporary mount"
    mount -t btrfs -o "subvol=@,$BTRFS_OPTS" "$ROOT_PART" "$MNT" || die "cannot mount @"
    mkdir -p "$MNT/home" "$MNT/.snapshots" "$MNT/var/log" "$MNT/efi"
    for pair in @home:home @snapshots:.snapshots @var_log:var/log; do
        mount -t btrfs -o "subvol=${pair%%:*},$BTRFS_OPTS" "$ROOT_PART" "$MNT/${pair#*:}" || die "cannot mount ${pair%%:*}"
    done
else
    mount -t "$ROOT_FS" "$ROOT_PART" "$MNT" || die "cannot mount $ROOT_PART"
    mkdir -p "$MNT/efi"
fi
if [ "$BOOT_MODE" = uefi ]; then mount -t vfat "$ESP_PART" "$MNT/efi" || die "cannot mount ESP"; fi

step "Extracting stage3: $STAGE3"
tar -xJpf "$STAGE3" -C "$MNT" || die "stage3 extraction failed"
cp -L /etc/resolv.conf "$MNT/etc/resolv.conf" || true

step "Writing system configuration"
printf '%s\n' "$HOSTNAME" > "$MNT/etc/hostname"
printf 'hostname="%s"\n' "$HOSTNAME" > "$MNT/etc/conf.d/hostname"
grep -qE "^[[:space:]]*127\.0\.1\.1[[:space:]]+$HOSTNAME\b" "$MNT/etc/hosts" || printf '127.0.1.1 %s\n' "$HOSTNAME" >> "$MNT/etc/hosts"
ln -sf "/usr/share/zoneinfo/$TIMEZONE" "$MNT/etc/localtime"
printf '%s\n' "$TIMEZONE" > "$MNT/etc/timezone"
printf '%s' "$LOCALES_LINES" > "$MNT/etc/locale.gen"
mkdir -p "$MNT/etc/env.d" "$MNT/etc/conf.d" "$MNT/etc/X11/xorg.conf.d" \
         "$MNT/etc/portage/package.use" "$MNT/etc/portage/package.license" \
         "$MNT/etc/portage/binrepos.conf"
cat > "$MNT/etc/portage/package.license/gentoo_firmware" <<'EOF'
# Generic firmware and microcode need explicit license acceptance.
sys-kernel/linux-firmware linux-fw-redistributable
sys-firmware/intel-microcode intel-ucode
EOF
cat > "$MNT/etc/env.d/02locale" <<EOF
LANG="$LOCALE"
LC_COLLATE="$LOCALE"
LC_MESSAGES="$LOCALE"
EOF
cat > "$MNT/etc/conf.d/keymaps" <<EOF
keymap="$CONSOLE_KEYMAP"
windowkeys="yes"
extended_keymaps=""
EOF
cat > "$MNT/etc/conf.d/consolefont" <<EOF
consolefont="$CONSOLE_FONT"
consoletranslation=""
EOF
cat > "$MNT/etc/X11/xorg.conf.d/20-keyboard.conf" <<EOF
Section "InputClass"
    Identifier "gentoo keyboard"
    MatchIsKeyboard "on"
    Option "XkbLayout" "$X11_LAYOUT"
    Option "XkbVariant" "$X11_VARIANT"
    Option "XkbOptions" "$X11_OPTIONS"
EndSection
EOF

cat >> "$MNT/etc/portage/make.conf" <<EOF

# --- generated by gentoo_generate_install.pl ---
MAKEOPTS="$MAKEOPTS"
CPU_FLAGS_X86="$CPU_FLAGS_X86"
VIDEO_CARDS="$VIDEO_CARDS"
INPUT_DEVICES="libinput"
USE="$GLOBAL_USE"
EOF
if [ "$BOOT_MODE" = uefi ]; then echo 'GRUB_PLATFORMS="efi-64"' >> "$MNT/etc/portage/make.conf"; fi
if [ "$BINPKG_USE" = 1 ]; then
    cat > "$MNT/etc/portage/binrepos.conf/gentoo.conf" <<EOF
[gentoo]
priority = 1
sync-uri = $BIN_URI
location = $BIN_LOCATION
verify-signature = $BIN_VERIFY
EOF
fi

# Swapfile creation (created after stage3 so the filesystem is mounted).
SWAPFILE_LINE=""
if [ "$SWAP_MODE" = swapfile ]; then
    if [ "$ROOT_FS" = btrfs ] && command -v btrfs >/dev/null 2>&1 && btrfs filesystem mkswapfile --help >/dev/null 2>&1; then
        btrfs filesystem mkswapfile --size "${SWAP_GB}G" "$MNT/swapfile" || die "cannot create btrfs swapfile"
    else
        [ "$ROOT_FS" = btrfs ] && chattr +C "$MNT" 2>/dev/null || true
        fallocate -l "${SWAP_GB}G" "$MNT/swapfile" 2>/dev/null || dd if=/dev/zero of="$MNT/swapfile" bs=1M count=$((SWAP_GB * 1024)) status=none || die "cannot create swapfile"
        chmod 0600 "$MNT/swapfile"
        mkswap "$MNT/swapfile" || die "mkswap swapfile failed"
    fi
    SWAPFILE_LINE="/swapfile none swap sw 0 0"
fi
ROOT_UUID=$(blkid -s UUID -o value "$ROOT_PART")
ESP_UUID=""; [ "$BOOT_MODE" = uefi ] && ESP_UUID=$(blkid -s UUID -o value "$ESP_PART")
if [ "$ROOT_FS" = btrfs ]; then
    cat > "$MNT/etc/fstab" <<EOF
UUID=$ROOT_UUID / btrfs $BTRFS_OPTS,subvol=@ 0 0
UUID=$ROOT_UUID /home btrfs $BTRFS_OPTS,subvol=@home 0 0
UUID=$ROOT_UUID /.snapshots btrfs $BTRFS_OPTS,subvol=@snapshots 0 0
UUID=$ROOT_UUID /var/log btrfs $BTRFS_OPTS,subvol=@var_log 0 0
EOF
else
    cat > "$MNT/etc/fstab" <<EOF
UUID=$ROOT_UUID / $ROOT_FS defaults,noatime 0 1
EOF
fi
if [ "$BOOT_MODE" = uefi ]; then printf 'UUID=%s\t/efi\tvfat\tdefaults,noatime\t0\t2\n' "$ESP_UUID" >> "$MNT/etc/fstab"; fi
[ -n "$SWAPFILE_LINE" ] && printf '%s\n' "$SWAPFILE_LINE" >> "$MNT/etc/fstab"
if [ "$SWAP_MODE" = partition ]; then printf 'UUID=%s\tnone\tswap\tsw\t0\t0\n' "$(blkid -s UUID -o value "$SWAP_PART")" >> "$MNT/etc/fstab"; fi
if [ "$SWAP_MODE" = zram ]; then
    cat > "$MNT/etc/conf.d/zram-init" <<'EOF'
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
EOF
fi

step "Copying install bundle into target"
mkdir -p "$MNT/root/gentoo-install"
cp -a "$BUNDLE_DIR/." "$MNT/root/gentoo-install/" || die "cannot copy install bundle"
chmod 0755 "$MNT/root/gentoo-install/scripts/"*.sh

step "Unmounting target"
sync
if [ "$ROOT_FS" = btrfs ]; then
    umount "$MNT/home" "$MNT/.snapshots" "$MNT/var/log" 2>/dev/null || true
fi
[ "$BOOT_MODE" = uefi ] && umount "$MNT/efi" 2>/dev/null || true
umount "$MNT" || die "cannot unmount $MNT"
echo "STAGE1_OK"
SH
my %v1 = (
    DISK_Q => shq($disk), BOOT_MODE_Q => shq($boot_mode), ROOT_FS_Q => shq($root_fs),
    SWAP_Q => shq($swap), SWAP_GB => int($swap_gb || 0),
    HOSTNAME_Q => shq($hostname), TIMEZONE_Q => shq($timezone), LOCALE_Q => shq($lang),
    LOCALES_Q => shq($locale_lines), KEYMAP_Q => shq($console_keymap), FONT_Q => shq($console_font),
    X11_LAYOUT_Q => shq($x11_layout), X11_VARIANT_Q => shq($x11_variant), X11_OPTIONS_Q => shq($x11_options),
    MAKEOPTS_Q => shq($makeopts), CPU_FLAGS_Q => shq($cpu_flags), VIDEO_CARDS_Q => shq($video_cards),
    GLOBAL_USE_Q => shq($global_use), BTRFS_OPTS_Q => shq($btrfs_opts),
    BINPKG_USE => $use_binpkg ? 1 : 0, BIN_URI_Q => shq($bin_uri), BIN_LOCQ => shq($bin_location),
    BIN_VERIFY => shq($bin_verify), ARCH_LC => $arch,
);
write_file("$out/scripts/01-partition-format.sh", render($stage1, \%v1), 0755);

# ---------------------------------------------------------------------------
# 02-chroot-install.sh
# ---------------------------------------------------------------------------
my $stage2 = <<'SH';
#!/bin/bash
# Stage 2: run inside the target chroot. Installs the minimal system, kernel,
# desktop (if selected), user and bootloader.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export TERM=linux
step() { echo; echo "### $*"; }
warn() { echo "WARN: $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }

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

[ -f /etc/portage/make.conf ] || die "not running inside the target chroot"
BUNDLE=/root/gentoo-install
[ -d "$BUNDLE/scripts" ] || die "install bundle is missing in /root/gentoo-install"

BOOT_MODE=@@BOOT_MODE_Q@@
ROOT_FS=@@ROOT_FS_Q@@
SWAP_MODE=@@SWAP_Q@@
DESKTOP_ENV=@@DESKTOP_ENV_Q@@
KERNEL_BUILD=@@KERNEL_BUILD_Q@@
KERNEL_PACKAGE=@@KERNEL_PACKAGE_Q@@
USERNAME=@@USERNAME_Q@@
PASSWORD=@@PASSWORD_Q@@
MAKEOPTS=@@MAKEOPTS_Q@@
EMERGE_JOBS=@@EMERGE_JOBS@@
BINPKG_USE=@@BINPKG_USE@@
BIN_URI=@@BIN_URI_Q@@
BIN_LOCATION=@@BIN_LOCQ@@
BIN_VERIFY=@@BIN_VERIFY@@
FIRMWARE_PKGS=@@FIRMWARE_Q@@
META_PKGS=@@META_PKGS_Q@@
EXTRA_PKGS=@@EXTRA_PKGS_Q@@
THINKPAD_PKGS=@@THINKPAD_Q@@
CONSOLE_FONT=@@FONT_Q@@
TARGET_DISK=@@DISK_Q@@

EMERGE_OPTS="$MAKEOPTS"
if [ "$BINPKG_USE" = 1 ]; then
    EMERGE_OPTS="--getbinpkg --binpkg-respect-use=y $EMERGE_OPTS"
fi

step "Portage tree and base profile"
if [ -f /var/db/repos/gentoo/profiles/profiles.desc ] && [ -f /var/db/repos/gentoo/.sync-complete ]; then
    echo "Portage tree already present"
else
    [ -d /var/db/repos/gentoo ] || mkdir -p /var/db/repos/gentoo
    emerge-webrsync || emerge --sync || die "Portage sync failed"
    touch /var/db/repos/gentoo/.sync-complete
fi
PROFILE=$(eselect profile list | sed -n 's/^ *\[[0-9]*\] *\(default\/linux\/amd64\/[0-9.]*\) .*/\1/p' | tail -n1)
[ -n "$PROFILE" ] || die "cannot find base amd64 OpenRC profile"
eselect profile set "$PROFILE" || die "eselect profile set failed"
env-update || die "env-update failed"
source /etc/profile

step "Updating @world (source @system, binary heavy packages)"
# shellcheck disable=SC2086
emerge -vuDN @world $EMERGE_OPTS || die "@world update failed"

HELPERS="app-admin/sudo sys-boot/grub net-misc/networkmanager net-wireless/wpa_supplicant net-wireless/iw net-misc/chrony dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake dev-util/pkgconf dev-debug/strace sys-process/lsof"
[ "$CONSOLE_FONT" = ter-v16n ] && HELPERS="$HELPERS media-fonts/terminus-font"
[ "$SWAP_MODE" = zram ] && HELPERS="$HELPERS sys-block/zram-init"
[ "$SWAP_MODE" = swapfile ] && HELPERS="$HELPERS sys-apps/util-linux"
[ "$KERNEL_BUILD" = manual ] && HELPERS="$HELPERS sys-kernel/dracut"
[ "$ROOT_FS" = btrfs ] && HELPERS="$HELPERS sys-fs/btrfs-progs"
[ "$ROOT_FS" = xfs ] && HELPERS="$HELPERS sys-fs/xfsprogs"
[ "$BOOT_MODE" = uefi ] && HELPERS="$HELPERS sys-fs/dosfstools"

step "Installing firmware and helper packages"
# shellcheck disable=SC2086
check_atoms $HELPERS $THINKPAD_PKGS $FIRMWARE_PKGS $EXTRA_PKGS || die "invalid package atoms in helper list"
# shellcheck disable=SC2086
emerge --noreplace $EMERGE_OPTS $HELPERS $THINKPAD_PKGS $FIRMWARE_PKGS $EXTRA_PKGS || die "helper package installation failed"
if [ -n "$THINKPAD_PKGS" ]; then
    mkdir -p /etc/modprobe.d
    printf 'options thinkpad_acpi fan_control=1\n' > /etc/modprobe.d/thinkpad.conf
    [ -x /etc/init.d/thinkfan ] && rc-update add thinkfan default >/dev/null 2>&1 || true
fi

step "Installing kernel ($KERNEL_BUILD)"
if [ "$KERNEL_BUILD" = binary ] || [ "$KERNEL_BUILD" = source ]; then
    # shellcheck disable=SC2086
    emerge --noreplace $EMERGE_OPTS "$KERNEL_PACKAGE" || die "cannot install $KERNEL_PACKAGE"
else
    emerge --noreplace =sys-kernel/gentoo-sources || die "cannot install gentoo-sources"
    KSRC=$(ls -d /usr/src/linux-* 2>/dev/null | sort -V | tail -n1)
    [ -n "$KSRC" ] || die "kernel source directory not found"
    ln -sfn "$KSRC" /usr/src/linux
    cd /usr/src/linux || die "cannot enter $KSRC"
    if [ -f "$BUNDLE/assets/kernel.config" ]; then
        cp "$BUNDLE/assets/kernel.config" .config
        make olddefconfig || die "make olddefconfig failed"
    else
        make defconfig || die "make defconfig failed"
    fi
    make -j"$(nproc)" bzImage modules || die "kernel build failed"
    make modules_install || die "modules_install failed"
    KVER=$(make -s kernelrelease)
    cp arch/x86/boot/bzImage "/boot/vmlinuz-$KVER"
    cp System.map "/boot/System.map-$KVER"
    cp .config "/boot/config-$KVER"
    depmod "$KVER" || warn "depmod failed"
    if command -v dracut >/dev/null 2>&1; then
        dracut --force "/boot/initramfs-$KVER.img" "$KVER" || die "dracut failed"
    else
        warn "dracut not found; install sys-kernel/dracut and build initramfs"
    fi
fi

if [ "$DESKTOP_ENV" = xfce ]; then
    step "Installing minimal XFCE desktop"
    bash "$BUNDLE/scripts/03-desktop-xfce.sh" || die "desktop installation failed"
elif [ -n "$META_PKGS" ]; then
    step "Installing desktop/framework packages"
    # shellcheck disable=SC2086
    emerge --noreplace $EMERGE_OPTS $META_PKGS || die "desktop package installation failed"
fi

step "User $USERNAME, sudo and services"
mkdir -p /etc/sudoers.d
printf '%%wheel ALL=(ALL:ALL) ALL\n' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel
if ! id "$USERNAME" >/dev/null 2>&1; then
    GROUPS=""
    for g in wheel audio video plugdev cdrom usb input bluetooth; do
        grep -q "^$g:" /etc/group && GROUPS="${GROUPS:+$GROUPS,}$g"
    done
    if [ -n "$GROUPS" ]; then
        useradd -m -s /bin/bash -G "$GROUPS" "$USERNAME" || die "useradd failed"
    else
        useradd -m -s /bin/bash "$USERNAME" || die "useradd failed"
    fi
fi
SALT=$(od -An -tx1 -N6 /dev/urandom 2>/dev/null | tr -d ' \n'); [ -n "$SALT" ] || SALT=gentoosalt
HASH=$(printf '%s' "$PASSWORD" | openssl passwd -6 -salt "$SALT" -stdin 2>/dev/null)
case "$HASH" in \$6\$*) usermod -p "$HASH" "$USERNAME"; usermod -p "$HASH" root ;; esac
[ -f "/home/$USERNAME/.xinitrc" ] || printf 'exec startxfce4\n' > "/home/$USERNAME/.xinitrc"
chown "$USERNAME:$USERNAME" "/home/$USERNAME/.xinitrc" 2>/dev/null || true

for pair in "dbus default" "elogind boot" "NetworkManager default" "chronyd default" "local default"; do
    set -- $pair
    [ -x "/etc/init.d/$1" ] && rc-update add "$1" "$2" >/dev/null 2>&1 || true
done
[ "$SWAP_MODE" = zram ] && [ -x /etc/init.d/zram-init ] && rc-update add zram-init boot >/dev/null 2>&1 || true
rc-update del dhcpcd default >/dev/null 2>&1 || true
chmod 0755 /etc/local.d/*.start 2>/dev/null || true
mkdir -p /etc/local.d

if [ -n "$THINKPAD_PKGS" ] && [ -f /etc/default/grub ]; then
    grep -q 'thinkpad_acpi.fan_control=1' /etc/default/grub || \
        sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 thinkpad_acpi.fan_control=1"/' /etc/default/grub
fi

step "Bootloader (GRUB, $BOOT_MODE)"
if [ "$BOOT_MODE" = uefi ]; then
    mkdir -p /efi
    grep -q ' /efi ' /proc/mounts || mount /efi || die "cannot mount /efi"
    grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=gentoo --removable || die "grub-install failed"
else
    grub-install --target=i386-pc "$TARGET_DISK" || die "grub-install failed"
fi
grub-mkconfig -o /boot/grub/grub.cfg || die "grub-mkconfig failed"

step "Final configuration check"
[ -f /etc/fstab ] || die "fstab missing"
[ -n "$(ls /boot/vmlinuz-* 2>/dev/null)" ] || warn "no kernel image in /boot yet"
sync
echo "GENTOO_INSTALL_OK"
SH
my $fw_str = join(' ', @firmware);
my $meta_str = join(' ', @meta_packages);
my $extra_str = join(' ', @extra_install);
my $thinkpad_str = join(' ', @thinkpad_pkgs);
my %v2 = (
    BOOT_MODE_Q => shq($boot_mode), ROOT_FS_Q => shq($root_fs), SWAP_Q => shq($swap),
    DESKTOP_ENV_Q => shq($desktop_env), KERNEL_BUILD_Q => shq($kernel_build),
    KERNEL_PACKAGE_Q => shq($kernel_package), USERNAME_Q => shq($opt{username}),
    PASSWORD_Q => shq($opt{password}), MAKEOPTS_Q => shq($makeopts),
    EMERGE_JOBS => int($emerge_jobs), BINPKG_USE => $use_binpkg ? 1 : 0,
    BIN_URI_Q => shq($bin_uri), BIN_LOCQ => shq($bin_location), BIN_VERIFY => shq($bin_verify),
    FIRMWARE_Q => shq($fw_str), META_PKGS_Q => shq($meta_str), EXTRA_PKGS_Q => shq($extra_str),
    THINKPAD_Q => shq($thinkpad_str), FONT_Q => shq($console_font), DISK_Q => shq($disk),
);
write_file("$out/scripts/02-chroot-install.sh", render($stage2, \%v2), 0755);

# ---------------------------------------------------------------------------
# 03-desktop-xfce.sh
# ---------------------------------------------------------------------------
my $desktop_script = <<'SH';
#!/bin/bash
# Minimal XFCE desktop for a generated profile (run as root in chroot).
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export TERM=linux
step() { echo; echo "### $*"; }
warn() { echo "WARN: $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }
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
[ -f /etc/portage/make.conf ] || die "not inside the target system"
BUNDLE=/root/gentoo-install
USERNAME=@@USERNAME_Q@@
SWAP_MODE=@@SWAP_Q@@
BINPKG_USE=@@BINPKG_USE@@
MAKEOPTS=@@MAKEOPTS_Q@@

step "XFCE: USE flags and package list"
mkdir -p /etc/portage/package.use /etc/portage/package.license
cat > /etc/portage/package.use/gentoo_xfce <<'EOF'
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
net-misc/networkmanager elogind policykit dhcpcd wifi wext tools -modemmanager -ppp -bluetooth -audit -teamd -ovs -iptables -nftables -nbft -psl -resolvconf -syslog -selinux -systemd -vala -gtk-doc -debug -test -ofono -connection-sharing -clat
gnome-extra/nm-applet -appindicator -modemmanager -teamd -selinux
net-wireless/wpa_supplicant dbus
sys-auth/polkit elogind -systemd -examples -pam -selinux
sys-fs/udisks elogind -systemd -lvm -smart -debug
gnome-base/gvfs udisks udev elogind -gcr -keyring -gnome-online-accounts -archive -afp -bluray -cdda -fuse -gphoto2 -ios -mtp -nfs -onedrive -policykit -samba -sftp -systemd -zeroconf -http
app-admin/sudo -sendmail
xfce-base/thunar udisks -exif -introspection -libnotify -pcre -trash-panel-plugin
xfce-base/thunar-volman -libnotify
xfce-base/tumbler jpeg -curl -epub -ffmpeg -gstreamer -gtk-doc -odf -pdf -raw
x11-themes/elementary-xfce-icon-theme
xfce-base/xfce4-power-manager X policykit -wayland
sys-power/upower elogind -systemd
xfce-extra/xfce4-screensaver X elogind -systemd -wayland -pam
xfce-extra/xfce4-pulseaudio-plugin -keybinder -libcanberra -libnotify
media-sound/pulseaudio-daemon X dbus glib elogind -alsa-plugin -systemd -valgrind bluetooth -equalizer -fftw -gstreamer -jack -lirc -aptx -ldac -ofono-headset -oss -sox -ssl -tcpd -webrtc-aec -zeroconf -system-wide
media-libs/libpulse X dbus glib -systemd -valgrind -gtk -selinux
media-sound/pavucontrol -sound
# pavucontrol -> gtkmm:4 -> cairomm[X=] must match cairo[X].
dev-cpp/cairomm X
xfce-extra/xfce4-xkb-plugin -libnotify
net-wireless/bluez -systemd -cups
net-wireless/blueman policykit pulseaudio nls -network -selinux
app-crypt/gcr gtk
net-firewall/ufw ipv6 -examples
EOF
cat > /etc/portage/package.license/gentoo_xfce <<'EOF'
media-fonts/ubuntu-font-family UbuntuFontLicense-1.0
EOF
DESKTOP_PKGS="
x11-base/xorg-server x11-apps/xinit x11-apps/xauth
x11-drivers/xf86-input-libinput sys-apps/dbus
xfce-base/xfce4-session xfce-base/xfwm4 xfce-base/xfce4-panel
xfce-base/xfce4-settings xfce-base/xfce4-appfinder xfce-base/xfdesktop
xfce-base/thunar x11-terms/xfce4-terminal
net-misc/networkmanager gnome-extra/nm-applet
net-wireless/wpa_supplicant net-wireless/iw
net-wireless/bluez net-wireless/blueman
sys-auth/polkit xfce-base/xfce4-polkit
net-misc/chrony media-sound/alsa-utils
media-sound/pulseaudio-daemon xfce-extra/xfce4-pulseaudio-plugin
media-sound/pavucontrol xfce-extra/xfce4-xkb-plugin
media-fonts/ubuntu-font-family x11-apps/xrandr
xfce-base/xfce4-power-manager sys-power/upower xfce-extra/xfce4-battery-plugin
xfce-extra/xfce4-screensaver
sys-fs/udisks gnome-base/gvfs
xfce-base/thunar-volman xfce-base/tumbler
x11-themes/elementary-xfce-icon-theme
app-admin/sudo app-misc/fastfetch
net-misc/openssh net-firewall/ufw
dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake
dev-util/pkgconf dev-debug/strace sys-process/lsof
"
EMERGE_OPTS="$MAKEOPTS"
[ "$BINPKG_USE" = 1 ] && EMERGE_OPTS="--getbinpkg --binpkg-respect-use=y $EMERGE_OPTS"
# shellcheck disable=SC2086
check_atoms $DESKTOP_PKGS || die "invalid package atoms in DESKTOP_PKGS"
# shellcheck disable=SC2086
emerge --noreplace $EMERGE_OPTS $DESKTOP_PKGS || die "desktop emerge failed"

step "XFCE: groups, sudo and services"
mkdir -p /etc/sudoers.d
printf '%%wheel ALL=(ALL:ALL) ALL\n' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel
if id "$USERNAME" >/dev/null 2>&1; then
    ADD=""
    for g in wheel audio cdrom video usb input plugdev bluetooth; do
        grep -q "^$g:" /etc/group && ADD="${ADD:+$ADD,}$g"
    done
    [ -n "$ADD" ] && usermod -aG "$ADD" "$USERNAME" 2>/dev/null || true
fi
for pair in "dbus default" "elogind boot" "NetworkManager default" "bluetooth default" "chronyd default" "local default"; do
    set -- $pair
    [ -x "/etc/init.d/$1" ] && rc-update add "$1" "$2" >/dev/null 2>&1 || true
done
if [ -x /etc/init.d/polkitd ]; then rc-update add polkitd default >/dev/null 2>&1 || true; fi
rc-update del dhcpcd default >/dev/null 2>&1 || true

step "XFCE: Ubuntu fonts, panel, widgets and Vim wallpaper"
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
mkdir -p /usr/share/backgrounds/gentoo /etc/xdg/autostart
if [ -f "$BUNDLE/assets/vim-cheatsheet.png" ]; then
    cp -f "$BUNDLE/assets/vim-cheatsheet.png" /usr/share/backgrounds/gentoo/vim-cheatsheet.png
    chmod 0644 /usr/share/backgrounds/gentoo/vim-cheatsheet.png
fi
if [ -f "$BUNDLE/assets/vim-cheatsheet-ru.png" ]; then
    cp -f "$BUNDLE/assets/vim-cheatsheet-ru.png" /usr/share/backgrounds/gentoo/vim-cheatsheet-ru.png
    chmod 0644 /usr/share/backgrounds/gentoo/vim-cheatsheet-ru.png
fi
if [ -f "$BUNDLE/assets/fastfetch.jsonc" ]; then
    mkdir -p /etc/fastfetch
    cp -f "$BUNDLE/assets/fastfetch.jsonc" /etc/fastfetch/config.jsonc
    chmod 0644 /etc/fastfetch/config.jsonc
fi
if [ -f "$BUNDLE/assets/set-wallpaper.sh" ]; then
    cp -f "$BUNDLE/assets/set-wallpaper.sh" /usr/local/bin/gentoo-set-wallpaper
    chmod 0755 /usr/local/bin/gentoo-set-wallpaper
fi
step "XFCE: SSH on port 44 and home firewall (UFW)"
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/10-gentoo.conf <<'EOF'
Port 44
PasswordAuthentication yes
PermitRootLogin no
EOF
if [ -f /etc/ssh/sshd_config ] && ! grep -q '^Include /etc/ssh/sshd_config.d' /etc/ssh/sshd_config; then
    sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config
fi
ssh-keygen -A >/dev/null 2>&1 || true
[ -x /etc/init.d/sshd ] && rc-update add sshd default >/dev/null 2>&1 || true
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
if [ -f /etc/ufw/user.rules ] && ! grep -q -- '--dport 44 -j ACCEPT' /etc/ufw/user.rules; then
    sed -i '/^### END RULES ###/i ### tuple ### allow tcp 44 0.0.0.0/0 any 0.0.0.0/0 in\n-A ufw-user-input -p tcp --dport 44 -j ACCEPT' /etc/ufw/user.rules
fi
if [ -f /etc/ufw/user6.rules ] && ! grep -q -- '--dport 44 -j ACCEPT' /etc/ufw/user6.rules; then
    sed -i '/^### END RULES ###/i ### tuple ### allow tcp 44 ::/0 any ::/0 in\n-A ufw6-user-input -p tcp --dport 44 -j ACCEPT' /etc/ufw/user6.rules
fi
[ -x /etc/init.d/ufw ] && rc-update add ufw boot >/dev/null 2>&1 || true
cat > /etc/xdg/autostart/gentoo-wallpaper.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=Gentoo Vim wallpaper
Comment=Set the Vim cheat sheet as the XFCE desktop wallpaper
Exec=/usr/local/bin/gentoo-set-wallpaper
OnlyShowIn=XFCE;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
if id "$USERNAME" >/dev/null 2>&1; then
    XDG=/home/$USERNAME/.config/xfce4/xfconf/xfce-perchannel-xml
    mkdir -p "$XDG"
    for f in xfce4-panel.xml xfce4-desktop.xml xsettings.xml; do
        [ -f "$BUNDLE/assets/$f" ] && cp -f "$BUNDLE/assets/$f" "$XDG/$f"
    done
    chown -R "$USERNAME:$USERNAME" "/home/$USERNAME/.config"
fi
[ "$SWAP_MODE" = zram ] && [ -x /etc/init.d/zram-init ] && rc-update add zram-init boot >/dev/null 2>&1 || true
if command -v grub-mkconfig >/dev/null 2>&1 && [ -f /boot/grub/grub.cfg ]; then
    grub-mkconfig -o /boot/grub/grub.cfg >/tmp/gentoo-grub.log 2>&1 || warn "grub-mkconfig failed"
fi
sync
echo "XFCE_DESKTOP_OK"
SH
my %vd = (
    USERNAME_Q => shq($opt{username}), SWAP_Q => shq($swap),
    BINPKG_USE => $use_binpkg ? 1 : 0, MAKEOPTS_Q => shq($makeopts),
);
write_file("$out/scripts/03-desktop-xfce.sh", render($desktop_script, \%vd), 0755);

# ---------------------------------------------------------------------------
# run-install.sh
# ---------------------------------------------------------------------------
my $run = <<'SH';
#!/bin/bash
# One-command entry point: stage 1 (partition/format/stage3), then mount,
# chroot and stage 2 (full install and bootloader).
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
step() { echo; echo "### $*"; }
die()  { echo "ERROR: $*" >&2; exit 1; }
BUNDLE_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DISK=@@DISK_Q@@
BOOT_MODE=@@BOOT_MODE_Q@@
ROOT_FS=@@ROOT_FS_Q@@
BTRFS_OPTS=@@BTRFS_OPTS_Q@@
MNT=/mnt/gentoo
[ "$(id -u)" -eq 0 ] || die "run as root"
[ "${CONFIRM_WIPE:-}" = "YES" ] || die "Set CONFIRM_WIPE=YES to allow full disk wipe of $DISK"
STAGE3="${1:-}"
[ -n "$STAGE3" ] || STAGE3=$(ls /root/stage3-@@ARCH_LC@@-openrc-*.tar.xz 2>/dev/null | tail -n1)
[ -n "$STAGE3" ] && [ -f "$STAGE3" ] || die "stage3 tarball not found"
step "Stage 1"
bash "$BUNDLE_DIR/scripts/01-partition-format.sh" "$STAGE3" || die "stage 1 failed"
case "$DISK" in *nvme*|*mmcblk*|*loop*) SFX=p ;; *) SFX= ;; esac
if [ "$BOOT_MODE" = uefi ]; then ROOT_PART="${DISK}${SFX}2"; ESP_PART="${DISK}${SFX}1"; else ROOT_PART="${DISK}${SFX}1"; ESP_PART=""; fi
step "Mounting target for chroot"
mkdir -p "$MNT"
if [ "$ROOT_FS" = btrfs ]; then
    mount -t btrfs -o "subvol=@,$BTRFS_OPTS" "$ROOT_PART" "$MNT" || die "cannot mount @"
    mkdir -p "$MNT/home" "$MNT/.snapshots" "$MNT/var/log" "$MNT/efi"
    for pair in @home:home @snapshots:.snapshots @var_log:var/log; do
        mount -t btrfs -o "subvol=${pair%%:*},$BTRFS_OPTS" "$ROOT_PART" "$MNT/${pair#*:}" || die "cannot mount ${pair%%:*}"
    done
else
    mount -t "$ROOT_FS" "$ROOT_PART" "$MNT" || die "cannot mount root"
    mkdir -p "$MNT/efi"
fi
[ "$BOOT_MODE" = uefi ] && { mount -t vfat "$ESP_PART" "$MNT/efi" || die "cannot mount ESP"; }
for d in dev proc sys run; do mount --rbind "/$d" "$MNT/$d" || die "cannot bind /$d"; done
cp -L /etc/resolv.conf "$MNT/etc/resolv.conf" || true
step "Stage 2 (chroot)"
chroot "$MNT" /bin/bash /root/gentoo-install/scripts/02-chroot-install.sh
rc=$?
sync
umount -R "$MNT" 2>/dev/null || true
if [ "$rc" -ne 0 ]; then echo "INSTALL FAILED rc=$rc"; exit "$rc"; fi
echo "INSTALL COMPLETE - remove the live media and reboot"
SH
write_file("$out/scripts/run-install.sh", render($run, {
    DISK_Q => shq($disk), BOOT_MODE_Q => shq($boot_mode), ROOT_FS_Q => shq($root_fs),
    BTRFS_OPTS_Q => shq($btrfs_opts), ARCH_LC => $arch,
}), 0755);

# ---------------------------------------------------------------------------
# README and copies of profile/system_info
# ---------------------------------------------------------------------------
copy($opt{profile}, "$out/profile.json") or die_msg("cannot copy profile: $!");
if (defined $opt{system_info} && length $opt{system_info}) {
    -f $opt{system_info} or die_msg("system_info not found: $opt{system_info}");
    copy($opt{system_info}, "$out/system_info.json") or die_msg("cannot copy system_info: $!");
}
my $readme = <<"MD";
# Gentoo installation bundle: $hostname

Generated by `gentoo_generate_install.pl $VERSION` from `$opt{profile}`.
The generated scripts target **OpenRC + GRUB** and follow the minimal,
optimized T430 reference design. For systemd, Wayland, another bootloader or a
different desktop, adapt the scripts with the `gentoo-install-generate` skill.

## Summary

- Disk: `$disk` (wipe warning: all data is destroyed)
- Boot: $boot_mode, GRUB, root filesystem: $root_fs, swap: $swap
- Kernel: $kernel_build ($kernel_package)
- Desktop: $desktop_env
- Hostname: $hostname, timezone: $timezone, locale: $lang
- Console: keymap `$console_keymap`, font `$console_font`
- X11 keyboard: `$x11_layout` `$x11_variant` `$x11_options`
- User: `$opt{username}` / temporary password `$opt{password}`
- Binaries: __BINPKG_STATE__; makeopts `$makeopts`

## Files

- `scripts/run-install.sh` - one-command stage 1 + stage 2
- `scripts/01-partition-format.sh` - wipe/partition/format, stage3, configs
- `scripts/02-chroot-install.sh` - full chroot install
- `scripts/03-desktop-xfce.sh` - minimal XFCE, panel, widgets, fonts, wallpaper
- `assets/` - XFCE panel/desktop/font configs, Vim wallpapers and fastfetch config
- `profile.json`, `system_info.json` - inputs used for generation

## Run

Prepare a Gentoo live system (UEFI for UEFI targets), internet, and stage3
tarball (`/root/stage3-amd64-openrc-*.tar.xz`). Copy this bundle to the live
system and run:

```sh
cd gentoo-install-bundle
CONFIRM_WIPE=YES bash scripts/run-install.sh /root/stage3-amd64-openrc-*.tar.xz
```

Expected markers: `STAGE1_OK`, `GENTOO_INSTALL_OK`, `XFCE_DESKTOP_OK` (for
XFCE). On failure read the `###` step and `ERROR:` line, fix the cause, and
re-run. The disk is wiped again by stage 1.

After reboot, log in as `$opt{username}` (password `$opt{password}`), run
`startx` for XFCE, then change passwords with `passwd root` and
`passwd $opt{username}`.

## Notes

- Panel widgets: menu, terminal, window list, systray (`nm-applet` and
  `blueman-applet`), PulseAudio volume (`pavucontrol`), keyboard layout
  (`xfce4-xkb-plugin`), battery and clock.
- Fonts: Ubuntu and Ubuntu Mono. Wallpaper: English Vim cheat sheet
  (`vim-cheatsheet.png`) by default, Russian (`vim-cheatsheet-ru.png`) with
  `gentoo-set-wallpaper ru`. Dock panel and hidden desktop icons.
- Base development tools: `dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`,
  `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`.
- `app-misc/fastfetch` with `/etc/fastfetch/config.jsonc` (Gentoo logo).
- `net-misc/openssh` on port 44 (`/etc/ssh/sshd_config.d/10-gentoo.conf`,
  `PermitRootLogin no`) and `net-firewall/ufw` home firewall: deny incoming,
  allow outgoing (browser, mail, torrents, messengers, Zoom, etc.), allow only
  SSH `44/tcp`; services `sshd` (default) and `ufw` (boot).
- Swap `zram` uses `/etc/conf.d/zram-init`; no swap partition/file.
- This generator does not install hardware-specific drivers such as old NVIDIA
  390 or ThinkPad firmware. Add them in `02-chroot-install.sh` / desktop
  package lists for the target hardware, guided by `system_info.json`.
MD
$readme =~ s/__BINPKG_STATE__/$use_binpkg ? 'official binhost + local cache' : 'source-only'/ge;
write_file("$out/README.md", $readme, 0644);

print "Generated install bundle: $out\n";
print "  scripts: 01-partition-format.sh, 02-chroot-install.sh, 03-desktop-xfce.sh, run-install.sh\n";
print "  assets: xfce4-panel.xml, xfce4-desktop.xml, xsettings.xml, ubuntu-fonts.conf, set-wallpaper.sh, fastfetch.jsonc\n";
print "  desktop: $desktop_env; filesystem: $root_fs; swap: $swap; boot: $boot_mode/$bootloader\n";
