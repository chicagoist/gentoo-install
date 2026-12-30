#!/usr/bin/env perl
#
# gentoo_profile.pl - self-check, interactive questions and JSON profile
# builder for a clean Gentoo install. Core Perl modules only.
#
use strict;
use warnings;

# Flush every prompt immediately, so an interactive prompt is never hidden.
$| = 1;

use Config ();
use File::Basename ();
use File::Spec ();
use File::Temp ();
use Getopt::Long ();
use IO::Socket::INET ();
use JSON::PP ();
use POSIX ();
use Time::Piece ();

our $VERSION = '1.0.0';
my $PROFILE_SCHEMA = 1;
my $SYSTEM_SCHEMA  = 1;
my $MIN_PERL       = '5.036';

my %opt = (out => 'gentoo_profile.json');
my $ok = Getopt::Long::GetOptions(
    'check'          => \$opt{check},
    'interactive'    => \$opt{interactive},
    'answers=s'      => \$opt{answers},
    'out|o=s'        => \$opt{out},
    'system-info=s'  => \$opt{system_info},
    'collector=s'    => \$opt{collector},
    'wiki-dir=s'     => \$opt{wiki_dir},
    'force'          => \$opt{force},
    'force-collect'  => \$opt{force_collect},
    'allow-offline'  => \$opt{allow_offline},
    'validate=s'     => \$opt{validate},
    'version'        => \$opt{version},
    'help|h'         => \$opt{help},
);
if (!$ok) { print STDERR "Bad option. Use --help.\n"; exit 2; }
if ($opt{help}) {
    print <<"HELP";
gentoo_profile.pl $VERSION - Gentoo install profile builder.

  --check              run self-diagnostics and exit
  --interactive        ask questions in the terminal and write JSON
  --answers FILE|-     read answers as JSON from FILE or STDIN
  --out FILE, -o FILE  output profile (default: gentoo_profile.json)
  --system-info FILE   use this system_info.json (do not collect)
  --collector FILE     path to collect_system_info.pl
  --wiki-dir DIR       local wiki.gentoo.org mirror (default: gentoo_wiki_pl_md)
  --force              overwrite existing output profile
  --force-collect      collect again even if system_info.json exists
  --allow-offline      do not fail when network check fails (planning only)
  --validate FILE      validate an existing profile JSON and exit
  --version            print version and exit
  -h, --help           print this help and exit
HELP
    exit 0;
}
if ($opt{version}) { print "gentoo_profile.pl $VERSION\n"; exit 0; }

my @ERRORS;
my @WARNINGS;
my @CHECKS;
sub ok     { push @CHECKS, ['OK',    $_[0]]; }
sub warnf  { push @CHECKS, ['WARN',  $_[0]]; push @WARNINGS, $_[0]; }
sub errf   { push @CHECKS, ['ERROR', $_[0]]; push @ERRORS,   $_[0]; }

sub print_checks {
    for my $c (@CHECKS) {
        printf "[%s] %s\n", $c->[0], $c->[1];
    }
    if (@ERRORS) {
        printf "Result: FAIL (%d error(s), %d warning(s))\n", scalar @ERRORS, scalar @WARNINGS;
    } elsif (@WARNINGS) {
        printf "Result: PASS with %d warning(s)\n", scalar @WARNINGS;
    } else {
        print "Result: PASS\n";
    }
}

sub read_raw {
    my ($path) = @_;
    open(my $fh, '<:raw', $path) or return undef;
    local $/;
    my $text = <$fh>;
    close $fh;
    return $text;
}

sub decode_json_file {
    my ($path) = @_;
    my $raw = read_raw($path);
    return (undef, "cannot read $path: $!") unless defined $raw;
    my $data = eval { JSON::PP->new->utf8(1)->decode($raw) };
    return (undef, "invalid JSON in $path: " . ($@ || 'decode error')) if $@;
    return (undef, "JSON in $path is not an object") unless ref $data eq 'HASH';
    return ($data, undef);
}

sub find_collector {
    my ($given) = @_;
    return $given if defined $given && length $given && -f $given;
    for my $k ('GENTOO_COLLECTOR') {
        return $ENV{$k} if defined $ENV{$k} && -f $ENV{$k};
    }
    my @dirs;
    push @dirs, File::Spec->rel2abs('.');
    my $dir = File::Spec->rel2abs(File::Basename::dirname(__FILE__));
    for (1 .. 5) {
        push @dirs, $dir;
        my $up = File::Basename::dirname($dir);
        last if $up eq $dir;
        $dir = $up;
    }
    for my $d (@dirs) {
        my $p = File::Spec->catfile($d, 'collect_system_info.pl');
        return $p if -f $p;
    }
    return undef;
}

sub validate_system_info {
    my ($data, $path) = @_;
    my @e;
    push @e, "system_info is missing meta"     unless ref $data->{meta} eq 'HASH';
    push @e, "system_info is missing platform" unless ref $data->{platform} eq 'HASH';
    push @e, "system_info is missing cpu"      unless ref $data->{cpu} eq 'HASH';
    my $v = ref $data->{meta} eq 'HASH' ? $data->{meta}{schema_version} : undef;
    push @e, "system_info schema_version is missing or not $SYSTEM_SCHEMA"
        unless defined $v && $v =~ /^\d+$/ && $v == $SYSTEM_SCHEMA;
    return @e;
}

