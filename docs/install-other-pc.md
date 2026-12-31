# Установка Gentoo на другой компьютер / Gentoo install on another computer

[Русский](#установка-gentoo-на-другой-компьютер) | [English](#gentoo-install-on-another-computer)

## Установка Gentoo на другой компьютер

Скрипты T430 нельзя запускать на произвольной машине: установщик T430 проверяет
модель, ставит NVIDIA 390.157, thinkfan и microcode Intel. Для другого
компьютера используйте эту инструкцию: она повторяет официальный Gentoo
Handbook, а профиль и полезные файлы можно взять из репозитория.

## 1. Собрать факты и профиль (необязательно, но полезно)

Скрипты профиля помогут выбрать параметры (архитектура, init, swap, ФС,
пакеты). Они работают на любой Linux-системе с Perl.

В каталоге репозитория:

```sh
perl tools/gentoo-install-skills/scripts/collect_system_info.pl --out system_info.json
perl tools/gentoo-install-skills/scripts/gentoo_profile.pl --interactive \
  --system-info system_info.json --out gentoo_profile.json
perl tools/gentoo-install-skills/scripts/gentoo_profile.pl --validate gentoo_profile.json
```

Если нужна локальная wiki для подсказок:

```sh
perl tools/gentoo-install-skills/scripts/fetch_gentoo_wiki.pl
```

Профиль — это JSON-план. Он не размечает диск и не запускает `emerge`.
Пример готового профиля: `vmdemo-profile.json` (VM) и
`vmdemo-profile_T430.json` (T430). Для своего компьютера создайте отдельный
файл, не переписывая примеры.

Затем можно автоматически сгенерировать полный установочный комплект
(разметка, stage3, chroot, GRUB, минимальный XFCE с LightDM, панель с
виджетами сети/Bluetooth/звука/раскладки, шрифты Ubuntu, обои Vim, zram):

```sh
perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
  --profile gentoo_profile.json --system-info system_info.json \
  --out gentoo-install-bundle --username user
```

Проверьте сгенерированные скрипты (`bash -n gentoo-install-bundle/scripts/*.sh`)
и адаптируйте драйверы/прошивки под своё железо по навыку
`tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md`. Генератор
создаёт каркас под OpenRC + GRUB и поддерживает ext4/btrfs/xfs, zram/swapfile/
swap-раздел, `gentoo-kernel-bin`/`gentoo-kernel`/ручное ядро. Для systemd,
Wayland-композиторов (KDE/GNOME/Sway) и других загрузчиков используйте
соответствующие разделы wiki и правьте сгенерированные скрипты вручную.

Навыки для LLM-агента:

- `gentoo-prepare-data` — собрать `system_info.json` и локальную wiki;
- `gentoo-install-profile` — задать вопросы и получить проверенный профиль;
- `gentoo-install-generate` — сгенерировать и адаптировать установочный
  комплект под конкретный компьютер.

## 2. Загрузить live-систему

1. Скачайте официальный Gentoo live ISO amd64 и запишите на USB.
2. Загрузитесь с USB. Для UEFI включите режим UEFI в firmware.
3. Проверьте режим загрузки:

```sh
[ -d /sys/firmware/efi ] && echo "UEFI" || echo "BIOS"
```

4. Проверьте сеть и время:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
date -u
```

Если время неверное, установите его (в live-системе обычно есть chrony):

```sh
rc-service chronyd start 2>/dev/null || chronyd -q 'pool pool.ntp.org iburst'
```

5. Определите целевой диск:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS
```

Запомните имя: `/dev/sdX` или `/dev/nvme0n1`. Все команды ниже используют
`/dev/sdX`; замените на своё.

## 3. Разметка и файловые системы

### Вариант A. UEFI GPT, ext4, без swap-раздела (как T430)

Схема:

```text
/dev/sdX1  512 MiB  FAT32 ESP  /efi
/dev/sdX2  остаток  ext4       /
```

Разметка через `fdisk`:

```sh
fdisk /dev/sdX
# g            - новая GPT-таблица
# n, Enter, 512M - раздел 1
# t, 1, ef00   - тип EFI System
# n, Enter, Enter - раздел 2 на весь остаток
# w            - записать
partx -u /dev/sdX
```

Проверка:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS /dev/sdX
```

Форматирование и монтирование:

```sh
mkfs.vfat -F 32 -n ESP /dev/sdX1
mkfs.ext4 -F -L gentoo-root /dev/sdX2
mkdir -p /mnt/gentoo
mount /dev/sdX2 /mnt/gentoo
mkdir -p /mnt/gentoo/efi
mount /dev/sdX1 /mnt/gentoo/efi
```

### Вариант B. BIOS MBR, ext4

```sh
fdisk /dev/sdX
# o            - новая MBR-таблица
# n, p, 1, Enter, Enter - один раздел на весь диск
# w
partx -u /dev/sdX
mkfs.ext4 -F -L gentoo-root /dev/sdX1
mkdir -p /mnt/gentoo
mount /dev/sdX1 /mnt/gentoo
```

### Вариант C. UEFI GPT, btrfs

Схема как у T430 btrfs: ESP 512 MiB + btrfs-раздел с подразделами
`@`, `@home`, `@snapshots`, `@var_log`. Порядок команд:

```sh
mkfs.vfat -F 32 -n ESP /dev/sdX1
mkfs.btrfs -f -L gentoo-root /dev/sdX2
mount /dev/sdX2 /mnt/gentoo
for sv in @ @home @snapshots @var_log; do
  btrfs subvolume create "/mnt/gentoo/$sv"
done
btrfs subvolume set-default /mnt/gentoo/@
umount /mnt/gentoo
mkdir -p /mnt/gentoo/{home,.snapshots,var/log,efi}
O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -t btrfs -o "subvol=@,$O" /dev/sdX2 /mnt/gentoo
mount -t btrfs -o "subvol=@home,$O" /dev/sdX2 /mnt/gentoo/home
mount -t btrfs -o "subvol=@snapshots,$O" /dev/sdX2 /mnt/gentoo/.snapshots
mount -t btrfs -o "subvol=@var_log,$O" /dev/sdX2 /mnt/gentoo/var/log
mount /dev/sdX1 /mnt/gentoo/efi
```

## 4. Stage3 и chroot

Скачайте stage3 amd64 OpenRC с `https://distfiles.gentoo.org/releases/amd64/autobuilds/`
(файл `stage3-amd64-openrc-*.tar.xz`) и распакуйте:

```sh
cd /mnt/gentoo
tar xpvf /path/to/stage3-amd64-openrc-*.tar.xz --xattrs-include='*.*' --numeric-owner
cp -L /etc/resolv.conf /mnt/gentoo/etc/resolv.conf
mount --rbind /dev /mnt/gentoo/dev
mount --rbind /proc /mnt/gentoo/proc
mount --rbind /sys /mnt/gentoo/sys
mount --rbind /run /mnt/gentoo/run
chroot /mnt/gentoo /bin/bash
source /etc/profile
export PS1="(chroot) $PS1"
```

## 5. Настройка внутри chroot

### 5.1 Дерево Portage и профиль

```sh
emerge-webrsync
eselect profile list
eselect profile set <номер базового профиля amd64 OpenRC>
```

Для обычного UEFI-ПК без рабочего стола подойдёт базовый профиль
`default/linux/amd64/23.0` (без systemd, desktop, gnome, plasma).
Проверьте выбор:

```sh
eselect profile show
env-update && source /etc/profile
```

### 5.2 make.conf и binhost

Определите флаги CPU:

```sh
emerge --ask app-portage/cpuid2cpuflags
cpuid2cpuflags
```

Отредактируйте `/etc/portage/make.conf`:

```sh
nano /etc/portage/make.conf
```

Пример:

```sh
COMMON_FLAGS="-O2 -pipe -march=native"
CFLAGS="${COMMON_FLAGS}"
CXXFLAGS="${COMMON_FLAGS}"
MAKEOPTS="-j4"
EMERGE_DEFAULT_OPTS="--jobs=4 --load-average=4"
CPU_FLAGS_X86="mmx sse sse2 ..."   # вставьте вывод cpuid2cpuflags
VIDEO_CARDS="intel"               # или amdgpu, nouveau, nvidia
INPUT_DEVICES="libinput"
GRUB_PLATFORMS="efi-64"           # для UEFI; "pc" для BIOS
```

Включите официальный binhost (бинарные пакеты) в
`/etc/portage/binrepos.conf/gentoo.conf`:

```sh
mkdir -p /etc/portage/binrepos.conf
cat > /etc/portage/binrepos.conf/gentoo.conf <<'EOF'
[gentoo]
priority = 1
sync-uri = https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64
location = /var/cache/binhost/gentoo
verify-signature = true
EOF
```

### 5.3 Обновление и пакеты

```sh
emerge --ask --verbose --update --deep --newuse @world
```

Для простого старта можно взять готовое ядро:

```sh
emerge --ask --getbinpkg --binpkg-respect-use=y \
  sys-kernel/gentoo-kernel-bin sys-boot/grub
```

Или собрать своё ядро:

```sh
emerge --ask sys-kernel/gentoo-sources
cd /usr/src/linux
make menuconfig
make -j4 && make modules_install
make install
```

Для минимального XFCE можно взять список пакетов из
`vm-demo/scripts/install_desktop_T430.sh`, но **адаптируйте его**:

- уберите `x11-drivers/nvidia-drivers` и `sys-firmware/intel-microcode`,
  если у вас нет NVIDIA и Intel соответственно;
- уберите `app-laptop/thinkfan`, если это не ThinkPad;
- измените `VIDEO_CARDS` в `make.conf` и удалите строки USE для NVIDIA;
- проверьте блок `package.use/T430_xfce`: он написан под T430 и может
  конфликтовать с вашим железом.

Установите только нужные пакеты:

```sh
emerge --ask --getbinpkg --binpkg-respect-use=y \
  net-misc/networkmanager gnome-extra/nm-applet \
  net-wireless/wpa_supplicant net-wireless/iw \
  net-wireless/bluez net-wireless/blueman \
  media-sound/pavucontrol xfce-extra/xfce4-xkb-plugin \
  media-fonts/ubuntu-font-family \
  sys-auth/polkit sys-fs/udisks gnome-base/gvfs \
  app-admin/sudo sys-block/zram-init \
  dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
  dev-util/pkgconf dev-debug/strace sys-process/lsof
```

Пакеты `dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`, `dev-build/cmake`,
`dev-util/pkgconf`, `dev-debug/strace` и `sys-process/lsof` входят в базовый
набор утилит разработки. Для консольной системы без XFCE установите их
отдельно:

```sh
emerge --ask --getbinpkg --binpkg-respect-use=y \
  dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
  dev-util/pkgconf dev-debug/strace sys-process/lsof
```

Если нужны Bluetooth и Bluetooth-аудио, включите USE `bluetooth` у
`media-sound/pulseaudio-daemon`, добавьте `user`/своего пользователя в
группу `bluetooth` и выполните `rc-update add bluetooth default`.
Готовую панель, обои и настройки шрифтов Ubuntu можно взять из
`assets/T430/` (`xfce4-panel.xml`, `xfce4-desktop.xml`, `xsettings.xml`,
`vim-cheatsheet.png`, `vim-cheatsheet-ru.png`, `fastfetch.jsonc`).

### 5.4 fstab, zram, сервисы, пользователь

Узнайте UUID:

```sh
blkid /dev/sdX1 /dev/sdX2
```

Создайте `/etc/fstab` по образцу. Для UEFI ext4:

```sh
cat > /etc/fstab <<'EOF'
UUID=<UUID-корня>  /     ext4  defaults,noatime  0 1
UUID=<UUID-ESP>    /efi  vfat  defaults,noatime  0 2
EOF
```

Для btrfs добавьте строки `/`, `/home`, `/.snapshots`, `/var/log` с
`subvol=@...` и опциями из раздела 3C. Для BIOS уберите строку `/efi`.

Настройте zram так же, как на T430 (подробно — в [zram.md](zram.md)):

```sh
cat > /etc/conf.d/zram-init <<'EOF'
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
EOF
rc-update add zram-init default
```

Сервисы и пользователь:

```sh
emerge --ask app-admin/sudo
rc-update add NetworkManager default
rc-update add dbus default
rc-update add elogind boot
# polkitd в новом Gentoo запускается через D-Bus; включайте сервис только если есть /etc/init.d/polkitd
[ -x /etc/init.d/polkitd ] && rc-update add polkitd default
rc-update add chronyd default
useradd -m -G wheel,audio,video,plugdev,cdrom,usb,input -s /bin/bash youruser
passwd youruser
passwd root
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel
```

### 5.5 Загрузчик

UEFI:

```sh
mkdir -p /efi
grep -q ' /efi ' /proc/mounts || mount /efi
emerge --ask sys-boot/grub
grub-install --target=x86_64-efi --efi-directory=/efi \
  --bootloader-id=gentoo --removable
grub-mkconfig -o /boot/grub/grub.cfg
```

BIOS:

```sh
emerge --ask sys-boot/grub
grub-install --target=i386-pc /dev/sdX
grub-mkconfig -o /boot/grub/grub.cfg
```

Проверьте, что в `grub.cfg` есть строка с ядром:

```sh
grep -n 'vmlinuz' /boot/grub/grub.cfg
```

## 6. Перезагрузка и проверка

```sh
exit
umount -R /mnt/gentoo
sync
reboot
```

После входа проверьте:

```sh
hostname
locale
ip -brief addr
swapon --show
zramctl
findmnt /
```

Ожидается:

- hostname и локаль совпадают с настройками;
- сеть работает;
- `swapon --show` показывает `/dev/zram0` и не показывает файл или раздел;
- корень смонтирован с нужными опциями.

Если ставите XFCE, установите `x11-misc/lightdm` и
`x11-misc/lightdm-gtk-greeter`, включите `display-manager` в `default` и
`dbus` в `default`. Добавьте `sys-apps/dbus X` в `package.use` (даёт
`/etc/X11/xinit/xinitrc.d/80-dbus` и автозапуск сессионной шины) и строку
`session-wrapper=/etc/lightdm/Xsession` в `/etc/lightdm/lightdm.conf`
(в Gentoo нет `lightdm-session`). Для входа через `startx` используйте
`.xinitrc` с `exec dbus-launch --exit-with-session startxfce4` — как на T430.

## 7. Чем отличается от T430

| Параметр | T430 | Другой ПК |
|---|---|---|
| Ядро | `gentoo-sources-6.1.196` (закреплено), ручная сборка | `gentoo-kernel-bin` или своё |
| Видео | Intel HD 4000 + NVIDIA 390.157 | Ваши `VIDEO_CARDS` |
| Microcode | Intel | Intel или AMD |
| Fan | thinkfan, `thinkpad_acpi` | Не нужен или свой |
| ESP | 512 MiB `/efi` | 512 MiB `/efi` для UEFI |
| Swap | zram | zram (или свой вариант) |

Если вам нужна автоматизация установки на другой ПК, адаптируйте
`vm-demo/scripts/install_from_profile_T430.pl` под своё железо в отдельной
ветке или скрипте. Не запускайте его как есть: он проверяет модель T430.

---

## Gentoo install on another computer

Do not run the T430 scripts on an arbitrary machine: the T430 installer checks
the model, installs NVIDIA 390.157, thinkfan and Intel microcode. For another
computer use this guide: it follows the official Gentoo Handbook, and you can
take the profile and useful files from the repository.

### 1. Collect facts and a profile (optional, but useful)

The profile scripts help choose settings (architecture, init, swap, FS,
packages). They work on any Linux system with Perl.

In the repository directory:

```sh
perl tools/gentoo-install-skills/scripts/collect_system_info.pl --out system_info.json
perl tools/gentoo-install-skills/scripts/gentoo_profile.pl --interactive \
  --system-info system_info.json --out gentoo_profile.json
perl tools/gentoo-install-skills/scripts/gentoo_profile.pl --validate gentoo_profile.json
```

If you need the local wiki for hints:

```sh
perl tools/gentoo-install-skills/scripts/fetch_gentoo_wiki.pl
```

The profile is a JSON plan. It does not partition a disk and does not run `emerge`.
Example ready profiles: `vmdemo-profile.json` (VM) and
`vmdemo-profile_T430.json` (T430). For your own computer create a separate
file and do not overwrite the examples.

Then you can generate a full install bundle automatically
(partitioning, stage3, chroot, GRUB, minimal XFCE with LightDM, panel with
network/Bluetooth/sound/layout widgets, Ubuntu fonts, Vim wallpapers, zram):

```sh
perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
  --profile gentoo_profile.json --system-info system_info.json \
  --out gentoo-install-bundle --username user
```

Check the generated scripts (`bash -n gentoo-install-bundle/scripts/*.sh`)
and adapt drivers/firmware to your hardware with the skill
`tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md`. The generator
creates a skeleton for OpenRC + GRUB and supports ext4/btrfs/xfs, zram/swapfile/
swap partition, `gentoo-kernel-bin`/`gentoo-kernel`/manual kernel. For systemd,
Wayland compositors (KDE/GNOME/Sway) and other boot loaders use the
relevant wiki pages and edit the generated scripts by hand.

LLM agent skills:

- `gentoo-prepare-data` — collect `system_info.json` and the local wiki;
- `gentoo-install-profile` — ask questions and get a validated profile;
- `gentoo-install-generate` — generate and adapt the install bundle to
  the specific computer.

### 2. Boot the live system

1. Download the official Gentoo live ISO amd64 and write it to a USB drive.
2. Boot from the USB drive. For UEFI enable UEFI mode in firmware.
3. Check the boot mode:

```sh
[ -d /sys/firmware/efi ] && echo "UEFI" || echo "BIOS"
```

4. Check the network and time:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
date -u
```

If the time is wrong, set it (the live system usually has chrony):

```sh
rc-service chronyd start 2>/dev/null || chronyd -q 'pool pool.ntp.org iburst'
```

5. Find the target disk:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS
```

Remember the name: `/dev/sdX` or `/dev/nvme0n1`. All commands below use
`/dev/sdX`; replace it with yours.

### 3. Partitioning and file systems

#### Variant A. UEFI GPT, ext4, no swap partition (like T430)

Layout:

```text
/dev/sdX1  512 MiB  FAT32 ESP  /efi
/dev/sdX2  rest     ext4       /
```

Partitioning with `fdisk`:

```sh
fdisk /dev/sdX
# g            - new GPT table
# n, Enter, 512M - partition 1
# t, 1, ef00   - EFI System type
# n, Enter, Enter - partition 2 using the rest
# w            - write
partx -u /dev/sdX
```

Check:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS /dev/sdX
```

Format and mount:

```sh
mkfs.vfat -F 32 -n ESP /dev/sdX1
mkfs.ext4 -F -L gentoo-root /dev/sdX2
mkdir -p /mnt/gentoo
mount /dev/sdX2 /mnt/gentoo
mkdir -p /mnt/gentoo/efi
mount /dev/sdX1 /mnt/gentoo/efi
```

#### Variant B. BIOS MBR, ext4

```sh
fdisk /dev/sdX
# o            - new MBR table
# n, p, 1, Enter, Enter - one partition for the whole disk
# w
partx -u /dev/sdX
mkfs.ext4 -F -L gentoo-root /dev/sdX1
mkdir -p /mnt/gentoo
mount /dev/sdX1 /mnt/gentoo
```

#### Variant C. UEFI GPT, btrfs

Layout as T430 btrfs: 512 MiB ESP + btrfs partition with subvolumes
`@`, `@home`, `@snapshots`, `@var_log`. Command order:

```sh
mkfs.vfat -F 32 -n ESP /dev/sdX1
mkfs.btrfs -f -L gentoo-root /dev/sdX2
mount /dev/sdX2 /mnt/gentoo
for sv in @ @home @snapshots @var_log; do
  btrfs subvolume create "/mnt/gentoo/$sv"
done
btrfs subvolume set-default /mnt/gentoo/@
umount /mnt/gentoo
mkdir -p /mnt/gentoo/{home,.snapshots,var/log,efi}
O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -t btrfs -o "subvol=@,$O" /dev/sdX2 /mnt/gentoo
mount -t btrfs -o "subvol=@home,$O" /dev/sdX2 /mnt/gentoo/home
mount -t btrfs -o "subvol=@snapshots,$O" /dev/sdX2 /mnt/gentoo/.snapshots
mount -t btrfs -o "subvol=@var_log,$O" /dev/sdX2 /mnt/gentoo/var/log
mount /dev/sdX1 /mnt/gentoo/efi
```

### 4. Stage3 and chroot

Download stage3 amd64 OpenRC from `https://distfiles.gentoo.org/releases/amd64/autobuilds/`
(file `stage3-amd64-openrc-*.tar.xz`) and unpack it:

```sh
cd /mnt/gentoo
tar xpvf /path/to/stage3-amd64-openrc-*.tar.xz --xattrs-include='*.*' --numeric-owner
cp -L /etc/resolv.conf /mnt/gentoo/etc/resolv.conf
mount --rbind /dev /mnt/gentoo/dev
mount --rbind /proc /mnt/gentoo/proc
mount --rbind /sys /mnt/gentoo/sys
mount --rbind /run /mnt/gentoo/run
chroot /mnt/gentoo /bin/bash
source /etc/profile
export PS1="(chroot) $PS1"
```

### 5. Setup inside chroot

#### 5.1 Portage tree and profile

```sh
emerge-webrsync
eselect profile list
eselect profile set <base amd64 OpenRC profile number>
```

For a common UEFI PC without a desktop, the base profile
`default/linux/amd64/23.0` fits (no systemd, desktop, gnome, plasma).
Check the selection:

```sh
eselect profile show
env-update && source /etc/profile
```

#### 5.2 make.conf and binhost

Find the CPU flags:

```sh
emerge --ask app-portage/cpuid2cpuflags
cpuid2cpuflags
```

Edit `/etc/portage/make.conf`:

```sh
nano /etc/portage/make.conf
```

Example:

```sh
COMMON_FLAGS="-O2 -pipe -march=native"
CFLAGS="${COMMON_FLAGS}"
CXXFLAGS="${COMMON_FLAGS}"
MAKEOPTS="-j4"
EMERGE_DEFAULT_OPTS="--jobs=4 --load-average=4"
CPU_FLAGS_X86="mmx sse sse2 ..."   # paste the cpuid2cpuflags output
VIDEO_CARDS="intel"               # or amdgpu, nouveau, nvidia
INPUT_DEVICES="libinput"
GRUB_PLATFORMS="efi-64"           # for UEFI; "pc" for BIOS
```

Enable the official binhost (binary packages) in
`/etc/portage/binrepos.conf/gentoo.conf`:

```sh
mkdir -p /etc/portage/binrepos.conf
cat > /etc/portage/binrepos.conf/gentoo.conf <<'EOF'
[gentoo]
priority = 1
sync-uri = https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64
location = /var/cache/binhost/gentoo
verify-signature = true
EOF
```

#### 5.3 Update and packages

```sh
emerge --ask --verbose --update --deep --newuse @world
```

For a simple start you can use a ready kernel:

```sh
emerge --ask --getbinpkg --binpkg-respect-use=y \
  sys-kernel/gentoo-kernel-bin sys-boot/grub
```

Or build your own kernel:

```sh
emerge --ask sys-kernel/gentoo-sources
cd /usr/src/linux
make menuconfig
make -j4 && make modules_install
make install
```

For minimal XFCE you can take the package list from
`vm-demo/scripts/install_desktop_T430.sh`, but **adapt it**:

- remove `x11-drivers/nvidia-drivers` and `sys-firmware/intel-microcode`
  if you have no NVIDIA and no Intel, respectively;
- remove `app-laptop/thinkfan` if it is not a ThinkPad;
- change `VIDEO_CARDS` in `make.conf` and remove NVIDIA USE lines;
- check the `package.use/T430_xfce` block: it is written for T430 and may
  conflict with your hardware.

Install only the needed packages:

```sh
emerge --ask --getbinpkg --binpkg-respect-use=y \
  net-misc/networkmanager gnome-extra/nm-applet \
  net-wireless/wpa_supplicant net-wireless/iw \
  net-wireless/bluez net-wireless/blueman \
  media-sound/pavucontrol xfce-extra/xfce4-xkb-plugin \
  media-fonts/ubuntu-font-family \
  sys-auth/polkit sys-fs/udisks gnome-base/gvfs \
  app-admin/sudo sys-block/zram-init \
  dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
  dev-util/pkgconf dev-debug/strace sys-process/lsof
```

The packages `dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`, `dev-build/cmake`,
`dev-util/pkgconf`, `dev-debug/strace` and `sys-process/lsof` are part of the base
development tools set. For a console system without XFCE install them
separately:

```sh
emerge --ask --getbinpkg --binpkg-respect-use=y \
  dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
  dev-util/pkgconf dev-debug/strace sys-process/lsof
```

If you need Bluetooth and Bluetooth audio, enable USE `bluetooth` on
`media-sound/pulseaudio-daemon`, add `user`/your user to group
`bluetooth` and run `rc-update add bluetooth default`.
The ready panel, wallpapers and Ubuntu font settings are in
`assets/T430/` (`xfce4-panel.xml`, `xfce4-desktop.xml`, `xsettings.xml`,
`vim-cheatsheet.png`, `vim-cheatsheet-ru.png`, `fastfetch.jsonc`).

#### 5.4 fstab, zram, services, user

Find the UUIDs:

```sh
blkid /dev/sdX1 /dev/sdX2
```

Create `/etc/fstab` following the sample. For UEFI ext4:

```sh
cat > /etc/fstab <<'EOF'
UUID=<root-UUID>  /     ext4  defaults,noatime  0 1
UUID=<ESP-UUID>   /efi  vfat  defaults,noatime  0 2
EOF
```

For btrfs add lines for `/`, `/home`, `/.snapshots`, `/var/log` with
`subvol=@...` and the options from section 3C. For BIOS remove the `/efi` line.

Set up zram as on T430 (details in [zram.md](zram.md)):

```sh
cat > /etc/conf.d/zram-init <<'EOF'
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
EOF
rc-update add zram-init default
```

Services and user:

```sh
emerge --ask app-admin/sudo
rc-update add NetworkManager default
rc-update add dbus default
rc-update add elogind boot
# polkitd in new Gentoo starts via D-Bus; enable the service only if /etc/init.d/polkitd exists
[ -x /etc/init.d/polkitd ] && rc-update add polkitd default
rc-update add chronyd default
useradd -m -G wheel,audio,video,plugdev,cdrom,usb,input -s /bin/bash youruser
passwd youruser
passwd root
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel
```

#### 5.5 Boot loader

UEFI:

```sh
mkdir -p /efi
grep -q ' /efi ' /proc/mounts || mount /efi
emerge --ask sys-boot/grub
grub-install --target=x86_64-efi --efi-directory=/efi \
  --bootloader-id=gentoo --removable
grub-mkconfig -o /boot/grub/grub.cfg
```

BIOS:

```sh
emerge --ask sys-boot/grub
grub-install --target=i386-pc /dev/sdX
grub-mkconfig -o /boot/grub/grub.cfg
```

Check that `grub.cfg` has a kernel line:

```sh
grep -n 'vmlinuz' /boot/grub/grub.cfg
```

### 6. Reboot and check

```sh
exit
umount -R /mnt/gentoo
sync
reboot
```

After login check:

```sh
hostname
locale
ip -brief addr
swapon --show
zramctl
findmnt /
```

Expected:

- hostname and locale match the settings;
- network works;
- `swapon --show` shows `/dev/zram0` and no swapfile or swap partition;
- root is mounted with the needed options.

If you install XFCE, install `x11-misc/lightdm` and
`x11-misc/lightdm-gtk-greeter`, enable `display-manager` in `default` and
`dbus` in `default`. Add `sys-apps/dbus X` to `package.use` (adds
`/etc/X11/xinit/xinitrc.d/80-dbus` and session bus autolaunch) and the line
`session-wrapper=/etc/lightdm/Xsession` to `/etc/lightdm/lightdm.conf`
(Gentoo has no `lightdm-session`). For `startx` login use `.xinitrc` with
`exec dbus-launch --exit-with-session startxfce4` — as on T430.

### 7. Differences from T430

| Setting | T430 | Another PC |
|---|---|---|
| Kernel | `gentoo-sources-6.1.196` (pinned), manual build | `gentoo-kernel-bin` or your own |
| Video | Intel HD 4000 + NVIDIA 390.157 | Your `VIDEO_CARDS` |
| Microcode | Intel | Intel or AMD |
| Fan | thinkfan, `thinkpad_acpi` | Not needed or your own |
| ESP | 512 MiB `/efi` | 512 MiB `/efi` for UEFI |
| Swap | zram | zram (or your variant) |

If you need automated install on another PC, adapt
`vm-demo/scripts/install_from_profile_T430.pl` to your hardware in a separate
branch or script. Do not run it as is: it checks the T430 model.

