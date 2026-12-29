#!/usr/bin/env perl
# detect_T430.pl - check that this machine is a ThinkPad T430 and report facts
# from system_T430_info.json.  Core Perl modules only.
use strict;
use warnings;
use JSON::PP ();
use Getopt::Long ();

my $info_path = 'system_T430_info.json';
my $allow_vm = 0;
my $json = 0;
my $ok = Getopt::Long::GetOptions(
    'info=s'   => \$info_path,
    'allow-vm' => \$allow_vm,
    'json'     => \$json,
    'help|h'   => sub { print "Usage: detect_T430.pl [--info FILE] [--allow-vm] [--json]\n"; exit 0 },
);
exit 2 unless $ok;

my $read = sub {
    my ($p) = @_;
    open(my $fh, '<:raw', $p) or return undef;
    local $/;
    my $raw = <$fh>;
    close $fh;
    return eval { JSON::PP->new->utf8(1)->decode($raw) };
};

my $info = $read->($info_path);
die "ERROR: cannot read $info_path\n" unless ref $info eq 'HASH';
my $want_product = $info->{motherboard}{product_version} // 'ThinkPad T430';
my $want_board   = $info->{motherboard}{board_name} // '';
my $want_vendor  = $info->{motherboard}{sys_vendor} // 'LENOVO';

sub dmi {
    my ($name) = @_;
    my $p = "/sys/devices/virtual/dmi/id/$name";
    return '' unless -r $p;
    open(my $fh, '<', $p) or return '';
    my $l = <$fh>;
    close $fh;
    $l //= '';
    $l =~ s/\s+$//;
    return $l;
}

my $product = dmi('product_version');
my $board   = dmi('board_name');
my $vendor  = dmi('sys_vendor');
my $is_t430 = ($product =~ /ThinkPad\s+T430/i) ? 1 : 0;
my $is_vm   = (!length($product) || $product =~ /Standard PC|KVM|QEMU|Virtual|Bochs/i) ? 1 : 0;
my $allowed = $is_t430 || ($allow_vm && $is_vm);

my %report = (
    is_t430      => $is_t430 ? JSON::PP::true : JSON::PP::false,
    accepted     => $allowed ? JSON::PP::true : JSON::PP::false,
    allow_vm     => $allow_vm ? JSON::PP::true : JSON::PP::false,
    detected     => { vendor => $vendor, product => $product, board => $board },
    expected     => { vendor => $want_vendor, product => $want_product, board => $want_board },
    info_path    => $info_path,
    model        => $info->{motherboard}{product_version} // '',
    cpu          => $info->{cpu}{model} // $info->{cpu}{model_name} // '',
    ram_gib      => $info->{memory}{total_gib} // '',
    boot_mode    => $info->{firmware}{boot_mode} // '',
    timezone     => $info->{locale}{timezone} // '',
    storage      => $info->{boot}{root_filesystem_source} // '',
);

if ($json) {
    print JSON::PP->new->utf8(1)->pretty(1)->encode(\%report);
} else {
    print "T430 detection: " . ($is_t430 ? 'yes' : ($is_vm ? 'no (virtual machine)' : 'no')) . "\n";
    print "  detected: $vendor / $product / $board\n";
    print "  expected: $want_vendor / $want_product / $want_board\n";
    if (!$allowed && $is_vm) {
        print "  Use --allow-vm only for building the training image in QEMU.\n";
    }
}
exit($allowed ? 0 : 1);
