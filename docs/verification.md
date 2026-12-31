# Проверка после установки / Check after install

[Русский](#проверка-после-установки) | [English](#check-after-install)

## Проверка после установки

Выполняйте команды в установленной системе. Для T430 и VM T430 ожидаемые
значения совпадают, кроме видео (NVIDIA только на реальном T430) и thinkfan
(в QEMU нет датчика).

## 1. Вход и базовые данные

Войдите как `user` (пароль `gentoo`) или `root` (пароль `gentoo`).

```sh
hostname
cat /etc/os-release
locale
cat /etc/timezone
readlink /etc/localtime
uname -r
```

Ожидается:

- `hostname` — `chicagoist`;
- `LANG=ru_RU.UTF-8`, кириллица отображается;
- `/etc/timezone` — `Europe/Berlin`;
- ядро на T430 — `6.1.196` (версия закреплена), на VM — ядро из `gentoo-kernel-bin` или 6.1.

Смените пароли:

```sh
passwd root
passwd user
```

## 2. Диск и файловая система

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,UUID,MOUNTPOINTS
cat /etc/fstab
findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS
df -h
```

Ожидается:

- VM: один раздел ext4 `/`, без swap-раздела;
- T430 ext4: `/dev/sda1` vfat `/efi`, `/dev/sda2` ext4 `/`;
- T430 btrfs: `/`, `/home`, `/.snapshots`, `/var/log` смонтированы с
  `subvol=@...` и опциями сжатия;
- в `fstab` нет строки swap.

Для btrfs:

```sh
btrfs subvolume list /
btrfs subvolume show /
```

## 3. Swap (zram)

```sh
swapon --show
zramctl
cat /proc/swaps
free -m
```

Ожидается:

- только `/dev/zram0`, приоритет `100`;
- алгоритм `zstd`;
- размер 50% RAM, в пределах 1024–8192 MiB;
- файла `/swapfile` нет (`ls -l /swapfile` — ошибка «No such file»).

## 4. Рабочий стол XFCE

После загрузки должен быть запущен LightDM. Войдите как `user` / `gentoo`
в окне входа — LightDM запустит сеанс XFCE.

Запасной вход из консоли: `user` / `gentoo`, затем `startx`
(`.xinitrc` запускает `dbus-launch --exit-with-session startxfce4`).

```sh
rc-service display-manager status
rc-service dbus status
cat /etc/lightdm/lightdm.conf
cat /etc/conf.d/display-manager
ls -l /etc/X11/xinit/xinitrc.d/80-dbus
```

Ожидается: `display-manager` и `dbus` — `started`, в конфиге
`DISPLAYMANAGER="lightdm"`, `user-session=xfce` и
`session-wrapper=/etc/lightdm/Xsession`, есть `/etc/X11/xinit/xinitrc.d/80-dbus`
(`sys-apps/dbus` собран с USE `X`); ошибки
`xfce4-session: Failed to register: Timeout was reached` в логах нет.

Ожидается рабочий стол XFCE: панель, меню «Приложения», значок сети/Wi-Fi
(`nm-applet`), значок Bluetooth (`blueman-applet`), регулятор громкости
(`pavucontrol`), виджет раскладки `us,de,ru`, батарея (на ноутбуке), часы.
Обои — английская шпаргалка команд Vim. Откройте Thunar из меню панели —
он должен показать `/home/user`.

Проверьте новые пакеты и шрифты:

```sh
command -v pavucontrol blueman-applet nm-applet bluetoothctl
rc-service bluetooth status
fc-list | grep -i Ubuntu | head
ls -lh /usr/share/backgrounds/T430/vim-cheatsheet.png /usr/share/backgrounds/T430/vim-cheatsheet-ru.png
fastfetch --version
ls -l /etc/fastfetch/config.jsonc
for c in git vim gdb cmake pkg-config strace lsof; do command -v "$c" || echo "MISSING: $c"; done
for c in git vim gdb cmake pkg-config strace lsof; do
  case "$c" in vim) vim --version | head -n 1 ;;
    gdb) gdb --version | head -n 1 ;;
    cmake) cmake --version | head -n 1 ;;
    strace) strace --version | head -n 1 ;;
    lsof) lsof -v 2>&1 | head -n 2 ;;
    *) "$c" --version 2>&1 | head -n 1 ;;
  esac
done
rc-service sshd status
ss -ltn | grep ':44 '
sudo ufw status verbose
ssh -p 44 user@localhost
ls -l /etc/ssh/sshd_config.d/10-T430.conf

