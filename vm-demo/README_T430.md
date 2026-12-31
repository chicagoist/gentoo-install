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
- Swap: zram в ОЗУ через `sys-block/zram-init` (runlevel `default`); swapfile и swap-раздел удалены
- XFCE установлен минимально: Xorg, dbus, elogind, xfce4-session, xfwm4,
  xfce4-panel, xfce4-settings, xfce4-appfinder, xfce4-terminal и Thunar;
  вход через LightDM (`lightdm-gtk-greeter`), запасной запуск — `startx` под `user`
  (`.xinitrc` запускает D-Bus, ошибка `Failed to register: Timeout was reached` исправлена)
- В текущей VM применён zram (swapfile удалён, свободно ~1,7 GiB), CapsLock
  проверен: выключен — LED 0, включён — LED 1
- Процесс установки обновлён: `install_desktop_T430.sh` добавляет
  LightDM + lightdm-gtk-greeter + linux-firmware,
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
- Live-требования: 8 GiB свободного места на корне live-системы;
  `emerge-webrsync`, затем `sys-fs/btrfs-progs`, `sys-fs/dosfstools`,
  `sys-apps/util-linux`. Если DNS не работает, остановите `dhcpcd` и задайте
  `nameserver 10.0.2.3` и `nameserver 1.1.1.1` в `/etc/resolv.conf`.
- Лицензия `sys-kernel/linux-firmware`: `linux-fw-redistributable`
  (`package.license/T430_linux_firmware`)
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

Полная установка T430 выполнена на новый btrfs-диск:

`vm-demo/vm/t430-btrfs-2026-12-30.qcow2` (20 GiB)

Карта диска (GPT UEFI): 512 MiB ESP + корень btrfs с подразделами `@`,
`@home`, `@snapshots`, `@var_log`; swap только zram (`zram-init`, zstd,
50% RAM). Установка прошла скриптами `install_from_profile_T430.pl`
(`--fs=btrfs`), `real-install-chroot_T430.sh` и `install_desktop_T430.sh`.
Прежний диск `vm-demo/vm/target-console-installed-2026-12-29.qcow2`
(минимальный XFCE, MBR/ext4) не изменялся; его SHA256 — в `.sha256`.

## Проверка в QEMU

- Загрузка через UEFI (OVMF): GRUB, ядро `6.1.196-gentoo-r1`,
  `/boot/initramfs-6.1.196-gentoo-r1.img` (19 MiB) и `intel-uc.img` (29 MiB)
- LightDM-greeter: пользователь `user`, русская локаль, кнопка «Войти»;
  пароль `gentoo` совпадает с `/etc/shadow`
- Вход `user/gentoo`: рабочий стол XFCE — панель (меню «Приложения»,
  терминал, сеть, Bluetooth, громкость, раскладка, батарея, часы), док,
  обои Vim; диалога ошибки `xfce4-settings` и строки
  `xfce4-session: Failed to register: Timeout was reached` нет
  (скриншот `vm-demo/vm/t430-xfce3.png`)
- Логи установки: `T430_DESKTOP_INSTALL_OK`, `T430_CONFIGURE_OK`,
  `T430_REAL_INSTALL_OK`, `RESUME_ALL_OK`; 285 пакетов desktop
  (22 из исходников, 255 из binhost), 56 пакетов helpers
- `qemu-img check` — ошибок нет; занято около 6,8 GiB

## Исправленные ошибки установки

- Переехавшие пакеты Portage: gdb и strace — теперь в категории
  `dev-debug`, cmake — в `dev-build`, lsof — в `sys-process`; добавлена
  проверка атомов `check_atoms` и валидатор
  `tools/gentoo-install-skills/scripts/check-package-atoms.pl`.
- `sys-apps/dbus` без USE `X`: не было `/etc/X11/xinit/xinitrc.d/80-dbus`,
  ломалась сессионная шина D-Bus и настройки XFCE. Добавлено `dbus X`.
- LightDM: в Gentoo нет `lightdm-session`, добавлена строка
  `session-wrapper=/etc/lightdm/Xsession` в `/etc/lightdm/lightdm.conf`.
