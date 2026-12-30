---
name: gentoo-install-generate
description: From a validated gentoo_profile.json and system_info.json, creates a full bundle of scripts, configs and assets for a minimal optimized Gentoo install on another computer. Use after the gentoo-prepare-data and gentoo-install-profile skills when you need a ready install bundle, not just a JSON plan.
---

# Skill: generate a Gentoo install bundle

## Purpose

The skill turns a validated plan (`gentoo_profile.json`) and computer facts
(`system_info.json`) into a **ready install directory**:

- partitioning/formatting scripts, stage3, chroot install and boot loader;
- minimal XFCE with a ready panel, widgets, Ubuntu fonts and wallpapers;
- Portage configs, systemd/OpenRC (OpenRC by default), zram/swap, network, Bluetooth;
- README with commands and expected success strings.

The reference result is the T430 process from `docs/install-t430.md`, but without
a hard tie to the ThinkPad T430. The generator script creates a portable
skeleton; the LLM agent must check and adapt the hardware details to the
specific computer using `system_info.json`.

The skill **does not format disks and does not run emerge** during generation.

## Hard rules

- First, `system_info.json` and a validated `gentoo_profile.json` must be ready
  (skills `gentoo-prepare-data` and `gentoo-install-profile`). Do not invent
  hardware facts.
- Do not run generated scripts on the host where generation runs.
  The install runs only from a Gentoo live medium on the target computer
  (or in a test VM).
- Do not skip generator warnings and errors. On error, stop and show the user
  the reason.
- Do not store real passwords, keys or tokens in the profile, bundle or git.
  Change the temporary password `gentoo` from the README after the first login.
- Always warn that `CONFIRM_WIPE=YES` and stage 1 fully erase the selected disk.
- Check the final scripts (`bash -n`), XML and the absence of remaining
  `@@...@@` placeholders before giving them to the user.
- Do not leave T430 paths, names and packages in the generated bundle if the
  target machine is not a T430. Exception: the user explicitly asks to repeat
  the T430 configuration.

## Files

- `scripts/gentoo_generate_install.pl` — bundle generator.
- `scripts/gentoo_profile.pl` — profile validator and builder.
- `scripts/collect_system_info.pl` — hardware facts collector.
- `skills/gentoo-install-profile/SKILL.md` — how to get the profile.
- `assets/T430/` in the repository root — reference panel with dock, fonts,
  wallpapers `vim-cheatsheet.png` / `vim-cheatsheet-ru.png`, `fastfetch.jsonc`
  config and the wallpaper setter script (the generator copies them).

## Step 1. Generate the skeleton

From the project root:

```sh
perl scripts/gentoo_generate_install.pl \
  --profile gentoo_profile.json \
  --system-info system_info.json \
  --out gentoo-install-bundle \
  --username user \
  --force
```

Useful options:

- `--kernel-config FILE` — if manual kernel build (`manual`) is selected, put
  a ready `.config` in `assets/kernel.config`;
- `--wallpaper FILE` — your own wallpaper instead of the built-in English Vim cheat sheet;
- `--password PASS` — temporary password (default `gentoo`);
- `--username NAME` — initial user (default `user`).

The generator supports and checks:

- `boot_mode`: `uefi` or `bios`; boot loader — GRUB;
- `filesystem.root`: `ext4`, `btrfs` (subvolumes `@`, `@home`, `@snapshots`,
  `@var_log`), `xfs`;
- `filesystem.swap`: `zram` (default), `swapfile`, `partition`, `none`;
- `kernel.build`: `binary` (`gentoo-kernel-bin`), `source` (`gentoo-kernel`),
  `manual` (`gentoo-sources` + manual build);
- `desktop.environment`: `xfce` (full minimal set and panel),
  `console` (no graphics), other environments via `meta_packages`;
- OpenRC. For systemd, Wayland compositors, `systemd-boot`/`refind`,
  LUKS and non-standard layouts the generator stops with a clear error —
  adapt the scripts from the T430 reference or extend the generator.

## Step 2. Check the generated bundle

You must run:

