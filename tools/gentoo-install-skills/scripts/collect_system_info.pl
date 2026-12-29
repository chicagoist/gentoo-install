#!/usr/bin/env perl
#
# collect_system_info.pl
#
# Collect hardware, operating system and driver facts from this computer and
# write them to JSON. The JSON is meant as input for an automated Gentoo
# install: CPU flags, GPU, storage, network, firmware mode, boot loader,
# locale, microcode and firmware packages are all included.
#
# Cross-platform: Linux (full), macOS and Windows (best effort).
# Uses only core Perl modules; external tools are optional and every tool has
# a /proc, /sys or OS API fallback.
#
use strict;
use warnings;

use Config ();
use File::Basename ();
use File::Spec ();
use Getopt::Long ();
use JSON::PP ();
use POSIX ();
use Sys::Hostname ();

our $VERSION = '0.1.0';
my $SCHEMA_VERSION = 1;

sub usage {
    print <<"USAGE";
collect_system_info.pl $VERSION - collect system facts for a clean Gentoo install.

Usage: $0 [options]

  -o, --out FILE   write JSON to FILE (default: system_info.json)
      --stdout     write JSON to standard output instead of a file
      --compact    write compact JSON (default: pretty)
      --version    print version and exit
  -h, --help       print this help and exit
USAGE
}

my %opt = (out => 'system_info.json');
Getopt::Long::Configure('bundling');
my $opts_ok = Getopt::Long::GetOptions(
    'out|o=s' => \$opt{out},
    'stdout'  => \$opt{stdout},
    'compact' => \$opt{compact},
    'version' => \$opt{version},
    'help|h'  => \$opt{help},
);
if (!$opts_ok) { usage(); exit 2; }
if ($opt{help}) { usage(); exit 0; }
if ($opt{version}) { print "collect_system_info.pl $VERSION\n"; exit 0; }

# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

my @NOTES;
sub note { push @NOTES, join('', map { defined $_ ? $_ : '' } @_); }

my %HAVE;
sub resolve_exe {
    my ($cmd) = @_;
    return $cmd if $cmd =~ m{[\\/]} && -f $cmd && -x $cmd;
    return $HAVE{$cmd} if exists $HAVE{$cmd};
    my $found = '';
    for my $dir (File::Spec->path) {
        my $p = File::Spec->catfile($dir, $cmd);
        if (-f $p && -x $p) { $found = $p; last; }
    }
    return $HAVE{$cmd} = $found;
}

# Run a program and return its stdout as one string (undef if it is missing).
sub run {
    my ($cmd, @args) = @_;
    my $exe = resolve_exe($cmd);
    return undef unless length $exe;
    my $pid = open(my $fh, '-|');
    return undef unless defined $pid;
    if (!$pid) {
        open STDERR, '>', File::Spec->devnull;
        { no warnings 'exec'; exec { $exe } $exe, @args; }
        POSIX::_exit(127);
    }
    local $/;
    my $out = <$fh>;
    close $fh;
    return $out;
}

sub slurp {
    my ($path) = @_;
    open(my $fh, '<', $path) or return undef;
    local $/;
    my $text = <$fh>;
    close $fh;
    return $text;
}

sub first_line {
    my ($path) = @_;
    my $text = slurp($path);
    return undef unless defined $text;
    my ($line) = split /\n/, $text;
    return undef unless defined $line;
    $line =~ s/^\s+|\s+$//g;
    return length $line ? $line : undef;
}

sub link_basename {
    my ($path) = @_;
    my $target = readlink($path);
    return undef unless defined $target;
    $target =~ s{/+$}{};
    return File::Basename::basename($target);
}

sub uniq { my %seen; return grep { !$seen{$_}++ } @_; }

sub jdecode {
    my ($text) = @_;
    return undef unless defined $text;
    return eval { JSON::PP->new->utf8(0)->decode($text) };
}

