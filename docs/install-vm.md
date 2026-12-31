# Установка Gentoo в VM QEMU / Gentoo install in a QEMU VM

[Русский](#установка-gentoo-в-vm-qemu) | [English](#gentoo-install-in-a-qemu-vm)

## Установка Gentoo в VM QEMU

В этом документе два этапа:

1. Установить базовую консольную Gentoo на виртуальный диск 7 GiB с помощью
   демо-стенда `vm-demo`.
2. Добавить минимальный XFCE, NetworkManager, звук, питание, udisks/polkit,
   sudo, microcode и zram скриптом `install_xfce_vm_T430.sh`.

В результате получится та же система, что и на T430, но с `VIDEO_CARDS="intel"`
и драйвером `modesetting` вместо NVIDIA.

Все команды на хосте выполняются из корня репозитория:

```sh
cd /path/to/gentoo-install
```

## 1. Требования к хосту

Проверьте инструменты:

```sh
command -v qemu-system-x86_64 qemu-img fakeroot mke2fs perl sha256sum tar xz
ls -l /dev/kvm
ls -l /boot/vmlinuz-6.1.0-16-amd64 /boot/initrd.img-6.1.0-16-amd64
ls -d /lib/modules/6.1.0-16-amd64
```

Если у вас другое ядро хоста, поправьте пути в
`vm-demo/scripts/run-interactive.sh`, `run-interactive_T430.sh`,
`run-demo.sh` и `prepare-rootfs.sh` (переменная `KERNEL_MODULES`).

Нужно около 12 GiB свободного места: `rootfs` (~2,4 GiB), временный raw-образ
6–8 GiB, `base.qcow2` (~2 GiB), `target.qcow2` 7 GiB.

## 2. Stage3 и локальная wiki

Stage3 уже должен лежать в `vm-demo/cache`:

```sh
ls -lh vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
sha256sum vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Ожидаемая сумма:
`d2839cc3e4063f5233d517fef6a4afc91cc39cdf6bcc1e51f70e904865fb1aec`.

Если файла нет, скачайте его:

```sh
mkdir -p vm-demo/cache
wget -O vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  https://distfiles.gentoo.org/releases/amd64/autobuilds/20261227T170109Z/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Если вы берёте более свежий stage3, измените имя файла в переменной `STAGE3`
в `vm-demo/scripts/prepare-rootfs.sh`.

Локальная wiki нужна генератору профиля. Если каталога `gentoo_wiki_pl_md`
нет, выполните в корне репозитория (нужен интернет и `cpanm`; скрипт сам
ставит Perl-модули в `scripts/local/`):

```sh
perl tools/gentoo-install-skills/scripts/fetch_gentoo_wiki.pl
```

Ожидается появление каталога `gentoo_wiki_pl_md/` с файлами `.md`.

## 3. Собрать live-образ и целевой диск

### 3.1 Rootfs и образы

```sh
sh vm-demo/scripts/prepare-rootfs.sh
```

Скрипт:

- распакует stage3 в `vm-demo/rootfs/`;
- скопирует скрипты профиля, wiki и stage3 внутрь образа;
- создаст `vm-demo/vm/base.img` (8 GiB, ext4) и `vm-demo/vm/target.qcow2`
  (8 GiB, пустой).

Ожидаемое окончание вывода:

```text
==> Building ext4 live image (fakeroot, mke2fs -d)
...
==> Creating empty 8 GiB target disk
Done.
```

Затем соберите загрузочный `base.qcow2` и чистый `target.qcow2` 7 GiB:

```sh
sh vm-demo/scripts/prepare-interactive.sh
```

Внимание: скрипт **удаляет** старый `vm-demo/vm/target.qcow2`. Сохраните
нужное состояние заранее. Ожидаемый вывод:

```text
==> Rebuilding live image and fresh target disk
...
-rw-r--r-- ... vm-demo/vm/base.qcow2
-rw-r--r-- ... vm-demo/vm/target.qcow2
```

### 3.2 Добавить скрипты XFCE в live-образ

```sh
sh vm-demo/scripts/prepare-interactive_T430.sh
```

Скрипт пересоберёт `base.qcow2` (8 GiB) со скриптами T430 и **не изменяет**
целевые диски. 8 GiB нужны, чтобы `emerge-webrsync` и установка live-утилит
поместились в live-системе. Ожидаемое окончание:

```text
Target disks were not modified or recreated.
```

## 4. Установить базовую консольную систему

Запустите live-VM с окном:

```sh
DISPLAY=:0 XAUTHORITY=$HOME/.Xauthority sh vm-demo/scripts/run-interactive.sh
```

Появится окно `Gentoo install skills - interactive`. Внутри автоматически
войдёт root, подготовит сеть и начнёт вопросы. Подождите 10–20 секунд.

### 4.1 Ответы профиля

Нажимайте Enter, чтобы принять значение в `[скобках]`. Для выбора из списка
введите одно слово. Для `yes/no` введите `yes` или `no`.

| Вопрос | Ответ |
|---|---|
| Hostname | `chicagoist` |
| Timezone | `Europe/Berlin` |
| Computer form factor | `vm` |
| Init system | `openrc` |
| Enable multilib (amd64 only) | `yes` |
| Target disk for Gentoo | `/dev/vdb` |
| Bootloader | `grub` |
| Kernel mode | `binary` |
| Root filesystem | `ext4` |
| Encrypt root with LUKS | `no` |
| Swap type | `swapfile` |
| Swap size in GiB | `1` |
| Power goal | `balanced` |
| Power tool | `none` |
| Package build policy | `compile_core_binary_heavy` |
| Packages compiled from source | Enter (список по умолчанию) |
| Packages installed as binary | Enter (список по умолчанию) |
| Binary package source | `official` или `official+local` |
| MAKEOPTS | `-j4` |
| Parallel emerge jobs | `4` |
| System locale UTF-8 | `ru_RU.UTF-8` |
| LINGUAS | `ru` |
| Locales to generate | `ru_RU.UTF-8` |
| X11/Wayland keyboard layouts | `us,de,ru` |
| X11 keyboard options | `grp:rctrl_rshift_toggle` |
| Console keymap | `us` |
| Console font | `ter-v16n` |
| Desktop environment / compositor | `console` |
| Login shell | `bash` |
| Extra packages to install | Enter (или `-`) |
| Extra global USE flags | Enter (или `-`) |

Важно: выберите `Desktop environment: console`. Иначе появятся вопросы про
рабочий стол и Xorg попадёт в установку раньше времени.

После экрана `Review of answers` нажмите Enter. Скрипт проверит профиль
(`Result: PASS`) и спросит:
`Install Gentoo on /dev/vdb using this profile?` — нажмите Enter.

### 4.2 Что происходит дальше

1. `install_from_profile.pl` разметит `/dev/vdb` (MBR, один раздел ext4),
   распакует stage3, запишет hostname, timezone, locale, keymap, `make.conf`,
   binhost и fstab с `/swapfile`.
2. Автоматически запустится `continue-real-install.sh`. У вас 20 секунд:
   нажмите Enter, чтобы начать сразу.
3. В chroot скрипт выполнит `emerge-webrsync`, выберет профиль OpenRC,
   обновит `@world`, поставит `gentoo-kernel-bin`, GRUB и `dhcpcd`.
4. Скрипт попросит LOGIN NAME и PASSWORD дважды:
   - логин: например `user`;
   - пароль: например `gentoo` (ввод не виден);
   - затем подтверждение логина `y`.
5. Появится `Password accepted for user '...'`, затем `REAL_INSTALL_OK` и
   `REAL INSTALL COMPLETE`.
6. Live-VM размонтирует диск и выключится (через 10 секунд или сразу по Enter).

Логи внутри live-VM:

- `/root/project/install.log` — первый этап;
- `/root/project/real-install.log` — chroot-этап.

После этапа 4 на `/dev/vdb1` есть загружаемая консольная Gentoo с GRUB BIOS
и `/swapfile` 1 GiB. Swapfile и сервис `swap` будут заменены на zram на
следующем этапе.

## 5. Добавить минимальный XFCE и zram

Скрипт `install_xfce_vm_T430.sh` запускается в live-системе, когда целевой
диск подключён как `/dev/vdb1`. Он монтирует цель в `/mnt/gentoo`, копирует
`install_desktop_T430.sh`, настраивает `VIDEO_CARDS="intel"` и `modesetting`
и запускает установку XFCE внутри chroot.

Запустите live-VM с `base.qcow2` и `target.qcow2`, но с оболочкой root на
экране:

```sh
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 4096 \
  -kernel /boot/vmlinuz-6.1.0-16-amd64 \
  -initrd /boot/initrd.img-6.1.0-16-amd64 \
  -append "root=/dev/vda rw rootfstype=ext4 console=tty0 init=/bin/bash" \
  -drive "file=$PWD/vm-demo/vm/base.qcow2,if=virtio,format=qcow2" \
  -drive "file=$PWD/vm-demo/vm/target.qcow2,if=virtio,format=qcow2" \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -vga std -display gtk -name "Gentoo T430 XFCE install" -no-reboot
```

В окне QEMU появится оболочка `bash`. Сначала подготовьте сеть и файловые
системы live-образа:

```sh
mount -t proc proc /proc
mount -t sysfs sys /sys
mount -t devtmpfs dev /dev
modprobe virtio_net 2>/dev/null || true
ip link set eth0 up
ip addr add 10.0.2.15/24 dev eth0
ip route add default via 10.0.2.2
rc-service dhcpcd stop 2>/dev/null || true
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf
ping -c 1 distfiles.gentoo.org
```

Затем запустите установку XFCE:

```sh
sh /root/install_xfce_vm_T430.sh
```

Скрипт выполнит шаги `### minimal desktop install start ...` и внутри chroot:

- запишет `/etc/portage/package.use/T430_xfce` и лицензии microcode, Ubuntu и `linux-firmware`;
- установит Xorg, XFCE, Thunar, NetworkManager, `nm-applet`, `wpa_supplicant`,
  `iw`, polkit, `xfce4-polkit`, udisks, gvfs, `thunar-volman`, tumbler,
  `elementary-xfce-icon-theme`, sudo, PulseAudio, `xfce4-pulseaudio-plugin`,
  `pavucontrol`, `xfce4-xkb-plugin`, `bluez`, `blueman`, `ubuntu-font-family`,
  `xfce4-power-manager`, upower, `xfce4-battery-plugin`, `xfce4-screensaver`,
  chrony, `intel-microcode`, `sys-kernel/linux-firmware`, `zram-init`,
  `x11-misc/lightdm`, `x11-misc/lightdm-gtk-greeter`, `xfce-base/xfdesktop`,
  `app-misc/fastfetch`, `net-misc/openssh`, `net-firewall/ufw`, а также
  утилиты разработки: `dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`,
  `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`;
- создаст панель XFCE с доком, громкостью, раскладкой, сетью (`nm-applet`),
  Bluetooth (`blueman-applet`), батареей и часами; поставит шрифты Ubuntu,
  `xfdesktop` с растянутыми обоями `vim-cheatsheet.png` (английские по
  умолчанию) и `vim-cheatsheet-ru.png`, конфиг `/etc/fastfetch/config.jsonc`;
- настроит SSH на порт 44 (`PermitRootLogin no`) и UFW: входящие запрещены,
  исходящие разрешены (браузер, почта, торренты, мессенджеры, Zoom и т.п.),
  открыт только SSH `44/tcp`;
- удалит `/swapfile`, уберёт swap из fstab и runlevel;
- запишет `/etc/conf.d/zram-init` и включит `zram-init` в `default`;
- настроит LightDM (`/etc/lightdm/lightdm.conf`, `DISPLAYMANAGER="lightdm"`)
  с `user-session=xfce` и `session-wrapper=/etc/lightdm/Xsession`
  (в Gentoo нет `lightdm-session`), поставит `sys-apps/dbus` с USE `X`
  (даёт `/etc/X11/xinit/xinitrc.d/80-dbus` и сессионную шину D-Bus)
  и `display-manager` в `default`; `.xinitrc` запускает
  `dbus-launch --exit-with-session startxfce4`;
- включит сервисы `dbus`, `display-manager`, `NetworkManager`, `bluetooth`,
  `chronyd`, `thinkfan`, `local`, `elogind` в `boot`, отключит `dhcpcd`;
- добавит `user` в группы `wheel audio cdrom video usb input plugdev bluetooth`;
- создаст `/etc/sudoers.d/10-wheel` для `%wheel`;
- пересоберёт GRUB, если появился `/boot/intel-uc.img`;
- очистит кеш binhost и `/var/tmp/portage`.

Ожидаемое окончание:

```text
T430_DESKTOP_INSTALL_OK
### minimal desktop install done rc=0
```

Если сборка идёт из исходников, это может занять заметное время. В текущей
VM с 3 GiB RAM и свободным местом около 1,7 GiB полная установка не влезла;
нужно не меньше 4–5 GiB свободного места на корне. При нехватке места
увеличьте размер `target.qcow2` до запуска установки (например, 15–20 GiB).

После завершения внутри live-оболочки выполните:

```sh
sync
umount -R /mnt/gentoo 2>/dev/null || true
poweroff -f
```

## 6. Первый запуск установленной VM

Запустите только целевой диск:

```sh
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 3072 \
  -drive "file=$PWD/vm-demo/vm/target.qcow2,if=virtio,format=qcow2" \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -vga std -display gtk -name "Gentoo T430 VM" -no-reboot
```

Либо используйте готовый скрипт, указав диск через переменную:

```sh
T430_TARGET_DISK=$PWD/vm-demo/vm/target.qcow2 \
  sh vm-demo/scripts/run-target-gui_T430.sh
```

В меню GRUB нажмите Enter. После загрузки появится окно LightDM:

- `user` / `gentoo` — LightDM запустит XFCE;
- запасной вход из консоли: `user` / `gentoo`, затем `startx`;
- или `root` / `gentoo`.

Ожидается рабочий стол XFCE, панель, меню «Приложения» и Thunar. Подробный
чек-лист — в [verification.md](verification.md).

## 7. Если уже есть архив установленной VM

В старых локальных сборках мог остаться сжатый образ
`vm-demo/vm/target-console-installed-2026-12-29.qcow2` (в Git он не входит).
С ним можно пропустить этап 4 и сразу выполнить этапы 3.2, 5 и 6, подключив
этот файл как `/dev/vdb` (вместо `target.qcow2`) или как единственный диск
в шаге 6. Проверьте целостность:

```sh
qemu-img check vm-demo/vm/target-console-installed-2026-12-29.qcow2
```

Ожидается `No errors were found on the image.`

## 8. Итог

- `/dev/vda1` (в live `/dev/vdb1`) — ext4, метка `gentoo_root`.
- fstab содержит только `/` и (если есть) `/efi`; swap-записей нет.
- `/dev/zram0` — swap в ОЗУ (zstd, приоритет 100, 50% RAM).
- XFCE запускается через LightDM; `startx` — запасной вход.
- Пароли временные: смените `passwd root` и `passwd user`.

---

## Gentoo install in a QEMU VM

This document has two stages:

1. Install a base console Gentoo on a 7 GiB virtual disk with the `vm-demo`
   demo stand.
2. Add minimal XFCE, NetworkManager, sound, power, udisks/polkit,
   sudo, microcode and zram with `install_xfce_vm_T430.sh`.

The result is the same system as on T430, but with `VIDEO_CARDS="intel"`
and the `modesetting` driver instead of NVIDIA.

Run all host commands from the repository root:

```sh
cd /path/to/gentoo-install
```

### 1. Host requirements

Check the tools:

```sh
command -v qemu-system-x86_64 qemu-img fakeroot mke2fs perl sha256sum tar xz
ls -l /dev/kvm
ls -l /boot/vmlinuz-6.1.0-16-amd64 /boot/initrd.img-6.1.0-16-amd64
ls -d /lib/modules/6.1.0-16-amd64
```

If you have another host kernel, change the paths in
`vm-demo/scripts/run-interactive.sh`, `run-interactive_T430.sh`,
`run-demo.sh` and `prepare-rootfs.sh` (`KERNEL_MODULES` variable).

You need about 12 GiB free space: `rootfs` (~2.4 GiB), temporary raw image
6–8 GiB, `base.qcow2` (~2 GiB), `target.qcow2` 7 GiB.

### 2. Stage3 and local wiki

Stage3 should already be in `vm-demo/cache`:

```sh
ls -lh vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
sha256sum vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Expected sum:
`d2839cc3e4063f5233d517fef6a4afc91cc39cdf6bcc1e51f70e904865fb1aec`.

If the file is missing, download it:

```sh
mkdir -p vm-demo/cache
wget -O vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  https://distfiles.gentoo.org/releases/amd64/autobuilds/20261227T170109Z/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

If you take a newer stage3, change the file name in `STAGE3` in
`vm-demo/scripts/prepare-rootfs.sh`.

The local wiki is needed by the profile generator. If `gentoo_wiki_pl_md`
does not exist, run from the repository root (needs internet and `cpanm`; the
script installs Perl modules into `scripts/local/` itself):

```sh
perl tools/gentoo-install-skills/scripts/fetch_gentoo_wiki.pl
```

Expected: a `gentoo_wiki_pl_md/` directory with `.md` files appears.

### 3. Build the live image and target disk

#### 3.1 Rootfs and images

```sh
sh vm-demo/scripts/prepare-rootfs.sh
```

The script:

- unpacks stage3 into `vm-demo/rootfs/`;
- copies profile scripts, wiki and stage3 into the image;
- creates `vm-demo/vm/base.img` (8 GiB, ext4) and `vm-demo/vm/target.qcow2`
  (8 GiB, empty).

Expected end of output:

```text
==> Building ext4 live image (fakeroot, mke2fs -d)
...
==> Creating empty 8 GiB target disk
Done.
```

Then build the bootable `base.qcow2` and a clean 7 GiB `target.qcow2`:

```sh
sh vm-demo/scripts/prepare-interactive.sh
```

Warning: the script **deletes** the old `vm-demo/vm/target.qcow2`. Save
what you need first. Expected output:

```text
==> Rebuilding live image and fresh target disk
...
-rw-r--r-- ... vm-demo/vm/base.qcow2
-rw-r--r-- ... vm-demo/vm/target.qcow2
```

#### 3.2 Add XFCE scripts to the live image

```sh
sh vm-demo/scripts/prepare-interactive_T430.sh
```

The script rebuilds `base.qcow2` (8 GiB) with T430 scripts and **does not change**
target disks. 8 GiB are needed so `emerge-webrsync` and live tools fit in the
live system. Expected end:

```text
Target disks were not modified or recreated.
```

### 4. Install the base console system

Start the live VM with a window:

```sh
DISPLAY=:0 XAUTHORITY=$HOME/.Xauthority sh vm-demo/scripts/run-interactive.sh
```

A window `Gentoo install skills - interactive` appears. Inside, root logs in
automatically, sets up the network and starts the questions. Wait 10–20 seconds.

#### 4.1 Profile answers

Press Enter to accept the value in `[brackets]`. For a list choice type one
word. For `yes/no` type `yes` or `no`.

| Question | Answer |
|---|---|
| Hostname | `chicagoist` |
| Timezone | `Europe/Berlin` |
| Computer form factor | `vm` |
| Init system | `openrc` |
| Enable multilib (amd64 only) | `yes` |
| Target disk for Gentoo | `/dev/vdb` |
| Bootloader | `grub` |
| Kernel mode | `binary` |
| Root filesystem | `ext4` |
| Encrypt root with LUKS | `no` |
| Swap type | `swapfile` |
| Swap size in GiB | `1` |
| Power goal | `balanced` |
| Power tool | `none` |
| Package build policy | `compile_core_binary_heavy` |
| Packages compiled from source | Enter (default list) |
| Packages installed as binary | Enter (default list) |
| Binary package source | `official` or `official+local` |
| MAKEOPTS | `-j4` |
| Parallel emerge jobs | `4` |
| System locale UTF-8 | `ru_RU.UTF-8` |
| LINGUAS | `ru` |
| Locales to generate | `ru_RU.UTF-8` |
| X11/Wayland keyboard layouts | `us,de,ru` |
| X11 keyboard options | `grp:rctrl_rshift_toggle` |
| Console keymap | `us` |
| Console font | `ter-v16n` |
| Desktop environment / compositor | `console` |
| Login shell | `bash` |
| Extra packages to install | Enter (or `-`) |
| Extra global USE flags | Enter (or `-`) |

Important: choose `Desktop environment: console`. Otherwise desktop questions
appear and Xorg enters the install too early.

On the `Review of answers` screen press Enter. The script validates the profile
(`Result: PASS`) and asks:
`Install Gentoo on /dev/vdb using this profile?` — press Enter.

#### 4.2 What happens next

1. `install_from_profile.pl` partitions `/dev/vdb` (MBR, one ext4 partition),
   unpacks stage3, writes hostname, timezone, locale, keymap, `make.conf`,
   binhost and fstab with `/swapfile`.
2. `continue-real-install.sh` starts automatically. You have 20 seconds:
   press Enter to start right away.
3. In chroot the script runs `emerge-webrsync`, selects the OpenRC profile,
   updates `@world`, installs `gentoo-kernel-bin`, GRUB and `dhcpcd`.
4. The script asks for LOGIN NAME and PASSWORD twice:
   - login: for example `user`;
   - password: for example `gentoo` (input is hidden);
   - then confirm the login with `y`.
5. `Password accepted for user '...'` appears, then `REAL_INSTALL_OK` and
   `REAL INSTALL COMPLETE`.
6. The live VM unmounts the disk and powers off (after 10 seconds or on Enter).

Logs inside the live VM:

- `/root/project/install.log` — first stage;
- `/root/project/real-install.log` — chroot stage.

After stage 4, `/dev/vdb1` has a bootable console Gentoo with GRUB BIOS
and a 1 GiB `/swapfile`. The swapfile and `swap` service are replaced by zram
in the next stage.

### 5. Add minimal XFCE and zram

`install_xfce_vm_T430.sh` runs in the live system when the target disk is
connected as `/dev/vdb1`. It mounts the target in `/mnt/gentoo`, copies
`install_desktop_T430.sh`, sets `VIDEO_CARDS="intel"` and `modesetting`
and starts the XFCE install inside chroot.

Start the live VM with `base.qcow2` and `target.qcow2`, but with a root shell
on screen:

```sh
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 4096 \
  -kernel /boot/vmlinuz-6.1.0-16-amd64 \
  -initrd /boot/initrd.img-6.1.0-16-amd64 \
  -append "root=/dev/vda rw rootfstype=ext4 console=tty0 init=/bin/bash" \
  -drive "file=$PWD/vm-demo/vm/base.qcow2,if=virtio,format=qcow2" \
  -drive "file=$PWD/vm-demo/vm/target.qcow2,if=virtio,format=qcow2" \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -vga std -display gtk -name "Gentoo T430 XFCE install" -no-reboot
```

A `bash` shell appears in the QEMU window. First prepare the network and the
live image file systems:

```sh
mount -t proc proc /proc
mount -t sysfs sys /sys
mount -t devtmpfs dev /dev
modprobe virtio_net 2>/dev/null || true
ip link set eth0 up
ip addr add 10.0.2.15/24 dev eth0
ip route add default via 10.0.2.2
rc-service dhcpcd stop 2>/dev/null || true
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf
ping -c 1 distfiles.gentoo.org
```

Then start the XFCE install:

```sh
sh /root/install_xfce_vm_T430.sh
```

The script runs `### minimal desktop install start ...` and inside chroot:

- writes `/etc/portage/package.use/T430_xfce` and microcode, Ubuntu and `linux-firmware` licenses;
- installs Xorg, XFCE, Thunar, NetworkManager, `nm-applet`, `wpa_supplicant`,
  `iw`, polkit, `xfce4-polkit`, udisks, gvfs, `thunar-volman`, tumbler,
  `elementary-xfce-icon-theme`, sudo, PulseAudio, `xfce4-pulseaudio-plugin`,
  `pavucontrol`, `xfce4-xkb-plugin`, `bluez`, `blueman`, `ubuntu-font-family`,
  `xfce4-power-manager`, upower, `xfce4-battery-plugin`, `xfce4-screensaver`,
  chrony, `intel-microcode`, `sys-kernel/linux-firmware`, `zram-init`,
  `x11-misc/lightdm`, `x11-misc/lightdm-gtk-greeter`, `xfce-base/xfdesktop`,
  `app-misc/fastfetch`, `net-misc/openssh`, `net-firewall/ufw`, and
  development tools: `dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`,
  `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`;
- creates the XFCE panel with dock, volume, layout, network (`nm-applet`),
  Bluetooth (`blueman-applet`), battery and clock; installs Ubuntu fonts,
  `xfdesktop` with stretched wallpapers `vim-cheatsheet.png` (English by
  default) and `vim-cheatsheet-ru.png`, config `/etc/fastfetch/config.jsonc`;
- configures SSH on port 44 (`PermitRootLogin no`) and UFW: incoming denied,
  outgoing allowed (browser, mail, torrents, messengers, Zoom, etc.),
  only SSH `44/tcp` is open;
- removes `/swapfile`, removes swap from fstab and runlevel;
- writes `/etc/conf.d/zram-init` and enables `zram-init` in `default`;
- configures LightDM (`/etc/lightdm/lightdm.conf`, `DISPLAYMANAGER="lightdm"`)
  with `user-session=xfce` and `session-wrapper=/etc/lightdm/Xsession`
  (Gentoo has no `lightdm-session`), installs `sys-apps/dbus` with USE `X`
  (adds `/etc/X11/xinit/xinitrc.d/80-dbus` and the D-Bus session bus)
  and `display-manager` in `default`; `.xinitrc` runs
  `dbus-launch --exit-with-session startxfce4`;
- enables services `dbus`, `display-manager`, `NetworkManager`, `bluetooth`,
  `chronyd`, `thinkfan`, `local`, `elogind` in `boot`, disables `dhcpcd`;
- adds `user` to groups `wheel audio cdrom video usb input plugdev bluetooth`;
- creates `/etc/sudoers.d/10-wheel` for `%wheel`;
- rebuilds GRUB if `/boot/intel-uc.img` appeared;
- cleans the binhost cache and `/var/tmp/portage`.

Expected end:

```text
T430_DESKTOP_INSTALL_OK
### minimal desktop install done rc=0
```

If building from source, this can take noticeable time. In the current
VM with 3 GiB RAM and about 1.7 GiB free the full install did not fit;
you need at least 4–5 GiB free on the root. If space is low, resize
`target.qcow2` before the install (for example, 15–20 GiB).

After it finishes, in the live shell run:

```sh
sync
umount -R /mnt/gentoo 2>/dev/null || true
poweroff -f
```

### 6. First boot of the installed VM

Start only the target disk:

```sh
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 3072 \
  -drive "file=$PWD/vm-demo/vm/target.qcow2,if=virtio,format=qcow2" \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -vga std -display gtk -name "Gentoo T430 VM" -no-reboot
```

Or use the ready script and set the disk with a variable:

```sh
T430_TARGET_DISK=$PWD/vm-demo/vm/target.qcow2 \
  sh vm-demo/scripts/run-target-gui_T430.sh
```

Press Enter in the GRUB menu. After boot the LightDM window appears:

- `user` / `gentoo` — LightDM starts XFCE;
- fallback console login: `user` / `gentoo`, then `startx`;
- or `root` / `gentoo`.

Expected: XFCE desktop, panel, "Applications" menu and Thunar. Full
checklist — in [verification.md](verification.md).

### 7. If an archive of an installed VM already exists

Older local builds may still have the compressed image
`vm-demo/vm/target-console-installed-2026-12-29.qcow2` (not in Git).
With it you can skip stage 4 and run stages 3.2, 5 and 6 directly, attaching
this file as `/dev/vdb` (instead of `target.qcow2`) or as the only disk
in step 6. Check integrity:

```sh
qemu-img check vm-demo/vm/target-console-installed-2026-12-29.qcow2
```

Expected: `No errors were found on the image.`

### 8. Result

- `/dev/vda1` (in the live system `/dev/vdb1`) — ext4, label `gentoo_root`.
- fstab contains only `/` and (if present) `/efi`; no swap entries.
- `/dev/zram0` — swap in RAM (zstd, priority 100, 50% RAM).
- XFCE starts via LightDM; `startx` is a fallback.
- Passwords are temporary: change `passwd root` and `passwd user`.