sub run_collector_stdout {
    my ($collector) = @_;
    my $pid = open(my $fh, '-|', $^X, $collector, '--stdout');
    return (undef, "cannot run collector $collector") unless defined $pid;
    local $/;
    my $out = <$fh>;
    close $fh;
    return (undef, "collector failed (exit $?)") if $? != 0;
    my $data = eval { JSON::PP->new->utf8(1)->decode($out // '') };
    return (undef, "collector returned invalid JSON: " . ($@ || 'decode error')) if $@;
    return ($data, undef);
}

sub network_check {
    my $host = 'www.gentoo.org';
    my $sock = IO::Socket::INET->new(
        PeerHost => $host, PeerPort => 443, Proto => 'tcp',
        Timeout => 5,
    );
    if ($sock) { close $sock; return (1, "TCP 443 to $host works"); }
    return (0, "TCP 443 to $host failed: $@");
}

sub load_system_info {
    my ($write_collected) = @_;
    my $path;
    my $source = 'existing';
    if (defined $opt{system_info} && length $opt{system_info}) {
        $path = $opt{system_info};
        $source = 'imported';
        return (undef, undef, undef, "system_info file not found: $path") unless -f $path;
    } elsif (defined $ENV{GENTOO_SYSTEM_INFO} && length $ENV{GENTOO_SYSTEM_INFO}) {
        $path = $ENV{GENTOO_SYSTEM_INFO};
        $source = 'imported';
        return (undef, undef, undef, "system_info file not found: $path") unless -f $path;
    } elsif (-f 'system_info.json' && !$opt{force_collect}) {
        $path = 'system_info.json';
        $source = 'existing';
    } else {
        my $collector = find_collector($opt{collector});
        return (undef, undef, undef,
            "No system_info.json and collect_system_info.pl not found. Put one in the current directory or pass --system-info/--collector.")
            unless defined $collector;
        if ($write_collected) {
            my $rc = system($^X, $collector, '--out', 'system_info.json');
            return (undef, undef, undef, "collector failed (exit " . ($rc >> 8) . ")")
                if $rc != 0 || !-f 'system_info.json';
            $path = 'system_info.json';
            $source = 'collected';
        } else {
            my ($data, $err) = run_collector_stdout($collector);
            return (undef, undef, undef, $err) if $err;
            return ($data, undef, $collector, undef);
        }
    }
    my ($data, $err) = decode_json_file($path);
    return (undef, undef, undef, $err) if $err;
    return ($data, $path, undef, undef);
}

sub to_list {
    my ($v) = @_;
    return [] unless defined $v;
    my @a = ref $v eq 'ARRAY' ? @$v : split(/[\s,]+/, $v);
    my %seen;
    my @out;
    for my $x (@a) {
        next unless defined $x;
        $x =~ s/^\s+|\s+$//g;
        next unless length $x;
        push @out, $x unless $seen{$x}++;
    }
    return \@out;
}

sub to_bool {
    my ($v) = @_;
    return $v ? 1 : 0 if ref $v;
    return 0 if !defined $v || $v =~ /^(?:0|no|false|off|)$/i;
    return 1 if $v =~ /^(?:1|yes|true|on)$/i;
    return $v ? 1 : 0;
}

sub is_true { my ($v) = @_; return ref $v && $v eq JSON::PP::true ? 1 : 0; }

sub autodetect_form_factor {
    my ($sys) = @_;
    my $v = $sys->{platform}{virtualization}
        // $sys->{cpu}{lscpu}{hypervisor_vendor}
        // '';
    return 'vm' if $v =~ /kvm|qemu|vmware|virtualbox|xen|hyperv|bochs|parallels|oracle/i;
    return 'laptop' if glob('/sys/class/power_supply/BAT*');
    my $ch = $sys->{motherboard}{chassis_type} // '';
    return 'laptop' if $ch =~ /^(?:8|9|10|11|14)$/;
    return 'desktop';
}

sub current_tz {
    if (-l '/etc/localtime') {
        my $t = readlink('/etc/localtime') // '';
        return $1 if $t =~ m{zoneinfo/(.+)$};
    }
    if (open(my $fh, '<', '/etc/timezone')) {
        my $l = <$fh>; close $fh;
        $l =~ s/\s+$// if defined $l;
        return $l if defined $l && length $l;
    }
    return 'UTC';
}

sub suggest_disk {
    my ($sys) = @_;
    my $root = $sys->{boot}{root_filesystem_source} // '';
    my @top = @{ $sys->{storage}{devices} || [] };
    my %part2disk;
    my @disks;
    my $walk;
    $walk = sub {
        my ($nodes, $parent) = @_;
        return unless ref $nodes eq 'ARRAY';
        for my $n (@$nodes) {
            next unless ref $n eq 'HASH';
            my $name = $n->{name} // '';
            my $path = $n->{path} || (length $name ? "/dev/$name" : '');
            my $type = $n->{type} // '';
            if (!$parent && $type eq 'disk' && $name !~ /^(?:loop|ram|zram|sr|fd|dm-)/) {
                push @disks, $path if length $path;
            }
            if ($parent && length $path) { $part2disk{$path} = $parent; }
            if ($parent && length $name) { $part2disk{"/dev/$name"} = $parent; }
            if ($n->{children}) {
                my $p = $parent || ($type eq 'disk' ? $path : undef);
                $walk->($n->{children}, $p);
            }
        }
    };
    $walk->(\@top, undef);
    my $root_disk = $root ? $part2disk{$root} : undef;
    $root_disk = $root if !$root_disk && $root && grep { $_ eq $root } @disks;
    # Prefer a disk that is not the running live system when another disk exists.
    my @other = grep { !defined $root_disk || $_ ne $root_disk } @disks;
    return $other[0] if @other;
    return $root_disk if defined $root_disk && length $root_disk;
    return $disks[0] if @disks;
    return '';
}

sub official_binhost_uri {
    my ($arch) = @_;
    my %uri = (
        amd64 => 'https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64',
        arm64 => 'https://distfiles.gentoo.org/releases/arm64/binpackages/23.0/arm64',
    );
    return $uri{$arch // ''} || '';
}

sub derive_defaults {
    my ($sys) = @_;
    my $h = ref $sys->{gentoo_hints} eq 'HASH' ? $sys->{gentoo_hints} : {};
    my $cpu = ref $sys->{cpu} eq 'HASH' ? $sys->{cpu} : {};
    my $meta = ref $sys->{meta} eq 'HASH' ? $sys->{meta} : {};
    my $loc = ref $sys->{locale} eq 'HASH' ? $sys->{locale} : {};
    my $fw = ref $sys->{firmware} eq 'HASH' ? $sys->{firmware} : {};
    my %archmap = (x86_64 => 'amd64', i386 => 'x86', i686 => 'x86',
        aarch64 => 'arm64', armv7l => 'arm', armv6l => 'arm',
        riscv64 => 'riscv', ppc64le => 'ppc64le', ppc64 => 'ppc64',
        loongarch64 => 'loong');
    my $machine = $sys->{platform}{machine} // '';
    my $arch = $h->{gentoo_arch} || $archmap{$machine} || 'amd64';
    my $jobs = $h->{makeopts}{jobs} || $cpu->{logical_cpus} || $cpu->{processors} || 1;
    $jobs = 1 unless defined $jobs && $jobs =~ /^\d+$/ && $jobs > 0;
    my $boot_mode = $fw->{boot_mode} || (-d '/sys/firmware/efi' ? 'uefi' : 'bios');
    my $bl = 'grub';
    for my $x (@{ $sys->{boot}{bootloaders_found} || [] }) {
        if    ($x eq 'grub2')        { $bl = 'grub'; last; }
        elsif ($x eq 'systemd-boot') { $bl = 'systemd-boot'; last; }
        elsif ($x eq 'refind')       { $bl = 'refind'; last; }
    }
    my $kb = $loc->{keyboard_config} || {};
    my $vc = $loc->{vconsole} || {};
    my $x11_layout = $kb->{XKBLAYOUT} || 'us';
    my $console_keymap = $vc->{KEYMAP} || (split /,/, $x11_layout)[0] || 'us';
    my $lang = $loc->{locale}{LANG} || 'en_US.UTF-8';
    my $linguas = $lang =~ /^([a-z]{2,3})_/i ? lc $1 : 'en';
    my $model = $sys->{motherboard}{product_version} || '';
    my $is_t430 = $model =~ /ThinkPad\s+T430/i ? 1 : 0;
    my $opts = $is_t430 ? 'grp:rctrl_rshift_toggle'
             : (length $x11_layout && $x11_layout =~ /,/ ? 'grp:alt_shift_toggle' : '');
    return {
        hostname => $is_t430 ? 'chicagoist' : ($meta->{hostname} || 'gentoo'),
        timezone => $loc->{timezone} || current_tz(),
        form_factor => $is_t430 ? 'laptop' : autodetect_form_factor($sys),
        init_system => 'openrc', gentoo_arch => $arch,
        multilib => $arch eq 'amd64' ? 1 : 0,
        target_disk => $is_t430 ? '/dev/sda' : suggest_disk($sys),
        boot_mode => $boot_mode, bootloader => $bl,
        kernel_build => $is_t430 ? 'manual' : 'binary',
        root_filesystem => 'ext4', luks => 0,
        swap => 'zram',
        swap_size_gb => 0,
        tuning_goal => $is_t430 ? 'performance' : 'balanced',
        power_tool => $is_t430 ? 'tuned' : 'auto',
        source_strategy => $is_t430 ? 'custom' : 'compile_core_binary_heavy',
        compile_from_source => undef, binary_install => undef,
        binary_source => 'official+local',
        makeopts => "-j$jobs", emerge_jobs => $jobs + 0,
        locale => $is_t430 ? 'ru_RU.UTF-8' : $lang,
        locales => [ $is_t430 ? 'ru_RU.UTF-8' : $lang ],
        linguas => $is_t430 ? 'ru' : $linguas,
        keyboard_layout => $is_t430 ? 'us,de,ru' : $x11_layout,
        keyboard_variant => $kb->{XKBVARIANT} || '',
        x11_options => $opts,
        console_keymap => $is_t430 ? 'us' : $console_keymap,
        console_font => $is_t430 ? 'ter-v16n' : 'default',
        desktop_environment => 'console', display_server => '',
        window_manager => '', display_manager => '',
        shell => 'bash', terminal => '',
        extra_packages => [], extra_use_flags => [],
        _jobs => $jobs + 0,
    };
}

my %DE = (
    kde      => { display_server => 'wayland', window_manager => 'kwin', display_manager => 'sddm', terminal => 'konsole', meta => ['kde-plasma/plasma-meta'] },
    gnome    => { display_server => 'wayland', window_manager => 'mutter', display_manager => 'gdm', terminal => 'gnome-terminal', meta => ['gnome-base/gnome'] },
    xfce     => { display_server => 'x11', window_manager => 'xfwm4', display_manager => 'none', terminal => 'xfce4-terminal', meta => ['xfce-base/xfce4-session', 'xfce-base/xfwm4', 'xfce-base/xfce4-panel', 'xfce-base/xfce4-settings', 'xfce-base/xfce4-appfinder', 'xfce-base/xfdesktop', 'xfce-base/thunar', 'x11-terms/xfce4-terminal', 'gnome-extra/nm-applet', 'xfce-extra/xfce4-pulseaudio-plugin', 'xfce-extra/xfce4-xkb-plugin', 'media-sound/pavucontrol', 'net-wireless/bluez', 'net-wireless/blueman', 'media-fonts/ubuntu-font-family', 'app-misc/fastfetch', 'net-misc/openssh', 'net-firewall/ufw'] },
    sway     => { display_server => 'wayland', window_manager => 'sway', display_manager => 'greetd', terminal => 'foot', meta => ['gui-wm/sway'] },
    hyprland => { display_server => 'wayland', window_manager => 'hyprland', display_manager => 'greetd', terminal => 'kitty', meta => ['gui-wm/hyprland'] },
    niri     => { display_server => 'wayland', window_manager => 'niri', display_manager => 'greetd', terminal => 'foot', meta => ['gui-wm/niri'] },
    i3       => { display_server => 'x11', window_manager => 'i3', display_manager => 'lightdm', terminal => 'xterm', meta => ['x11-wm/i3'] },
    console  => { display_server => 'none', window_manager => 'none', display_manager => 'none', terminal => 'none', meta => [] },
    custom   => { display_server => 'wayland', window_manager => 'custom', display_manager => 'none', terminal => 'foot', meta => [] },
);

my %KNOWN_KEYS = map { $_ => 1 } qw(
    hostname timezone form_factor init_system gentoo_arch multilib target_disk
    bootloader kernel_build root_filesystem luks swap swap_size_gb
    tuning_goal power_tool source_strategy compile_from_source binary_install
    binary_source makeopts emerge_jobs locale locales linguas
    keyboard_layout keyboard_variant x11_options console_keymap console_font
    desktop_environment display_server window_manager display_manager
    shell terminal extra_packages extra_use_flags video_cards
);

sub build_profile {
    my ($sys, $ans, $srcinfo) = @_;
    $ans ||= {};
    my @bad = grep { !$KNOWN_KEYS{$_} } sort keys %$ans;
    die "unknown answer key(s): " . join(', ', @bad) . "\n" if @bad;
    my $d = derive_defaults($sys);
    my %g = map { $_ => 1 } keys %$ans;
    my %v = (
        hostname => $d->{hostname}, timezone => $d->{timezone},
        form_factor => $d->{form_factor}, init_system => $d->{init_system},
        gentoo_arch => $d->{gentoo_arch}, multilib => $d->{multilib},
        target_disk => $d->{target_disk}, boot_mode => $d->{boot_mode},
        bootloader => $d->{bootloader}, kernel_build => $d->{kernel_build},
        root_filesystem => $d->{root_filesystem}, luks => $d->{luks},
        swap => $d->{swap}, swap_size_gb => $d->{swap_size_gb},
        tuning_goal => $d->{tuning_goal}, power_tool => $d->{power_tool},
        source_strategy => $d->{source_strategy}, binary_source => $d->{binary_source},
        makeopts => $d->{makeopts}, emerge_jobs => $d->{emerge_jobs},
        locale => $d->{locale}, locales => $d->{locales}, linguas => $d->{linguas},
        keyboard_layout => $d->{keyboard_layout}, keyboard_variant => $d->{keyboard_variant},
        x11_options => $d->{x11_options}, console_keymap => $d->{console_keymap},
        console_font => $d->{console_font}, desktop_environment => $d->{desktop_environment},
        shell => $d->{shell},
    );
    for my $k (qw(hostname timezone form_factor init_system gentoo_arch target_disk
                   bootloader kernel_build root_filesystem swap tuning_goal power_tool
                   source_strategy binary_source makeopts locale linguas
                   keyboard_layout keyboard_variant x11_options console_keymap
                   console_font desktop_environment shell
                   display_server window_manager display_manager terminal)) {
        $v{$k} = $ans->{$k} if $g{$k} && defined $ans->{$k};
    }
    for my $k (qw(multilib luks)) { $v{$k} = to_bool($ans->{$k}) if $g{$k}; }
    for my $k (qw(swap_size_gb emerge_jobs)) {
        next unless $g{$k} && defined $ans->{$k} && $ans->{$k} =~ /^\d+$/;
        $v{$k} = $ans->{$k} + 0;
    }
    for my $k (qw(locales extra_packages extra_use_flags video_cards)) {
        $v{$k} = to_list($ans->{$k}) if $g{$k};
    }
    my $de = $DE{$v{desktop_environment}} || $DE{console};
    for my $k (qw(display_server window_manager display_manager terminal)) {
        if (!$g{$k}) {
            if (!$g{desktop_environment} || $v{desktop_environment} eq 'console') {
                $v{$k} = $de->{$k};
            } else {
                $v{$k} = $de->{$k};
            }
        }
    }
    if ($v{desktop_environment} eq 'console') {
        for my $k (qw(display_server window_manager display_manager terminal)) {
            $v{$k} = 'none' unless $g{$k};
        }
    }
    if (!$g{console_font} && $v{console_keymap} =~ /^(?:ru|ua|by|bg|sr|mk|kk|ky|tg|mn|tt|ba|ce)$/i) {
        $v{console_font} = 'ter-v16n';
    }
    if (!$g{swap_size_gb} && $v{swap} !~ /^(?:swapfile|partition)$/) { $v{swap_size_gb} = 0; }

    my %kp = (binary => 'sys-kernel/gentoo-kernel-bin',
              source => 'sys-kernel/gentoo-kernel',
              manual => 'sys-kernel/gentoo-sources');
    my $kern_pkg = $kp{$v{kernel_build}} || $kp{binary};
    my @heavy = qw(app-office/libreoffice dev-lang/rust llvm-core/llvm
                   dev-qt/qtwebengine www-client/firefox www-client/chromium
                   net-libs/webkit-gtk);
    my $compile = $g{compile_from_source} ? to_list($ans->{compile_from_source}) : undef;
    my $binary  = $g{binary_install}     ? to_list($ans->{binary_install})     : undef;
    my $strat = $v{source_strategy};
    if ($strat eq 'all_source') {
        $compile = ['@world'] unless $compile;
        $binary  = [] unless $binary;
        push @$compile, $kern_pkg if $v{kernel_build} ne 'binary';
    } elsif ($strat eq 'all_binary') {
        $compile = [] unless $compile;
        $binary  = ['@world'] unless $binary;
        push @$binary, $kern_pkg if $v{kernel_build} eq 'binary';
    } elsif ($strat eq 'custom') {
        my $t430 = (($sys->{motherboard}{product_version} // '') =~ /ThinkPad\s+T430/i);
        $compile = ['@system'] unless $compile;
        $binary  = $t430 ? ['@world'] : [@heavy] unless $binary;
    } else {
        $compile = ['@system'] unless $compile;
        $binary  = [@heavy] unless $binary;
        push @$compile, $kern_pkg if $v{kernel_build} ne 'binary';
        push @$binary,  $kern_pkg if $v{kernel_build} eq 'binary';
    }
    $compile = to_list($compile);
    $binary  = to_list($binary);

    my $tool = $v{power_tool};
    if ($tool eq 'auto') {
        if ($v{form_factor} eq 'laptop' && $v{tuning_goal} eq 'powersave') { $tool = 'tlp'; }
        elsif ($v{form_factor} eq 'server' || $v{desktop_environment} eq 'console') { $tool = 'tuned'; }
        else { $tool = 'power-profiles-daemon'; }
    }
    my %pkg = (tlp => 'sys-power/tlp', tuned => 'sys-power/tuned',
               'power-profiles-daemon' => 'sys-power/power-profiles-daemon', none => '');
    my %mode = (
        'power-profiles-daemon' => { powersave => 'power-saver', balanced => 'balanced', performance => 'performance' },
        tlp                     => { powersave => 'power-saver', balanced => 'balanced', performance => 'performance' },
        tuned                   => { powersave => 'powersave',   balanced => 'balanced', performance => 'throughput-performance' },
        none                    => { powersave => 'powersave',   balanced => 'balanced', performance => 'performance' },
    );
    my %gov = (powersave => 'powersave', balanced => 'schedutil', performance => 'performance');
    my @conflicts;
    if ($tool eq 'power-profiles-daemon') { @conflicts = ('sys-power/tlp'); }
    elsif ($tool eq 'tlp') { @conflicts = ('sys-power/power-profiles-daemon'); }
    elsif ($tool eq 'tuned') { @conflicts = ('sys-power/power-profiles-daemon', 'sys-power/tlp'); }
    my $svc = $tool eq 'power-profiles-daemon' ? 'power-profiles-daemon' : $tool;
    my @services = $tool eq 'none' ? () : ($svc);
    my $h = ref $sys->{gentoo_hints} eq 'HASH' ? $sys->{gentoo_hints} : {};
    my $video = $g{video_cards} ? to_list($ans->{video_cards}) : to_list($h->{video_cards_candidates} || []);
    my @cpu_flags = @{ to_list($h->{cpu_flags_x86} || []) };
    my @firmware = @{ to_list($h->{firmware_packages} || []) };
    my $locales = to_list($v{locales});
    push @$locales, $v{locale} unless grep { $_ eq $v{locale} } @$locales;
    $locales = to_list($locales);
    my @use;
    if ($v{init_system} eq 'systemd') { push @use, 'systemd'; }
    elsif ($v{desktop_environment} ne 'console') { push @use, 'elogind'; }
    if ($v{display_server} eq 'wayland') { push @use, 'wayland'; }
    elsif ($v{display_server} eq 'x11') { push @use, 'X'; }
    push @use, @{ to_list($v{extra_use_flags} || []) };
    @use = @{ to_list(\@use) };
    my $extra = $g{extra_packages} ? to_list($ans->{extra_packages}) : [];
    my $meta_pkgs = $de->{meta} || [];
    my $bin_src = $v{binary_source};
    my $now = POSIX::strftime('%Y-%m-%dT%H:%M:%SZ', gmtime);
    my $profile = {
        meta => {
            schema_version => $PROFILE_SCHEMA,
            generator => "gentoo_profile.pl $VERSION",
            generated_at => $now,
            source_system_info => {
                path => $srcinfo->{path},
                origin => $srcinfo->{origin},
                schema_version => $SYSTEM_SCHEMA,
                generated_at => $sys->{meta}{generated_at},
                hostname => $sys->{meta}{hostname},
            },
        },
        target => {
            hostname => $v{hostname},
            timezone => $v{timezone},
            form_factor => $v{form_factor},
            init_system => $v{init_system},
            gentoo_arch => $v{gentoo_arch},
            multilib => $v{multilib} ? JSON::PP::true : JSON::PP::false,
            target_disk => $v{target_disk},
            boot_mode => $v{boot_mode},
            bootloader => $v{bootloader},
            kernel => {
                build => $v{kernel_build},
                package => $kern_pkg,
            },
            filesystem => {
                root => $v{root_filesystem},
                luks => $v{luks} ? JSON::PP::true : JSON::PP::false,
                swap => $v{swap},
                swap_size_gb => $v{swap_size_gb} + 0,
            },
        },
        keyboard => {
            console_keymap => $v{console_keymap},
            console_font => $v{console_font},
            x11_layout => $v{keyboard_layout},
            x11_variant => $v{keyboard_variant},
            x11_options => $v{x11_options},
        },
        locale => {
            lang => $v{locale},
            locales => $locales,
            linguas => $v{linguas},
        },
        desktop => {
            environment => $v{desktop_environment},
            display_server => $v{display_server},
            window_manager => $v{window_manager},
            display_manager => $v{display_manager},
            shell => $v{shell},
            terminal => $v{terminal},
            meta_packages => $meta_pkgs,
        },
        performance => {
            tuning_goal => $v{tuning_goal},
            cpu_governor_target => $gov{$v{tuning_goal}} || 'schedutil',
            makeopts => $v{makeopts},
            emerge_default_opts => '--jobs=' . $v{emerge_jobs} . ' --load-average=' . $v{emerge_jobs},
            cpu_flags_x86 => \@cpu_flags,
            video_cards => $video,
            power_management => {
                tool => $tool,
                package => $pkg{$tool} || '',
                profile => $mode{$tool}{$v{tuning_goal}} || 'balanced',
                services_enable => \@services,
                conflict_packages => \@conflicts,
            },
        },
        packages => {
            source_strategy => $strat,
            compile_from_source => $compile,
            binary_install => $binary,
            binary_source => {
                mode => $bin_src,
                use_binpkg => ($bin_src =~ /official|local/ ? JSON::PP::true : JSON::PP::false),
                features_buildpkg => ($bin_src =~ /local/ ? JSON::PP::true : JSON::PP::false),
                emerge_flags_hint => ($bin_src =~ /official/ ? '--getbinpkg --binpkg-respect-use=y' : ''),
                binrepos_conf_hint => ($bin_src =~ /official/ ? official_binhost_uri($v{gentoo_arch}) : ''),
                binrepos_conf => ($bin_src =~ /official/ && official_binhost_uri($v{gentoo_arch}) ? {
                    path => '/etc/portage/binrepos.conf/gentoo.conf',
                    name => 'gentoo',
                    priority => 1,
                    'sync-uri' => official_binhost_uri($v{gentoo_arch}),
                    location => '/var/cache/binhost/gentoo',
                    'verify-signature' => JSON::PP::true,
                } : undef),
            },
            extra_install => $extra,
            meta_packages => $meta_pkgs,
            firmware_packages => \@firmware,
            kernel_package => $kern_pkg,
            verify_package_names_before_emerge => JSON::PP::true,
        },
        portage => {
            arch => $v{gentoo_arch},
            init_system => $v{init_system},
            multilib => $v{multilib} ? JSON::PP::true : JSON::PP::false,
            makeopts => $v{makeopts},
            emerge_default_opts => '--jobs=' . $v{emerge_jobs} . ' --load-average=' . $v{emerge_jobs},
            suggested_global_use_flags => \@use,
            binpkg_cmd_hint => ($bin_src =~ /official/ ? 'emerge --getbinpkg --binpkg-respect-use=y' : ($bin_src =~ /local/ ? 'emerge --usepkg' : 'emerge')),
            profile_selection_hint => 'Choose the current stable Gentoo profile for this arch, init system and desktop; verify with eselect profile list.',
            local_binpkg_dir => ($bin_src =~ /local/ ? '/var/cache/binpkgs' : ''),
        },
        system_facts => {
            platform => {
                distribution => $sys->{platform}{distribution},
                machine => $sys->{platform}{machine},
                os_family => $sys->{platform}{os_family},
                virtualization => $sys->{platform}{virtualization},
            },
            cpu => $sys->{cpu} || {},
            memory => $sys->{memory} || {},
            firmware => $sys->{firmware} || {},
            gentoo_hints => $h,
        },
        meta_warnings => [],
    };
    my $t430 = (($sys->{motherboard}{product_version} // '') =~ /ThinkPad\s+T430/i);
    if ($t430) {
        $profile->{t430} = {
            model => 'ThinkPad T430',
            board => $sys->{motherboard}{board_name},
            firmware_dir => 'assets/T430/firmware',
            kernel_sources => 'sys-kernel/gentoo-sources:6.1',
            kernel_config => 'assets/T430/kernel.config',
            kernel_release => '6.1.159-T430',
            nvidia_package => 'x11-drivers/nvidia-drivers-390.157',
            nvidia_distfile => 'NVIDIA-Linux-x86_64-390.157.run',
            nvidia_mode => 'intel-primary-nvidia-offload',
            thinkfan_config => 'assets/T430/thinkfan.conf',
            fan_control => 1,
            hibernate_swap_gb => 16,
            xkb_layouts => 'us,de,ru',
            xkb_options => 'grp:rctrl_rshift_toggle',
            console_font => 'ter-v16n',
            xfce_prepared => JSON::PP::true,
            binhost => official_binhost_uri($v{gentoo_arch}),
        };
    }
    return $profile;
}

sub valid_atom {
    my ($x) = @_;
    return defined $x && $x =~ m{^(?:@[A-Za-z0-9._+-]+|[A-Za-z0-9._+-]+/[A-Za-z0-9._+-]+)$};
}

sub validate_profile {
    my ($p) = @_;
    my (@e, @w);
    return (["profile is not a JSON object"], []) unless ref $p eq 'HASH';
    for my $k (qw(meta target keyboard locale desktop performance packages portage system_facts)) {
        push @e, "missing section '$k'" unless ref $p->{$k} eq 'HASH' || $k eq 'meta' && ref $p->{$k} eq 'HASH';
    }
    push @e, "meta.schema_version must be $PROFILE_SCHEMA"
        unless ref $p->{meta} eq 'HASH' && defined $p->{meta}{schema_version}
            && $p->{meta}{schema_version} =~ /^\d+$/ && $p->{meta}{schema_version} == $PROFILE_SCHEMA;
    my $t = ref $p->{target} eq 'HASH' ? $p->{target} : {};
    my $k = ref $p->{keyboard} eq 'HASH' ? $p->{keyboard} : {};
    my $l = ref $p->{locale} eq 'HASH' ? $p->{locale} : {};
    my $d = ref $p->{desktop} eq 'HASH' ? $p->{desktop} : {};
    my $pf = ref $p->{performance} eq 'HASH' ? $p->{performance} : {};
    my $pk = ref $p->{packages} eq 'HASH' ? $p->{packages} : {};
    my $pt = ref $p->{portage} eq 'HASH' ? $p->{portage} : {};

    my $host = $t->{hostname} // '';
    push @e, "target.hostname is empty or invalid" unless valid_hostname($host);
    my $tz = $t->{timezone} // '';
    push @e, "target.timezone is empty" unless length $tz;
    push @e, "target.timezone '$tz' not found under /usr/share/zoneinfo"
        if length $tz && -d '/usr/share/zoneinfo' && !-e "/usr/share/zoneinfo/$tz";
    my %arch = map { $_ => 1 } qw(amd64 x86 arm64 arm riscv ppc64le ppc64 loong);
    push @e, "target.gentoo_arch is not supported" unless $arch{$t->{gentoo_arch} // ''};
    my %form = map { $_ => 1 } qw(laptop desktop server vm);
    push @e, "target.form_factor is invalid" unless $form{$t->{form_factor} // ''};
    my %init = map { $_ => 1 } qw(openrc systemd);
    push @e, "target.init_system must be openrc or systemd" unless $init{$t->{init_system} // ''};
    my $disk = $t->{target_disk} // '';
    push @e, "target.target_disk is empty or not a /dev path (example: /dev/nvme0n1)"
        unless $disk =~ m{^/dev/[A-Za-z0-9._/-]+$} && $disk !~ /\/\.\./;
    my %bm = map { $_ => 1 } qw(uefi bios);
    push @e, "target.boot_mode must be uefi or bios" unless $bm{$t->{boot_mode} // ''};
    my %bl = map { $_ => 1 } qw(grub systemd-boot refind);
    push @e, "target.bootloader is invalid" unless $bl{$t->{bootloader} // ''};
    if (($t->{bootloader} // '') =~ /^(?:systemd-boot|refind)$/ && ($t->{boot_mode} // '') ne 'uefi') {
        push @e, "target.bootloader '$t->{bootloader}' needs UEFI boot mode";
    }
    my $kn = ref $t->{kernel} eq 'HASH' ? $t->{kernel} : {};
    my %kb = map { $_ => 1 } qw(binary source manual);
    push @e, "target.kernel.build must be binary, source or manual" unless $kb{$kn->{build} // ''};
    push @e, "target.kernel.package is empty" unless defined $kn->{package} && valid_atom($kn->{package});
    my $fs = ref $t->{filesystem} eq 'HASH' ? $t->{filesystem} : {};
    my %rf = map { $_ => 1 } qw(ext4 btrfs xfs);
    push @e, "target.filesystem.root must be ext4, btrfs or xfs" unless $rf{$fs->{root} // ''};
    my %sw = map { $_ => 1 } qw(swapfile partition zram none);
    push @e, "target.filesystem.swap is invalid" unless $sw{$fs->{swap} // ''};
    push @e, "target.filesystem.swap_size_gb must be > 0 for swapfile/partition"
        if ($fs->{swap} // '') =~ /^(?:swapfile|partition)$/ && !(($fs->{swap_size_gb} // 0) =~ /^\d+$/ && $fs->{swap_size_gb} > 0);

    for my $key (qw(console_keymap console_font x11_layout)) {
        push @e, "keyboard.$key is empty" unless defined $k->{$key} && length $k->{$key};
    }
    push @e, "keyboard.console_keymap has invalid characters"
        if defined $k->{console_keymap} && $k->{console_keymap} !~ /^[A-Za-z0-9._-]+$/;
    push @e, "keyboard.x11_layout has invalid characters"
        if defined $k->{x11_layout} && $k->{x11_layout} !~ /^[A-Za-z0-9_,-]+$/;
    if (defined $k->{console_keymap} && $k->{console_keymap} =~ /^(?:ru|ua|by|bg|sr|mk|kk|ky|tg|mn|tt|ba|ce)$/i
        && defined $k->{console_font} && $k->{console_font} eq 'default') {
        push @w, "Cyrillic console keymap '$k->{console_keymap}' with console_font=default may need a Cyrillic font (for example ter-v16n from media-fonts/terminus-font).";
    }

    my $lang = $l->{lang} // '';
    push @e, "locale.lang must be a UTF-8 locale (for example en_US.UTF-8)"
        unless $lang =~ /^(?:C|POSIX|[A-Za-z]{2,3}_[A-Za-z]{2})(?:\.(?:UTF-8|utf8))?(?:@[A-Za-z0-9]+)?$/
            && $lang =~ /(?:UTF-8|utf8)$/i;
    my $locales = ref $l->{locales} eq 'ARRAY' ? $l->{locales} : [];
    push @e, "locale.locales must contain locale.lang" if length $lang && !grep { $_ eq $lang } @$locales;
    for my $x (@$locales) {
        push @e, "locale.locales contains invalid entry '$x'" unless defined $x && $x =~ /^[A-Za-z0-9_.@-]+$/;
    }
    push @e, "locale.linguas is missing" unless defined $l->{linguas} && $l->{linguas} =~ /^[A-Za-z0-9_ -]+$/;

    my %de = map { $_ => 1 } qw(kde gnome xfce sway hyprland niri i3 console custom);
    push @e, "desktop.environment is invalid" unless $de{$d->{environment} // ''};
    my %ds = map { $_ => 1 } qw(wayland x11 none);
    push @e, "desktop.display_server must be wayland, x11 or none" unless $ds{$d->{display_server} // ''};
    my %dm = map { $_ => 1 } qw(greetd ly sddm gdm lightdm none);
    push @e, "desktop.display_manager is invalid" unless $dm{$d->{display_manager} // ''};
    for my $key (qw(window_manager shell terminal)) {
        push @e, "desktop.$key is empty or invalid"
            unless defined $d->{$key} && $d->{$key} =~ /^[A-Za-z0-9._+-]+$/;
    }
    my $env = $d->{environment} // '';
    my $dmname = $d->{display_manager} // '';
    if ($env eq 'console') {
        push @e, "console target must use display_server=none and display_manager=none"
            if (($d->{display_server} // '') ne 'none') || ($dmname ne 'none');
        push @e, "console target must use window_manager=none" if ($d->{window_manager} // '') ne 'none';
    } else {
        push @e, "GUI target needs display_server wayland or x11" if ($d->{display_server} // '') eq 'none';
        push @e, "GUI target needs a window_manager (not none)" if ($d->{window_manager} // '') eq 'none';
    }
    my $wm = $d->{window_manager} // '';
    my $sv = $d->{display_server} // '';
    if ($wm =~ /^(?:sway|hyprland|niri)$/ && $sv eq 'x11') { push @e, "$wm needs display_server=wayland"; }
    if ($wm =~ /^(?:i3|openbox|fluxbox|xfwm4)$/ && $sv eq 'wayland') { push @e, "$wm needs display_server=x11"; }
    if ($env eq 'gnome' && $dmname eq 'gdm' && ($t->{init_system} // '') eq 'openrc') {
        push @w, "GNOME with GDM normally uses systemd; OpenRC needs extra work. Verify before install.";
    }
    if ($env eq 'gnome' && ($t->{init_system} // '') eq 'openrc') {
        push @w, "GNOME on OpenRC is not the default Gentoo combination; KDE/Xfce or systemd is safer.";
    }
    if ($dmname eq 'gdm' && ($t->{init_system} // '') eq 'openrc') {
        push @w, "GDM on OpenRC may need extra configuration; consider greetd, ly or sddm.";
    }

    my %tg = map { $_ => 1 } qw(powersave balanced performance);
    push @e, "performance.tuning_goal is invalid" unless $tg{$pf->{tuning_goal} // ''};
    push @e, "performance.makeopts must look like -j4"
        unless defined $pf->{makeopts} && $pf->{makeopts} =~ /^-j\d+$/;
    push @e, "performance.emerge_default_opts is empty" unless defined $pf->{emerge_default_opts} && length $pf->{emerge_default_opts};
    for my $key (qw(cpu_flags_x86 video_cards)) {
        push @e, "performance.$key must be an array" unless ref $pf->{$key} eq 'ARRAY';
    }
    my $pm = ref $pf->{power_management} eq 'HASH' ? $pf->{power_management} : {};
    my %tm = map { $_ => 1 } qw(power-profiles-daemon tlp tuned none);
    push @e, "performance.power_management.tool is invalid" unless $tm{$pm->{tool} // ''};
    push @e, "performance.power_management.package is empty" if ($pm->{tool} // '') ne 'none' && !defined $pm->{package};

    my %ss = map { $_ => 1 } qw(compile_core_binary_heavy all_source all_binary custom);
    push @e, "packages.source_strategy is invalid" unless $ss{$pk->{source_strategy} // ''};
    for my $key (qw(compile_from_source binary_install extra_install meta_packages firmware_packages)) {
        push @e, "packages.$key must be an array" unless ref $pk->{$key} eq 'ARRAY';
        next unless ref $pk->{$key} eq 'ARRAY';
        for my $x (@{ $pk->{$key} }) {
            push @e, "packages.$key has invalid package atom '$x'" unless valid_atom($x);
        }
    }
    if (ref $pk->{compile_from_source} eq 'ARRAY' && ref $pk->{binary_install} eq 'ARRAY') {
        my %c = map { $_ => 1 } @{ $pk->{compile_from_source} };
        my @both = grep { $c{$_} } @{ $pk->{binary_install} };
        push @e, "packages appear in both compile_from_source and binary_install: " . join(', ', @both) if @both;
    }
    my %bs = map { $_ => 1 } qw(official+local official local none);
    my $bx = ref $pk->{binary_source} eq 'HASH' ? $pk->{binary_source} : {};
    push @e, "packages.binary_source.mode is invalid" unless $bs{$bx->{mode} // ''};
    push @e, "packages.kernel_package is missing or invalid"
        unless defined $pk->{kernel_package} && valid_atom($pk->{kernel_package});
    push @e, "portage.init_system does not match target.init_system"
        if defined $pt->{init_system} && defined $t->{init_system} && $pt->{init_system} ne $t->{init_system};
    return (\@e, \@w);
}

my $TTY_SAVED;
my $TTY_RAW = 0;

sub tty_raw_on {
    return unless -t STDIN;
    return if $TTY_RAW;
    my $saved = `stty -g 2>/dev/null`;
    chomp $saved if defined $saved;
    return unless defined $saved && length $saved;
    $TTY_SAVED = $saved;
    system('stty', '-echo', '-icanon', '-isig', '-iexten', 'min', '1', 'time', '0');
    $TTY_RAW = 1;
}

sub tty_raw_off {
    return unless $TTY_RAW;
    $TTY_RAW = 0;
    system('stty', $TTY_SAVED) if defined $TTY_SAVED && length $TTY_SAVED;
}

END { tty_raw_off(); }

sub read_input_line {
    if (!$TTY_RAW) {
        my $l = <STDIN>;
        return undef unless defined $l;
        $l =~ s/\r?\n$//;
        return $l;
    }
    my $buf = '';
    while (1) {
        my $c = '';
        my $n = sysread(STDIN, $c, 1);
        if (!defined $n) { next if $!{EINTR}; last; }
        last if $n == 0;
        my $o = ord($c);
        if ($c eq "\r" || $c eq "\n") { print "\n"; last; }
        if ($o == 3) { print "^C\n"; tty_raw_off(); exit 130; }
        if ($o == 4) {
            if (!length $buf) { print "\n"; tty_raw_off(); exit 0; }
            next;
        }
        if ($o == 127 || $o == 8) {
            if (length $buf) { chop $buf; print "\b \b"; }
            next;
        }
        if ($o == 21) {
            print "\b \b" x length($buf) if length $buf;
            $buf = '';
            next;
        }
        if ($o == 27) {
            my $rin = '';
            vec($rin, fileno(STDIN), 1) = 1;
            my $seq = '';
            while (length $seq < 8) {
                my $rout = $rin;
                last unless select($rout, undef, undef, 0.05);
                my $b = '';
                my $r = sysread(STDIN, $b, 1);
                last unless defined $r && $r == 1;
                $seq .= $b;
                last if $seq =~ /[A-Za-z~]$/;
            }
            next;
        }
        next if $o < 32;
        $buf .= $c;
        print $c;
    }
    return $buf;
}

sub ask_line {
    my ($label, $def) = @_;
    $def = '' unless defined $def;
    print "$label [$def]: ";
    my $l = read_input_line();
    return $def unless defined $l;
    $l =~ s/^\s+|\s+$//g;
    return length $l ? $l : $def;
}

sub valid_hostname {
    my ($h) = @_;
    return 0 unless defined $h && length $h && length $h <= 253;
    return $h =~ /^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$/ ? 1 : 0;
}

sub ask_hostname {
    my ($label, $def) = @_;
    $def = 'gentoo' unless defined $def && length $def;
    while (1) {
        my $h = ask_line($label, $def);
        my $fixed = $h;
        $fixed =~ s/\s+/-/g;
        if ($fixed ne $h) {
            print "Hostname cannot contain spaces. Using '$fixed' instead of '$h'.\n";
            $h = $fixed;
        }
        return $h if valid_hostname($h);
        print "Invalid hostname '$h'. Use only Latin letters, digits, '-' and '.'. Example: gentoo-vm\n";
    }
}

sub ask_choice {
    my ($label, $allowed, $def) = @_;
    my $list = join('|', @$allowed);
    while (1) {
        my $a = ask_line("$label ($list)", $def);
        return $a if grep { $_ eq $a } @$allowed;
        print "Invalid value. Allowed: $list\n";
    }
}

sub ask_bool {
    my ($label, $def) = @_;
    my $a = ask_line("$label (yes/no)", $def ? 'yes' : 'no');
    return $a =~ /^(?:y|yes|1|true|on)$/i ? 1 : 0;
}

sub ask_list {
    my ($label, $def) = @_;
    my $ds = ref $def eq 'ARRAY' ? join(', ', @$def) : '';
    my $l = ask_line("$label (comma-separated, '-' for none)", $ds);
    return undef if !length($l) && !length($ds);
    return [] if $l =~ /^(?:-|none)$/i;
    return [ grep { length } split(/[,\s]+/, $l) ];
}

sub ask_package_lists {
    my ($a) = @_;
    my %kp = (binary => 'sys-kernel/gentoo-kernel-bin', source => 'sys-kernel/gentoo-kernel', manual => 'sys-kernel/gentoo-sources');
    my $kern = $kp{$a->{kernel_build} || 'binary'} || $kp{binary};
    my @heavy = qw(app-office/libreoffice dev-lang/rust llvm-core/llvm dev-qt/qtwebengine www-client/firefox www-client/chromium net-libs/webkit-gtk);
    my (@cd, @bd);
    my $strat = $a->{source_strategy} || 'compile_core_binary_heavy';
    if ($strat eq 'all_source') {
        @cd = ('@world', ($a->{kernel_build} ne 'binary' ? $kern : ()));
    } elsif ($strat eq 'all_binary') {
        @bd = ('@world', ($a->{kernel_build} eq 'binary' ? $kern : ()));
        @cd = ($a->{kernel_build} ne 'binary' ? $kern : ());
    } elsif ($strat eq 'custom') {
        @cd = ('@system');
    } else {
        @cd = ('@system', ($a->{kernel_build} ne 'binary' ? $kern : ()));
        @bd = (@heavy, ($a->{kernel_build} eq 'binary' ? $kern : ()));
    }
    my $c = ask_list('Packages compiled from source', \@cd);
    $a->{compile_from_source} = defined $c ? $c : [];
    my $b = ask_list('Packages installed as binary', \@bd);
    $a->{binary_install} = defined $b ? $b : [];
}

sub edit_one_answer {
    my ($key, $d, $a) = @_;
    if    ($key eq 'hostname') { $a->{hostname} = ask_hostname('Hostname', $a->{hostname}); }
    elsif ($key eq 'timezone') { $a->{timezone} = ask_line('Timezone (for example Europe/Berlin)', $a->{timezone}); }
    elsif ($key eq 'form_factor') { $a->{form_factor} = ask_choice('Computer form factor', [qw(laptop desktop server vm)], $a->{form_factor}); }
    elsif ($key eq 'init_system') { $a->{init_system} = ask_choice('Init system', [qw(openrc systemd)], $a->{init_system}); }
    elsif ($key eq 'multilib') { $a->{multilib} = ask_bool('Enable multilib (amd64 only)', $a->{multilib}); }
    elsif ($key eq 'target_disk') { $a->{target_disk} = ask_line('Target disk for Gentoo (for example /dev/nvme0n1)', $a->{target_disk}); }
    elsif ($key eq 'bootloader') { $a->{bootloader} = ask_choice('Bootloader (systemd-boot/refind need UEFI)', [qw(grub systemd-boot refind)], $a->{bootloader}); }
    elsif ($key eq 'kernel_build') {
        my $old = $a->{kernel_build};
        $a->{kernel_build} = ask_choice('Kernel mode', [qw(binary source manual)], $old);
        if ($a->{kernel_build} ne $old) {
            print "Package lists are asked again for the new kernel mode.\n";
            ask_package_lists($a);
        }
    }
    elsif ($key eq 'root_filesystem') { $a->{root_filesystem} = ask_choice('Root filesystem', [qw(ext4 btrfs xfs)], $a->{root_filesystem}); }
    elsif ($key eq 'luks') { $a->{luks} = ask_bool('Encrypt root with LUKS', $a->{luks}); }
    elsif ($key eq 'swap') {
        $a->{swap} = ask_choice('Swap type', [qw(swapfile partition zram none)], $a->{swap});
        if ($a->{swap} =~ /^(?:swapfile|partition)$/) {
            $a->{swap_size_gb} = ask_line('Swap size in GiB', $a->{swap_size_gb});
        } else { $a->{swap_size_gb} = 0; }
    }
    elsif ($key eq 'swap_size_gb') { $a->{swap_size_gb} = ask_line('Swap size in GiB', $a->{swap_size_gb}); }
    elsif ($key eq 'tuning_goal') { $a->{tuning_goal} = ask_choice('Power goal', [qw(powersave balanced performance)], $a->{tuning_goal}); }
    elsif ($key eq 'power_tool') { $a->{power_tool} = ask_choice('Power tool', [qw(auto power-profiles-daemon tlp tuned none)], $a->{power_tool}); }
    elsif ($key eq 'source_strategy') {
        my $old = $a->{source_strategy};
        $a->{source_strategy} = ask_choice('Package build policy', [qw(compile_core_binary_heavy all_source all_binary custom)], $old);
        if ($a->{source_strategy} ne $old) {
            print "Package lists are asked again for the new policy.\n";
            ask_package_lists($a);
        }
    }
    elsif ($key eq 'compile_from_source') {
        my $v = ask_list('Packages compiled from source', $a->{compile_from_source} || []);
        $a->{compile_from_source} = defined $v ? $v : [];
    }
    elsif ($key eq 'binary_install') {
        my $v = ask_list('Packages installed as binary', $a->{binary_install} || []);
        $a->{binary_install} = defined $v ? $v : [];
    }
    elsif ($key eq 'binary_source') { $a->{binary_source} = ask_choice('Binary package source', ['official+local', 'official', 'local', 'none'], $a->{binary_source}); }
    elsif ($key eq 'makeopts') { $a->{makeopts} = ask_line('MAKEOPTS', $a->{makeopts}); }
    elsif ($key eq 'emerge_jobs') { $a->{emerge_jobs} = ask_line('Parallel emerge jobs', $a->{emerge_jobs}); }
    elsif ($key eq 'locale') {
        my $old = $a->{locale};
        $a->{locale} = ask_line('System locale UTF-8', $old);
        if ($a->{locale} ne $old) {
            my $ol = $old =~ /^([a-z]{2,3})_/i ? lc $1 : $d->{linguas};
            my $nl = $a->{locale} =~ /^([a-z]{2,3})_/i ? lc $1 : $d->{linguas};
            $a->{linguas} = $nl if ($a->{linguas} // '') eq $ol;
            my $locs = $a->{locales} || [];
            $a->{locales} = [$a->{locale}] if @$locs == 1 && $locs->[0] eq $old;
        }
    }
    elsif ($key eq 'linguas') { $a->{linguas} = ask_line('LINGUAS (for example en ru)', $a->{linguas}); }
    elsif ($key eq 'locales') {
        my $v = ask_list('Locales to generate', $a->{locales} || [$a->{locale}]);
        $a->{locales} = defined $v ? $v : [];
    }
    elsif ($key eq 'keyboard_layout') { $a->{keyboard_layout} = ask_line('X11/Wayland keyboard layouts (for example us,ru)', $a->{keyboard_layout}); }
    elsif ($key eq 'keyboard_variant') { $a->{keyboard_variant} = ask_line('Keyboard variant (empty for default)', $a->{keyboard_variant}); }
    elsif ($key eq 'x11_options') { $a->{x11_options} = ask_line('X11 keyboard options (for example grp:alt_shift_toggle)', $a->{x11_options}); }
    elsif ($key eq 'console_keymap') { $a->{console_keymap} = ask_line('Console keymap', $a->{console_keymap}); }
    elsif ($key eq 'console_font') { $a->{console_font} = ask_line('Console font (default or ter-v16n)', $a->{console_font}); }
    elsif ($key eq 'desktop_environment') {
        my $old = $a->{desktop_environment};
        $a->{desktop_environment} = ask_choice('Desktop environment / compositor', [qw(kde gnome xfce sway hyprland niri i3 console custom)], $old);
        if ($a->{desktop_environment} eq 'console') {
            $a->{display_server} = 'none'; $a->{window_manager} = 'none'; $a->{display_manager} = 'none'; $a->{terminal} = 'none';
        } else {
            my $de = $DE{$a->{desktop_environment}} || $DE{custom};
            if ($old eq 'console' || $old ne $a->{desktop_environment}) {
                $a->{display_server} = $de->{display_server};
                $a->{window_manager} = $de->{window_manager};
                $a->{display_manager} = $de->{display_manager};
                $a->{terminal} = $de->{terminal};
            }
            $a->{display_server} = ask_choice('Display server', [qw(wayland x11)], $a->{display_server});
            $a->{window_manager} = ask_line('Window manager or compositor', $a->{window_manager});
            $a->{display_manager} = ask_choice('Display manager', [qw(greetd ly sddm gdm lightdm none)], $a->{display_manager});
            $a->{terminal} = ask_line('Terminal emulator (or none)', $a->{terminal});
        }
    }
    elsif ($key eq 'display_server') { $a->{display_server} = ask_choice('Display server', [qw(wayland x11)], $a->{display_server}); }
    elsif ($key eq 'window_manager') { $a->{window_manager} = ask_line('Window manager or compositor', $a->{window_manager}); }
    elsif ($key eq 'display_manager') { $a->{display_manager} = ask_choice('Display manager', [qw(greetd ly sddm gdm lightdm none)], $a->{display_manager}); }
    elsif ($key eq 'terminal') { $a->{terminal} = ask_line('Terminal emulator (or none)', $a->{terminal}); }
    elsif ($key eq 'shell') { $a->{shell} = ask_choice('Login shell', [qw(bash zsh fish)], $a->{shell}); }
    elsif ($key eq 'extra_packages') {
        my $v = ask_list('Extra packages to install', $a->{extra_packages} || []);
        $a->{extra_packages} = defined $v ? $v : [];
    }
    elsif ($key eq 'extra_use_flags') {
        my $v = ask_list('Extra global USE flags', $a->{extra_use_flags} || []);
        $a->{extra_use_flags} = defined $v ? $v : [];
    }
}

sub review_answers {
    my ($sys, $d, $a) = @_;
    while (1) {
        my @items = (
            ['hostname', 'Hostname'],
            ['timezone', 'Timezone'],
            ['form_factor', 'Computer form factor'],
            ['init_system', 'Init system'],
            ['multilib', 'Enable multilib'],
            ['target_disk', 'Target disk'],
            ['bootloader', 'Bootloader'],
            ['kernel_build', 'Kernel mode'],
            ['root_filesystem', 'Root filesystem'],
            ['luks', 'Encrypt root with LUKS'],
            ['swap', 'Swap type'],
        );
        push @items, ['swap_size_gb', 'Swap size in GiB'] if ($a->{swap} // '') =~ /^(?:swapfile|partition)$/;
        push @items,
            ['tuning_goal', 'Power goal'],
            ['power_tool', 'Power tool'],
            ['source_strategy', 'Package build policy'],
            ['compile_from_source', 'Packages compiled from source'],
            ['binary_install', 'Packages installed as binary'],
            ['binary_source', 'Binary package source'],
            ['makeopts', 'MAKEOPTS'],
            ['emerge_jobs', 'Parallel emerge jobs'],
            ['locale', 'System locale UTF-8'],
            ['linguas', 'LINGUAS'],
            ['locales', 'Locales to generate'],
            ['keyboard_layout', 'X11/Wayland keyboard layouts'],
            ['keyboard_variant', 'Keyboard variant'],
            ['x11_options', 'X11 keyboard options'],
            ['console_keymap', 'Console keymap'],
            ['console_font', 'Console font'],
            ['desktop_environment', 'Desktop environment / compositor'];
        if (($a->{desktop_environment} // 'console') ne 'console') {
            push @items,
                ['display_server', 'Display server'],
                ['window_manager', 'Window manager or compositor'],
                ['display_manager', 'Display manager'],
                ['terminal', 'Terminal emulator'];
        }
        push @items,
            ['shell', 'Login shell'],
            ['extra_packages', 'Extra packages to install'],
            ['extra_use_flags', 'Extra global USE flags'];

        my @shown;
        for my $it (@items) {
            my ($k, $label) = @$it;
            my $v = $a->{$k};
            if (ref $v eq 'ARRAY') { $v = @$v ? join(', ', @$v) : '(empty)'; }
            elsif (!defined $v) { $v = '(empty)'; }
            elsif ($k =~ /^(?:multilib|luks)$/) { $v = $v ? 'yes' : 'no'; }
            push @shown, [$k, $label, $v];
        }

        print "\n=== Review of answers ===\n";
        for my $i (0 .. $#shown) {
            printf "%2d. %-32s %s\n", $i + 1, $shown[$i][1], $shown[$i][2];
        }
        print "\nEnter = accept these answers and write the profile.\n";
        print "Type a number to change that value, or q and Enter to cancel: ";
        my $r = read_input_line();
        $r = '' unless defined $r;
        $r =~ s/^\s+|\s+$//g;
        print "\n" if length $r;
        return $a if $r eq '';
        if ($r =~ /^(?:q|quit|cancel)$/i) {
            print "Cancelled. No profile was written.\n";
            tty_raw_off();
            exit 1;
        }
        if ($r =~ /^\d+$/ && $r >= 1 && $r <= @shown) {
            my $idx = $r - 1;
            print "\n-- Change: $shown[$idx][1] (current: $shown[$idx][2]) --\n";
            edit_one_answer($shown[$idx][0], $d, $a);
            next;
        }
        print "Invalid choice. Enter a number from 1 to " . scalar(@shown) . ".\n";
    }
}

sub interactive_answers {
    my ($sys, $d) = @_;
    my %a;
    tty_raw_on();
    print "\n--- System facts ---\n";
    print "Host: " . ($d->{hostname} || '') . "; arch: $d->{gentoo_arch}; CPU jobs: $d->{_jobs}; RAM: "
        . ($sys->{memory}{total_gib} // '?') . " GiB; boot: $d->{boot_mode}; form: $d->{form_factor}\n";
    print "Detected disk: " . ($d->{target_disk} || '(none)') . "\n";
    print "Press Enter to accept the value in brackets.\n\n";

    $a{hostname} = ask_hostname('Hostname', $d->{hostname});
    $a{timezone} = ask_line('Timezone (for example Europe/Berlin)', $d->{timezone});
    $a{form_factor} = ask_choice('Computer form factor', [qw(laptop desktop server vm)], $d->{form_factor});
    $a{init_system} = ask_choice('Init system', [qw(openrc systemd)], $d->{init_system});
    $a{multilib} = ask_bool('Enable multilib (amd64 only)', $d->{multilib});
    $a{target_disk} = ask_line('Target disk for Gentoo (for example /dev/nvme0n1)', $d->{target_disk});
    $a{bootloader} = ask_choice('Bootloader (systemd-boot/refind need UEFI)', [qw(grub systemd-boot refind)], $d->{bootloader});
    $a{kernel_build} = ask_choice('Kernel mode', [qw(binary source manual)], $d->{kernel_build});
    $a{root_filesystem} = ask_choice('Root filesystem', [qw(ext4 btrfs xfs)], $d->{root_filesystem});
    $a{luks} = ask_bool('Encrypt root with LUKS', $d->{luks});
    $a{swap} = ask_choice('Swap type', [qw(swapfile partition zram none)], $d->{swap});
    if ($a{swap} =~ /^(?:swapfile|partition)$/) {
        $a{swap_size_gb} = ask_line('Swap size in GiB', $d->{swap_size_gb});
    } else { $a{swap_size_gb} = 0; }
    $a{tuning_goal} = ask_choice('Power goal', [qw(powersave balanced performance)], $d->{tuning_goal});
    $a{power_tool} = ask_choice('Power tool', [qw(auto power-profiles-daemon tlp tuned none)], $d->{power_tool});
    $a{source_strategy} = ask_choice('Package build policy',
        [qw(compile_core_binary_heavy all_source all_binary custom)], $d->{source_strategy});

    my %kp = (binary => 'sys-kernel/gentoo-kernel-bin', source => 'sys-kernel/gentoo-kernel', manual => 'sys-kernel/gentoo-sources');
    my $kern = $kp{$a{kernel_build}} || $kp{binary};
    my @heavy = qw(app-office/libreoffice dev-lang/rust llvm-core/llvm dev-qt/qtwebengine www-client/firefox www-client/chromium net-libs/webkit-gtk);
    my (@cd, @bd);
    if ($a{source_strategy} eq 'all_source') {
        @cd = ('@world', ($a{kernel_build} ne 'binary' ? $kern : ()));
    } elsif ($a{source_strategy} eq 'all_binary') {
        @bd = ('@world', ($a{kernel_build} eq 'binary' ? $kern : ()));
        @cd = ($a{kernel_build} ne 'binary' ? $kern : ());
    } elsif ($a{source_strategy} eq 'custom') {
        @cd = ('@system');
    } else {
        @cd = ('@system', ($a{kernel_build} ne 'binary' ? $kern : ()));
        @bd = (@heavy, ($a{kernel_build} eq 'binary' ? $kern : ()));
    }
    my $c = ask_list('Packages compiled from source', \@cd);
    $a{compile_from_source} = $c if defined $c;
    my $b = ask_list('Packages installed as binary', \@bd);
    $a{binary_install} = $b if defined $b;
    $a{binary_source} = ask_choice('Binary package source', ['official+local', 'official', 'local', 'none'], $d->{binary_source});
    $a{makeopts} = ask_line('MAKEOPTS', $d->{makeopts});
    $a{emerge_jobs} = ask_line('Parallel emerge jobs', $d->{emerge_jobs});
    $a{locale} = ask_line('System locale UTF-8', $d->{locale});
    my $linguas_def = $a{locale} =~ /^([a-z]{2,3})_/i ? lc $1 : $d->{linguas};
    $a{linguas} = ask_line('LINGUAS (for example en ru)', $linguas_def);
    $a{locales} = ask_list('Locales to generate', [$a{locale}]);
    delete $a{locales} unless defined $a{locales};
    $a{keyboard_layout} = ask_line('X11/Wayland keyboard layouts (for example us,ru)', $d->{keyboard_layout});
    $a{keyboard_variant} = ask_line('Keyboard variant (empty for default)', $d->{keyboard_variant});
    $a{x11_options} = ask_line('X11 keyboard options (for example grp:alt_shift_toggle)', $d->{x11_options});
    $a{console_keymap} = ask_line('Console keymap', $d->{console_keymap});
    my $cf_def = $d->{console_font};
    if ($a{console_keymap} =~ /^(?:ru|ua|by|bg|sr|mk|kk|ky|tg|mn|tt|ba|ce)$/i && $cf_def eq 'default') { $cf_def = 'ter-v16n'; }
    $a{console_font} = ask_line('Console font (default or ter-v16n)', $cf_def);
    $a{desktop_environment} = ask_choice('Desktop environment / compositor',
        [qw(kde gnome xfce sway hyprland niri i3 console custom)], $d->{desktop_environment});
    if ($a{desktop_environment} eq 'console') {
        $a{display_server} = 'none'; $a{window_manager} = 'none'; $a{display_manager} = 'none'; $a{terminal} = 'none';
    } else {
        my $de = $DE{$a{desktop_environment}} || $DE{custom};
        $a{display_server} = ask_choice('Display server', [qw(wayland x11)], $de->{display_server});
        $a{window_manager} = ask_line('Window manager or compositor', $de->{window_manager});
        $a{display_manager} = ask_choice('Display manager', [qw(greetd ly sddm gdm lightdm none)], $de->{display_manager});
        $a{terminal} = ask_line('Terminal emulator (or none)', $de->{terminal});
    }
    $a{shell} = ask_choice('Login shell', [qw(bash zsh fish)], $d->{shell});
    my $ep = ask_list('Extra packages to install', []);
    $a{extra_packages} = $ep if defined $ep;
    my $eu = ask_list('Extra global USE flags', []);
    $a{extra_use_flags} = $eu if defined $eu;
    my $final = review_answers($sys, $d, \%a);
    tty_raw_off();
    return $final;
}

sub read_answers {
    my ($src) = @_;
    my $raw;
    if ($src eq '-') { local $/; $raw = <STDIN>; }
    else { $raw = read_raw($src); die "cannot read answers file $src: $!\n" unless defined $raw; }
    my $d = eval { JSON::PP->new->utf8(1)->decode($raw // '') };
    die "invalid answers JSON: " . ($@ || 'decode error') . "\n" if $@;
    die "answers JSON must be an object\n" unless ref $d eq 'HASH';
    return $d;
}

sub write_profile {
    my ($profile, $out, $force) = @_;
    die "Output file exists: $out (use --force to overwrite)\n" if -e $out && !$force;
    my $dir = File::Basename::dirname($out);
    die "Output directory does not exist: $dir\n" unless -d $dir;
    my ($fh, $tmp) = eval { File::Temp::tempfile('gentoo_profile-XXXXXX', DIR => $dir, UNLINK => 0) };
    die "Cannot create temp file in $dir: $@\n" unless $fh;
    binmode $fh, ':raw';
    my $json = JSON::PP->new->utf8(1)->canonical->pretty->encode($profile);
    print {$fh} $json or die "Cannot write $tmp: $!\n";
    close $fh or die "Cannot close $tmp: $!\n";
    chmod 0644, $tmp;
    rename($tmp, $out) or do { unlink $tmp; die "Cannot rename $tmp to $out: $!\n"; };
}

my %MODULES = qw(JSON::PP 1 Getopt::Long 1 File::Spec 1 File::Basename 1 File::Temp 1 POSIX 1 Time::Piece 1 IO::Socket::INET 1 Config 1);
sub system_info_origin {
    return 'imported' if ($opt{system_info} // '') ne '' || ($ENV{GENTOO_SYSTEM_INFO} // '') ne '';
    return 'existing' if -f 'system_info.json' && !$opt{force_collect};
    return 'collected';
}

sub find_wiki_dir {
    my ($given) = @_;
    my $explicit = defined $given && length $given ? $given
        : (defined $ENV{GENTOO_WIKI_DIR} && length $ENV{GENTOO_WIKI_DIR} ? $ENV{GENTOO_WIKI_DIR} : undef);
    return $explicit if defined $explicit;
    my $dir = File::Spec->rel2abs('.');
    for (1 .. 5) {
        my $p = File::Spec->catdir($dir, 'gentoo_wiki_pl_md');
        return $p if -d $p;
        my $up = File::Basename::dirname($dir);
        last if $up eq $dir;
        $dir = $up;
    }
    return 'gentoo_wiki_pl_md';
}

sub check_local_wiki {
    my $dir = find_wiki_dir($opt{wiki_dir});
    my ($count, $newest) = (0, 0);
    if (opendir(my $dh, $dir)) {
        while (defined(my $f = readdir($dh))) {
            next unless $f =~ /\.md$/;
            my $p = File::Spec->catfile($dir, $f);
            my $m = (stat($p))[9] // 0;
            $count++;
            $newest = $m if $m > $newest;
        }
        closedir $dh;
    }
    if (!$count) {
        errf("Local wiki mirror is missing or empty: $dir (run scripts/fetch_gentoo_wiki.pl first, or pass --wiki-dir)");
        return;
    }
    my $age_days = $newest ? int((time - $newest) / 86400) : 0;
    ok("Local wiki: $dir ($count pages; newest file $age_days day(s) old)");
    my @required = ('Handbook_AMD64.md', 'Installation.md', 'Binary package guide.md', 'Portage.md', 'Power management.md');
    my @missing = grep { !-f File::Spec->catfile($dir, $_) } @required;
    warnf('Local wiki is missing key page(s): ' . join(', ', @missing)) if @missing;
    warnf("Local wiki may be stale (newest file is $age_days days old); run scripts/fetch_gentoo_wiki.pl --update")
        if $age_days > 30;
}

sub preflight {
    my ($do_write) = @_;
    my ($origin, $sys, $path);
    require version;
    my $pv = version->parse(sprintf('%vd', $^V));
    if ($pv >= version->parse($MIN_PERL)) { ok("Perl " . sprintf('%vd', $^V) . " (>= $MIN_PERL)"); }
    else { errf("Perl " . sprintf('%vd', $^V) . " is older than $MIN_PERL"); }
    my @missing;
    for my $m (sort keys %MODULES) {
        eval "require $m";
        push @missing, $m if $@;
    }
    if (@missing) { errf("Missing core Perl module(s): " . join(', ', @missing)); }
    else { ok('Required core Perl modules are present'); }

    my $gentoo = -f '/etc/gentoo-release' ? 1 : 0;
    if (-f '/etc/os-release') {
        my $r = read_raw('/etc/os-release') // '';
        $gentoo = 1 if $r =~ /^ID="?gentoo"?$/m;
    }
    my $emerge = 0;
    for my $d (File::Spec->path) { $emerge = 1 if -x File::Spec->catfile($d, 'emerge'); }
    $gentoo ||= $emerge;
    if ($gentoo) { ok('Gentoo base system detected'); }
    else { warnf('Host is not Gentoo (emerge and /etc/gentoo-release not found); planning works, install steps need Gentoo.'); }
    if ($< != 0) { warnf('Not running as root; Secure Boot and some hardware fields may be missing.'); }

    my $out_dir = File::Basename::dirname($opt{out});
    if (!-d $out_dir) { errf("Output directory does not exist: $out_dir"); }
    elsif (!-w $out_dir) { errf("Output directory is not writable: $out_dir"); }
    elsif (-e $opt{out} && !$opt{force}) {
        if ($do_write) { errf("Output file exists: $opt{out} (use --force to overwrite)"); }
        else { warnf("Output file exists: $opt{out} (use --force to overwrite)"); }
    } else { ok("Output path is writable: $opt{out}"); }

    my ($net, $netmsg) = network_check();
    if ($net) { ok("Network check: $netmsg"); }
    elsif ($opt{allow_offline}) { warnf("Network check failed: $netmsg (allowed by --allow-offline)"); }
    else { errf("Network check failed: $netmsg (use --allow-offline only for offline planning)"); }

    check_local_wiki();

    $origin = system_info_origin();
    my ($data, $ipath, $collector, $err) = load_system_info($do_write ? 1 : 0);
    if ($err) { errf($err); }
    else {
        my @se = validate_system_info($data);
        if (@se) { errf($_) for @se; }
        else {
            $sys = $data; $path = $ipath;
            my $shown = defined $path ? $path : '(collector stdout; not saved)';
            my $gen = ref $data->{meta} eq 'HASH' ? ($data->{meta}{generated_at} // 'unknown') : 'unknown';
            ok("System facts: $shown (source: $origin, schema $SYSTEM_SCHEMA, generated $gen)");
            if (ref $data->{gentoo_hints} ne 'HASH') {
                warnf('system_info has no gentoo_hints; some defaults will be limited.');
            }
        }
    }
    return ($sys, $path, $origin);
}

if (defined $opt{validate}) {
    my ($d, $err) = decode_json_file($opt{validate});
    if ($err) { print STDERR "ERROR: $err\n"; exit 1; }
    my ($e, $w) = validate_profile($d);
    print "WARN: $_\n" for @$w;
    if (@$e) { print "ERROR: $_\n" for @$e; print "Result: FAIL (" . scalar(@$e) . " error(s))\n"; exit 1; }
    print "Result: PASS" . (@$w ? ' with ' . scalar(@$w) . ' warning(s)' : '') . "\n";
    exit 0;
}

my $modes = ($opt{check} ? 1 : 0) + ($opt{interactive} ? 1 : 0) + (defined $opt{answers} ? 1 : 0);
if ($modes != 1) {
    print STDERR "Choose exactly one mode: --check, --interactive or --answers FILE. Use --help.\n";
    exit 2;
}

if ($opt{check}) {
    preflight(0);
    print_checks();
    exit(@ERRORS ? 1 : 0);
}

my ($sys, $path, $origin) = preflight(1);
print_checks();
if (@ERRORS || !defined $sys) { exit 1; }

my $answers;
if (defined $opt{answers}) {
    $answers = eval { read_answers($opt{answers}) };
    if ($@) { print STDERR 'ERROR: ' . $@; exit 1; }
} else {
    my $defaults = derive_defaults($sys);
    $answers = interactive_answers($sys, $defaults);
}

my $profile = eval {
    build_profile($sys, $answers, {
        path => defined $path ? $path : '(collector stdout)',
        origin => $origin,
    });
};
if ($@) { print STDERR 'ERROR: ' . $@; exit 1; }

my ($verrs, $vwarns) = validate_profile($profile);
if (@$verrs) {
    print STDERR "Profile validation failed:\n";
    print STDERR "  - $_\n" for @$verrs;
    exit 1;
}
$profile->{meta_warnings} = $vwarns;
my $wr = eval { write_profile($profile, $opt{out}, $opt{force}); 1 };
if (!$wr) { print STDERR 'ERROR: ' . $@; exit 1; }
print "Wrote $opt{out}\n";
print "WARN: $_\n" for @$vwarns;
print "Profile schema $PROFILE_SCHEMA is ready. Review it before any disk or emerge action.\n";
exit 0;