sub parse_kv_file {
    my ($path) = @_;
    my %kv;
    my $text = slurp($path);
    return %kv unless defined $text;
    for my $line (split /\n/, $text) {
        next if $line =~ /^\s*(?:#|$)/;
        next unless $line =~ /=/;
        my ($k, $v) = split /=/, $line, 2;
        $k =~ s/^\s+|\s+$//g;
        $v =~ s/^\s+|\s+$//g;
        $v =~ s/^"(.*)"$/$1/;
        $v =~ s/^'(.*)'$/$1/;
        $kv{$k} = $v;
    }
    return %kv;
}

sub walk_block {
    my ($nodes, $cb) = @_;
    return unless ref $nodes eq 'ARRAY';
    for my $node (@$nodes) {
        next unless ref $node eq 'HASH';
        $cb->($node);
        walk_block($node->{children}, $cb) if $node->{children};
    }
}

# Run one collector; a failure is recorded in notes and in the section itself
# instead of aborting the whole run.
sub try_section {
    my ($data, $name, $code, @args) = @_;
    my $result = eval { $code->(@args) };
    if ($@) {
        my $err = $@;
        $err =~ s/\s+$//;
        note("$name: $err");
        $data->{$name} = { error => $err };
        return;
    }
    $data->{$name} = $result;
}

# ---------------------------------------------------------------------------
# Platform info
# ---------------------------------------------------------------------------

sub collect_platform {
    my %p;
    my @u = POSIX::uname();
    @p{qw(sysname nodename release version machine)} = @u[0 .. 4];
    $p{perl_archname} = $Config::Config{archname};
    $p{os_family}     = $^O;

    if ($^O eq 'linux') {
        my $text = slurp('/etc/os-release');
        $text = slurp('/usr/lib/os-release') unless defined $text;
        if (defined $text) {
            my %rel;
            for my $line (split /\n/, $text) {
                next if $line =~ /^\s*(?:#|$)/;
                next unless $line =~ /=/;
                my ($k, $v) = split /=/, $line, 2;
                $v =~ s/^\s+|\s+$//g;
                $v =~ s/^"(.*)"$/$1/;
                $rel{$k} = $v;
            }
            $p{os_release}   = \%rel;
            $p{distribution} = $rel{PRETTY_NAME} || $rel{NAME};
        }
        my $virt = run('systemd-detect-virt');
        if (defined $virt) {
            $virt =~ s/\s+$//;
            $p{virtualization} = $virt if length $virt && $virt ne 'none';
        }
    }

    return \%p;
}

# ---------------------------------------------------------------------------
# CPU
# ---------------------------------------------------------------------------

sub cpu_from_procfs {
    my $text = slurp('/proc/cpuinfo');
    return undef unless defined $text && length $text;

    my @cpus;
    for my $block (split /\n\n+/, $text) {
        my %h;
        for my $line (split /\n/, $block) {
            $h{$1} = $2 if $line =~ /^([^:]+?)\s*:\s*(.*?)\s*$/;
        }
        push @cpus, \%h if keys %h;
    }
    return undef unless @cpus;

    my %first = %{ $cpus[0] };
    my %info = (
        processors => scalar @cpus,
    );
    $info{model}  = $first{'model name'}         if defined $first{'model name'};
    $info{vendor} = $first{vendor_id}            if defined $first{vendor_id};
    $info{cpu_family} = $first{'cpu family'} + 0 if defined $first{'cpu family'};
    $info{model_id}   = $first{model} + 0        if defined $first{model};
    $info{stepping}   = $first{stepping} + 0     if defined $first{stepping};
    $info{microcode}  = $first{microcode}        if defined $first{microcode};
    $info{cache_size} = $first{'cache size'}     if defined $first{'cache size'};
    $info{cores_per_socket} = $first{'cpu cores'} + 0 if defined $first{'cpu cores'};

    my %sockets = map { defined $_->{'physical id'} ? ($_->{'physical id'} => 1) : () } @cpus;
    $info{sockets} = keys %sockets ? scalar keys %sockets : 1;

    if ($info{sockets} && $info{cores_per_socket} && $info{processors}) {
        $info{threads_per_core} = $info{processors} / ($info{sockets} * $info{cores_per_socket});
    }
    if (defined $first{siblings} && defined $info{cores_per_socket} && $info{cores_per_socket}) {
        $info{threads_per_core} //= $first{siblings} / $info{cores_per_socket};
    }

    if (defined $first{flags}) {
        $info{flags} = [ split /\s+/, $first{flags} ];
    }

    return \%info;
}

sub collect_cpu {
    my %cpu;

    if ($^O eq 'linux') {
        my $procfs = cpu_from_procfs();
        %cpu = %$procfs if $procfs;
    }

    my $json = run('lscpu', '-J');
    if (defined $json && length $json) {
        my $d = jdecode($json);
        if (ref $d eq 'HASH' && ref $d->{lscpu} eq 'ARRAY') {
            my %m;
            for my $entry (@{ $d->{lscpu} }) {
                next unless ref $entry eq 'HASH' && defined $entry->{field};
                my $k = lc $entry->{field};
                $k =~ s/[^a-z0-9]+/_/g;
                $k =~ s/^_+|_+$//g;
                $m{$k} = $entry->{data};
            }
            $cpu{lscpu} = \%m;
            $cpu{model}     = $m{model_name} if defined $m{model_name};
            $cpu{vendor}    = $m{vendor_id}  if defined $m{vendor_id};
            $cpu{architecture} = $m{architecture} if defined $m{architecture};
            $cpu{sockets}   = $m{socket_s} + 0 if defined $m{socket_s} && $m{socket_s} =~ /^\d+$/;
            $cpu{cores_per_socket} = $m{core_s_per_socket} + 0
                if defined $m{core_s_per_socket} && $m{core_s_per_socket} =~ /^\d+$/;
            $cpu{logical_cpus} = $m{cpu_s} + 0
                if defined $m{cpu_s} && $m{cpu_s} =~ /^\d+$/;
            $cpu{max_mhz} = $m{max_mhz} + 0
                if defined $m{max_mhz} && $m{max_mhz} =~ /^\d/;
        }
    }

    $cpu{logical_cpus} //= $cpu{processors};
    if ($cpu{logical_cpus} && $cpu{sockets} && $cpu{cores_per_socket} && !$cpu{threads_per_core}) {
        $cpu{threads_per_core} = $cpu{logical_cpus} / ($cpu{sockets} * $cpu{cores_per_socket});
    }

    if ($^O eq 'darwin') {
        my $brand = run('sysctl', '-n', 'machdep.cpu.brand_string');
        if (defined $brand) { $brand =~ s/\s+$//; $cpu{model} = $brand if length $brand; }
        my $ncpu = run('sysctl', '-n', 'hw.logicalcpu');
        $cpu{logical_cpus} = $ncpu + 0 if defined $ncpu && $ncpu =~ /^\d+/;
    }

    return \%cpu;
}

# ---------------------------------------------------------------------------
# Memory
# ---------------------------------------------------------------------------

sub collect_memory {
    my %mem;
    my $text = slurp('/proc/meminfo');
    if (defined $text) {
        for my $line (split /\n/, $text) {
            if ($line =~ /^(\w+):\s+(\d+)\s*kB/) {
                my ($k, $v) = (lc $1, $2 + 0);
                $mem{"${k}_kb"}    = $v;
                $mem{"${k}_bytes"} = $v * 1024;
            }
        }
        $mem{total_gib} = sprintf('%.2f', $mem{memtotal_bytes} / 1073741824)
            if $mem{memtotal_bytes};
    }

    return \%mem;
}

# ---------------------------------------------------------------------------
# Motherboard / firmware / chassis (DMI)
# ---------------------------------------------------------------------------

sub collect_motherboard {
    my %board;
    my @fields = qw(
        sys_vendor product_name product_version
        board_vendor board_name board_version
        bios_vendor bios_version bios_date
        chassis_vendor chassis_type
    );
    for my $f (@fields) {
        my $v = first_line("/sys/class/dmi/id/$f");
        $board{$f} = $v if defined $v;
    }
    return \%board;
}

# ---------------------------------------------------------------------------
# Storage
# ---------------------------------------------------------------------------

sub collect_storage {
    my @attempts = (
        [ '-J', '-b', '-o', 'NAME,KNAME,PATH,SIZE,TYPE,FSTYPE,LABEL,UUID,PARTUUID,MOUNTPOINT,MODEL,SERIAL,ROTA,TRAN' ],
        [ '-J', '-b', '-o', 'NAME,KNAME,SIZE,TYPE,FSTYPE,LABEL,UUID,MOUNTPOINT,MODEL,SERIAL,ROTA,TRAN' ],
    );
    for my $args (@attempts) {
        my $out = run('lsblk', @$args);
        next unless defined $out && length $out;
        my $d = jdecode($out);
        if (ref $d eq 'HASH' && ref $d->{blockdevices} eq 'ARRAY') {
            return { source => 'lsblk', devices => $d->{blockdevices} };
        }
    }

    note('storage: lsblk unavailable, using /sys/block');
    my @devs;
    for my $dir (sort glob '/sys/block/*') {
        my $name = File::Basename::basename($dir);
        my %dev = (name => $name, kname => $name, path => "/dev/$name");
        my $sz = first_line("$dir/size");
        $dev{size} = ($sz + 0) * 512 if defined $sz;
        my $rota = first_line("$dir/queue/rotational");
        $dev{rota} = $rota + 0 if defined $rota;
        my $model = first_line("$dir/device/model");
        $dev{model} = $model if defined $model;
        $dev{type} = -f "$dir/partition" ? 'part' : ($name =~ /^(?:loop|ram|zram)/ ? 'loop' : 'disk');
        push @devs, \%dev;
    }
    return { source => 'sysfs', devices => \@devs };
}

# ---------------------------------------------------------------------------
# PCI devices and their drivers
# ---------------------------------------------------------------------------

sub collect_pci {
    my $out = run('lspci', '-nnk');
    if (!defined $out || !length $out) {
        note('pci: lspci not available (install pciutils for driver details)');
        return { devices => [] };
    }

    my (@devs, $cur);
    for my $line (split /\n/, $out) {
        if ($line =~ /^([0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-9a-f]|[0-9a-f]{2}:[0-9a-f]{2}\.[0-9a-f])\s+([^:]+):\s*(.*)$/) {
            my ($slot, $class, $rest) = ($1, $2, $3);
            my $dev = { slot => $slot, class => $class };
            if ($rest =~ /^(.*?)\s*\[([0-9a-f]{4}):([0-9a-f]{4})\]\s*(?:\(rev\s+([0-9a-f]+)\))?\s*$/) {
                $dev->{name}      = $1;
                $dev->{vendor_id} = $2;
                $dev->{device_id} = $3;
                $dev->{revision}  = $4 if defined $4;
            } else {
                $dev->{name} = $rest;
            }
            push @devs, $dev;
            $cur = $dev;
        } elsif ($cur && $line =~ /^\s+Subsystem:\s*(.*)$/) {
            $cur->{subsystem} = $1;
        } elsif ($cur && $line =~ /^\s+Kernel driver in use:\s*(.*)$/) {
            $cur->{driver} = $1;
        } elsif ($cur && $line =~ /^\s+Kernel modules:\s*(.*)$/) {
            my @mods = split /\s+/, $1;
            $cur->{modules} = \@mods if @mods;
        }
    }

    return { devices => \@devs };
}

# ---------------------------------------------------------------------------
# USB devices
# ---------------------------------------------------------------------------

sub collect_usb {
    my %usb;
    my @devs;

    my $out = run('lsusb');
    if (defined $out && length $out) {
        for my $line (split /\n/, $out) {
            if ($line =~ /^Bus\s+(\d+)\s+Device\s+(\d+):\s+ID\s+([0-9a-f]{4}):([0-9a-f]{4})\s*(.*)$/) {
                push @devs, {
                    bus        => $1 + 0,
                    device     => $2 + 0,
                    vendor_id  => $3,
                    product_id => $4,
                    description => $5,
                };
            }
        }
        $usb{source} = 'lsusb';
    }

    if (!@devs && -d '/sys/bus/usb/devices') {
        $usb{source} = 'sysfs';
        for my $dir (sort glob '/sys/bus/usb/devices/*') {
            my $vid = first_line("$dir/idVendor");
            next unless defined $vid;
            push @devs, {
                vendor_id  => $vid,
                product_id => first_line("$dir/idProduct"),
                manufacturer => first_line("$dir/manufacturer"),
                product    => first_line("$dir/product"),
                serial     => first_line("$dir/serial"),
            };
        }
    }

    if (!@devs) {
        note('usb: no USB information available');
    }
    $usb{devices} = \@devs;
    return \%usb;
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------

sub collect_network {
    my %net;
    my @ifaces;

    my %addresses;
    my $ipjson = run('ip', '-j', 'addr', 'show');
    if (defined $ipjson && length $ipjson) {
        my $list = jdecode($ipjson);
        if (ref $list eq 'ARRAY') {
            for my $if (grep { ref $_ eq 'HASH' } @$list) {
                next unless defined $if->{ifname};
                my @addrs;
                for my $a (@{ $if->{addr_info} || [] }) {
                    next unless ref $a eq 'HASH';
                    push @addrs, {
                        family    => $a->{family},
                        address   => $a->{local},
                        prefixlen => $a->{prefixlen},
                        scope     => $a->{scope},
                        label     => $a->{label},
                    };
                }
                $addresses{ $if->{ifname} } = \@addrs;
            }
        }
    }

    if ($^O eq 'linux' && -d '/sys/class/net') {
        for my $dir (sort glob '/sys/class/net/*') {
            my $name = File::Basename::basename($dir);
            my %if = (name => $name);
            my $v;

            $v = first_line("$dir/address");
            $if{mac_address} = $v if defined $v;
            $v = first_line("$dir/operstate");
            $if{operstate} = $v if defined $v;
            $v = first_line("$dir/mtu");
            $if{mtu} = $v + 0 if defined $v;
            $v = first_line("$dir/speed");
            $if{speed_mbps} = $v + 0 if defined $v && $v =~ /^\d+$/ && $v > 0;
            $if{driver} = link_basename("$dir/device/driver");
            $if{pci_slot} = link_basename("$dir/device") if -e "$dir/device";
            $if{wireless} = (-d "$dir/phy80211" || -d "$dir/wireless") ? JSON::PP::true : JSON::PP::false;

            if ($if{wireless}) {
                $if{type} = 'wifi';
            } elsif ($name =~ /^(?:lo|docker\d*|veth|br-|virbr|tun\d*|tap\d*|sit\d*|bond\d*|vlan)/) {
                $if{type} = 'virtual';
            } elsif ($name =~ /^ww/) {
                $if{type} = 'wwan';
            } elsif ($name =~ /^(?:en|eth|em\d|ens|eno|enp)/) {
                $if{type} = 'ethernet';
            } else {
                $if{type} = 'unknown';
            }
            $if{addresses} = $addresses{$name} if exists $addresses{$name};
            push @ifaces, \%if;
        }
    }

    $net{interfaces} = \@ifaces;

    my $routes = run('ip', '-j', 'route', 'show', 'default');
    if (defined $routes && length $routes) {
        my $r = jdecode($routes);
        $net{default_routes} = $r if ref $r eq 'ARRAY';
    }

    my @dns;
    my $resolv = slurp('/etc/resolv.conf');
    if (defined $resolv) {
        for my $line (split /\n/, $resolv) {
            push @dns, $1 if $line =~ /^\s*nameserver\s+(\S+)/;
        }
    }
    $net{dns_servers} = \@dns if @dns;

    return \%net;
}

# ---------------------------------------------------------------------------
# Kernel modules
# ---------------------------------------------------------------------------

sub collect_kernel_modules {
    my $out = run('lsmod');
    $out = slurp('/proc/modules') if !defined $out || !length $out;
    return { modules => [] } unless defined $out;

    my @mods;
    for my $line (split /\n/, $out) {
        next if $line =~ /^Module\s/;
        next unless $line =~ /^(\S+)\s+(\d+)\s+(\d+)\s*(.*)$/;
        my ($name, $size, $used, $deps) = ($1, $2, $3, $4);
        my @d = grep { length $_ && $_ ne '-' } split /[,\s]+/, $deps;
        push @mods, { name => $name, size => $size + 0, used_by => $used + 0, deps => \@d };
    }

    return { count => scalar(@mods), modules => \@mods };
}

# ---------------------------------------------------------------------------
# Firmware / boot mode
# ---------------------------------------------------------------------------

sub collect_firmware {
    my %fw;
    if ($^O eq 'linux') {
        $fw{boot_mode} = -d '/sys/firmware/efi' ? 'uefi' : 'bios';
        if ($fw{boot_mode} eq 'uefi') {
            my ($size_file) = glob '/sys/firmware/efi/fw_platform_size';
            if ($size_file) {
                my $v = first_line($size_file);
                $fw{efi_platform_bits} = $v + 0 if defined $v && $v =~ /^\d+$/;
            }
            my ($efivar) = glob '/sys/firmware/efi/efivars/SecureBoot-*';
            if ($efivar) {
                my $raw = slurp($efivar);
                if (defined $raw && length($raw) >= 5) {
                    $fw{secure_boot} = ord(substr($raw, 4, 1)) ? JSON::PP::true : JSON::PP::false;
                }
            } else {
                note('firmware: SecureBoot efivar is not readable (run as root for this field)');
            }
        }
    }
    return \%fw;
}

# ---------------------------------------------------------------------------
# Boot
# ---------------------------------------------------------------------------

sub collect_boot {
    my %boot;
    if ($^O eq 'linux') {
        my $cmdline = first_line('/proc/cmdline');
        if (defined $cmdline) {
            $boot{kernel_cmdline} = $cmdline;
            $boot{root_parameter} = $1 if $cmdline =~ /(?:^|\s)root=(\S+)/;
        }

        my %candidates = (
            grub2        => [ '/boot/grub/grub.cfg', '/boot/grub2/grub.cfg' ],
            'systemd-boot' => [ '/boot/loader/loader.conf' ],
            refind       => [ '/boot/EFI/refind/refind.conf' ],
            syslinux     => [ '/boot/syslinux/syslinux.cfg', '/boot/extlinux/extlinux.conf' ],
        );
        my @found;
        for my $name (sort keys %candidates) {
            push @found, $name if grep { -e $_ } @{ $candidates{$name} };
        }
        $boot{bootloaders_found} = \@found if @found;

        my $src = run('findmnt', '-n', '-o', 'SOURCE', '/');
        if (defined $src) {
            $src =~ s/\s+$//;
            $boot{root_filesystem_source} = $src if length $src;
        }
    }
    return \%boot;
}

# ---------------------------------------------------------------------------
# Locale, timezone, keyboard
# ---------------------------------------------------------------------------

sub collect_locale {
    my %loc;
    if ($^O eq 'linux') {
        my %locale = parse_kv_file('/etc/locale.conf');
        $loc{locale} = \%locale if %locale;
        my %vconsole = parse_kv_file('/etc/vconsole.conf');
        $loc{vconsole} = \%vconsole if %vconsole;
        my %keyboard = parse_kv_file('/etc/default/keyboard');
        $loc{keyboard_config} = \%keyboard if %keyboard;

        my $tz;
        if (-l '/etc/localtime') {
            my $target = readlink('/etc/localtime');
            $tz = $1 if defined $target && $target =~ m{zoneinfo/(.+)$};
        }
        $tz //= first_line('/etc/timezone');
        $loc{timezone} = $tz if defined $tz;
    }
    return \%loc;
}

# ---------------------------------------------------------------------------
# Gentoo install hints (derived from the collected facts)
# ---------------------------------------------------------------------------

sub block_drivers {
    my %seen;
    for my $dir (glob '/sys/block/*') {
        my $name = File::Basename::basename($dir);
        next if $name =~ /^(?:loop|ram|zram|sr|fd|dm-)/;
        my $drv = link_basename("$dir/device/driver");
        $seen{$drv} = 1 if defined $drv;
    }
    return [ sort keys %seen ];
}

sub collect_gentoo_hints {
    my ($d) = @_;
    my %h;

    my $cpu = $d->{cpu} || {};
    my $threads = $cpu->{logical_cpus} || $cpu->{processors} || 1;
    $h{makeopts} = { jobs => $threads + 0, suggested => "-j$threads" };

    my %archmap = (
        x86_64  => 'amd64',
        i386    => 'x86',
        i686    => 'x86',
        aarch64 => 'arm64',
        armv7l  => 'arm',
        armv6l  => 'arm',
        riscv64 => 'riscv',
        ppc64le => 'ppc64le',
        ppc64   => 'ppc64',
        loongarch64 => 'loong',
    );
    my $machine = $d->{platform}{machine} // '';
    $h{gentoo_arch} = $archmap{$machine} if exists $archmap{$machine};

    # CPU flags in Gentoo USE flag names.
    my %flags = map { $_ => 1 } @{ $cpu->{flags} || [] };
    my @flag_map = (
        [ mmx      => 'mmx' ],
        [ sse      => 'sse' ],
        [ sse2     => 'sse2' ],
        [ pni      => 'sse3' ],
        [ ssse3    => 'ssse3' ],
        [ sse4_1   => 'sse4_1' ],
        [ sse4_2   => 'sse4_2' ],
        [ avx      => 'avx' ],
        [ avx2     => 'avx2' ],
        [ avx512f  => 'avx512f' ],
        [ fma      => 'fma3' ],
        [ fma4     => 'fma4' ],
        [ xop      => 'xop' ],
        [ f16c     => 'f16c' ],
        [ bmi1     => 'bmi1' ],
        [ bmi2     => 'bmi2' ],
        [ popcnt   => 'popcnt' ],
        [ movbe    => 'movbe' ],
        [ aes      => 'aes' ],
        [ pclmul   => 'pclmul' ],
        [ sha_ni   => 'sha' ],
    );
    my @cpu_flags;
    for my $pair (@flag_map) {
        push @cpu_flags, $pair->[1] if $flags{ $pair->[0] };
    }
    $h{cpu_flags_x86} = \@cpu_flags if @cpu_flags;

    # Graphics cards and driver candidates.
    my (@gpus, %video_cards);
    for my $dev (@{ $d->{pci}{devices} || [] }) {
        next unless ($dev->{class} // '') =~ /VGA compatible controller|3D controller|Display controller/i;
        push @gpus, {
            slot      => $dev->{slot},
            name      => $dev->{name},
            vendor_id => $dev->{vendor_id},
            device_id => $dev->{device_id},
            driver    => $dev->{driver},
        };
        my $vid = lc($dev->{vendor_id} // '');
        if    ($vid eq '8086') { $video_cards{intel} = 1; }
        elsif ($vid eq '1002') { $video_cards{amdgpu} = 1; $video_cards{radeon} = 1; }
        elsif ($vid eq '10de') { $video_cards{nvidia} = 1; $video_cards{nouveau} = 1; }
        elsif ($vid eq '80ee') { $video_cards{virtualbox} = 1; }
        elsif ($vid eq '15ad') { $video_cards{vmware} = 1; }
        elsif ($vid eq '1234' || $vid eq '1b36') { $video_cards{qxl} = 1; $video_cards{virgl} = 1; }
    }
    $h{gpu_devices} = \@gpus if @gpus;
    $h{video_cards_candidates} = [ sort keys %video_cards ] if %video_cards;

    # Firmware and microcode packages.
    my @fw = ('sys-kernel/linux-firmware');
    my $vendor = $cpu->{vendor} // '';
    if    ($vendor =~ /Intel/i) { push @fw, 'sys-firmware/intel-microcode'; }
    elsif ($vendor =~ /AMD/i)   { push @fw, 'sys-firmware/amd-ucode'; }
    $h{firmware_packages} = \@fw;

    # Kernel driver modules needed at boot.
    my (%storage, %network, %graphics, %audio);
    for my $dev (@{ $d->{pci}{devices} || [] }) {
        my $class  = $dev->{class} // '';
        my $driver = $dev->{driver};
        next unless defined $driver && length $driver;
        if    ($class =~ /SATA|IDE|RAID|SCSI|NVMe|Non-Volatile/i) { $storage{$driver} = 1; }
        elsif ($class =~ /Ethernet|Network controller|Wireless/i)  { $network{$driver} = 1; }
        elsif ($class =~ /VGA|3D controller|Display controller/i)  { $graphics{$driver} = 1; }
        elsif ($class =~ /Audio device|Multimedia audio/i)         { $audio{$driver} = 1; }
    }
    if ($^O eq 'linux') {
        for my $drv (@{ block_drivers() }) { $storage{$drv} = 1; }
    }
    for my $if (@{ $d->{network}{interfaces} || [] }) {
        next unless ($if->{type} // '') ne 'virtual';
        my $drv = $if->{driver};
        $network{$drv} = 1 if defined $drv && length $drv;
    }
    my %transports;
    walk_block($d->{storage}{devices}, sub {
        my ($n) = @_;
        $transports{ lc($n->{tran} // '') } = 1 if defined $n->{tran};
    });
    $storage{'usb-storage'} = 1 if $transports{usb};
    $storage{nvme} = 1 if $transports{nvme};

    $h{kernel_modules_needed} = {
        storage  => [ sort keys %storage ],
        network  => [ sort keys %network ],
        graphics => [ sort keys %graphics ],
        audio    => [ sort keys %audio ],
    };

    # Filesystems in use, useful for kernel config and install steps.
    my %fs;
    walk_block($d->{storage}{devices}, sub {
        my ($n) = @_;
        $fs{ $n->{fstype} } = 1 if defined $n->{fstype} && length $n->{fstype};
    });
    $h{filesystems_in_use} = [ sort keys %fs ] if %fs;

    return \%h;
}

# ---------------------------------------------------------------------------
# Linux collector
# ---------------------------------------------------------------------------

sub collect_linux {
    my %d;
    try_section(\%d, 'platform',      \&collect_platform);
    try_section(\%d, 'cpu',           \&collect_cpu);
    try_section(\%d, 'memory',        \&collect_memory);
    try_section(\%d, 'motherboard',   \&collect_motherboard);
    try_section(\%d, 'storage',       \&collect_storage);
    try_section(\%d, 'pci',           \&collect_pci);
    try_section(\%d, 'usb',           \&collect_usb);
    try_section(\%d, 'network',       \&collect_network);
    try_section(\%d, 'kernel_modules', \&collect_kernel_modules);
    try_section(\%d, 'firmware',      \&collect_firmware);
    try_section(\%d, 'boot',          \&collect_boot);
    try_section(\%d, 'locale',        \&collect_locale);
    try_section(\%d, 'gentoo_hints',  \&collect_gentoo_hints, \%d);
    return \%d;
}

# ---------------------------------------------------------------------------
# macOS collector (best effort)
# ---------------------------------------------------------------------------

sub collect_darwin {
    my %d;
    try_section(\%d, 'platform', \&collect_platform);
    try_section(\%d, 'cpu',      \&collect_cpu);

    my %sysctl;
    for my $key (qw(
        machdep.cpu.brand_string hw.ncpu hw.physicalcpu hw.logicalcpu
        hw.memsize kern.osproductversion kern.osrelease
    )) {
        my $v = run('sysctl', '-n', $key);
        if (defined $v) { $v =~ s/\s+$//; $sysctl{$key} = $v if length $v; }
    }
    $d{platform}{sysctl} = \%sysctl if %sysctl;

    my $sp = run('system_profiler', '-json',
        'SPHardwareDataType', 'SPDisplaysDataType', 'SPStorageDataType',
        'SPUSBDataType', 'SPNetworkDataType', 'SPAudioDataType');
    if (defined $sp && length $sp) {
        my $j = jdecode($sp);
        if (defined $j) { $d{macos}{system_profiler} = $j; }
    } else {
        note('darwin: system_profiler did not return data');
    }

    return \%d;
}

# ---------------------------------------------------------------------------
# Windows collector (best effort)
# ---------------------------------------------------------------------------

sub collect_windows {
    my %d;
    try_section(\%d, 'platform', \&collect_platform);

    my $ps = resolve_exe('powershell') || resolve_exe('powershell.exe') || resolve_exe('pwsh');
    if (length $ps) {
        my $script = 'Get-CimInstance Win32_OperatingSystem,Win32_ComputerSystem,Win32_Processor,Win32_BIOS,Win32_BaseBoard,Win32_DiskDrive,Win32_VideoController,Win32_NetworkAdapterConfiguration,Win32_SoundDevice | ConvertTo-Json -Depth 4 -Compress';
        my $out = run($ps, '-NoProfile', '-NonInteractive', '-Command', $script);
        if (defined $out && length $out) {
            $out =~ s/^\x{FEFF}//;
            my $j = jdecode($out);
            if (defined $j) { $d{windows}{cim} = $j; }
            else { note('windows: cannot decode PowerShell JSON output'); }
        } else {
            note('windows: PowerShell CIM query returned no data');
        }
    } else {
        note('windows: PowerShell not available, CIM data skipped');
    }

    return \%d;
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

my %data;
{
    my $host = eval { Sys::Hostname::hostname() };
    if ($@ || !defined $host) { $host = ''; }
    $data{meta} = {
        schema_version => $SCHEMA_VERSION,
        generator      => "collect_system_info.pl $VERSION",
        generated_at   => POSIX::strftime('%Y-%m-%dT%H:%M:%SZ', gmtime),
        platform_family => $^O,
        hostname       => $host,
        perl           => {
            version   => sprintf('%vd', $^V),
            archname  => $Config::Config{archname},
        },
    };
}

my $collected;
if    ($^O eq 'linux')   { $collected = collect_linux(); }
elsif ($^O eq 'darwin')  { $collected = collect_darwin(); }
elsif ($^O eq 'MSWin32') { $collected = collect_windows(); }
else { note("unsupported OS '$^O': only meta information was collected"); }

if (defined $collected) {
    @data{ keys %$collected } = values %$collected;
}

$data{meta}{notes} = \@NOTES if @NOTES;

my $json = JSON::PP->new->utf8(0)->canonical;
$json = $opt{compact} ? $json->encode(\%data) : $json->pretty->encode(\%data);

if ($opt{stdout}) {
    print $json;
} else {
    open(my $fh, '>', $opt{out}) or die "Cannot write $opt{out}: $!\n";
    print {$fh} $json;
    close $fh or die "Cannot close $opt{out}: $!\n";
    print STDERR "Wrote $opt{out}\n";
}
exit 0;