```

Ожидается: `bluetooth` — `started`, видны `Ubuntu` и `Ubuntu Mono`, файл
обоев на месте, файл
`/home/user/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml`
содержит плагины `pulseaudio`, `xkb`, `systray`, `battery`, `clock`.

Проверьте группы и sudo:

```sh
groups
sudo -v
```

Ожидается запрос пароля и успешное выполнение (`sudo -v` возвращает 0).

## 5. Сеть

```sh
nmcli device status
rc-service NetworkManager status
```

Ожидается `NetworkManager` в состоянии `started`, устройства Ethernet/Wi-Fi
видны. Wi-Fi подключается через значок `nm-applet` в панели (меню сетей и
«Изменить подключения...») или командой:

```sh
nmcli device wifi list
nmcli device wifi connect "SSID" password "пароль"
```

Проверьте, что `dhcpcd` не запущен в default:

```sh
rc-update show | grep -E 'dhcpcd|NetworkManager'
```

Ожидается `NetworkManager | default`, строки `dhcpcd | default` нет.

## 6. Звук

```sh
pavucontrol
alsamixer
pactl info
```

Ожидается окно `pavucontrol` и значок громкости в панели XFCE. Один звуковой
стек PulseAudio, без PipeWire. Bluetooth-наушники подключаются через
`blueman-applet` (значок Bluetooth в панели) или `bluetoothctl`.

## 7. Питание и блокировка

```sh
xfce4-power-manager-settings
```

Ожидается окно настроек питания. Закройте крышку на T430 — система должна
уйти в suspend-to-RAM (`deep`), а не в hibernate.

```sh
cat /etc/elogind/sleep.conf
grep -o 'mem_sleep_default=deep' /boot/grub/grub.cfg | head -1
```

Ожидается `SuspendMode=deep` и `mem_sleep_default=deep`.

## 8. Время

```sh
rc-service chronyd status
chronyc tracking
```

Ожидается `started` и синхронизированные часы.

## 9. Микрокод (реальный T430)

```sh
dmesg | grep -i microcode
ls -lh /boot/intel-uc.img
grep -c 'intel-uc.img' /boot/grub/grub.cfg
```

Ожидается: файл `/boot/intel-uc.img` есть, в `grub.cfg` он указан, в `dmesg`
есть сообщение об обновлении микрокода. В QEMU microcode хоста не
обновляется — это нормально.

## 10. Видео

Real T430:

```sh
lsmod | grep -E 'i915|nvidia'
glxinfo -B   # если установлен mesa-progs
```

Ожидается загруженный `i915`; `nvidia` — если драйвер загружен. Основной
видеоадаптер в X — Intel HD 4000 (modesetting). При необходимости включите
NVIDIA для X: добавьте `X` в USE для `x11-drivers/nvidia-drivers` и
пересоберите пакет под закреплённое ядро 6.1.196.

VM:

```sh
lsmod | grep -E 'i915|bochs|virtio'
```

Ожидается `modesetting`/`bochs` (в зависимости от QEMU).

## 11. USB-накопители

Вставьте флешку:

```sh
lsblk
```

Ожидается появление нового устройства, а в Thunar — значок флешки.
Проверьте службы:

```sh
rc-service dbus status
rc-service elogind status
pgrep -a polkitd || ls -l /usr/lib/polkit-1/polkitd
```

Ожидается `started` у `dbus` и `elogind`; `polkitd` в новом Gentoo
запускается через D-Bus (OpenRC-скрипта нет).

## 12. Сервисы

```sh
rc-update show | grep -E 'boot|default|zram-init|thinkfan|local'
```

Ожидается в default: `dbus`, `display-manager`, `NetworkManager`,
`chronyd`, `zram-init`, `local`, `thinkfan`, `sysklogd`; в boot: `elogind`, `keymaps`,
`hostname`, `consolefont`. В QEMU `thinkfan` может писать ошибку про
отсутствующий hwmon — это нормально. Пакет `sys-kernel/linux-firmware`
должен быть установлен (`ls /lib/firmware`), а `zram-init` — в `default`.

## 13. Дополнительно для T430

```sh
cat /etc/T430-release
cat /etc/portage/package.use/T430_xfce | head -5
cat /etc/portage/package.license/T430_intel_microcode
ls -lh /boot/vmlinuz-* /boot/initramfs-*.img
```

Также проверьте обслуживание и журнал:

```sh
rc-service sysklogd status
ls -l /var/log/messages
cat /etc/dracut.conf.d/10-T430-i18n.conf
command -v eclean-dist
grep -n 'logind-check-graphical' /etc/lightdm/lightdm.conf
ls -ld /home/user/.ssh
eselect news count
```

Ожидается: `sysklogd` — `started`, файл `/var/log/messages` есть,
`i18n_vars` задан, `eclean-dist` найдено, в `lightdm.conf` стоит
`logind-check-graphical=false`, каталог `.ssh` с правами `0700`, `eselect news`
показывает число новостей (прочитайте их: `eselect news read`).

Ожидается наличие файла `/etc/T430-release` с `swap=zram`, конфигов Portage,
ядра и initramfs.

## 14. Если что-то не совпало

Смотрите [troubleshooting.md](troubleshooting.md) и логи:

- `/tmp/t430-grub.log` — вывод `grub-mkconfig`;
- `/root/project/apply_T430.log` — применение настроек в live-VM;
- `/root/project/real-install.log` — chroot-установка T430 в демо-VM;
- `dmesg`, `/var/log/messages`, `/var/log/rc.log`.

---

## Check after install

Run commands in the installed system. For T430 and VM T430 the expected
values match, except video (NVIDIA only on a real T430) and thinkfan
(no sensor in QEMU).

### 1. Login and basic data

Log in as `user` (password `gentoo`) or `root` (password `gentoo`).

```sh
hostname
cat /etc/os-release
locale
cat /etc/timezone
readlink /etc/localtime
uname -r
```

Expected:

- `hostname` — `chicagoist`;
- `LANG=ru_RU.UTF-8`, Cyrillic is displayed;
- `/etc/timezone` — `Europe/Berlin`;
- kernel on T430 — `6.1.196` (pinned version), on VM — the kernel from `gentoo-kernel-bin` or 6.1.

Change passwords:

```sh
passwd root
passwd user
```

### 2. Disk and file system

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,UUID,MOUNTPOINTS
cat /etc/fstab
findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS
df -h
```