- `/etc/T430-release`: пустое `kernel=` заменяется версией из
  `/boot/vmlinuz-*`.
- `real-install-chroot_T430.sh` сам пишет лицензию
  `package.license/T430_linux_firmware`.

## Рекомендации после установки

- `dracut`: предупреждение `i18n_vars not set!` снято файлом
  `/etc/dracut.conf.d/10-T430-i18n.conf`.
- `llvm-runtimes/libclc`: Portage сам ставит совместимый `libclc-22`
  (в проверенной установке — `22.1.8`).
- `wpa_supplicant`: `TKIP support disabled` — так задумано; для старого роутера
  добавьте `net-wireless/wpa_supplicant tkip` в `package.use/T430_xfce`.
- Журнал: `app-admin/sysklogd` в `default` (`/var/log/messages`).
- Новости Portage: `eselect news read`; обновление конфигов: `dispatch-conf`.
- Очистка диска: `eclean-dist --deep` (`app-portage/gentoolkit`).
- SSH-ключ: `ssh-keygen -t ed25519`, `ssh-copy-id -p 44 user@<IP-T430>`;
  каталог `/home/user/.ssh` (`0700`) создаёт скрипт.
- Снимки btrfs: `btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`.
- LightDM с NVIDIA: `logind-check-graphical=false`.
- Ядро `6.1.196` не обновлять: ветка 6.1 устарела (EOL), но закреплена
  для T430 ради NVIDIA 390.157.
- Предупреждения ACPI/`floppy` в QEMU — артефакты виртуальной машины.
- Звук: PulseAudio; PipeWire — только вручную для Bluetooth-наушников.

## Ограничения

- На реальном T430 полные скрипты ещё не запускались (проверено в QEMU
  с btrfs и UEFI).
- В QEMU нет hwmon `thinkpad`, поэтому служба thinkfan пишет ошибку при старте
  виртуальной машины. На реальном T430 этот hwmon есть.
- Hibernate отключён (swap только в RAM); suspend-to-RAM сохранён.
- Драйвер NVIDIA 390.157 установлен, но в VM не используется (`VIDEO_CARDS=intel`).
- Звук — PulseAudio, без PipeWire. Если Bluetooth-наушники работают только
  с PipeWire (как на реальном T430), замените стек вручную:
  `pipewire`, `wireplumber`, `pipewire-pulse` вместо `pulseaudio-daemon`.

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
- Swap: zram in RAM via `sys-block/zram-init` (runlevel `default`); swapfile and swap partition removed
- Minimal XFCE: Xorg, dbus, elogind, xfce4-session, xfwm4,
  xfce4-panel, xfce4-settings, xfce4-appfinder, xfce4-terminal and Thunar;
  login via LightDM (`lightdm-gtk-greeter`), fallback `startx` as `user`
  (`.xinitrc` starts D-Bus, fixes `Failed to register: Timeout was reached`)
- In the current VM zram is applied (swapfile removed, ~1.7 GiB free), CapsLock
  checked: off — LED 0, on — LED 1
- Install process updated: `install_desktop_T430.sh` adds
  LightDM + lightdm-gtk-greeter + linux-firmware,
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
- Live requirements: 8 GiB free on the live root; run `emerge-webrsync`, then
  install `sys-fs/btrfs-progs`, `sys-fs/dosfstools`, `sys-apps/util-linux`.
  If DNS does not work, stop `dhcpcd` and set `nameserver 10.0.2.3` and
  `nameserver 1.1.1.1` in `/etc/resolv.conf`.
- License for `sys-kernel/linux-firmware`: `linux-fw-redistributable`
  (`package.license/T430_linux_firmware`)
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

The full T430 install was done on the new btrfs disk:

`vm-demo/vm/t430-btrfs-2026-12-30.qcow2` (20 GiB)

Disk map (GPT UEFI): 512 MiB ESP + btrfs root with `@`, `@home`,
`@snapshots`, `@var_log` subvolumes; swap is zram only (`zram-init`, zstd,
50% RAM). The install ran `install_from_profile_T430.pl` (`--fs=btrfs`),
`real-install-chroot_T430.sh` and `install_desktop_T430.sh`.
The old disk `vm-demo/vm/target-console-installed-2026-12-29.qcow2`
(minimal XFCE, MBR/ext4) was not changed; its SHA256 is in `.sha256`.

