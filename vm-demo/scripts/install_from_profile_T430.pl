#!/usr/bin/perl
# install_from_profile_T430.pl - installer for a ThinkPad T430 driven by
# vmdemo-profile_T430.json. Creates UEFI GPT layout: 512 MiB ESP + root
# filesystem (ext4 or btrfs with subvolumes). Swap is zram in RAM, created
# at boot by sys-block/zram-init (no swap partition and no swapfile).
# Run as root on a Gentoo live system on a real T430. For QEMU tests use
# apply_T430_live.sh instead; this script wipes the target disk.
# Select btrfs with the profile field filesystem.root=btrfs or --fs=btrfs.
use strict;
use warnings;
use JSON::PP;
use File::Basename qw(basename dirname);
use File::Spec;
use File::Path qw(make_path);

my $VERSION = '1.0.0';
my $profile_path = shift @ARGV // 'vmdemo-profile_T430.json';
my $stage3_tar = shift @ARGV // (glob('/root/stage3-amd64-openrc-*.tar.xz'))[0];
my $allow_vm = 0;
my $fs_override;
for (@ARGV) {
    $allow_vm = 1 if $_ eq '--allow-vm';
    $fs_override = $1 if /^--fs=(ext4|btrfs)$/;
}
my $mnt = '/mnt/gentoo';

sub say_msg { print "==> $_[0]\n"; }
sub step    { print "\n### $_[0]\n"; }
sub die_msg { print STDERR "ERROR: $_[0]\n"; exit 1; }

die_msg("must run as root") unless $< == 0;
die_msg("profile not found: $profile_path") unless -f $profile_path;
die_msg("stage3 tarball not found") unless defined $stage3_tar && -f $stage3_tar;

open(my $fh, '<:raw', $profile_path) or die_msg("cannot read $profile_path: $!");
my $raw = do { local $/; <$fh>; };
close $fh;
my $p = eval { JSON::PP->new->utf8(1)->decode($raw) };
die_msg("invalid profile JSON: " . ($@ || 'decode error')) if $@ || ref $p ne 'HASH';

my $t   = $p->{target}    || die_msg("profile has no target section");
my $pk  = $p->{packages}  || {};
my $loc = $p->{locale}    || {};
my $kb  = $p->{keyboard}  || {};
my $perf= $p->{performance} || {};
my $pt  = $p->{portage}   || {};
my $desk= $p->{desktop}   || {};
my $t430= $p->{t430}      || {};

# Check ThinkPad T430 model (or allow a VM only with --allow-vm).
my $product = '';
my $product_name = '';
if (open(my $dfh, '<', '/sys/devices/virtual/dmi/id/product_version')) {
    my $l = <$dfh>; close $dfh; $l //= ''; $l =~ s/\s+$//; $product = $l;
}
if (open(my $nfh, '<', '/sys/devices/virtual/dmi/id/product_name')) {
    my $l = <$nfh>; close $nfh; $l //= ''; $l =~ s/\s+$//; $product_name = $l;
}
my $dmi = "$product $product_name";
my $is_t430 = $dmi =~ /ThinkPad\s+T430/i;
my $is_vm = (!length($dmi) || $dmi =~ /Standard PC|KVM|QEMU|Virtual|Bochs|i440FX|Q35|pc-i440fx|pc-q35/i);
if (!$is_t430 && !($allow_vm && $is_vm)) {
    die_msg("this is not a ThinkPad T430 (detected '$product'); use --allow-vm only for QEMU");
}
say_msg("hardware check: $product" . ($is_t430 ? " (T430)" : " (allowed VM)"));

my $disk = $t->{target_disk} // '/dev/sda';
die_msg("target.target_disk is empty") unless length $disk;
die_msg("target disk must be a whole /dev disk (example: /dev/sda)") unless $disk =~ m{^/dev/(?:vd[a-z]+|sd[a-z]+|hd[a-z]+|nvme\d+n\d+)$};
die_msg("target disk $disk does not exist") unless -b $disk;
my $boot_mode = $t->{boot_mode} // 'uefi';
die_msg("install_from_profile_T430.pl supports boot_mode=uefi") unless $boot_mode eq 'uefi';

open(my $mfh, '<', '/proc/mounts') or die_msg("cannot read /proc/mounts");
while (my $l = <$mfh>) {
    my ($src) = split /\s+/, $l;
    next unless defined $src;
    die_msg("refusing to install onto $disk: $src is mounted") if $src eq $disk || index($src, "$disk") == 0;
}
close $mfh;

