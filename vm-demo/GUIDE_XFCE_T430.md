# ThinkPad T430: минимальный образ Gentoo + XFCE и модернизация (29.12.2026) / ThinkPad T430: minimal Gentoo + XFCE image and upgrade (29.12.2026)

[Русский](#thinkpad-t430-минимальный-образ-gentoo--xfce-и-модернизация-29122026) | [English](#thinkpad-t430-minimal-gentoo--xfce-image-and-upgrade-29122026)

## Инструкция для актуального процесса установки T430

Старые варианты с полным набором XFCE, Firefox, LibreOffice, swapfile и
отдельным swap-разделом удалены как не нужные и конфликтующие. Вход в XFCE
теперь идёт через LightDM. Всё выполняется от root (`su -`, пароль `gentoo`).

## 1. Что входит в установку

Базовый образ: OpenRC, русская локаль `ru_RU.UTF-8`, TZ `Europe/Berlin`,
hostname `chicagoist`, консольный шрифт `ter-v16n`, ядро 6.1 (ручная сборка),
NVIDIA 390.157 (локальный `.run`), прошивки Intel Wi-Fi 6000 и Bluetooth
BCM20702, thinkfan, X11-раскладка `us,de,ru` (`grp:rctrl_rshift_toggle`),
пользователь `user`.

Минимальный XFCE и полезные пакеты (ставит `install_desktop_T430.sh`):
- Xorg: `xorg-server`, `xinit`, `xauth`, `xf86-input-libinput`, `dbus` (с USE `X`,
  `/etc/X11/xinit/xinitrc.d/80-dbus`), `elogind`;
- вход: `x11-misc/lightdm` + `x11-misc/lightdm-gtk-greeter`, сервис
  `display-manager` в `default`, сеанс XFCE; в `/etc/lightdm/lightdm.conf`
  заданы `user-session=xfce` и `session-wrapper=/etc/lightdm/Xsession`
  (в Gentoo нет `lightdm-session`); `startx` остаётся запасным
  входом (`.xinitrc` запускает `dbus-launch --exit-with-session startxfce4`);
- XFCE: `xfce4-session`, `xfwm4`, `xfce4-panel`, `xfce4-settings`,
  `xfce4-appfinder`, `xfce4-terminal`, `thunar` (с `udisks`, без корзины/exif/
  libnotify/pcre), `thunar-volman`, `tumbler`, `elementary-xfce-icon-theme`;
- сеть: `networkmanager`, `nm-applet` (значок Wi-Fi/Ethernet и редактор подключений), `wpa_supplicant` (`dbus`), `iw`;
- Bluetooth: `bluez`, `blueman` (`blueman-applet` в трее), сервис `bluetooth`;
- права/USB: `polkit`, `xfce4-polkit`, `udisks`, `gvfs` (`udisks`,`udev`,
  без gcr/keyring/GNOME online accounts), `sudo` (`%wheel`);
- звук: только PulseAudio (`pulseaudio-daemon` с `bluetooth`, `alsa-utils`,
  `xfce4-pulseaudio-plugin`, `pavucontrol`); PipeWire не ставится, чтобы не было двух стеков;
- шрифты: `media-fonts/ubuntu-font-family` (Ubuntu и Ubuntu Mono для интерфейса и терминала);
- панель XFCE: готовая (`assets/T430/xfce4-panel.xml`) — меню, терминал, окна,
  трей (сеть и Bluetooth), громкость, раскладка `xfce4-xkb-plugin`, батарея, часы;
- обои: `assets/T430/vim-cheatsheet.png` — список команд Vim на английском
  (по умолчанию), `assets/T430/vim-cheatsheet-ru.png` — русская версия;
  устанавливаются на все мониторы через `T430-set-wallpaper` (`en` или `ru`);
- `app-misc/fastfetch` с конфигом `/etc/fastfetch/config.jsonc`
  (`assets/T430/fastfetch.jsonc`) — красивая сводка о системе в терминале;
- SSH: `net-misc/openssh`, порт 44 (`sshd_config.d/10-T430.conf`),
  `PermitRootLogin no`, `PasswordAuthentication yes`;
- firewall: `net-firewall/ufw` — входящие запрещены, исходящие разрешены
  (браузер, почта, торренты, мессенджеры, Zoom, etc.), открыт только SSH `44/tcp`;
  проверить: `sudo ufw status verbose`, `ssh -p 44 user@localhost`;

Скриншот готового рабочего стола: [`../docs/images/t430-xfce-fastfetch.png`](../docs/images/t430-xfce-fastfetch.png).
- питание/блокировка: `xfce4-power-manager`, `upower`,
  `xfce4-battery-plugin`, `xfce4-screensaver`;
- прошивки: `sys-kernel/linux-firmware` (общий набор Wi-Fi, Bluetooth и GPU);
- сервисы: `chrony`, `intel-microcode` (лицензия `intel-ucode`, `initramfs`),
  `bluetooth`, `zram-init` в runlevel `default` (swap в ОЗУ вместо
  swapfile/swap-раздела), `display-manager` в `default`.

Удалено/отключено: `/swapfile`, `swap` в fstab и runlevel, отдельный swap-раздел,
hibernate/resume, сервис `dhcpcd` в default (сеть теперь у NetworkManager),
`sys-kernel/gentoo-kernel-bin` из world, старый `make.conf.T430_xfce`,
полный `xfce4-meta`, Firefox/LibreOffice, дублирующий PipeWire,
`ModemManager`/PPP/Bluetooth в NetworkManager.

Файл USE-флагов: `/etc/portage/package.use/T430_xfce` (копия —
`assets/T430/T430_xfce.use`). Лицензия: `package.license/T430_intel_microcode`.

## 2. Карта разбивки диска сейчас (VM, ext4)

Текущий виртуальный диск `vm-demo/vm/target-console-installed-2026-12-29.qcow2`
(7 GiB): таблица MBR (dos), загрузка через BIOS GRUB, один раздел ext4.

```
Диск /dev/vda (в live-VM /dev/vdb): 7 GiB, 14680064 сектора по 512 байт
Тип таблицы: dos (MBR)
Раздел 1: /dev/vda1, начало 2048, конец 14680063, 7G, тип 83 Linux
ext4, метка gentoo_root, UUID 05095ea3-bde2-4ffe-b7b6-dba7abe4244f
Точка монтирования: /
```

Отдельного ESP, `/boot` и swap-раздела нет. После перехода на zram fstab
содержит только корень; swapfile удалён, свободно около 1,7 GiB из 6,8 GiB.
Проверка:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,UUID,MOUNTPOINTS
fdisk -l /dev/vda
cat /etc/fstab
swapon --show
zramctl
```

### Вариант для реального T430 с UEFI GPT и ext4 (по умолчанию)

```
GPT:
  /dev/sda1  512 MiB  FAT32 ESP  (/efi), флаг ef00
  /dev/sda2  остаток  ext4       (/), метка T430-root
swap: zram в ОЗУ (отдельного раздела нет)
```

`/etc/fstab`: `UUID=... / ext4 defaults,noatime 0 1` и
`UUID=... /efi vfat defaults,noatime 0 2`. Загрузчик — GRUB UEFI
(`GRUB_PLATFORMS="efi-64"`), `mem_sleep_default=deep` (suspend-to-RAM).
Hibernate не используется, потому что swap только в RAM.

### Специальный вариант для выбора ФС btrfs

GPT, без separate `/boot` и без swap-раздела (swap — zram):

```
  /dev/sda1  512 MiB  FAT32 ESP  (/efi)
  /dev/sda2  остаток  btrfs      (T430-root)
```

Подразделы btrfs на `/dev/sda2`:

| Подраздел   | Точка монтирования | Назначение |
|-------------|--------------------|------------|
| `@`         | `/`                | корень (по умолчанию) |
| `@home`     | `/home`            | домашние каталоги |
| `@snapshots`| `/.snapshots`      | снимки (можно подключить Snapper/Timeshift) |
| `@var_log`  | `/var/log`         | журналы вне снимков корня |

Параметры монтирования: `noatime,compress=zstd:3,ssd,discard=async,space_cache=v2`
плюс `subvol=@` для корня. Подраздел `@` назначается подразделом по умолчанию:
`btrfs subvolume set-default <id> /mnt/gentoo/@`.

Установщик поддерживает этот вариант: в профиле
`vmdemo-profile_T430.json` укажите `"filesystem": {"root": "btrfs", "swap": "zram"}`
или запустите `perl install_from_profile_T430.pl profile.json stage3.tar.xz --allow-vm --fs=btrfs`.
Для ext4 используйте `root=ext4` (по умолчанию). В live-системе нужны
`sys-fs/btrfs-progs`, `sys-fs/dosfstools` и `sys-apps/util-linux`; если дерева
Portage нет, сначала выполните `emerge-webrsync` (для него нужно не меньше
8 GiB свободного места на корне live-системы). В установленную систему
`btrfs-progs` добавляет `real-install-chroot_T430.sh`.

Создать вручную (для справки):

```sh
mkfs.btrfs -f -L T430-root /dev/sda2
mount /dev/sda2 /mnt/gentoo
for sv in @ @home @snapshots @var_log; do btrfs subvolume create /mnt/gentoo/$sv; done
btrfs subvolume set-default /mnt/gentoo/@ 2>/dev/null || \
  btrfs subvolume set-default "$(btrfs subvolume list /mnt/gentoo | awk '$NF=="@"{print $2}')" /mnt/gentoo
umount /mnt/gentoo
mkdir -p /mnt/gentoo/{home,.snapshots,var/log,efi}
O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -o subvol=@,$O /dev/sda2 /mnt/gentoo
mount -o subvol=@home,$O /dev/sda2 /mnt/gentoo/home
mount -o subvol=@snapshots,$O /dev/sda2 /mnt/gentoo/.snapshots
mount -o subvol=@var_log,$O /dev/sda2 /mnt/gentoo/var/log
```

## 3. zram: swap в ОЗУ на лету

Вместо swapfile/swap-раздела установлен `sys-block/zram-init`. Файл
`/etc/conf.d/zram-init`:

```
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
```

Служба `zram-init` в runlevel `default` (как советует postinst пакета),
`swap` из runlevel удалена. На VM с 3 GiB
RAM проверено: `/dev/zram0` 1,5 GiB, приоритет 100, алгоритм zstd, swap
подключается при загрузке. На реальном T430 с 16 GiB RAM будет 8 GiB.
Проверка: `swapon --show`, `zramctl`, `cat /proc/swaps`.

Hibernate отключён (для него нужен дисковый swap), suspend-to-RAM (`deep`)
сохранён. Конфигурация resume/`10-resume.conf` удалена.

## 4. Установка

### Виртуальный диск (live-VM)

```sh
# в live-VM смонтирован /dev/vdb1 -> /mnt/gentoo
sh /path/to/install_xfce_vm_T430.sh
```

Скрипт ставит `VIDEO_CARDS="intel"` и `modesetting` (через `bochs` в QEMU),
запускает `install_desktop_T430.sh` в chroot, настраивает zram, службы,
sudo, microcode и GRUB.

### Реальный T430 (UEFI GPT)

1. `perl vm-demo/scripts/install_from_profile_T430.pl vmdemo-profile_T430.json stage3-amd64-openrc-*.tar.xz` на live-системе T430 (можно добавить `--fs=btrfs`).
2. Войти в chroot `/mnt/gentoo`, положить скрипты и payload в `/root` (их копирует установщик) и выполнить `bash /root/real-install-chroot_T430.sh`.

Скрипт собирает ядро 6.1, ставит NVIDIA 390.157, затем вызывает
`install_desktop_T430.sh` и настраивает GRUB UEFI (включая `/boot/intel-uc.img`).
Лицензия `linux-fw-redistributable` для `sys-kernel/linux-firmware` пишется в
`/etc/portage/package.license/T430_linux_firmware` скриптом
`configure_T430_chroot.sh`; вручную примите её так:
`echo 'sys-kernel/linux-firmware linux-fw-redistributable' >> /etc/portage/package.license/T430_linux_firmware`.

## 5. Первый вход и проверка

Вход: в окне LightDM выберите `user` / `gentoo` — запустится XFCE.
Запасной вход из консоли: `user` / `gentoo`, затем `startx` (`.xinitrc`
запускает `dbus-launch --exit-with-session startxfce4`, поэтому ошибка
`xfce4-session: Failed to register: Timeout was reached` не появляется).
Root-пароль `gentoo`; смените оба пароля:
`passwd root`, `passwd user`.

На панели: меню, терминал, список окон, значки сети (`nm-applet`) и
Bluetooth (`blueman-applet`), громкость (`pavucontrol`), раскладка
(`xfce4-xkb-plugin`), батарея, часы. Обои — шпаргалка Vim на английском;
шрифты — Ubuntu и Ubuntu Mono.

Проверьте после входа:
1. Рабочий стол XFCE, меню «Приложения», панель, Thunar из меню панели.
2. Сеть: `nmcli device status`; Wi-Fi выбирается в `nm-applet` (значок в
   трее/панели); Ethernet тоже через NetworkManager. `dhcpcd` в default
   отключён. При необходимости: `nmcli device wifi list`, `nmcli device wifi connect SSID password ...`.
3. sudo: `sudo -v` под `user` (группа `wheel`).
4. USB: флешка появляется в Thunar и монтируется через udisks/polkit.
5. Звук: `alsamixer`, значок `xfce4-pulseaudio-plugin` в панели; проверьте
   `pactl info` (если команда есть) или громкость.
6. Питание/блокировка: `xfce4-power-manager-settings`, закрытие крышки
   (suspend-to-RAM), экран блокировки `xfce4-screensaver`.
7. Время: `rc-service chronyd status`, `chronyc tracking`.
8. Микрокод: `dmesg | grep -i microcode`, наличие `/boot/intel-uc.img`.
9. Swap: `swapon --show` — только `/dev/zram0`; файла `/swapfile` нет.
10. NVIDIA на реальном T430 (в VM нет GPU): `lsmod | grep nvidia`, `glxinfo -B`;
    при необходимости включите `x11-drivers/nvidia-drivers X` в package.use и
    пересоберите драйвер под ядро 6.1.

## 6. Если что-то не так

- Нет места: очистите `/var/cache/binhost/gentoo` и `/var/tmp/portage`; для
  полной установки с исходниками (gtk4, NetworkManager, gvfs и др.) лучше
  иметь не меньше 4–5 GiB свободного места или отдельный раздел побольше.
- USE-конфликты: проверьте `emerge -puDN @world`; файл `package.use` уже
  содержит согласованные флаги для `libpulse`/`pulseaudio-daemon`, `gcr`,
  `wpa_supplicant` и XFCE.
- Нет X: `Xorg -logfile /var/log/Xorg.0.log`, проверьте группы
  `video,input`, `/etc/X11/xorg.conf.d/20-keyboard-T430.conf` и
  `20-video-T430.conf`.
- Нет Wi-Fi: проверьте `iw dev`, `rfkill list`, firmware в `/lib/firmware`,
  `rc-service NetworkManager status`.
- Нет USB-монтирования: `rc-service dbus status`, `rc-service elogind status`,
  `rc-service polkitd status`, `groups user`.
- Нет zram: `modprobe zram`, `rc-service zram-init status`,
  `dmesg | grep -i zram`.
- Нет `intel-uc.img`: проверьте USE `initramfs` у `sys-firmware/intel-microcode`
  и вывод `grub-mkconfig -o /boot/grub/grub.cfg`.
- После обновления конфигов: `dispatch-conf`; новости Portage: `eselect news read`.
- `dracut`: предупреждение `i18n_vars not set!` снято файлом
  `/etc/dracut.conf.d/10-T430-i18n.conf`.
- `llvm-runtimes/libclc`: Portage сам ставит совместимый `libclc-22`.
- `wpa_supplicant`: предупреждение `TKIP support disabled` — так задумано;
  для старого роутера добавьте `net-wireless/wpa_supplicant tkip`.
- Журнал: `app-admin/sysklogd` (`/var/log/messages`, `sysklogd` в `default`).
- Очистка диска: `eclean-dist --deep` (`app-portage/gentoolkit`).
- SSH-ключ: `ssh-keygen -t ed25519`, `ssh-copy-id -p 44 user@<IP-T430>`;
  каталог `/home/user/.ssh` (`0700`) создаёт скрипт.
- Снимки btrfs: `btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`.
- LightDM с NVIDIA: `logind-check-graphical=false`.
- Ядро `6.1.196` не обновлять: ветка 6.1 устарела (EOL), но закреплена
  для T430 ради NVIDIA 390.157.
- Предупреждения ACPI/`floppy` в QEMU — артефакты VM, не ошибки.

---

## ThinkPad T430: minimal Gentoo + XFCE image and upgrade (29.12.2026)

Guide for the current T430 install process. Old variants with the full
XFCE set, Firefox, LibreOffice, swapfile and a separate swap partition
were removed as unnecessary and conflicting. XFCE now starts through LightDM.
Everything runs as root (`su -`, password `gentoo`).

### 1. What the install includes

Base image: OpenRC, Russian locale `ru_RU.UTF-8`, TZ `Europe/Berlin`,
hostname `chicagoist`, console font `ter-v16n`, kernel 6.1 (manual build),
NVIDIA 390.157 (local `.run`), Intel Wi-Fi 6000 and Bluetooth
BCM20702 firmware, thinkfan, X11 layout `us,de,ru` (`grp:rctrl_rshift_toggle`),
user `user`.

Minimal XFCE and useful packages (`install_desktop_T430.sh` installs them):
- Xorg: `xorg-server`, `xinit`, `xauth`, `xf86-input-libinput`, `dbus`, `elogind`;
- login: `x11-misc/lightdm` + `x11-misc/lightdm-gtk-greeter`, service
  `display-manager` in `default`, XFCE session; `startx` stays as a fallback
  (`.xinitrc` runs `dbus-launch --exit-with-session startxfce4`);
- XFCE: `xfce4-session`, `xfwm4`, `xfce4-panel`, `xfce4-settings`,
  `xfce4-appfinder`, `xfce4-terminal`, `thunar` (with `udisks`, no trash/exif/
  libnotify/pcre), `thunar-volman`, `tumbler`, `elementary-xfce-icon-theme`;
- network: `networkmanager`, `nm-applet` (Wi-Fi/Ethernet icon and connection editor), `wpa_supplicant` (`dbus`), `iw`;
- Bluetooth: `bluez`, `blueman` (`blueman-applet` in the tray), `bluetooth` service;
- permissions/USB: `polkit`, `xfce4-polkit`, `udisks`, `gvfs` (`udisks`,`udev`,
  no gcr/keyring/GNOME online accounts), `sudo` (`%wheel`);
- sound: PulseAudio only (`pulseaudio-daemon` with `bluetooth`, `alsa-utils`,
  `xfce4-pulseaudio-plugin`, `pavucontrol`); PipeWire is not installed to avoid two stacks;
- fonts: `media-fonts/ubuntu-font-family` (Ubuntu and Ubuntu Mono for the interface and terminal);
- XFCE panel: ready (`assets/T430/xfce4-panel.xml`) — menu, terminal, windows,
  tray (network and Bluetooth), volume, layout `xfce4-xkb-plugin`, battery, clock;
- wallpapers: `assets/T430/vim-cheatsheet.png` — English Vim command list
  (default), `assets/T430/vim-cheatsheet-ru.png` — Russian version;
  set on all monitors via `T430-set-wallpaper` (`en` or `ru`);
- `app-misc/fastfetch` with config `/etc/fastfetch/config.jsonc`
  (`assets/T430/fastfetch.jsonc`) — a nice system summary in the terminal;
- SSH: `net-misc/openssh`, port 44 (`sshd_config.d/10-T430.conf`),
  `PermitRootLogin no`, `PasswordAuthentication yes`;
- firewall: `net-firewall/ufw` — incoming denied, outgoing allowed
  (browser, mail, torrents, messengers, Zoom, etc.), only SSH `44/tcp` open;
  check: `sudo ufw status verbose`, `ssh -p 44 user@localhost`;

Screenshot of the ready desktop: [`../docs/images/t430-xfce-fastfetch.png`](../docs/images/t430-xfce-fastfetch.png).
- power/locking: `xfce4-power-manager`, `upower`,
  `xfce4-battery-plugin`, `xfce4-screensaver`;
- firmware: `sys-kernel/linux-firmware` (common Wi-Fi, Bluetooth and GPU set);
- services: `chrony`, `intel-microcode` (license `intel-ucode`, `initramfs`),
  `bluetooth`, `zram-init` in runlevel `default` (swap in RAM instead of
  swapfile/swap partition), `display-manager` in `default`.

Removed/disabled: `/swapfile`, `swap` in fstab and runlevel, separate swap partition,
hibernate/resume, `dhcpcd` service in default (network is NetworkManager now),
`sys-kernel/gentoo-kernel-bin` from world, old `make.conf.T430_xfce`,
full `xfce4-meta`, Firefox/LibreOffice, duplicate PipeWire,
`ModemManager`/PPP/Bluetooth in NetworkManager.

USE flags file: `/etc/portage/package.use/T430_xfce` (copy —
`assets/T430/T430_xfce.use`). License: `package.license/T430_intel_microcode`.

### 2. Disk layout now (VM, ext4)

Current virtual disk `vm-demo/vm/target-console-installed-2026-12-29.qcow2`
(7 GiB): MBR table (dos), BIOS GRUB boot, one ext4 partition.

```
Disk /dev/vda (in the live VM /dev/vdb): 7 GiB, 14680064 sectors of 512 bytes
Table type: dos (MBR)
Partition 1: /dev/vda1, start 2048, end 14680063, 7G, type 83 Linux
ext4, label gentoo_root, UUID 05095ea3-bde2-4ffe-b7b6-dba7abe4244f
Mount point: /
```

No separate ESP, `/boot` or swap partition. After switching to zram, fstab
contains only the root; swapfile removed, about 1.7 GiB free of 6.8 GiB.
Check:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,UUID,MOUNTPOINTS
fdisk -l /dev/vda
cat /etc/fstab
swapon --show
zramctl
```

#### Variant for a real T430 with UEFI GPT and ext4 (default)

```
GPT:
  /dev/sda1  512 MiB  FAT32 ESP  (/efi), flag ef00
  /dev/sda2  rest     ext4       (/), label T430-root
swap: zram in RAM (no separate partition)
```

`/etc/fstab`: `UUID=... / ext4 defaults,noatime 0 1` and
`UUID=... /efi vfat defaults,noatime 0 2`. Boot loader — GRUB UEFI
(`GRUB_PLATFORMS="efi-64"`), `mem_sleep_default=deep` (suspend-to-RAM).
Hibernate is not used because swap is RAM only.

#### Special variant for btrfs

GPT, no separate `/boot` and no swap partition (swap is zram):

```
  /dev/sda1  512 MiB  FAT32 ESP  (/efi)
  /dev/sda2  rest     btrfs      (T430-root)
```

btrfs subvolumes on `/dev/sda2`:

| Subvolume   | Mount point        | Purpose |
|-------------|--------------------|-------------|
| `@`         | `/`                | root (default) |
| `@home`     | `/home`            | home directories |
| `@snapshots`| `/.snapshots`      | snapshots (Snapper/Timeshift can connect) |
| `@var_log`  | `/var/log`         | logs outside root snapshots |

Mount options: `noatime,compress=zstd:3,ssd,discard=async,space_cache=v2`
plus `subvol=@` for the root. Subvolume `@` is set as default:
`btrfs subvolume set-default <id> /mnt/gentoo/@`.

The installer supports this variant: in profile
`vmdemo-profile_T430.json` set `"filesystem": {"root": "btrfs", "swap": "zram"}`
or run `perl install_from_profile_T430.pl profile.json stage3.tar.xz --allow-vm --fs=btrfs`.
For ext4 use `root=ext4` (default). The live system needs `sys-fs/btrfs-progs`,
`sys-fs/dosfstools` and `sys-apps/util-linux`; if there is no Portage tree, run
`emerge-webrsync` first (it needs at least 8 GiB free on the live root).
`real-install-chroot_T430.sh` adds `btrfs-progs` to the installed system.

Manual setup (for reference):

```sh
mkfs.btrfs -f -L T430-root /dev/sda2
mount /dev/sda2 /mnt/gentoo
for sv in @ @home @snapshots @var_log; do btrfs subvolume create /mnt/gentoo/$sv; done
btrfs subvolume set-default /mnt/gentoo/@ 2>/dev/null || \
  btrfs subvolume set-default "$(btrfs subvolume list /mnt/gentoo | awk '$NF=="@"{print $2}')" /mnt/gentoo
umount /mnt/gentoo
mkdir -p /mnt/gentoo/{home,.snapshots,var/log,efi}
O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -o subvol=@,$O /dev/sda2 /mnt/gentoo
mount -o subvol=@home,$O /dev/sda2 /mnt/gentoo/home
mount -o subvol=@snapshots,$O /dev/sda2 /mnt/gentoo/.snapshots
mount -o subvol=@var_log,$O /dev/sda2 /mnt/gentoo/var/log
```

### 3. zram: swap in RAM on the fly

Instead of a swapfile/swap partition, `sys-block/zram-init` is installed. File
`/etc/conf.d/zram-init`:

```
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
```

`zram-init` service in runlevel `default` (as the package post-install
message advises), `swap` removed from the runlevel. On the VM with 3 GiB
RAM checked: `/dev/zram0` 1.5 GiB, priority 100, zstd algorithm, swap
connects at boot. On a real T430 with 16 GiB RAM it will be 8 GiB.
Check: `swapon --show`, `zramctl`, `cat /proc/swaps`.

Hibernate is off (it needs disk swap), suspend-to-RAM (`deep`)
kept. Resume config/`10-resume.conf` removed.

### 4. Install

#### Virtual disk (live VM)

```sh
# in the live VM /dev/vdb1 is mounted -> /mnt/gentoo
sh /path/to/install_xfce_vm_T430.sh
```

The script sets `VIDEO_CARDS="intel"` and `modesetting` (via `bochs` in QEMU),
runs `install_desktop_T430.sh` in chroot, sets zram, services,
sudo, microcode and GRUB.

#### Real T430 (UEFI GPT)

1. `perl vm-demo/scripts/install_from_profile_T430.pl vmdemo-profile_T430.json stage3-amd64-openrc-*.tar.xz` on the T430 live system (you can add `--fs=btrfs`).
2. Enter chroot `/mnt/gentoo`, put scripts and payload in `/root` (the installer copies them) and run `bash /root/real-install-chroot_T430.sh`.

The script builds kernel 6.1, installs NVIDIA 390.157, then calls
`install_desktop_T430.sh` and sets up GRUB UEFI (including `/boot/intel-uc.img`).
The license `linux-fw-redistributable` for `sys-kernel/linux-firmware` is written
to `/etc/portage/package.license/T430_linux_firmware` by
`configure_T430_chroot.sh`; to accept it manually run:
`echo 'sys-kernel/linux-firmware linux-fw-redistributable' >> /etc/portage/package.license/T430_linux_firmware`.

### 5. First login and check

Login: in the LightDM window choose `user` / `gentoo` — XFCE starts.
Fallback console login: `user` / `gentoo`, then `startx` (`.xinitrc` runs
`dbus-launch --exit-with-session startxfce4`, so the old
`xfce4-session: Failed to register: Timeout was reached` error is fixed).
Root password `gentoo`; change both passwords:
`passwd root`, `passwd user`.

The panel has: menu, terminal, window list, network icons (`nm-applet`) and
Bluetooth (`blueman-applet`), volume (`pavucontrol`), layout
(`xfce4-xkb-plugin`), battery, clock. Wallpaper — English Vim cheat sheet;
fonts — Ubuntu and Ubuntu Mono.

Check after login:
1. XFCE desktop, "Applications" menu, panel, Thunar from the panel menu.
2. Network: `nmcli device status`; Wi-Fi chosen in `nm-applet` (tray/panel icon);
   Ethernet also via NetworkManager. `dhcpcd` is off in default.
   If needed: `nmcli device wifi list`, `nmcli device wifi connect SSID password ...`.
3. sudo: `sudo -v` as `user` (group `wheel`).
4. USB: a flash drive appears in Thunar and mounts via udisks/polkit.
5. Sound: `alsamixer`, `xfce4-pulseaudio-plugin` icon in the panel; check
   `pactl info` (if the command exists) or volume.
6. Power/locking: `xfce4-power-manager-settings`, lid close
   (suspend-to-RAM), lock screen `xfce4-screensaver`.
7. Time: `rc-service chronyd status`, `chronyc tracking`.
8. Microcode: `dmesg | grep -i microcode`, presence of `/boot/intel-uc.img`.
9. Swap: `swapon --show` — only `/dev/zram0`; no `/swapfile`.
10. NVIDIA on a real T430 (no GPU in VM): `lsmod | grep nvidia`, `glxinfo -B`;
    if needed enable `x11-drivers/nvidia-drivers X` in package.use and
    rebuild the driver for kernel 6.1.

### 6. If something is wrong

- No space: clean `/var/cache/binhost/gentoo` and `/var/tmp/portage`; for a
  full install with sources (gtk4, NetworkManager, gvfs, etc.) it is better
  to have at least 4–5 GiB free or a bigger separate partition.
- USE conflicts: check `emerge -puDN @world`; the `package.use` file already
  has agreed flags for `libpulse`/`pulseaudio-daemon`, `gcr`,
  `wpa_supplicant` and XFCE.
- No X: `Xorg -logfile /var/log/Xorg.0.log`, check groups
  `video,input`, `/etc/X11/xorg.conf.d/20-keyboard-T430.conf` and
  `20-video-T430.conf`.
- No Wi-Fi: check `iw dev`, `rfkill list`, firmware in `/lib/firmware`,
  `rc-service NetworkManager status`.
- No USB mounting: `rc-service dbus status`, `rc-service elogind status`,
  `rc-service polkitd status`, `groups user`.
- No zram: `modprobe zram`, `rc-service zram-init status`,
  `dmesg | grep -i zram`.
- No `intel-uc.img`: check USE `initramfs` on `sys-firmware/intel-microcode`
  and `grub-mkconfig -o /boot/grub/grub.cfg` output.
- After config updates: `dispatch-conf`; Portage news: `eselect news read`.
- `dracut`: the `i18n_vars not set!` warning is fixed by
  `/etc/dracut.conf.d/10-T430-i18n.conf`.
- `llvm-runtimes/libclc`: Portage installs a compatible `libclc-22` itself.
- `wpa_supplicant`: `TKIP support disabled` is intentional;
  for an old router add `net-wireless/wpa_supplicant tkip`.
- Logging: `app-admin/sysklogd` (`/var/log/messages`, `sysklogd` in `default`).
- Disk cleanup: `eclean-dist --deep` (`app-portage/gentoolkit`).
- SSH key: `ssh-keygen -t ed25519`, `ssh-copy-id -p 44 user@<T430-IP>`;
  the script creates `/home/user/.ssh` (`0700`).
- btrfs snapshots: `btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`.
- LightDM with NVIDIA: `logind-check-graphical=false`.
- Do not update kernel `6.1.196`: branch 6.1 is old (EOL), but it is pinned
  for T430 because of NVIDIA 390.157.
- ACPI/`floppy` warnings in QEMU are VM artifacts, not errors.

