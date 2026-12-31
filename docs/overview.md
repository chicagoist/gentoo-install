# Обзор: три сценария установки / Overview: three install scenarios

[Русский](#обзор-три-сценария-установки) | [English](#overview-three-install-scenarios)

## Коротко

| Сценарий | Где запускается | Диск | Загрузка | Итог |
|---|---|---|---|---|
| VM QEMU | Linux-хост с KVM | `/dev/vda` live, `/dev/vdb` цель | BIOS GRUB | Консольный базис, затем минимальный XFCE и zram |
| ThinkPad T430 | Live-система Gentoo на самом T430 | `/dev/sda` (или `/dev/nvme0n1`) | UEFI GPT | Gentoo + XFCE + NVIDIA 390.157 + microcode |
| Другой компьютер | Live-система Gentoo | `/dev/sdX` или `/dev/nvme0n1` | UEFI или BIOS | Система по вашим параметрам |

Во всех сценариях диск установки полностью стирается. Проверьте имя диска
до запуска.

## Общие настройки T430 и VM T430

- Hostname: `chicagoist`.
- Локаль: `ru_RU.UTF-8`, язык интерфейса `ru`.
- Часовой пояс: `Europe/Berlin`.
- Клавиатура X11: `us,de,ru`, переключение `grp:rctrl_rshift_toggle`.
- Консоль: раскладка `us`, шрифт `ter-v16n`.
- Init: OpenRC.
- Пользователь: `user`, временный пароль `gentoo`.
- Root: временный пароль `gentoo`.
- Swap: zram в ОЗУ, без swapfile и swap-раздела.
- Сеть: NetworkManager, `nm-applet` (меню Wi-Fi/Ethernet, редактор подключений),
  `wpa_supplicant` с `dbus`, `iw`.
- Bluetooth: BlueZ + Blueman, значок `blueman-applet` в системном трее,
  сервис `bluetooth`; Bluetooth-аудио через PulseAudio.
- Звук: только PulseAudio. PipeWire не устанавливается, чтобы не было двух
  звуковых стеков. `pavucontrol`, `xfce4-pulseaudio-plugin`, `alsa-utils`.
- Шрифты: Ubuntu и Ubuntu Mono (`media-fonts/ubuntu-font-family`), предпочтение
  задано через `/etc/fonts/local.conf` и `xsettings.xml`.
- XFCE минимальный: сессия, оконный менеджер, панель, настройки, appfinder,
  терминал, Thunar; вход через LightDM (`lightdm-gtk-greeter`, в конфиге
  `session-wrapper=/etc/lightdm/Xsession`), запасной
  вход — `startx`. `sys-apps/dbus` собирается с USE `X` (сессионная шина,
  `/etc/X11/xinit/xinitrc.d/80-dbus`). Готовая панель содержит
  меню, терминал, окна, трей (`nm-applet`, `blueman-applet`), громкость,
  раскладку `us,de,ru`, батарею и часы.
- Обои: `assets/T430/vim-cheatsheet.png` — список команд Vim на английском
  (по умолчанию); русская версия — `assets/T430/vim-cheatsheet-ru.png`,
  переключение: `T430-set-wallpaper en|ru`.
- `app-misc/fastfetch` с конфигом `/etc/fastfetch/config.jsonc`
  (`assets/T430/fastfetch.jsonc`, логотип Gentoo).
- Базовые утилиты разработки: `dev-vcs/git`, `app-editors/vim`,
  `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`,
  `sys-process/lsof`.
- SSH: `net-misc/openssh`, порт 44, `PermitRootLogin no`, пароль для `user`.
- Firewall: `net-firewall/ufw`: входящие запрещены, исходящие разрешены
  (браузер, почта, торренты, мессенджеры, Zoom, etc.), открыт только SSH 44/tcp.

Скриншот установленной системы: [`images/t430-xfce-fastfetch.png`](images/t430-xfce-fastfetch.png).
- Питание: `xfce4-power-manager`, upower, `xfce4-battery-plugin`,
  `xfce4-screensaver`; suspend-to-RAM `deep`, hibernate отключён.
- USB: polkit, `xfce4-polkit`, udisks, gvfs, `thunar-volman`, tumbler.
- Sync времени: chrony (`chronyd`).
- Микрокод Intel: `sys-firmware/intel-microcode` с USE `initramfs` и
  лицензией `intel-ucode`, файл `/boot/intel-uc.img`.
- Журнал: `app-admin/sysklogd` в `default`, файл `/var/log/messages`.
- Обслуживание: `eselect news read`, `dispatch-conf`, `eclean-dist --deep`
  (`app-portage/gentoolkit`), SSH-ключи в `/home/user/.ssh`, снимки btrfs
  в `/.snapshots`.

## Чем отличается ThinkPad T430

- Ядро `sys-kernel/gentoo-sources-6.1.196` собирается вручную с конфигом
  `assets/T430/kernel.config`. Версия закреплена: не обновляйте её. Ветка 6.1
  уже устарела (EOL), но это нужно для NVIDIA 390.157.
- Прошивки Intel Wi-Fi 6000 и Bluetooth BCM20702 встраиваются в ядро.
- NVIDIA NVS 5400M: пакет `x11-drivers/nvidia-drivers-390.157` из локального
  файла `.run`; Intel HD 4000 остаётся основным видеоадаптером.
- `app-laptop/thinkfan` и `thinkpad_acpi fan_control=1`.
- Загрузчик GRUB UEFI, 512 MiB ESP в `/efi`, корень ext4 или btrfs.
- Поддерживается специальная разбивка btrfs:
  `@`, `@home`, `@snapshots`, `@var_log`.

## Чем отличается VM QEMU

- В демо-стенде два диска: `/dev/vda` — live-образ Gentoo, `/dev/vdb` —
  целевой диск.
- Базовый демо-установщик создаёт MBR, один раздел ext4 и ставит консольную
  систему с GRUB BIOS.
- Затем `install_xfce_vm_T430.sh` добавляет минимальный XFCE, NetworkManager,
  PulseAudio, питание, udisks/polkit, sudo, microcode и zram.
- В QEMU нет датчика `thinkpad` для thinkfan, нет NVIDIA GPU; `thinkfan`
  может писать ошибку при старте VM — это нормально.
- Текущая карта диска VM: MBR, `/dev/vda1` ext4, без ESP и без swap-раздела.
  Подробности — в [disk-layout.md](disk-layout.md).

## Чем отличается другой компьютер

Скрипты T430 нельзя запускать на произвольном компьютере: они проверяют
модель T430 и рассчитаны на его железо. Для другого компьютера используйте
инструкцию [install-other-pc.md](install-other-pc.md): она основана на
официальном Gentoo Handbook, а профиль и полезные настройки можно взять из
этого репозитория.

## Требования

### Хост для VM

```sh
command -v qemu-system-x86_64 qemu-img fakeroot mke2fs perl sha256sum tar xz
ls -l /dev/kvm
```

Также нужны ядро и модули хоста для live-образа. В скриптах указаны
`/boot/vmlinuz-6.1.0-16-amd64`, `/boot/initrd.img-6.1.0-16-amd64` и
`/lib/modules/6.1.0-16-amd64`. Если у вас другое ядро, поправьте пути в
`vm-demo/scripts/run-interactive.sh`, `run-interactive_T430.sh` и
`prepare-rootfs.sh`.

### Live-система для реального T430

- Gentoo live amd64 (OpenRC), загруженная в режиме UEFI.
- Интернет и DNS.
- `perl`, `tar`, `xz`, `curl` или `wget`.
- `sys-fs/dosfstools` для FAT32 ESP.
- `sys-fs/btrfs-progs` — только для варианта btrfs.
- `sys-apps/util-linux` (`lsblk`, `blkid`, `partx`, `blockdev`).
- Если дерева Portage нет: `emerge-webrsync`, затем установить эти пакеты.
  Для `emerge-webrsync` нужно не меньше 8 GiB свободного места на корне live-системы.
- Если DNS не работает, остановите `dhcpcd` и задайте в `/etc/resolv.conf`
  `nameserver 10.0.2.3` и `nameserver 1.1.1.1`.
- Свободное место на целевом корне: 4–5 GiB (часть пакетов собирается из
  исходников). Для комфортной сборки лучше 10 GiB и больше.

### Свободное место на хосте

Около 12 GiB на время сборки VM: `rootfs` (~2,4 GiB), временный raw 6–8 GiB,
`base.qcow2` (~2 GiB), `target.qcow2` (7 GiB, растёт по мере заполнения),
архивы и кеш.

## Ограничения

- Hibernate и resume отключены: swap только в RAM.
- Полный набор пакетов T430 в текущей VM не установлен: для сборки
  26 исходных пакетов (gtk4, NetworkManager, gvfs и другие) нужно больше
  свободного места.
- `install_from_profile_T430.pl` и `real-install-chroot_T430.sh` проверены
  синтаксически, но не запускались на реальном T430.
- В QEMU `thinkfan` не находит hwmon `thinkpad`; на реальном T430 он есть.
- Пароли по умолчанию временные.

## Что читать дальше

1. [install-vm.md](install-vm.md) — если нет реального T430 или нужно
   проверить процесс безопасно.
2. [install-t430.md](install-t430.md) — для реального ThinkPad T430.
3. [install-other-pc.md](install-other-pc.md) — для другого компьютера.
4. [verification.md](verification.md) — чек-лист после первого входа.

---

## Overview: three install scenarios

### In short

| Scenario | Where it runs | Disk | Boot | Result |
|---|---|---|---|---|
| QEMU VM | Linux host with KVM | `/dev/vda` live, `/dev/vdb` target | BIOS GRUB | Console base, then minimal XFCE and zram |
| ThinkPad T430 | Gentoo live system on the T430 itself | `/dev/sda` (or `/dev/nvme0n1`) | UEFI GPT | Gentoo + XFCE + NVIDIA 390.157 + microcode |
| Another computer | Gentoo live system | `/dev/sdX` or `/dev/nvme0n1` | UEFI or BIOS | System with your settings |

In every scenario the install disk is fully erased. Check the disk name
before you start.

### Shared T430 and VM T430 settings

- Hostname: `chicagoist`.
- Locale: `ru_RU.UTF-8`, interface language `ru`.
- Time zone: `Europe/Berlin`.
- X11 keyboard: `us,de,ru`, switch with `grp:rctrl_rshift_toggle`.
- Console: keymap `us`, font `ter-v16n`.
- Init: OpenRC.
- User: `user`, temporary password `gentoo`.
- Root: temporary password `gentoo`.
- Swap: zram in RAM, no swapfile and no swap partition.
- Network: NetworkManager, `nm-applet` (Wi-Fi/Ethernet menu, connection editor),
  `wpa_supplicant` with `dbus`, `iw`.
- Bluetooth: BlueZ + Blueman, `blueman-applet` icon in the tray,
  `bluetooth` service; Bluetooth audio through PulseAudio.
- Sound: PulseAudio only. PipeWire is not installed to avoid two audio stacks.
  `pavucontrol`, `xfce4-pulseaudio-plugin`, `alsa-utils`.
- Fonts: Ubuntu and Ubuntu Mono (`media-fonts/ubuntu-font-family`), preference
  set via `/etc/fonts/local.conf` and `xsettings.xml`.
- Minimal XFCE: session, window manager, panel, settings, appfinder,
  terminal, Thunar; login via LightDM (`lightdm-gtk-greeter`, config has
  `session-wrapper=/etc/lightdm/Xsession`), fallback
  `startx`. `sys-apps/dbus` is built with USE `X` (session bus,
  `/etc/X11/xinit/xinitrc.d/80-dbus`). The ready panel has
  menu, terminal, windows, tray (`nm-applet`, `blueman-applet`), volume,
  layout `us,de,ru`, battery and clock.
- Wallpaper: `assets/T430/vim-cheatsheet.png` — English Vim commands
  (default); Russian version — `assets/T430/vim-cheatsheet-ru.png`,
  switch with `T430-set-wallpaper en|ru`.
- `app-misc/fastfetch` with config `/etc/fastfetch/config.jsonc`
  (`assets/T430/fastfetch.jsonc`, Gentoo logo).
- Base development tools: `dev-vcs/git`, `app-editors/vim`,
  `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`,
  `sys-process/lsof`.
- SSH: `net-misc/openssh`, port 44, `PermitRootLogin no`, password for `user`.
- Firewall: `net-firewall/ufw`: incoming denied, outgoing allowed
  (browser, mail, torrents, messengers, Zoom, etc.), only SSH 44/tcp is open.

Installed system screenshot: [`images/t430-xfce-fastfetch.png`](images/t430-xfce-fastfetch.png).
- Power: `xfce4-power-manager`, upower, `xfce4-battery-plugin`,
  `xfce4-screensaver`; suspend-to-RAM `deep`, hibernate off.
- USB: polkit, `xfce4-polkit`, udisks, gvfs, `thunar-volman`, tumbler.
- Time sync: chrony (`chronyd`).
- Intel microcode: `sys-firmware/intel-microcode` with USE `initramfs` and
  license `intel-ucode`, file `/boot/intel-uc.img`.
- Logging: `app-admin/sysklogd` in `default`, file `/var/log/messages`.
- Maintenance: `eselect news read`, `dispatch-conf`, `eclean-dist --deep`
  (`app-portage/gentoolkit`), SSH keys in `/home/user/.ssh`, btrfs snapshots
  in `/.snapshots`.

### What is different on the ThinkPad T430

- Kernel `sys-kernel/gentoo-sources-6.1.196` is built manually with config
  `assets/T430/kernel.config`. The version is pinned: do not update it.
  Branch 6.1 is already old (EOL), but this is needed for NVIDIA 390.157.
- Intel Wi-Fi 6000 and Bluetooth BCM20702 firmware are built into the kernel.
- NVIDIA NVS 5400M: package `x11-drivers/nvidia-drivers-390.157` from a local
  `.run` file; Intel HD 4000 stays the main video adapter.
- `app-laptop/thinkfan` and `thinkpad_acpi fan_control=1`.
- GRUB UEFI boot loader, 512 MiB ESP in `/efi`, ext4 or btrfs root.
- Special btrfs layout is supported:
  `@`, `@home`, `@snapshots`, `@var_log`.

### What is different in the QEMU VM

- The demo stand has two disks: `/dev/vda` — Gentoo live image, `/dev/vdb` —
  target disk.
- The base demo installer creates MBR, one ext4 partition and a console
  system with GRUB BIOS.
- Then `install_xfce_vm_T430.sh` adds minimal XFCE, NetworkManager,
  PulseAudio, power, udisks/polkit, sudo, microcode and zram.
- QEMU has no `thinkpad` sensor for thinkfan and no NVIDIA GPU; `thinkfan`
  may log an error at VM start — this is normal.
- Current VM disk map: MBR, `/dev/vda1` ext4, no ESP and no swap partition.
  Details in [disk-layout.md](disk-layout.md).

### What is different on another computer

Do not run the T430 scripts on an arbitrary computer: they check the
T430 model and depend on its hardware. For another computer use
[install-other-pc.md](install-other-pc.md): it is based on the official
Gentoo Handbook, and you can take the profile and useful settings from
this repository.

### Requirements

#### Host for the VM

```sh
command -v qemu-system-x86_64 qemu-img fakeroot mke2fs perl sha256sum tar xz
ls -l /dev/kvm
```

You also need host kernel and modules for the live image. The scripts use
`/boot/vmlinuz-6.1.0-16-amd64`, `/boot/initrd.img-6.1.0-16-amd64` and
`/lib/modules/6.1.0-16-amd64`. If you have another kernel, change the paths in
`vm-demo/scripts/run-interactive.sh`, `run-interactive_T430.sh` and
`prepare-rootfs.sh`.

#### Live system for a real T430

- Gentoo live amd64 (OpenRC), booted in UEFI mode.
- Internet and DNS.
- `perl`, `tar`, `xz`, `curl` or `wget`.
- `sys-fs/dosfstools` for the FAT32 ESP.
- `sys-fs/btrfs-progs` — only for the btrfs variant.
- `sys-apps/util-linux` (`lsblk`, `blkid`, `partx`, `blockdev`).
- If there is no Portage tree: run `emerge-webrsync`, then install these
  packages. `emerge-webrsync` needs at least 8 GiB free on the live root.
- If DNS does not work, stop `dhcpcd` and set `nameserver 10.0.2.3` and
  `nameserver 1.1.1.1` in `/etc/resolv.conf`.
- Free space on the target root: 4–5 GiB (some packages build from source).
  For comfortable builds use 10 GiB or more.

#### Free space on the host

About 12 GiB while building the VM: `rootfs` (~2.4 GiB), temporary raw 6–8 GiB,
`base.qcow2` (~2 GiB), `target.qcow2` (7 GiB, grows with use),
archives and cache.

### Limits

- Hibernate and resume are off: swap in RAM only.
- The full T430 package set is not installed in the current VM: building
  26 source packages (gtk4, NetworkManager, gvfs and others) needs more
  free space.
- `install_from_profile_T430.pl` and `real-install-chroot_T430.sh` passed
  syntax checks but were not run on a real T430.
- In QEMU `thinkfan` finds no `thinkpad` hwmon; on a real T430 it exists.
- Default passwords are temporary.

### What to read next

1. [install-vm.md](install-vm.md) — if you have no real T430 or want to test
   the process safely.
2. [install-t430.md](install-t430.md) — for a real ThinkPad T430.
3. [install-other-pc.md](install-other-pc.md) — for another computer.
4. [verification.md](verification.md) — checklist after the first login.