my $fst  = $t->{filesystem} || {};
my $fs   = $fs_override // $fst->{root} // 'ext4';
my $host = $t->{hostname} // 'chicagoist';
my $tz   = $t->{timezone} // 'Europe/Berlin';
my $swap = $fst->{swap} // 'zram';
die_msg("root filesystem must be ext4 or btrfs") unless $fs eq 'ext4' || $fs eq 'btrfs';
die_msg("swap must be zram in the T430 profile (RAM zram swap)") unless $swap eq 'zram';
if ($fs eq 'btrfs') {
    my $have_btrfs = 0;
    for my $d (split /:/, ($ENV{PATH} // '')) { if (-x "$d/btrfs") { $have_btrfs = 1; last; } }
    die_msg("btrfs command not found (install sys-fs/btrfs-progs in the live system)") unless $have_btrfs;
}

my $kname = basename($disk);
my $sfx = $disk =~ m{nvme\d+n\d+$} ? 'p' : '';
my $esp = "${disk}${sfx}1";
my $part = "${disk}${sfx}2";

step("T430 installation plan: $profile_path");
say_msg("hostname        = $host");
say_msg("timezone        = $tz");
say_msg("locale          = " . ($loc->{lang} // '?'));
say_msg("keyboard        = " . ($kb->{x11_layout} // '?') . " / " . ($kb->{x11_options} // ''));
say_msg("console font    = " . ($kb->{console_font} // '?'));
say_msg("target disk     = $disk (GPT: ESP 512 MiB + ${fs} root, zram swap)");
say_msg("swap            = zram in RAM (no swap partition/file)");
say_msg("kernel          = " . ($t430->{kernel_sources} // '~sys-kernel/gentoo-sources-6.1.196') . " (manual build, frozen)");
say_msg("nvidia          = " . ($t430->{nvidia_package} // 'x11-drivers/nvidia-drivers-390.157'));
say_msg("desktop         = minimal XFCE + NetworkManager + Blueman + pavucontrol + xkb plugin (installed in chroot)");
say_msg("makeopts        = " . ($pt->{makeopts} // $perf->{makeopts} // '?'));

step("Partitioning $disk (GPT)");
system('dd', 'if=/dev/zero', "of=$disk", 'bs=1M', 'count=4', 'conv=fsync', 'status=none') == 0
    or die_msg("cannot wipe $disk");
open(my $sfdisk, '|-', 'sfdisk', '--wipe', 'always', $disk) or die_msg("cannot run sfdisk: $!");
print $sfdisk <<'SFDISK';
label: gpt
start=2048, size=512M, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="ESP"
size=+, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="T430-root"
SFDISK
close $sfdisk;
die_msg("sfdisk failed") if $? != 0;
system('partx', '-u', $disk);
for (1 .. 15) { last if -b $part; select(undef, undef, undef, 1); }
system('blockdev', '--rereadpt', $disk) unless -b $part;
for (1 .. 15) { last if -b $part; select(undef, undef, undef, 1); }
die_msg("partitions did not appear: $part") unless -b $part;
say_msg("partitions ready: $esp (ESP), $part ($fs root)");

step("Formatting filesystems");
my @fmt = (
    ['mkfs.vfat', '-F', '32', '-n', 'ESP', $esp],
    $fs eq 'btrfs'
        ? ['mkfs.btrfs', '-f', '-L', 'T430-root', $part]
        : ['mkfs.ext4', '-F', '-q', '-L', 'T430-root', $part],
);
for my $cmd (@fmt) {
    my $bin = $cmd->[0];
    my $found = 0;
    for my $d (split /:/, ($ENV{PATH} // '')) { if (-x "$d/$bin") { $found = 1; last; } }
    die_msg("$bin not found (install sys-fs/dosfstools / sys-apps/util-linux before running)") unless $found;
    system(@$cmd) == 0 or die_msg("command failed: @$cmd");
}
my $uuid = `blkid -s UUID -o value $part`; chomp $uuid if defined $uuid;
my $esp_uuid = `blkid -s UUID -o value $esp`; chomp $esp_uuid if defined $esp_uuid;
die_msg("cannot read partition UUIDs") unless $uuid && $esp_uuid;
say_msg("root UUID=$uuid; ESP UUID=$esp_uuid; swap=zram");

make_path($mnt) unless -d $mnt;
my @btrfs_opts = ('noatime', 'compress=zstd:3', 'ssd', 'discard=async', 'space_cache=v2');
my $btrfs_opts = join(',', @btrfs_opts);
if ($fs eq 'btrfs') {
    step('Creating btrfs subvolumes @, @home, @snapshots, @var_log');
    system('mount', '-t', 'btrfs', $part, $mnt) == 0 or die_msg("cannot mount $part");
    for my $sv (qw(@ @home @snapshots @var_log)) {
        system('btrfs', 'subvolume', 'create', "$mnt/$sv") == 0
            or die_msg("cannot create btrfs subvolume $sv");
    }
    system('btrfs', 'subvolume', 'set-default', "$mnt/\@") == 0
        or die_msg("cannot set default btrfs subvolume");
    system('umount', $mnt) == 0 or die_msg("cannot unmount $mnt");
    system('mount', '-t', 'btrfs', '-o', "subvol=\@,$btrfs_opts", $part, $mnt) == 0
        or die_msg("cannot mount btrfs subvolume \@");
    make_path("$mnt/home", "$mnt/.snapshots", "$mnt/var/log", "$mnt/efi");
    for my $sv (
        ['@home', "$mnt/home"],
        ['@snapshots', "$mnt/.snapshots"],
        ['@var_log', "$mnt/var/log"],
    ) {
        system('mount', '-t', 'btrfs', '-o', "subvol=$sv->[0],$btrfs_opts", $part, $sv->[1]) == 0
            or die_msg("cannot mount btrfs subvolume $sv->[0]");
    }
} else {
    system('mount', '-t', $fs, $part, $mnt) == 0 or die_msg("cannot mount $part");
    make_path("$mnt/efi");
}
system('mount', '-t', 'vfat', $esp, "$mnt/efi") == 0 or die_msg("cannot mount $esp");

step("Extracting stage3: $stage3_tar");
system('tar', '-xJpf', $stage3_tar, '-C', $mnt) == 0 or die_msg("stage3 extraction failed");
system('cp', '-L', '/etc/resolv.conf', "$mnt/etc/resolv.conf");

step("Mounting /proc, /sys, /dev, /run for chroot");
for my $d (qw(proc sys dev run)) { make_path("$mnt/$d") unless -d "$mnt/$d"; }
for my $d (qw(proc sys dev run)) {
    system('mount', '--bind', "/$d", "$mnt/$d") == 0 or die_msg("bind mount /$d failed");
}

my $write_file = sub {
    my ($path, $content, $mode) = @_;
    open(my $w, '>', $path) or die_msg("cannot write $path: $!");
    print $w $content; close $w;
    chmod($mode, $path) if defined $mode;
    say_msg("wrote $path");
};

step("Applying T430 profile values");
$write_file->("$mnt/etc/hostname", "$host\n", 0644);
$write_file->("$mnt/etc/conf.d/hostname", "hostname=\"$host\"\n", 0644);
my $hosts = '';
if (open(my $h, '<', "$mnt/etc/hosts")) { local $/; $hosts = <$h> // ''; close $h; }
$hosts .= "\n" if length($hosts) && $hosts !~ /\n\z/;
$hosts .= "127.0.1.1 $host\n";
$write_file->("$mnt/etc/hosts", $hosts, 0644);

my $zi = "$mnt/usr/share/zoneinfo/$tz";
die_msg("timezone $tz not found") unless -f $zi;
unlink("$mnt/etc/localtime");
symlink("/usr/share/zoneinfo/$tz", "$mnt/etc/localtime") or die_msg("cannot create localtime symlink");
$write_file->("$mnt/etc/timezone", "$tz\n", 0644);

my $lang = $loc->{lang} // 'ru_RU.UTF-8';
my @locales = @{ $loc->{locales} || [$lang] };
my $lg = '';
for my $l (@locales) {
    next unless defined $l && length $l;
    if ($l =~ /^([A-Za-z0-9_@-]+)\.(UTF-8|utf8)$/i) { $lg .= "$1 UTF-8\n"; }
    else { $lg .= "$l\n"; }
}
$lg ||= "en_US.UTF-8 UTF-8\n";
$write_file->("$mnt/etc/locale.gen", $lg, 0644);
$write_file->("$mnt/etc/env.d/02locale", "LANG=\"$lang\"\nLC_COLLATE=\"$lang\"\nLC_MESSAGES=\"$lang\"\n", 0644);
$write_file->("$mnt/etc/conf.d/keymaps", "keymap=\"" . ($kb->{console_keymap} // 'us') . "\"\nwindowkeys=\"yes\"\n", 0644);
$write_file->("$mnt/etc/conf.d/consolefont", "consolefont=\"" . ($kb->{console_font} // 'ter-v16n') . "\"\nconsoletranslation=\"\"\n", 0644);
make_path("$mnt/etc/X11/xorg.conf.d");
$write_file->("$mnt/etc/X11/xorg.conf.d/20-keyboard-T430.conf",
    "Section \"InputClass\"\n    Identifier \"T430 keyboard\"\n    MatchIsKeyboard \"on\"\n    Option \"XkbLayout\" \"" . ($kb->{x11_layout} // 'us,de,ru') . "\"\n    Option \"XkbOptions\" \"" . ($kb->{x11_options} // 'grp:rctrl_rshift_toggle') . "\"\nEndSection\n", 0644);

my $mc = '';
if (open(my $m, '<', "$mnt/etc/portage/make.conf")) { local $/; $mc = <$m> // ''; close $m; }
$mc .= "\n# --- ThinkPad T430 from vmdemo-profile_T430.json ---\n";
$mc .= 'MAKEOPTS="' . ($pt->{makeopts} // '-j4') . "\"\n";
$mc .= 'CPU_FLAGS_X86="mmx sse sse2 sse3 ssse3 sse4_1 sse4_2 avx f16c popcnt aes"' . "\n";
$mc .= 'VIDEO_CARDS="intel nvidia"' . "\n";
$mc .= 'INPUT_DEVICES="libinput"' . "\n";
$mc .= 'GRUB_PLATFORMS="efi-64"' . "\n";
$mc .= 'DISTDIR="/var/cache/distfiles"' . "\n" unless $mc =~ /^DISTDIR=/m;
$write_file->("$mnt/etc/portage/make.conf", $mc, 0644);

make_path("$mnt/etc/portage/binrepos.conf");
$write_file->("$mnt/etc/portage/binrepos.conf/gentoo.conf",
    "[gentoo]\npriority = 1\nsync-uri = https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64\nlocation = /var/cache/binhost/gentoo\nverify-signature = true\n", 0644);

my $fstab;
if ($fs eq 'btrfs') {
    $fstab =
        "UUID=$uuid\t/\tbtrfs\t$btrfs_opts,subvol=\@\t0\t0\n" .
        "UUID=$uuid\t/home\tbtrfs\t$btrfs_opts,subvol=\@home\t0\t0\n" .
        "UUID=$uuid\t/.snapshots\tbtrfs\t$btrfs_opts,subvol=\@snapshots\t0\t0\n" .
        "UUID=$uuid\t/var/log\tbtrfs\t$btrfs_opts,subvol=\@var_log\t0\t0\n";
} else {
    $fstab = "UUID=$uuid\t/\text4\tdefaults,noatime\t0\t1\n";
}
$fstab .= "UUID=$esp_uuid\t/efi\tvfat\tdefaults,noatime\t0\t2\n";
# No swap entry: swap is zram in RAM (sys-block/zram-init, /etc/conf.d/zram-init).
$write_file->("$mnt/etc/fstab", $fstab, 0644);
unlink("$mnt/etc/T430-swap-uuid");

# Copy T430 assets and scripts into the target for the chroot stage.
my $base = dirname(dirname(dirname(File::Spec->rel2abs(__FILE__))));
my $assets_src = "$base/assets/T430";
if (-d $assets_src) {
    make_path("$mnt/root/T430-payload/assets");
    system('cp', '-a', "$assets_src/.", "$mnt/root/T430-payload/assets/");
    rename("$mnt/root/T430-payload/assets/T430_xfce.use", "$mnt/root/T430-payload/assets/T430_xfce.use");
}
my $script_src = dirname(File::Spec->rel2abs(__FILE__));
for my $s (qw(configure_T430_chroot.sh real-install-chroot_T430.sh install_desktop_T430.sh apply_T430_live.sh)) {
    my $src = "$script_src/$s";
    if (-f $src) {
        system('cp', $src, "$mnt/root/$s") == 0 and chmod(0755, "$mnt/root/$s");
    }
}
$write_file->("$mnt/etc/T430-release", "model=ThinkPad T430\nhostname=$host\nlocale=$lang\nboot_mode=uefi\nfilesystem=$fs\nswap=zram\n", 0644);

step("Unmounting and syncing");
system('sync');
for my $d (qw(run dev sys proc efi)) { system('umount', "$mnt/$d") if -d "$mnt/$d"; }
if ($fs eq 'btrfs') {
    # Unmount nested subvolumes first.
    system('umount', "$mnt/home");
    system('umount', "$mnt/.snapshots");
    system('umount', "$mnt/var/log");
}
system('umount', $mnt) == 0 or die_msg("cannot unmount $mnt");
system('sync');
say_msg("Stage 1 finished. Mount $mnt again and run /root/real-install-chroot_T430.sh inside chroot.");