```sh
find gentoo-install-bundle -maxdepth 2 -type f | sort
for f in gentoo-install-bundle/scripts/*.sh; do bash -n "$f" || exit 1; done
grep -R '@@' gentoo-install-bundle --exclude='*.png' && echo 'PLACEHOLDERS FOUND'
python3 - <<'PY'
import xml.etree.ElementTree as ET
for f in ('xfce4-panel.xml', 'xfce4-desktop.xml', 'xsettings.xml'):
    ET.parse('gentoo-install-bundle/assets/' + f)
print('XML OK')
PY
```

Expected: no errors, no `@@...@@` placeholders, XML parses.

Check that the scripts do not contain accidental example/foreign machine values:

```sh
grep -RInE 'T430|ThinkPad|NVIDIA|nvidia|/dev/sda|chicagoist' gentoo-install-bundle/scripts || true
```

Every match must have an explanation: for example, `/dev/sda` — if that is
really the target disk from the profile.

## Step 3. Adapt to the specific hardware

The generator gives a working skeleton of "minimal optimized Gentoo". Before
running on a real computer, the LLM agent must check it against
`system_info.json` and `gentoo_profile.json` and make these changes.

### Kernel and drivers

- `binary`: keep `sys-kernel/gentoo-kernel-bin`, do not create
  `assets/kernel.config`.
- `source`: `sys-kernel/gentoo-kernel` — the ebuild builds the kernel and initramfs.
- `manual`: put `assets/kernel.config` via `--kernel-config`. If the needed
  config is absent, take `make defconfig` from the generated script and add
  drivers for the hardware (disk, FS, network, video, input, USB).
- Old NVIDIA (like NVS 5400M / Fermi / Kepler on T430): driver
  `nvidia-drivers-390.157` requires kernel 6.1 and a local `.run`; pin the
  kernel version with a mask and do not update it. For modern NVIDIA install
  current `x11-drivers/nvidia-drivers` and `VIDEO_CARDS="... nvidia"`.
- AMD/Intel: `VIDEO_CARDS` comes from the profile (`amdgpu`, `intel`, `radeon`,
  `nouveau`); add `media-libs/mesa` USE and firmware if needed.
- Wi-Fi/Bluetooth: check `firmware_packages` in the profile and firmware in
  `/lib/firmware`; if missing, add `sys-kernel/linux-firmware` or specific files.
- ThinkPad: the generator sees `ThinkPad` in `system_info.json` itself and adds
  the only ThinkPad-specific package needed for the T430 class,
  `app-laptop/thinkfan`, configures `thinkpad_acpi fan_control=1`, the `thinkfan`
  service and GRUB option `thinkpad_acpi.fan_control=1`. Old
  `tp_smapi`, `tpacpi-bat`, `tpb` are not needed for Ivy Bridge and newer and
  are not installed. For laptops add `mem_sleep_default=deep` to GRUB if
  suspend-to-RAM is needed; adjust the fan config (`/etc/thinkfan.conf`) to
  the sensors of the specific model (`/sys/class/hwmon`).
- Microcode: `sys-firmware/intel-microcode` (license `intel-ucode`, USE
  `initramfs`) or `sys-firmware/amd-ucode`; add the package, license and
  check initramfs generation.
- Firmware packages and extra profile packages are already added in
  stage 2; packages with licenses (for example `intel-ucode`,
  `UbuntuFontLicense-1.0`) must be in `package.license/`.

### Boot, FS and swap

- UEFI: ESP 512 MiB in `/efi`, `GRUB_PLATFORMS="efi-64"`, `grub-install
  --target=x86_64-efi --efi-directory=/efi --removable`.
- BIOS: MBR, `grub-install --target=i386-pc /dev/sdX`.
- ext4/btrfs/xfs and swap `zram`/`swapfile`/`partition`/`none` are already chosen from
  the profile. For btrfs check the `compress=zstd:3` option and subvolumes.
- Hibernation needs disk swap (`swapfile`/`partition`) and
  `resume=`; with `zram` hibernation is off, suspend-to-RAM works.

### Desktop and panel

If `desktop.environment=xfce`, the generated `03-desktop-xfce.sh`
installs the reference minimal XFCE:

- no LightDM: login via `startx` from the console;
- panel `assets/xfce4-panel.xml`: menu, terminal, windows, `systray`
  (`nm-applet`, `blueman-applet`), volume (`pavucontrol`),
  layout (`xfce4-xkb-plugin`), battery, clock and dock;
- `xfce-base/xfdesktop` (`X -wayland -libnotify`), stretched wallpaper
  (`image-style=3`), desktop icons hidden;
