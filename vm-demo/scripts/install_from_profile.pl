#!/usr/bin/perl
# install_from_profile.pl - demo installer driven by gentoo_profile.json.
# Core Perl modules only. Run as root inside the Gentoo live VM.
# It applies the profile values to the target disk: partition, filesystem,
# stage3, hostname, timezone, locale, keymap, make.conf, swapfile, fstab.
use strict;
use warnings;
use JSON::PP;
use File::Basename qw(basename dirname);
use File::Path qw(make_path);

my $VERSION = '0.1.0';
my $profile_path = shift @ARGV // 'gentoo_profile.json';
my $stage3_tar = shift @ARGV // (glob('/root/stage3-amd64-openrc-*.tar.xz'))[0];
my $mnt = '/mnt/gentoo';

sub say_msg { print "==> $_[0]\n"; }
sub step    { print "\n### $_[0]\n"; }
sub die_msg { print STDERR "ERROR: $_[0]\n"; exit 1; }

die_msg("must run as root") unless $< == 0;
die_msg("profile not found: $profile_path") unless -f $profile_path;
die_msg("stage3 tarball not found") unless defined $stage3_tar && -f $stage3_tar;

open(my $fh, '<:raw', $profile_path) or die_msg("cannot read $profile_path: $!");
my $raw = do { local $/; <$fh> };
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

my $disk = $t->{target_disk} // '';
die_msg("target.target_disk is empty") unless length $disk;
die_msg("target disk must be a whole /dev disk (example: /dev/vdb)") unless $disk =~ m{^/dev/(?:vd[a-z]+|sd[a-z]+|hd[a-z]+|nvme\d+n\d+)$};
die_msg("target disk $disk does not exist") unless -b $disk;

# Safety: never touch a disk that is part of the running system.
open(my $mfh, '<', '/proc/mounts') or die_msg("cannot read /proc/mounts");
while (my $l = <$mfh>) {
    my ($src) = split /\s+/, $l;
    next unless defined $src;
    die_msg("refusing to install onto $disk: $src is mounted (live system)") if $src eq $disk || index($src, "$disk") == 0;
}
close $mfh;

my $fs   = $t->{filesystem}{root} // 'ext4';
my $fst  = $t->{filesystem} || {};
my $host = $t->{hostname} // 'gentoo';
my $tz   = $t->{timezone} // 'UTC';
my $swap = $fst->{swap} // 'none';
my $swap_gb = $fst->{swap_size_gb} // 0;

my $kname = basename($disk);
my $part = $disk =~ m{nvme\d+n\d+$} ? "${disk}p1" : "${disk}1";