### Check in QEMU

- Boot via UEFI (OVMF): GRUB, kernel `6.1.196-gentoo-r1`,
  `/boot/initramfs-6.1.196-gentoo-r1.img` (19 MiB) and `intel-uc.img` (29 MiB)
- LightDM greeter: `user`, Russian locale, "Log In" button; password `gentoo`
  matches `/etc/shadow`
- Login `user/gentoo`: XFCE desktop — panel (Applications menu, terminal,
  network, Bluetooth, volume, layout, battery, clock), dock, Vim wallpaper;
  no `xfce4-settings` error dialog and no
  `xfce4-session: Failed to register: Timeout was reached` line
  (screenshot `vm-demo/vm/t430-xfce3.png`)
- Install logs: `T430_DESKTOP_INSTALL_OK`, `T430_CONFIGURE_OK`,
  `T430_REAL_INSTALL_OK`, `RESUME_ALL_OK`; 285 desktop packages
  (22 from source, 255 from binhost), 56 helper packages
- `qemu-img check` — no errors; about 6.8 GiB used

### Fixed install errors

- Moved Portage packages: gdb and strace are now in category
  `dev-debug`, cmake — in `dev-build`, lsof — in `sys-process`; added atom
  checks `check_atoms` and the validator
  `tools/gentoo-install-skills/scripts/check-package-atoms.pl`.
- `sys-apps/dbus` without USE `X`: `/etc/X11/xinit/xinitrc.d/80-dbus` was
  missing, the D-Bus session bus and XFCE settings failed. Added `dbus X`.
- LightDM: Gentoo has no `lightdm-session`; added
  `session-wrapper=/etc/lightdm/Xsession` to `/etc/lightdm/lightdm.conf`.
- `/etc/T430-release`: empty `kernel=` now falls back to the version from
  `/boot/vmlinuz-*`.
- `real-install-chroot_T430.sh` writes `package.license/T430_linux_firmware`
  itself.

### Recommendations after install

- `dracut`: the `i18n_vars not set!` warning is fixed by
  `/etc/dracut.conf.d/10-T430-i18n.conf`.
- `llvm-runtimes/libclc`: Portage installs a compatible `libclc-22` itself
  (the tested install got `22.1.8`).
- `wpa_supplicant`: `TKIP support disabled` is intentional; for an old router
  add `net-wireless/wpa_supplicant tkip` to `package.use/T430_xfce`.
- Logging: `app-admin/sysklogd` in `default` (`/var/log/messages`).
- Portage news: `eselect news read`; config updates: `dispatch-conf`.
- Disk cleanup: `eclean-dist --deep` (`app-portage/gentoolkit`).
- SSH key: `ssh-keygen -t ed25519`, `ssh-copy-id -p 44 user@<T430-IP>`;
  the script creates `/home/user/.ssh` (`0700`).
- btrfs snapshots: `btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`.
- LightDM with NVIDIA: `logind-check-graphical=false`.
- Do not update kernel `6.1.196`: branch 6.1 is old (EOL), but it is pinned
  for T430 because of NVIDIA 390.157.
- ACPI/`floppy` warnings in QEMU are virtual machine artifacts.
- Sound: PulseAudio; PipeWire only manually for Bluetooth headphones.

### Limits

- The full scripts have not been run on a real T430 yet (tested in QEMU
  with btrfs and UEFI).
- QEMU has no `thinkpad` hwmon, so the thinkfan service logs an error at
  VM start. A real T430 has this hwmon.
- Hibernate is off (swap in RAM only); suspend-to-RAM is kept.
- NVIDIA 390.157 driver is installed but not used in the VM (`VIDEO_CARDS=intel`).
- Sound is PulseAudio, no PipeWire. If Bluetooth headphones work only with
  PipeWire (as on the real T430), replace the stack manually:
  `pipewire`, `wireplumber`, `pipewire-pulse` instead of `pulseaudio-daemon`.

