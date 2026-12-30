# ThinkPad T430: минимальный образ Gentoo + XFCE и модернизация (29.12.2026)

Инструкция для актуального процесса установки T430. Старые варианты с полным
набором XFCE, LightDM, Firefox, LibreOffice, swapfile и отдельным swap-разделом
удалены как не нужные и конфликтующие. Всё выполняется от root (`su -`, пароль
`gentoo`).

## 1. Что входит в установку

Базовый образ: OpenRC, русская локаль `ru_RU.UTF-8`, TZ `Europe/Berlin`,
hostname `chicagoist`, консольный шрифт `ter-v16n`, ядро 6.1 (ручная сборка),
NVIDIA 390.157 (локальный `.run`), прошивки Intel Wi-Fi 6000 и Bluetooth
BCM20702, thinkfan, X11-раскладка `us,de,ru` (`grp:rctrl_rshift_toggle`),
пользователь `user`.

Минимальный XFCE и полезные пакеты (ставит `install_desktop_T430.sh`):
- Xorg: `xorg-server`, `xinit`, `xauth`, `xf86-input-libinput`, `dbus`, `elogind`;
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
- сервисы: `chrony`, `intel-microcode` (лицензия `intel-ucode`, `initramfs`),
  `bluetooth`, `zram-init` (swap в ОЗУ вместо swapfile/swap-раздела).

Удалено/отключено: `/swapfile`, `swap` в fstab и runlevel, отдельный swap-раздел,
hibernate/resume, сервис `dhcpcd` в default (сеть теперь у NetworkManager),
`sys-kernel/gentoo-kernel-bin` из world, старый `make.conf.T430_xfce`,
LightDM, полный `xfce4-meta`, Firefox/LibreOffice, дублирующий PipeWire,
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
Для ext4 используйте `root=ext4` (по умолчанию). В live-системе нужен
`sys-fs/btrfs-progs`; в установленную систему его добавляет
`real-install-chroot_T430.sh`.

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

Служба `zram-init` в runlevel `boot`, `swap` из runlevel удалена. На VM с 3 GiB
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

## 5. Первый вход и проверка

Вход: `user` / `gentoo`, затем `startx` (без LightDM; `.xinitrc` ->
`exec startxfce4`). Root-пароль `gentoo`; смените оба пароля:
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
- После обновления конфигов: `dispatch-conf`.