step("Reading the profile: $profile_path");
say_msg("hostname        = $host");
say_msg("timezone        = $tz");
say_msg("init system     = " . ($t->{init_system} // '?'));

say_msg("root filesystem = $fs");
say_msg("swap            = $swap" . ($swap =~ /swapfile|partition/ ? " (${swap_gb} GiB)" : ''));
say_msg("target disk     = $disk -> $part");
say_msg("kernel          = " . ($t->{kernel}{package} // '?') . " (" . ($t->{kernel}{build} // '?') . ")");
say_msg("makeopts        = " . ($pt->{makeopts} // $perf->{makeopts} // '?'));
say_msg("emerge opts     = " . ($pt->{emerge_default_opts} // $perf->{emerge_default_opts} // '?'));
say_msg("locale          = " . ($loc->{lang} // '?'));
say_msg("keymap / font   = " . ($kb->{console_keymap} // '?') . ' / ' . ($kb->{console_font} // '?'));
say_msg("desktop         = " . ($desk->{environment} // '?'));
say_msg("binary packages = " . join(', ', @{ $pk->{binary_install} || [] }));
say_msg("source packages = " . join(', ', @{ $pk->{compile_from_source} || [] }));
say_msg("extra packages  = " . join(', ', @{ $pk->{extra_install} || [] }));
say_msg("package policy  = " . ($pk->{source_strategy} // '?'));

# 1. Partition table (MBR) with one Linux partition.
step("Partitioning $disk (MBR, one Linux partition)");
system('dd', 'if=/dev/zero', "of=$disk", 'bs=1M', 'count=4', 'conv=fsync', 'status=none') == 0
    or die_msg("cannot wipe $disk");
# Use sfdisk: fdisk 2.42 can break non-interactive stdin scripts.
open(my $sfdisk, '|-', 'sfdisk', '--wipe', 'always', $disk) or die_msg("cannot run sfdisk: $!");
print $sfdisk <<'SFDISK';
label: dos
start=2048, type=83
SFDISK
close $sfdisk;
die_msg("sfdisk failed") if $? != 0;

system('partx', '-u', $disk) if system('sh', '-c', 'command -v partx >/dev/null 2>&1') == 0;
for (1 .. 10) { last if -b $part; select(undef, undef, undef, 1); }
if (!-b $part) {
    system('blockdev', '--rereadpt', $disk);
    for (1 .. 10) { last if -b $part; select(undef, undef, undef, 1); }
}
die_msg("partition $part did not appear") unless -b $part;
say_msg("partition ready: $part");

# 2. Filesystem.
step("Creating $fs filesystem on $part");
my @mk = $fs eq 'ext4' ? ('mkfs.ext4', '-F', '-q', '-L', 'gentoo_root', $part)
       : $fs eq 'xfs'  ? ('mkfs.xfs', '-f', '-q', '-L', 'gentoo_root', $part)
       : $fs eq 'btrfs'? ('mkfs.btrfs', '-f', '-L', 'gentoo_root', $part)
       : die_msg("unsupported root filesystem: $fs");
system(@mk) == 0 or die_msg("mkfs failed");

my $uuid = `blkid -s UUID -o value $part`;
chomp $uuid if defined $uuid;
die_msg("cannot read UUID of $part") unless defined $uuid && length $uuid;
say_msg("UUID=$uuid");

make_path($mnt) unless -d $mnt;
system('mount', '-t', $fs, $part, $mnt) == 0 or die_msg("cannot mount $part");

# 3. Extract stage3.
step("Extracting stage3: $stage3_tar");
my $rc = system('tar', '-xJpf', $stage3_tar, '-C', $mnt);
die_msg("stage3 extraction failed") if $rc != 0;
say_msg("stage3 extracted to $mnt");

system('cp', '-L', '/etc/resolv.conf', "$mnt/etc/resolv.conf");

# 4. Bind mounts for chroot.
step("Mounting /proc, /sys, /dev for chroot");
for my $d (qw(proc sys dev run)) {
    make_path("$mnt/$d") unless -d "$mnt/$d";
}
for my $d (qw(proc sys dev run)) {
    system('mount', '--bind', "/$d", "$mnt/$d") == 0 or die_msg("bind mount /$d failed");
}

# 5. Apply profile values as target configuration files.
step("Applying profile values to the installed system");

sub write_file {
    my ($path, $content, $mode) = @_;
    open(my $w, '>', $path) or die_msg("cannot write $path: $!");
    print $w $content;
    close $w;
    chmod($mode, $path) if defined $mode;
    say_msg("wrote $path");
}

# hostname
write_file("$mnt/etc/hostname", "$host\n", 0644);
write_file("$mnt/etc/conf.d/hostname", "hostname=\"$host\"\n", 0644);
my $hosts = '';
if (open(my $h, '<', "$mnt/etc/hosts")) { local $/; $hosts = <$h> // ''; close $h; }
if ($hosts !~ /^\s*127\.0\.1\.1\s+$host\b/m) {
    $hosts .= "127.0.1.1 $host\n" unless $hosts =~ /\n\z/ || $hosts eq '';
    $hosts .= "127.0.1.1 $host\n" if $hosts eq '';
    write_file("$mnt/etc/hosts", $hosts, 0644);
}

# timezone
my $zi = "$mnt/usr/share/zoneinfo/$tz";
die_msg("timezone $tz not found in stage3 zoneinfo") unless -f $zi;
unlink("$mnt/etc/localtime");
symlink("/usr/share/zoneinfo/$tz", "$mnt/etc/localtime") or die_msg("cannot create localtime symlink: $!");
write_file("$mnt/etc/timezone", "$tz\n", 0644);

# locale
my @locales = @{ $loc->{locales} || [] };
@locales = ($loc->{lang}) if !@locales && $loc->{lang};
my $lg = '';
for my $l (@locales) {
    next unless defined $l && length $l;
    if ($l =~ /^([A-Za-z0-9_@-]+)\.(UTF-8|utf8)$/i) { $lg .= "$1 UTF-8\n"; }
    else { $lg .= "$l\n"; }
}
$lg ||= "en_US.UTF-8 UTF-8\n";
write_file("$mnt/etc/locale.gen", $lg, 0644);
write_file("$mnt/etc/env.d/02locale", "LANG=\"$loc->{lang}\"\nLC_COLLATE=\"$loc->{lang}\"\n", 0644);
system('chroot', $mnt, 'locale-gen') == 0 or die_msg("locale-gen failed");
system('chroot', $mnt, 'env-update') == 0 or die_msg("env-update failed");

# console keymap / font
my $keymap = $kb->{console_keymap} // 'us';
my $font   = $kb->{console_font} // 'default';
write_file("$mnt/etc/conf.d/keymaps",
    "keymap=\"$keymap\"\nwindowkeys=\"yes\"\nconsolefont=\"$font\"\n", 0644);

# make.conf (keep stage3 base, append profile block)
my $mc = '';
if (open(my $m, '<', "$mnt/etc/portage/make.conf")) { local $/; $mc = <$m> // ''; close $m; }
$mc .= "\n# --- values from gentoo_profile.json ---\n";
$mc .= 'MAKEOPTS="' . ($pt->{makeopts} // '-j1') . "\"\n";
$mc .= 'EMERGE_DEFAULT_OPTS="' . ($pt->{emerge_default_opts} // '') . "\"\n";
my @use = @{ $pt->{suggested_global_use_flags} || [] };
$mc .= 'USE="' . join(' ', @use) . "\"\n" if @use;
write_file("$mnt/etc/portage/make.conf", $mc, 0644);

# Binary package host: write /etc/portage/binrepos.conf/gentoo.conf for the official Gentoo binhost.
my $bin_src = ref $pk->{binary_source} eq 'HASH' ? ($pk->{binary_source}{mode} // '') : '';
my $arch = $pt->{arch} // 'amd64';
my %binhost_uri = (
    amd64 => 'https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64',
    arm64 => 'https://distfiles.gentoo.org/releases/arm64/binpackages/23.0/arm64',
);
if ($bin_src =~ /official/ && $binhost_uri{$arch}) {
    make_path("$mnt/etc/portage/binrepos.conf");
    write_file("$mnt/etc/portage/binrepos.conf/gentoo.conf",
        "[gentoo]\npriority = 1\nsync-uri = $binhost_uri{$arch}\nlocation = /var/cache/binhost/gentoo\nverify-signature = true\n",
        0644);
} elsif ($bin_src =~ /official/) {
    say_msg("WARN: no official binhost URI known for arch '$arch'; binrepos.conf not written");
}

# swapfile
my @fstab;
push @fstab, "UUID=$uuid\t/\t$fs\tdefaults,noatime\t0\t1";
if ($swap eq 'swapfile') {
    my $requested_mb = int($swap_gb * 1024);
    die_msg("swap_size_gb must be > 0 for swapfile") unless $requested_mb > 0;
    my $size_mb = $requested_mb > 1024 ? 1024 : $requested_mb;
    if ($size_mb != $requested_mb) {
        say_msg("WARN: target disk is 4 GiB; limiting swapfile from ${swap_gb} GiB to 1 GiB");
    }
    say_msg("creating " . ($size_mb / 1024) . " GiB swapfile");
    # dd with status=progress is noisy; use conv=fsync and no status.
    system('dd', 'if=/dev/zero', "of=$mnt/swapfile", 'bs=1M', "count=$size_mb", 'status=none') == 0
        or die_msg("swapfile creation failed");
    chmod(0600, "$mnt/swapfile");
    system('mkswap', "$mnt/swapfile") == 0 or die_msg("mkswap failed");
    push @fstab, "/swapfile\tnone\tswap\tsw\t0\t0";
} elsif ($swap eq 'zram') {
    say_msg("zram swap selected: configure OpenRC zram service after first boot");
} elsif ($swap eq 'partition') {
    say_msg("WARN: swap partition is not implemented in this demo installer");
}
write_file("$mnt/etc/fstab", join("\n", @fstab) . "\n", 0644);

# Enable OpenRC services from profile.
for my $svc ('keymaps', 'hostname', 'swap') {
    my $initscript = "$mnt/etc/init.d/$svc";
    next unless -x $initscript;
    system('chroot', $mnt, 'rc-update', 'add', $svc, 'boot') == 0
        or say_msg("WARN: rc-update add $svc failed");
}

# Demo-only hook: the installed VM prints the applied profile and powers off.
if (-f '/root/verify-target.sh') {
    system('chroot', $mnt, 'rc-update', 'add', 'local', 'default') == 0
        or say_msg("WARN: rc-update add local default failed");
    make_path("$mnt/etc/local.d");
    system('cp', '/root/verify-target.sh', "$mnt/etc/local.d/demo-verify.start") == 0
        or die_msg("cannot install verify script");
    chmod(0755, "$mnt/etc/local.d/demo-verify.start");
    say_msg("installed demo verification hook /etc/local.d/demo-verify.start");
}

# Package plan printed for the next phase.
step("Package plan from the profile (verified on Gentoo before running)");
say_msg("binhost sync-uri = " . ($binhost_uri{$arch} && $bin_src =~ /official/ ? $binhost_uri{$arch} : 'not configured'));
say_msg("init system: " . ($t->{init_system} // '?') . "; profile hint: " . ($pt->{profile_selection_hint} // '?'));
say_msg("kernel package: " . ($t->{kernel}{package} // '?'));
say_msg("binary source: " . ($pk->{binary_source}{mode} // '?') . "; flags hint: " . ($pk->{binary_source}{emerge_flags_hint} // '?'));
if (@{ $pk->{binary_install} || [] }) {
    say_msg("emerge --getbinpkg --binpkg-respect-use=y " . join(' ', @{ $pk->{binary_install} }));
}
if (@{ $pk->{compile_from_source} || [] }) {
    say_msg("compile from source (\@world/\@system): " . join(' ', @{ $pk->{compile_from_source} }));
}
if (@{ $pk->{meta_packages} || [] }) {
    say_msg("desktop meta packages: " . join(' ', @{ $pk->{meta_packages} }));
}
if (@{ $pk->{extra_install} || [] }) {
    say_msg("extra packages: " . join(' ', @{ $pk->{extra_install} }));
}

# 6. Unmount.
step("Unmounting and syncing");
system('sync');
for my $d (qw(run dev sys proc)) {
    system('umount', "$mnt/$d") if -d "$mnt/$d";
}
system('umount', $mnt) == 0 or die_msg("cannot unmount $mnt");
system('sync');
say_msg("Install finished. Target disk: $disk (UUID=$uuid)");
