#!/bin/sh
# Runs on tty1 after root autologin in the interactive VM window.
cd /root/project || exit 1

# If a profile was already saved, skip the questions and continue with the
# real installation plan.
if [ -s /root/project/gentoo_profile.json ] && [ -x /root/continue-real-install.sh ]; then
    bash /root/continue-real-install.sh
    rc=$?
    if [ $rc -eq 0 ] && [ -f /root/project/real-install.log ] && grep -q 'REAL INSTALL COMPLETE' /root/project/real-install.log; then
        exit 0
    fi
    echo
    echo "Real installation did not finish. You are back in the live shell."
    exit 0
fi

clear
echo "======================================================================"
echo " Gentoo install skills - interactive VM demo"
echo "======================================================================"
echo "Live system disk: /dev/vda    Target disk for Gentoo: /dev/vdb"
echo "Type each answer and press Enter. Press Enter alone for the [default]."
echo
echo "Collecting system facts from this VM ..."
perl scripts/collect_system_info.pl --out system_info.json
echo
echo "Facts saved to system_info.json:"
perl -MJSON::PP -e 'local $/; open my $f,"<","system_info.json" or exit; my $d=decode_json(<$f>); my $m=$d->{cpu}{model_name} // $d->{cpu}{lscpu}{model_name} // "unknown"; my $v=$d->{platform}{virtualization} || $d->{cpu}{lscpu}{hypervisor_vendor} || ""; print "  host: $d->{meta}{hostname}; CPU: $m x $d->{cpu}{logical_cpus}; RAM: $d->{memory}{total_gib} GiB; boot: $d->{firmware}{boot_mode}; virt: $v\n"; print "  disks: "; for my $x (@{$d->{storage}{devices}||[]}) { print "$x->{name} "; } print "\n";'

echo
echo "Now answer the interactive profile questions."
echo "IMPORTANT: at the 'Target disk for Gentoo' question keep /dev/vdb"
echo "(the default is now the non-live disk; /dev/vda is the live system)."
echo "----------------------------------------------------------------------"
perl scripts/gentoo_profile.pl --interactive --out gentoo_profile.json --force
rc=$?
if [ $rc -ne 0 ] || [ ! -s gentoo_profile.json ]; then
    echo
    echo "Profile was not created (exit code $rc). You are back in the shell."
    exit 1
fi
echo "----------------------------------------------------------------------"
echo "Checking the profile:"
perl scripts/gentoo_profile.pl --validate gentoo_profile.json
echo
echo "Profile saved to /root/project/gentoo_profile.json"
echo
echo "Install Gentoo on /dev/vdb using this profile?"
echo "Press Enter to install, or Ctrl-C to stop and explore in the shell."
read _x
perl /root/install_from_profile.pl gentoo_profile.json 2>&1 | tee install.log
echo
echo "Install finished. Files: /root/project/gentoo_profile.json, install.log"
echo "Press Enter to power off the VM, or Ctrl-C to stay in the shell."
read _x
sync
/sbin/openrc-shutdown -p now || poweroff -f
