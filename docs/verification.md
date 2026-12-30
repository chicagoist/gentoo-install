# Проверка после установки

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

Под `user`:

```sh
startx
```

Ожидается рабочий стол XFCE: панель, меню «Приложения», значок сети/Wi-Fi
(`nm-applet`), значок Bluetooth (`blueman-applet`), регулятор громкости
(`pavucontrol`), виджет раскладки `us,de,ru`, батарея (на ноутбуке), часы.
Обои — английская шпаргалка команд Vim. Откройте Thunar из меню панели —
он должен показать `/home/user`. LightDM не используется: вход только
через `startx` из консоли.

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

Ожидается в boot/default: `dbus`, `elogind`, `NetworkManager`,
`chronyd`, `zram-init`, `local`, `keymaps`, `hostname`, `consolefont`; на
T430 — `thinkfan`. В QEMU `thinkfan` может писать ошибку про отсутствующий
hwmon — это нормально.

## 13. Дополнительно для T430

```sh
cat /etc/T430-release
cat /etc/portage/package.use/T430_xfce | head -5
cat /etc/portage/package.license/T430_intel_microcode
ls -lh /boot/vmlinuz-* /boot/initramfs-*.img
```

Ожидается наличие файла `/etc/T430-release` с `swap=zram`, конфигов Portage,
ядра и initramfs.

## 14. Если что-то не совпало

Смотрите [troubleshooting.md](troubleshooting.md) и логи:

- `/tmp/t430-grub.log` — вывод `grub-mkconfig`;
- `/root/project/apply_T430.log` — применение настроек в live-VM;
- `/root/project/real-install.log` — chroot-установка T430 в демо-VM;
- `dmesg`, `/var/log/messages`, `/var/log/rc.log`.
