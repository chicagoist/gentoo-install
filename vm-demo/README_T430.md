# ThinkPad T430 — минимальный образ Gentoo + XFCE и модернизация / ThinkPad T430 — minimal Gentoo + XFCE image and upgrade

[Русский](#thinkpad-t430--минимальный-образ-gentoo--xfce-и-модернизация) | [English](#thinkpad-t430--minimal-gentoo--xfce-image-and-upgrade)

## Что собрано

- Hostname: `chicagoist`
- Локаль: `ru_RU.UTF-8`
- Клавиатура X11: `us,de,ru`, переключение `grp:rctrl_rshift_toggle`
- Консоль: шрифт `ter-v16n`, keymap `us`
- Ядро: 6.1.196, ручная сборка через `~sys-kernel/gentoo-sources-6.1.196` (версия закреплена, для реального T430)
- NVIDIA: `x11-drivers/nvidia-drivers-390.157` (драйвер не из binhost)
- Binhost: `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`
- Политика пакетов: `@system` собирается из исходников, остальное ставится из binhost
- Прошивки: Intel Wi-Fi 6000 и Bluetooth BCM20702
- Веер: `app-laptop/thinkfan`, `thinkpad_acpi fan_control=1`
- Swap: zram в ОЗУ через `sys-block/zram-init`; swapfile и swap-раздел удалены
- XFCE установлен минимально: Xorg, dbus, elogind, xfce4-session, xfwm4,
  xfce4-panel, xfce4-settings, xfce4-appfinder, xfce4-terminal и Thunar;
  запуск через `startx` под `user` (без LightDM)
- В текущей VM применён zram (swapfile удалён, свободно ~1,7 GiB), CapsLock
  проверен: выключен — LED 0, включён — LED 1
- Процесс установки обновлён: `install_desktop_T430.sh` добавляет
  NetworkManager + nm-applet + wpa_supplicant + iw, BlueZ + Blueman
  (bluetooth-applet, сервис bluetooth), PulseAudio + alsa-utils +
  xfce4-pulseaudio-plugin + pavucontrol (без PipeWire), xfce4-xkb-plugin,
  xfce4-power-manager + upower + xfce4-battery-plugin + xfce4-screensaver,
  polkit + xfce4-polkit + udisks + gvfs, Thunar с udisks и thunar-volman,
  tumbler, elementary-xfce-icon-theme, media-fonts/ubuntu-font-family,
  sudo, chrony, intel-microcode, zram-init; готовая панель XFCE и обои
  `vim-cheatsheet.png` с командами Vim на английском (по умолчанию) и
  `vim-cheatsheet-ru.png` на русском; переключение: `T430-set-wallpaper en|ru`;
  `app-misc/fastfetch` с конфигом `/etc/fastfetch/config.jsonc`;
  `net-misc/openssh` на порту 44 и `net-firewall/ufw` (входящие запрещены,
  исходящие разрешены, открыт только SSH `44/tcp`)
- Реальный T430: GPT UEFI, 512 MiB ESP + root (ext4 или btrfs с подразделами
  @, @home, @snapshots, @var_log), swap только zram; установщик поддерживает
  ext4 и btrfs (`--fs=btrfs`)
- Временный пользователь: `user` (пароль `gentoo`), root-пароль `gentoo`
- `/etc/hostname` и профиль: `chicagoist`; `user` — только имя пользователя

## Новые файлы

- `system_T430_info.json` — данные T430, исходный `system_info.json` не изменён
- `vmdemo-profile_T430.json` — итоговый профиль (swap=zram)
- `vm-demo/scripts/answers_T430.json` — ответы для генерации профиля
- `vm-demo/scripts/configure_T430_chroot.sh` — настройка системы в chroot
- `vm-demo/scripts/apply_T430_live.sh` — применение к существующему виртуальному диску
- `vm-demo/scripts/prepare-interactive_T430.sh` — сборка live-образа `base.qcow2`
- `vm-demo/scripts/run-interactive_T430.sh` — запуск live-VM с целевым диском
- `vm-demo/scripts/install_from_profile_T430.pl` — установка на реальный T430 (UEFI GPT, ext4 или btrfs)
- `vm-demo/scripts/real-install-chroot_T430.sh` — chroot-установка T430
- `vm-demo/scripts/install_desktop_T430.sh` — минимальный XFCE + современные пакеты, zram, sudo, microcode
- `vm-demo/scripts/install_xfce_vm_T430.sh` — установка/модернизация в VM из live-VM
- `vm-demo/GUIDE_XFCE_T430.md` — инструкция: карта диска, ext4/btrfs, zram, установка и проверка
- `vm-demo/scripts/vm_gui_ctl_T430.py` — ввод и снимки окна QEMU через XTEST
- `assets/T430/` — конфиг ядра, прошивки, NVIDIA 390.157, thinkfan, XFCE USE

## Проверенный виртуальный диск

Использован только существующий диск:

`vm-demo/vm/target-console-installed-2026-12-29.qcow2`

Файл `vm-demo/vm/target.qcow2` не изменялся. Внутри образа создан снимок
состояния `working-xfce-2026-12-29` (qemu-img snapshot). Контрольная сумма
SHA256 файла — в `vm-demo/vm/target-console-installed-2026-12-29.qcow2.sha256`
(сумма обновляется после изменений образа).

Карта диска текущей VM (MBR, один раздел ext4): `/dev/vda1`, 7 GiB,
тип 83 Linux, метка `gentoo_root`, UUID `05095ea3-bde2-4ffe-b7b6-dba7abe4244f`.
ESP, `/boot` и swap-раздела нет. Fstab: только `/` (ext4, noatime).
Swap создаётся при загрузке в `/dev/zram0` (zram-init, zstd, 50% RAM).

## Проверка в QEMU

- Загрузка через GRUB, hostname `chicagoist`
- Вход `root/gentoo` и `user/gentoo`, запуск `startx`: рабочий стол XFCE
- Thunar запускается из меню панели, показывает `/home/user`
- CapsLock: выключен — индикатор 0, включён — 1, повторно выключен — 0
- zram: `/dev/zram0` 1,5 GiB, приоритет 100, алгоритм zstd, `swapon --show`
  показывает только `/dev/zram0`; `/swapfile` удалён
- `qemu-img check` — ошибок нет; свободно около 1,7 GiB

## Ограничения

- На реальном T430 скрипты `install_from_profile_T430.pl` и
  `real-install-chroot_T430.sh` ещё не запускались.
- Пакеты модернизации (NetworkManager, PulseAudio, питание, udisks/polkit,
  микро­код и др.) включены в обновлённый процесс установки, но в текущую VM
  ещё не установлены: для полной установки с исходниками нужно больше места.
  Текущая VM: минимальный XFCE, Thunar, zram; установка пакетов — через
  `install_xfce_vm_T430.sh` или переустановку с новым профилем.
- В QEMU нет hwmon `thinkpad`, поэтому служба thinkfan пишет ошибку при старте
  виртуальной машины. На реальном T430 этот hwmon есть.
- Hibernate отключён (swap только в RAM); suspend-to-RAM сохранён.
- Драйвер NVIDIA 390.157 установлен, но в VM не используется (`VIDEO_CARDS=intel`).

---

## ThinkPad T430 — minimal Gentoo + XFCE image and upgrade

### What is built

- Hostname: `chicagoist`
- Locale: `ru_RU.UTF-8`
- X11 keyboard: `us,de,ru`, switch `grp:rctrl_rshift_toggle`
- Console: font `ter-v16n`, keymap `us`
- Kernel: 6.1.196, manual build via `~sys-kernel/gentoo-sources-6.1.196` (pinned version, for a real T430)
- NVIDIA: `x11-drivers/nvidia-drivers-390.157` (driver not from binhost)
- Binhost: `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`
- Package policy: `@system` builds from source, the rest comes from binhost
- Firmware: Intel Wi-Fi 6000 and Bluetooth BCM20702
- Fan: `app-laptop/thinkfan`, `thinkpad_acpi fan_control=1`
- Swap: zram in RAM via `sys-block/zram-init`; swapfile and swap partition removed
- Minimal XFCE: Xorg, dbus, elogind, xfce4-session, xfwm4,
  xfce4-panel, xfce4-settings, xfce4-appfinder, xfce4-terminal and Thunar;
  started via `startx` as `user` (no LightDM)
- In the current VM zram is applied (swapfile removed, ~1.7 GiB free), CapsLock
  checked: off — LED 0, on — LED 1
- Install process updated: `install_desktop_T430.sh` adds
  NetworkManager + nm-applet + wpa_supplicant + iw, BlueZ + Blueman
  (bluetooth-applet, bluetooth service), PulseAudio + alsa-utils +
  xfce4-pulseaudio-plugin + pavucontrol (no PipeWire), xfce4-xkb-plugin,
  xfce4-power-manager + upower + xfce4-battery-plugin + xfce4-screensaver,
  polkit + xfce4-polkit + udisks + gvfs, Thunar with udisks and thunar-volman,
  tumbler, elementary-xfce-icon-theme, media-fonts/ubuntu-font-family,
  sudo, chrony, intel-microcode, zram-init; ready XFCE panel and wallpapers
  `vim-cheatsheet.png` with English Vim commands (default) and
  `vim-cheatsheet-ru.png` in Russian; switch: `T430-set-wallpaper en|ru`;
  `app-misc/fastfetch` with config `/etc/fastfetch/config.jsonc`;
  `net-misc/openssh` on port 44 and `net-firewall/ufw` (incoming denied,
  outgoing allowed, only SSH `44/tcp` open)
- Real T430: UEFI GPT, 512 MiB ESP + root (ext4 or btrfs with subvolumes
  @, @home, @snapshots, @var_log), swap zram only; installer supports
  ext4 and btrfs (`--fs=btrfs`)
- Temporary user: `user` (password `gentoo`), root password `gentoo`
- `/etc/hostname` and profile: `chicagoist`; `user` is only the user name

### New files

- `system_T430_info.json` — T430 data, the source `system_info.json` was not changed
- `vmdemo-profile_T430.json` — final profile (swap=zram)
- `vm-demo/scripts/answers_T430.json` — answers for profile generation
- `vm-demo/scripts/configure_T430_chroot.sh` — system setup in chroot
- `vm-demo/scripts/apply_T430_live.sh` — apply to an existing virtual disk
- `vm-demo/scripts/prepare-interactive_T430.sh` — build live image `base.qcow2`
- `vm-demo/scripts/run-interactive_T430.sh` — start live VM with target disk
- `vm-demo/scripts/install_from_profile_T430.pl` — install on a real T430 (UEFI GPT, ext4 or btrfs)
- `vm-demo/scripts/real-install-chroot_T430.sh` — T430 chroot install
- `vm-demo/scripts/install_desktop_T430.sh` — minimal XFCE + modern packages, zram, sudo, microcode
- `vm-demo/scripts/install_xfce_vm_T430.sh` — install/upgrade in the VM from the live VM
- `vm-demo/GUIDE_XFCE_T430.md` — guide: disk map, ext4/btrfs, zram, install and check
- `vm-demo/scripts/vm_gui_ctl_T430.py` — QEMU window input and screenshots via XTEST
- `assets/T430/` — kernel config, firmware, NVIDIA 390.157, thinkfan, XFCE USE

### Tested virtual disk

Only the existing disk was used:

`vm-demo/vm/target-console-installed-2026-12-29.qcow2`

File `vm-demo/vm/target.qcow2` was not changed. Inside the image a state snapshot
`working-xfce-2026-12-29` was created (qemu-img snapshot). The file SHA256 is in
`vm-demo/vm/target-console-installed-2026-12-29.qcow2.sha256`
(the sum is updated after image changes).

Disk map of the current VM (MBR, one ext4 partition): `/dev/vda1`, 7 GiB,
type 83 Linux, label `gentoo_root`, UUID `05095ea3-bde2-4ffe-b7b6-dba7abe4244f`.
No ESP, no `/boot` and no swap partition. Fstab: only `/` (ext4, noatime).
Swap is created at boot in `/dev/zram0` (zram-init, zstd, 50% RAM).

### Check in QEMU

- Boot via GRUB, hostname `chicagoist`
- Login `root/gentoo` and `user/gentoo`, run `startx`: XFCE desktop
- Thunar starts from the panel menu, shows `/home/user`
- CapsLock: off — LED 0, on — 1, off again — 0
- zram: `/dev/zram0` 1.5 GiB, priority 100, zstd algorithm, `swapon --show`
  shows only `/dev/zram0`; `/swapfile` removed
- `qemu-img check` — no errors; about 1.7 GiB free

### Limits

- On a real T430 the scripts `install_from_profile_T430.pl` and
  `real-install-chroot_T430.sh` have not been run yet.
- Upgrade packages (NetworkManager, PulseAudio, power, udisks/polkit,
  microcode, etc.) are included in the updated install process, but are not
  installed in the current VM yet: a full install with source builds needs more space.
  Current VM: minimal XFCE, Thunar, zram; install packages via
  `install_xfce_vm_T430.sh` or reinstall with the new profile.
- QEMU has no `thinkpad` hwmon, so the thinkfan service logs an error at
  VM start. A real T430 has this hwmon.
- Hibernate is off (swap in RAM only); suspend-to-RAM is kept.
- NVIDIA 390.157 driver is installed but not used in the VM (`VIDEO_CARDS=intel`).

