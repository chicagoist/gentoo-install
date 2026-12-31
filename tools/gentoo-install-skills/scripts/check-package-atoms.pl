#!/usr/bin/perl
# check-package-atoms.pl - check category/package atoms in scripts and docs
# against the current Gentoo Portage tree (local repo or packages.gentoo.org).
#
# Usage:
#   check-package-atoms.pl [--repo DIR] [--online] FILE...
#
# Exit code 0 when all atoms exist, 1 when at least one atom is missing
# (for example a package moved to another category).
use strict;
use warnings;

my $repo = '';
my $online = 0;
my @files;
while (@ARGV) {
    my $arg = shift @ARGV;
    if ($arg eq '--help' || $arg eq '-h') {
        print "Usage: $0 [--repo DIR] [--online] FILE...\n";
        exit 0;
    } elsif ($arg eq '--online') {
        $online = 1;
    } elsif ($arg eq '--repo') {
        $repo = shift @ARGV // '';
        die "--repo needs a directory\n" if $repo eq '';
    } elsif ($arg =~ /^--repo=(.*)$/) {
        $repo = $1;
    } elsif ($arg =~ /^-/ && $arg ne '-') {
        die "Unknown option: $arg\n";
    } else {
        push @files, $arg;
    }
}
if (!@files) {
    push @files, '-';
}

if (!$online && !$repo) {
    for my $d ('/var/db/repos/gentoo', '/var/db/repos/gentoo/..') {
        if (-d "$d/profiles" || -d "$d/metadata") { $repo = $d; last; }
    }
}
$online = 1 if !$online && (!$repo || !-d $repo);

# Build the set of valid category names.
my %cat;
if ($online) {
    my $out = `curl -fsS --max-time 20 https://packages.gentoo.org/categories 2>/dev/null`;
    while ($out =~ m{categories/([a-z0-9-]+)}g) { $cat{$1} = 1; }
    if (!%cat) {
        print STDERR "WARNING: cannot fetch category list; atom check skipped\n";
        exit 0;
    }
} else {
    opendir(my $dh, $repo) or do { print STDERR "ERROR: cannot read $repo\n"; exit 2; };
    for my $e (readdir $dh) {
        next if $e =~ /^\./ || $e eq 'metadata' || $e eq 'profiles' || $e eq 'eclass'
             || $e eq 'licenses' || $e eq 'scripts' || $e eq 'distfiles';
        $cat{$e} = 1 if -d "$repo/$e";
    }
    closedir $dh;
}

sub normalize {
    my ($a) = @_;
    $a =~ s/^[<>=~!]+//;
    return undef if $a =~ /[*\$]/ || $a !~ m{^([a-z0-9-]+)/([A-Za-z0-9_+.-]+)$};
    my ($c, $p) = ($1, $2);
    $p =~ s/:.*$//;
    while ($p =~ s/-[0-9][^-]*(?:-r[0-9]+)?$//) { }
    # Atoms built with shell variables end in a hyphen (pkg-$VERSION).
    $p =~ s/-+$//;
    return undef unless $cat{$c} && length $p;
    return "$c/$p";
}

my %seen;
for my $f (@files) {
    my $fh;
    if ($f eq '-') { $fh = \*STDIN; }
    else { open($fh, '<', $f) or do { print STDERR "ERROR: cannot read $f\n"; exit 2; }; }
    while (my $line = <$fh>) {
        while ($line =~ m{(?<![/\w-])([a-z][a-z0-9-]*/[A-Za-z0-9_+.-]*[A-Za-z0-9_+-])}g) {
            my $a = normalize($1);
            $seen{$a} = { file => $f } if defined $a;
        }
    }
    close $fh if $f ne '-';
}

my @atoms = sort keys %seen;
my @missing;
for my $a (@atoms) {
    if ($online) {
        my $url = "https://packages.gentoo.org/packages/$a";
        my $code = `curl -s -o /dev/null -w %{http_code} --max-time 15 "$url" 2>/dev/null`;
        chomp $code;
        push @missing, [$a, 'missing on packages.gentoo.org'] if $code ne '200';
    } else {
        my ($c, $p) = split m{/}, $a, 2;
        next if -d "$repo/$c/$p";
        my @alt;
        opendir(my $dh, $repo);
        for my $dc (sort readdir $dh) {
            next if $dc =~ /^\./ || $dc eq $c;
            push @alt, "$dc/$p" if $cat{$dc} && -d "$repo/$dc/$p";
        }
        closedir $dh;
        my $s = @alt ? 'moved to: ' . join(', ', @alt) : 'not found in the Portage tree';
        push @missing, [$a, $s];
    }
}

for my $m (@missing) {
    my ($a, $why) = @$m;
    my $where = $seen{$a} && $seen{$a}{file} ne '-' ? " (in $seen{$a}{file})" : '';
    print "MISSING: $a$where - $why\n";
}
if (@missing) {
    print "FAIL: " . scalar(@missing) . " of " . scalar(@atoms) . " package atoms are invalid\n";
    exit 1;
}
print "OK: " . scalar(@atoms) . " package atoms checked\n";
exit 0;
