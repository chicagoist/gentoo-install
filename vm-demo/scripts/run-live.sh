#!/bin/sh
# Runs inside the live Gentoo VM (started from /etc/inittab on ttyS0).
# No serial input is used: interactive answers come from /root/answers.txt.
exec > /dev/ttyS0 2>&1

echo
echo "######################################################################"
echo "# GENTOO INSTALL SKILLS - LIVE VM DEMO"
echo "# kernel: $(uname -r)   host: $(hostname)   date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo "######################################################################"

echo
echo "=== 1. Network inside the VM (user-mode NAT, 10.0.2.2) ==="
modprobe virtio_net 2>/dev/null || true
IFACE=""
for _i in 1 2 3 4 5 6 7 8 9 10; do
    IFACE=$(ip -o link | awk -F': ' '$2 !~ /^lo$/ {print $2; exit}')
    [ -n "$IFACE" ] && break
    sleep 1
done
ip link set "$IFACE" up
ip addr add 10.0.2.15/24 dev "$IFACE" 2>/dev/null || true
ip route replace default via 10.0.2.2 2>/dev/null || true
# Stop dhcpcd: it can rewrite resolv.conf and break DNS in the live VM.
rc-service dhcpcd stop >/dev/null 2>&1 || true
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf
for _i in 1 2 3 4 5 6 7 8 9 10; do
    perl -MIO::Socket::INET -e '$s=IO::Socket::INET->new(PeerHost=>"www.gentoo.org",PeerPort=>443,Proto=>"tcp",Timeout=>5); exit($s?0:1)' && break
    printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf
    sleep 1
done
echo "interface=$IFACE"
ip -brief addr show "$IFACE"
ip route show default
cat /etc/resolv.conf

cd /root/project || exit 1

echo
echo "=== 2. Self-check: perl scripts/gentoo_profile.pl --check ==="
perl scripts/gentoo_profile.pl --check
echo "(exit code: $?)"

echo
echo "=== 3. Collect system facts: perl scripts/collect_system_info.pl --out system_info.json ==="
perl scripts/collect_system_info.pl --out system_info.json
echo "(exit code: $?)"
perl -MJSON::PP -e '
local $/; open my $f,"<","system_info.json" or die $!; my $d=decode_json(<$f>);
print "--- collected facts ---\n";
my $distro = $d->{platform}{distribution} // ""; $distro =~ s/^["\x27]|["\x27]$//g;
my $model = $d->{cpu}{model_name} // $d->{cpu}{lscpu}{model_name} // "unknown";
my $virt = $d->{platform}{virtualization} || $d->{cpu}{lscpu}{hypervisor_vendor} || "unknown";
print "hostname: $d->{meta}{hostname}\n";
print "distro:   $distro ($d->{platform}{os_family}/$d->{platform}{machine}), virt: $virt\n";
print "cpu:      $model, logical=$d->{cpu}{logical_cpus}\n";
print "memory:   $d->{memory}{total_gib} GiB\n";
print "firmware: boot_mode=$d->{firmware}{boot_mode}\n";
print "gentoo:   arch=$d->{gentoo_hints}{gentoo_arch}, makeopts=$d->{gentoo_hints}{makeopts}{jobs} jobs\n";
my @vid = @{ $d->{gentoo_hints}{video_cards_candidates} || [] };
print "video:    ", (@vid ? join(",", @vid) : "(none)"), "\n";
print "disks:    ";
for my $x (@{ $d->{storage}{devices} || [] }) { print "$x->{name}($x->{type}) "; }
print "\n";
'

echo
echo "=== 4. Interactive questions: perl scripts/gentoo_profile.pl --interactive ==="
echo "--- answers supplied for this demo (one per prompt, empty = accept default) ---"
nl -ba /root/answers.txt
echo "--- session ---"
if command -v script >/dev/null 2>&1; then
    rm -f /tmp/ans.fifo
    mkfifo /tmp/ans.fifo
    ( sleep 1; while IFS= read -r line; do printf '%s\n' "$line"; sleep 0.4; done < /root/answers.txt ) > /tmp/ans.fifo &
    script -q -c "perl scripts/gentoo_profile.pl --interactive --out gentoo_profile.json --force" /dev/null < /tmp/ans.fifo
    rc=$?
    rm -f /tmp/ans.fifo
else
    perl scripts/gentoo_profile.pl --interactive --out gentoo_profile.json --force < /root/answers.txt
    rc=$?
fi
echo "(exit code: $rc)"
if [ ! -s gentoo_profile.json ]; then
    echo "ERROR: gentoo_profile.json was not created. Stopping the demo."
    poweroff -f
    exit 1
fi

echo
echo "=== 5. Validate profile: perl scripts/gentoo_profile.pl --validate gentoo_profile.json ==="
perl scripts/gentoo_profile.pl --validate gentoo_profile.json
echo "(exit code: $?)"
perl -MJSON::PP -e '
local $/; open my $f,"<","gentoo_profile.json" or die $!; my $p=decode_json(<$f>); my $t=$p->{target};
print "--- profile summary ---\n";
print "target disk: $t->{target_disk}\n";
print "hostname:    $t->{hostname}\n";
print "timezone:    $t->{timezone}\n";
print "boot:        $t->{boot_mode}/$t->{bootloader}, kernel $t->{kernel}{package}\n";
print "root fs:     $t->{filesystem}{root}, swap $t->{filesystem}{swap} $t->{filesystem}{swap_size_gb} GiB\n";
print "makeopts:    $p->{portage}{makeopts}, emerge $p->{portage}{emerge_default_opts}\n";
print "locale:      $p->{locale}{lang} (locales: @{$p->{locale}{locales}}), keymap $p->{keyboard}{console_keymap}\n";
print "desktop:     $p->{desktop}{environment}, shell $p->{desktop}{shell}\n";
'

echo
echo "=== 6. Install to the virtual disk: perl /root/install_from_profile.pl gentoo_profile.json ==="
perl /root/install_from_profile.pl gentoo_profile.json 2>&1 | tee install.log
echo "(exit code: $?)"

echo
echo "=== 7. Target disk state ==="
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,UUID /dev/vdb
blkid /dev/vdb1

echo
echo "######################################################################"
echo "# LIVE PHASE DONE"
echo "######################################################################"
sync
poweroff -f