- `media-fonts/ubuntu-font-family`, `/etc/fonts/local.conf` and `xsettings.xml`
  (`Ubuntu`, `Ubuntu Mono`);
- wallpapers `vim-cheatsheet.png` (English Vim cheat sheet, default) and
  `vim-cheatsheet-ru.png` (Russian, `gentoo-set-wallpaper ru`), autostart
  `gentoo-set-wallpaper`;
- `app-misc/fastfetch` and `/etc/fastfetch/config.jsonc` (Gentoo logo);
- `net-misc/openssh` on port 44 (`/etc/ssh/sshd_config.d/10-gentoo.conf`,
  `PermitRootLogin no`) and `net-firewall/ufw`: incoming denied, outgoing
  allowed (browser, mail, torrents, messengers, Zoom, etc.), only SSH
  `44/tcp` is open;
- NetworkManager + `nm-applet` (Wi-Fi/Ethernet and connection editor),
  BlueZ + Blueman, PulseAudio with Bluetooth, `pavucontrol`, `alsa-utils`.

If another DE is needed (KDE/GNOME/Sway/Hyprland/Niri/i3), the generator only
installs `meta_packages` from the profile; configure the display manager, sessions,
panel/widgets and autostart manually per the relevant wiki pages.
Wayland needs `USE=wayland`, `elogind`/seatd and video driver checks.

### Network and DNS

- The live environment needs internet and DNS. If DNS in QEMU slirp returns only
  IPv6 or does not resolve distfiles, temporarily add the IPv4 address of
  `distfiles.gentoo.org` to `/etc/hosts` of the live and target systems. This
  is a test workaround, not a permanent setting.
- `nm-applet` works through NetworkManager; `dhcpcd` is not needed in default.
- Wi-Fi: `wpa_supplicant` with USE `dbus`, `iw`, adapter firmware.

### Test in a VM before a real disk

- In QEMU the disk is usually `/dev/vda`/`/dev/vdb`; edit
  `target.target_disk` or the `--out` profile for the test.
- For T430-like scripts, the DMI check allows a VM only with the `--allow-vm` flag.
  In the generated bundle check that the disk is not mounted and that the right
  partition is selected (`/dev/vdb2` with UEFI GPT, `/dev/vdb1` with BIOS/MBR).
- After install check: `findmnt`, `fstab`, `swapon --show`,
  `rc-update show`, `startx`, panel and widgets, `nmcli`, `bluetoothctl`,
  `pactl info`, `fc-list | grep -i Ubuntu`, wallpapers.

## Step 4. Run on the target computer

Copy `gentoo-install-bundle` and stage3 to the Gentoo live system.
Boot in the right mode (UEFI for a UEFI profile), check `lsblk` and run:

```sh
cd gentoo-install-bundle
CONFIRM_WIPE=YES bash scripts/run-install.sh /root/stage3-amd64-openrc-*.tar.xz
```

Expected strings:

- `STAGE1_OK` — partitioning, FS, stage3 and configs are written;
- `XFCE_DESKTOP_OK` — if XFCE is selected;
- `GENTOO_INSTALL_OK` — the chroot stage and GRUB are complete;
- `INSTALL COMPLETE` — you can remove the live medium and reboot.

On error, stop, read the `### ...` step and the `ERROR:` line, fix the cause in
the generated script (and, if the error is general, in the generator or skill)
and run again. Stage 1 erases the disk again.

After login, change the passwords:

```sh
passwd root
passwd user
```

## Generation quality checklist

- [ ] The profile passed `gentoo_profile.pl --validate`.
- [ ] The generator finished without errors; the directory contains `README.md`,
      `profile.json`, `scripts/`, `assets/`.
- [ ] All `scripts/*.sh` passed `bash -n`; XML is valid; no placeholders.
- [ ] Correct `target_disk`, `boot_mode`, `root_fs`, `swap` are set.
- [ ] Video, Wi-Fi/Bluetooth firmware, microcode, power and laptop details of
      the target computer are covered.
- [ ] For XFCE the panel has network, Bluetooth, volume, layout, battery,
      clock; Ubuntu fonts and Vim wallpapers are installed.
- [ ] The user is warned about full disk wipe and the temporary password.
- [ ] A VM test is recommended if there are doubts about drivers/boot.