Expected:

- VM: one ext4 partition `/`, no swap partition;
- T430 ext4: `/dev/sda1` vfat `/efi`, `/dev/sda2` ext4 `/`;
- T430 btrfs: `/`, `/home`, `/.snapshots`, `/var/log` mounted with
  `subvol=@...` and compression options;
- no swap line in `fstab`.

For btrfs:

```sh
btrfs subvolume list /
btrfs subvolume show /
```

### 3. Swap (zram)

```sh
swapon --show
zramctl
cat /proc/swaps
free -m
```

Expected:

- only `/dev/zram0`, priority `100`;
- algorithm `zstd`;
- size 50% RAM, within 1024–8192 MiB;
- no `/swapfile` (`ls -l /swapfile` fails with "No such file").

### 4. XFCE desktop

After boot, LightDM must run. Log in as `user` / `gentoo` in the login
window — LightDM starts the XFCE session.

Fallback console login: `user` / `gentoo`, then `startx`
(`.xinitrc` runs `dbus-launch --exit-with-session startxfce4`).

```sh
rc-service display-manager status
rc-service dbus status
cat /etc/lightdm/lightdm.conf
cat /etc/conf.d/display-manager
ls -l /etc/X11/xinit/xinitrc.d/80-dbus
```

Expected: `display-manager` and `dbus` are `started`, the config has
`DISPLAYMANAGER="lightdm"`, `user-session=xfce` and
`session-wrapper=/etc/lightdm/Xsession`, `/etc/X11/xinit/xinitrc.d/80-dbus`
exists (`sys-apps/dbus` built with USE `X`); no
`xfce4-session: Failed to register: Timeout was reached` error in the logs.

Expected: XFCE desktop with a panel, "Applications" menu, network/Wi-Fi icon
(`nm-applet`), Bluetooth icon (`blueman-applet`), volume control
(`pavucontrol`), layout widget `us,de,ru`, battery (on a laptop), clock.
Wallpaper — the English Vim cheat sheet. Open Thunar from the panel menu —
it must show `/home/user`.

Check the new packages and fonts:

```sh
command -v pavucontrol blueman-applet nm-applet bluetoothctl
rc-service bluetooth status
fc-list | grep -i Ubuntu | head
ls -lh /usr/share/backgrounds/T430/vim-cheatsheet.png /usr/share/backgrounds/T430/vim-cheatsheet-ru.png
fastfetch --version
ls -l /etc/fastfetch/config.jsonc
for c in git vim gdb cmake pkg-config strace lsof; do command -v "$c" || echo "MISSING: $c"; done
for c in git vim gdb cmake pkg-config strace lsof; do
  case "$c" in vim) vim --version | head -n 1 ;;
    gdb) gdb --version | head -n 1 ;;
    cmake) cmake --version | head -n 1 ;;
    strace) strace --version | head -n 1 ;;
    lsof) lsof -v 2>&1 | head -n 2 ;;
    *) "$c" --version 2>&1 | head -n 1 ;;
  esac
done
rc-service sshd status
ss -ltn | grep ':44 '
sudo ufw status verbose
ssh -p 44 user@localhost
ls -l /etc/ssh/sshd_config.d/10-T430.conf

```

Expected: `bluetooth` — `started`, `Ubuntu` and `Ubuntu Mono` are visible, the
wallpaper file exists, and
`/home/user/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml`
contains plugins `pulseaudio`, `xkb`, `systray`, `battery`, `clock`.

Check groups and sudo:

```sh
groups
sudo -v
```

Expected: a password prompt and success (`sudo -v` returns 0).

### 5. Network

```sh
nmcli device status
rc-service NetworkManager status
```

Expected: `NetworkManager` in state `started`, Ethernet/Wi-Fi devices
visible. Wi-Fi connects via the `nm-applet` icon in the panel (network menu and
"Edit Connections...") or with:

```sh
nmcli device wifi list
nmcli device wifi connect "SSID" password "password"
```

Check that `dhcpcd` is not in default:

```sh
rc-update show | grep -E 'dhcpcd|NetworkManager'
```

Expected: `NetworkManager | default`, no `dhcpcd | default` line.

### 6. Sound

```sh
pavucontrol
alsamixer
pactl info
```

Expected: `pavucontrol` window and a volume icon in the XFCE panel. One audio
stack — PulseAudio, no PipeWire. Bluetooth headphones connect via
`blueman-applet` (Bluetooth icon in the panel) or `bluetoothctl`.

### 7. Power and locking

```sh
xfce4-power-manager-settings
```

Expected: a power settings window. Close the lid on T430 — the system must
enter suspend-to-RAM (`deep`), not hibernate.

```sh
cat /etc/elogind/sleep.conf
grep -o 'mem_sleep_default=deep' /boot/grub/grub.cfg | head -1
```

Expected: `SuspendMode=deep` and `mem_sleep_default=deep`.

### 8. Time

```sh
rc-service chronyd status
chronyc tracking
```

Expected: `started` and synchronized clock.

### 9. Microcode (real T430)

```sh
dmesg | grep -i microcode
ls -lh /boot/intel-uc.img
grep -c 'intel-uc.img' /boot/grub/grub.cfg
```

Expected: `/boot/intel-uc.img` exists, it is listed in `grub.cfg`, and `dmesg`
shows a microcode update message. In QEMU the host microcode is not
updated — this is normal.

### 10. Video

Real T430:

```sh
lsmod | grep -E 'i915|nvidia'
glxinfo -B   # if mesa-progs is installed
```

Expected: `i915` loaded; `nvidia` if the driver is loaded. The main video
adapter in X is Intel HD 4000 (modesetting). If needed enable NVIDIA for X:
add `X` to USE for `x11-drivers/nvidia-drivers` and rebuild the package for the
pinned 6.1.196 kernel.

VM:

```sh
lsmod | grep -E 'i915|bochs|virtio'
```

Expected: `modesetting`/`bochs` (depending on QEMU).

### 11. USB drives

Plug in a flash drive:

```sh
lsblk
```

Expected: a new device appears, and a flash drive icon in Thunar.
Check services:

```sh
rc-service dbus status
rc-service elogind status
pgrep -a polkitd || ls -l /usr/lib/polkit-1/polkitd
```

Expected: `started` for `dbus` and `elogind`; in new Gentoo `polkitd`
starts via D-Bus (no OpenRC script).

### 12. Services

```sh
rc-update show | grep -E 'boot|default|zram-init|thinkfan|local'
```

Expected in default: `dbus`, `display-manager`, `NetworkManager`,
`chronyd`, `zram-init`, `local`, `thinkfan`, `sysklogd`; in boot: `elogind`, `keymaps`,
`hostname`, `consolefont`. In QEMU `thinkfan` may log an error about a
missing hwmon — this is normal. Package `sys-kernel/linux-firmware` must be
installed (`ls /lib/firmware`), and `zram-init` must be in `default`.

### 13. Extra for T430

```sh
cat /etc/T430-release
cat /etc/portage/package.use/T430_xfce | head -5
cat /etc/portage/package.license/T430_intel_microcode
ls -lh /boot/vmlinuz-* /boot/initramfs-*.img
```

Also check maintenance and logging:

```sh
rc-service sysklogd status
ls -l /var/log/messages
cat /etc/dracut.conf.d/10-T430-i18n.conf
command -v eclean-dist
grep -n 'logind-check-graphical' /etc/lightdm/lightdm.conf
ls -ld /home/user/.ssh
eselect news count
```

Expected: `sysklogd` is `started`, `/var/log/messages` exists,
`i18n_vars` is set, `eclean-dist` is found, `lightdm.conf` has
`logind-check-graphical=false`, `.ssh` has mode `0700`, and `eselect news`
shows the number of news items (read them: `eselect news read`).

Expected: `/etc/T430-release` with `swap=zram`, Portage configs,
kernel and initramfs.

### 14. If something does not match

See [troubleshooting.md](troubleshooting.md) and logs:

- `/tmp/t430-grub.log` — `grub-mkconfig` output;
- `/root/project/apply_T430.log` — settings apply in the live VM;
- `/root/project/real-install.log` — T430 chroot install in the demo VM;
- `dmesg`, `/var/log/messages`, `/var/log/rc.log`.

