# Установка Gentoo на ThinkPad T430 / Gentoo install on ThinkPad T430

[Русский](#установка-gentoo-на-thinkpad-t430) | [English](#gentoo-install-on-thinkpad-t430)

## Установка Gentoo на ThinkPad T430

Инструкция для реального ThinkPad T430. Установщик создаёт UEFI GPT:
512 MiB FAT32 ESP в `/efi` и корневой раздел ext4 или btrfs. Swap — только
zram в ОЗУ, отдельного swap-раздела и swapfile нет.

**Внимание:** скрипт `install_from_profile_T430.pl` полностью стирает
выбранный диск. Сделайте резервную копию данных.

## 0. Что понадобится

- Загрузочная Gentoo live-система amd64 (OpenRC), загруженная в UEFI.
- Интернет и DNS в live-системе.
- Файл `NVIDIA-Linux-x86_64-390.157.run` — 82 MiB, в Git не хранится.
- Stage3 tarball amd64 OpenRC.
- Копия этого репозитория на live-системе или USB-флешке.
- Свободное место на целевом корне: не меньше 4–5 GiB, лучше 10 GiB.
- В live-системе: `sys-fs/dosfstools`, `sys-fs/btrfs-progs` (для btrfs),
  `sys-apps/util-linux`, `perl`, `tar`, `xz`, `curl` или `wget`.

## 1. Загрузиться в UEFI и проверить live-систему

```sh
[ -d /sys/firmware/efi ] && echo "UEFI OK" || echo "BIOS mode - перезагрузитесь в UEFI"
```

Ожидается `UEFI OK`.

Проверьте сеть:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
```

Если DNS не работает, остановите `dhcpcd`: он может перезаписать
`resolv.conf`. Затем задайте DNS заново:

```sh
rc-service dhcpcd stop 2>/dev/null || true
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf
ping -c 1 distfiles.gentoo.org
```

Установите недостающие инструменты в live-системе (если их нет):

```sh
# Если в live-системе ещё нет дерева Portage (минимальный stage3):
emerge-webrsync
emerge --ask sys-fs/dosfstools sys-apps/util-linux
# только для btrfs:
emerge --ask sys-fs/btrfs-progs
```

Для `emerge-webrsync` в live-системе нужно свободное место: не меньше
8 GiB на корне. Если места меньше, увеличьте live-раздел или образ.

Для btrfs и FAT32 нужны `sfdisk`, `mkfs.vfat` и `btrfs` в `PATH`
(пакеты `sys-apps/util-linux`, `sys-fs/dosfstools`, `sys-fs/btrfs-progs`).

Проверьте диски и выберите целевой:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS
```

Ожидается список дисков; у T430 обычно `/dev/sda` (или `/dev/nvme0n1`).
Не выбирайте диск, с которого загружена live-система.

## 2. Подготовить репозиторий и файлы

На live-системе перейдите в каталог с репозиторием:

```sh
cd /path/to/gentoo-install
```

Скачайте stage3 (имя может быть свежее; тогда укажите его в команде ниже):

```sh
wget -O /root/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  https://distfiles.gentoo.org/releases/amd64/autobuilds/20261227T170109Z/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Положите файл драйвера NVIDIA в `assets/T430/`:

```sh
ls -lh assets/T430/NVIDIA-Linux-x86_64-390.157.run
```

Если файла нет, скачайте его с сайта NVIDIA (архив драйвера 390.157 для
Linux x86_64) и положите по этому пути. Без файла этап сборки NVIDIA не
пройдёт.

Проверьте профиль `vmdemo-profile_T430.json`:

- `target.target_disk` — должен совпадать с вашим диском (`/dev/sda` по
  умолчанию);
- `target.filesystem.root` — `ext4` или `btrfs`;
- `target.filesystem.swap` — `zram`;
- `target.boot_mode` — `uefi`.

Для NVMe или другого диска отредактируйте `target_disk`:

```sh
perl -MJSON::PP -e '
  local $/; my $f="vmdemo-profile_T430.json";
  open my $h,"<",$f or die; my $p=decode_json(<$h>); close $h;
  $p->{target}{target_disk}="/dev/nvme0n1";
  open my $o,">",$f or die; print $o JSON::PP->new->pretty->encode($p);
'
```

## 3. Этап 1: разметка, файловая система, stage3, конфиги

### 3.1 Вариант ext4 (по умолчанию)

```sh
perl vm-demo/scripts/install_from_profile_T430.pl \
  vmdemo-profile_T430.json /root/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

### 3.2 Вариант btrfs

```sh
perl vm-demo/scripts/install_from_profile_T430.pl \
  vmdemo-profile_T430.json /root/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  --fs=btrfs
```

В профиле также можно заранее указать `"root": "btrfs"`.

Для пробного запуска в QEMU добавьте флаг `--allow-vm`. На реальном T430
флаг не нужен: скрипт проверяет модель по DMI иначе откажется работать.

### 3.3 Что и как ожидать

Скрипт проверит, что модель — ThinkPad T430, и откажется работать на другой
машине (сообщение `this is not a ThinkPad T430`).

Ход работы и ключевые строки вывода:

```text
==> hardware check: ThinkPad T430 ... (T430)
==> target disk = /dev/sda (GPT: ESP 512 MiB + ext4 root, zram swap)
==> swap = zram in RAM (no swap partition/file)
### Partitioning /dev/sda (GPT)
==> partitions ready: /dev/sda1 (ESP), /dev/sda2 (ext4 root)
### Formatting filesystems
==> root UUID=...; ESP UUID=...; swap=zram
### Extracting stage3: /root/stage3-...
### Mounting /proc, /sys, /dev, /run for chroot
### Applying T430 profile values
...
### Unmounting and syncing
==> Stage 1 finished. Mount /mnt/gentoo again and run /root/real-install-chroot_T430.sh inside chroot.
```

Для btrfs дополнительно:

```text
### Creating btrfs subvolumes @, @home, @snapshots, @var_log
```

Скрипт создаёт:

- GPT: `/dev/sda1` — ESP 512 MiB, тип `ef00`; `/dev/sda2` — root;
- ext4-раздел с меткой `T430-root` или btrfs с подразделами
  `@`, `@home`, `@snapshots`, `@var_log`;
- `/etc/fstab` без swap:
  - ext4: `/` и `/efi`;
  - btrfs: `/`, `/home`, `/.snapshots`, `/var/log` с `subvol=@...` и `/efi`;
- `/etc/hostname`, `/etc/conf.d/hostname`, `/etc/hosts` (chicagoist);
- время `Europe/Berlin`, локаль `ru_RU.UTF-8`, `locale.gen`;
- клавиатуру `us,de,ru`, `grp:rctrl_rshift_toggle`, шрифт `ter-v16n`;
- `/etc/portage/make.conf`, binhost, `/etc/portage/binrepos.conf/gentoo.conf`;
- копии `assets/T430`, скриптов и payload в `/mnt/gentoo/root/T430-payload`
  и `/mnt/gentoo/root/`.

Код возврата 0 и последняя строка `Stage 1 finished...` означают успех.

## 4. Этап 2: chroot-установка

Скрипт этапа 1 размонтировал диск. Смонтируйте его снова.

### 4.1 ext4

```sh
mkdir -p /mnt/gentoo
mount /dev/sda2 /mnt/gentoo
mkdir -p /mnt/gentoo/efi
mount /dev/sda1 /mnt/gentoo/efi
```

### 4.2 btrfs

```sh
mkdir -p /mnt/gentoo
O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -t btrfs -o "subvol=@,$O" /dev/sda2 /mnt/gentoo
mount -t btrfs -o "subvol=@home,$O" /dev/sda2 /mnt/gentoo/home
mount -t btrfs -o "subvol=@snapshots,$O" /dev/sda2 /mnt/gentoo/.snapshots
mount -t btrfs -o "subvol=@var_log,$O" /dev/sda2 /mnt/gentoo/var/log
mount /dev/sda1 /mnt/gentoo/efi
```

### 4.3 Подготовка chroot

```sh
mount --rbind /dev /mnt/gentoo/dev
mount --rbind /proc /mnt/gentoo/proc
mount --rbind /sys /mnt/gentoo/sys
mount --rbind /run /mnt/gentoo/run
cp -L /etc/resolv.conf /mnt/gentoo/etc/resolv.conf
chroot /mnt/gentoo /bin/bash
```

В chroot:

```sh
export PS1="(chroot) $PS1"
bash /root/real-install-chroot_T430.sh
```

### 4.4 Что делает скрипт и что ожидать

1. Запускает `configure_T430_chroot.sh`: hostname, TZ, локаль, консоль,
   клавиатура, пользователь `user` с временным паролем `gentoo`,
   firmware, ядро 6.1.196, NVIDIA, thinkfan, zram, сервисы.
   Скрипт снимает маску и `~amd64` для `~sys-kernel/gentoo-sources-6.1.196`
   (допускается ревизия ebuild `-rN`, но upstream-версия строго 6.1.196)
   и маскирует все остальные версии ядра.
2. Синхронизирует дерево Portage (`emerge-webrsync` или `emerge --sync`).
3. Выбирает базовый OpenRC-профиль amd64.
4. Настраивает политику `@system` из исходников, остальное — из binhost.
5. Выполняет `emerge -vuDN @world`, ставит `thinkfan`, `terminus-font`,
   `linux-firmware`, `zram-init` (runlevel `default`), `grub`, `dhcpcd`
   (для начальной сети), `dosfstools`, `dracut` (для initramfs),
   при btrfs — `btrfs-progs`.
6. Собирает ядро `~sys-kernel/gentoo-sources-6.1.196` (upstream-версия
   закреплена; ревизия ebuild может быть `-rN`):

```sh
emerge --noreplace '~sys-kernel/gentoo-sources-6.1.196'
...
make -j4 bzImage modules
make modules_install
cp arch/x86/boot/bzImage /boot/vmlinuz-$(make -s kernelrelease)
dracut --force /boot/initramfs-$(make -s kernelrelease).img $(make -s kernelrelease)
```

Ожидается появление `/boot/vmlinuz-6.1.196*`, `/boot/System.map-6.1.196*`,
`/boot/initramfs-6.1.196*.img`.

**Важно:** ядро T430 заморожено на версии `6.1.196`. Обновление на другую
версию запрещено. Файл `/etc/portage/package.mask/T430_kernel_6_1_pin.conf`
блокирует остальные версии `gentoo-sources`; не удаляйте его и не меняйте
`6.1.196`. Ветка 6.1 уже не получает исправлений от upstream (EOL), но для
T430 это осознанный выбор: NVIDIA 390.157 работает только с этим ядром.

7. Собирает `x11-drivers/nvidia-drivers-390.157` из
   `/var/cache/distfiles/NVIDIA-Linux-x86_64-390.157.run`.
8. Запускает `install_desktop_T430.sh` — минимальный XFCE, LightDM с
   `lightdm-gtk-greeter`, NetworkManager
   с `nm-applet`, BlueZ + Blueman, PulseAudio + `pavucontrol`, питание,
   udisks/polkit, sudo, микроcode, `linux-firmware`, zram, шрифты Ubuntu.
   Скрипт также устанавливает готовую панель XFCE (`xfce4-xkb-plugin`,
   громкость, сеть, Bluetooth, батарея, часы) и обои с командами Vim.
   Скрипт включает `dbus` в `default`, `elogind` в `boot`,
   `display-manager` (`lightdm`) в `default`, а `zram-init` — в `default`.
   `sys-apps/dbus` собирается с USE `X`: это ставит
   `/etc/X11/xinit/xinitrc.d/80-dbus` и включает автозапуск сессионной шины.
   В `/etc/lightdm/lightdm.conf` записан `session-wrapper=/etc/lightdm/Xsession`:
   в Gentoo нет `lightdm-session`, и без этой строки LightDM сразу завершает
   сессию и снова показывает экран входа.
   Для входа через `startx` в `.xinitrc` используется
   `dbus-launch --exit-with-session startxfce4` — это исправляет старую
   ошибку `xfce4-session: Failed to register: Timeout was reached`.
   Скрипт также ставит `app-admin/sysklogd` (журнал `/var/log/messages`,
   сервис `sysklogd` в `default`), `app-portage/gentoolkit` (`eclean-dist`),
   пишет `logind-check-graphical=false` для NVIDIA и создаёт
   `/home/user/.ssh` с `authorized_keys`. `dracut` получает
   `/etc/dracut.conf.d/10-T430-i18n.conf` с `i18n_vars`, поэтому
   предупреждения `i18n_vars not set!` нет.
   Ожидается `T430_DESKTOP_INSTALL_OK`.
9. Ставит GRUB UEFI:

```sh
grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=gentoo --removable
grub-mkconfig -o /boot/grub/grub.cfg
```

В `grub.cfg` для закреплённого ядра есть `mem_sleep_default=deep`,
а также `intel-uc.img` и `initramfs-6.1.196-gentoo.img`, если они есть в
`/boot`.

10. Выполняет финальную проверку и печатает:

```text
T430_REAL_INSTALL_OK
```

Успех — код возврата 0 и строка `T430_REAL_INSTALL_OK` в конце. Если скрипт
сообщает `ERROR:`, исправьте причину (см. [troubleshooting.md](troubleshooting.md))
и запустите его повторно: скрипт рассчитан на повторный запуск.

## 5. Завершение и перезагрузка

Выйдите из chroot и размонтируйте диск:

```sh
exit
umount -R /mnt/gentoo
sync
reboot
```

Выньте USB-флешку. В firmware T430 (UEFI) выберите загрузку с диска
Gentoo. В меню GRUB нажмите Enter.

## 6. Первый вход

После загрузки запускается LightDM (`display-manager` в runlevel `default`).
В окне входа выберите пользователя `user`, пароль `gentoo` — LightDM
запустит сеанс XFCE.

Запасной вход из консоли: `user` / `gentoo`, затем `startx`
(`.xinitrc` сам запускает D-Bus и XFCE); или `root` / `gentoo`.

После входа на панели будут: меню, терминал, окна, значки сети и
Bluetooth (`nm-applet`, `blueman-applet`), громкость, раскладка, батарея и
часы. Обои — шпаргалка команд Vim на английском.

Сразу смените пароли:

```sh
passwd root
passwd user
```

Проверьте систему по чек-листу [verification.md](verification.md).

## 7. btrfs: что проверить

```sh
findmnt /
findmnt /home
findmnt /var/log
btrfs subvolume list /
btrfs subvolume show /
```

Ожидается:

- `/` смонтирован с `subvol=@`, `/home` — `subvol=@home`,
  `/var/log` — `subvol=@var_log`, `/.snapshots` — `subvol=@snapshots`;
- опции монтирования содержат `noatime`, `compress=zstd:3`, `ssd`,
  `discard=async`, `space_cache=v2`.

Снимки можно подключить позже через Snapper или Timeshift; подраздел
`@snapshots` уже готов.

## 8. Новые пакеты и оформление

Скрипт `install_desktop_T430.sh` ставит:

- `media-sound/pavucontrol` — регулятор громкости PulseAudio;
- `xfce-extra/xfce4-xkb-plugin` — виджет раскладки клавиатуры;
- `net-wireless/bluez`, `net-wireless/blueman` — Bluetooth и менеджер
  с виджетом в трее; сервис `bluetooth` включается в default;
- `gnome-extra/nm-applet` — значок сети/Wi-Fi и редактор подключений;
- `media-fonts/ubuntu-font-family` — шрифты Ubuntu и Ubuntu Mono;
- `x11-misc/lightdm`, `x11-misc/lightdm-gtk-greeter` — вход в XFCE через
  LightDM (`/etc/lightdm/lightdm.conf`, `/etc/conf.d/display-manager`);
- `sys-kernel/linux-firmware` — общий набор прошивок Wi-Fi, Bluetooth и GPU;
- `x11-apps/xrandr` — определение мониторов для обоев;
- утилиты разработки: `dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`,
  `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`.

Готовые файлы лежат в `assets/T430/`: `xfce4-panel.xml`,
`xfce4-desktop.xml`, `xsettings.xml`, `set-wallpaper_T430.sh`,
`vim-cheatsheet.png`, `vim-cheatsheet-ru.png`, `fastfetch.jsonc`. Проверка после входа:

```sh
command -v pavucontrol blueman-applet nm-applet bluetoothctl fastfetch lightdm
command -v ssh sshd ufw
git --version; vim --version | head -n 1; gdb --version | head -n 1
cmake --version | head -n 1; pkg-config --version; strace --version | head -n 1; lsof -v 2>&1 | head -n 1
rc-service display-manager status
rc-service dbus status
rc-service bluetooth status
rc-service sshd status
rc-service zram-init status
rc-update show | grep -E 'zram-init|display-manager'
ls /lib/firmware | head
ss -ltn | grep ':44 '
sudo ufw status verbose
groups | tr ' ' '\n' | grep -E 'bluetooth|wheel'
fastfetch
ls -l /etc/fastfetch/config.jsonc
fc-list | grep -i Ubuntu | head
```

Ожидается: команды найдены, LightDM, `dbus`, `bluetooth` и `sshd` (порт 44)
запущены, `zram-init` и `display-manager` включены в runlevel `default`,
каталог `/lib/firmware` заполнен, `zram-init` создал `/dev/zram0`,
UFW активен (входящие запрещены, исходящие разрешены, открыт только `44/tcp`),
в панели есть значки громкости, раскладки, сети и Bluetooth, шрифты Ubuntu установлены.

## 9. Обслуживание после установки

Выполните после первого входа и периодически:

```sh
eselect news read          # прочитать новости Portage
eselect news count
dispatch-conf              # обновить конфиги с .cfg файлами
eclean-dist --deep         # очистить старые исходники и бинарные пакеты
rc-service sysklogd status # журнал /var/log/messages
ls -l /var/log/messages
```

SSH-ключ (на клиенте, не на T430):

```sh
ssh-keygen -t ed25519
ssh-copy-id -p 44 user@<IP-T430>
ssh -p 44 user@<IP-T430>
```

Снимки btrfs (если корень на btrfs):

```sh
btrfs subvolume snapshot -r / /.snapshots/$(date +%F)
btrfs subvolume list /
```

Для автоматических снимков можно поставить Snapper или Timeshift.

Предупреждения, которые не требуют действий:

- `dracut: i18n_vars not set!` — исправлено файлом
  `/etc/dracut.conf.d/10-T430-i18n.conf`;
- конфликт `llvm-runtimes/libclc` — Portage сам ставит совместимый `libclc-22`;
- `wpa_supplicant: TKIP support disabled` — так задумано (TKIP небезопасен);
- `logind-check-graphical=false` для LightDM с NVIDIA уже записан в конфиг.

Ядро `6.1.196` не обновляйте: это закреплённая версия для T430.

## 10. Что не проверено

Скрипты `install_from_profile_T430.pl` и `real-install-chroot_T430.sh`
проверены на синтаксис и логику, но не запускались на каждом реальном T430.
Перед установкой на важный диск сначала проверьте процесс в VM.

---

## Gentoo install on ThinkPad T430

Guide for a real ThinkPad T430. The installer creates UEFI GPT:
512 MiB FAT32 ESP in `/efi` and an ext4 or btrfs root partition. Swap is
zram in RAM only; there is no swap partition and no swapfile.

**Warning:** `install_from_profile_T430.pl` fully erases the selected disk.
Back up your data.

### 0. What you need

- A bootable Gentoo live amd64 system (OpenRC) booted in UEFI mode.
- Internet and DNS in the live system.
- The file `NVIDIA-Linux-x86_64-390.157.run` — 82 MiB, not stored in Git.
- Stage3 tarball amd64 OpenRC.
- A copy of this repository on the live system or a USB flash drive.
- Free space on the target root: at least 4–5 GiB, better 10 GiB.
- In the live system: `sys-fs/dosfstools`, `sys-fs/btrfs-progs` (for btrfs),
  `sys-apps/util-linux`, `perl`, `tar`, `xz`, `curl` or `wget`.

### 1. Boot in UEFI and check the live system

```sh
[ -d /sys/firmware/efi ] && echo "UEFI OK" || echo "BIOS mode - reboot in UEFI"
```

Expected: `UEFI OK`.

Check the network:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
```

If DNS does not work, stop `dhcpcd`: it can rewrite `resolv.conf`. Then set
DNS again:

```sh
rc-service dhcpcd stop 2>/dev/null || true
printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf
ping -c 1 distfiles.gentoo.org
```

Install missing tools in the live system (if absent):

```sh
# If the live system has no Portage tree yet (minimal stage3):
emerge-webrsync
emerge --ask sys-fs/dosfstools sys-apps/util-linux
# btrfs only:
emerge --ask sys-fs/btrfs-progs
```

For btrfs and FAT32 you need `sfdisk`, `mkfs.vfat` and `btrfs` in `PATH`
(packages `sys-apps/util-linux`, `sys-fs/dosfstools`, `sys-fs/btrfs-progs`).
For `emerge-webrsync` the live system needs at least 8 GiB free on its root.
If there is less space, enlarge the live partition or image.
For `emerge-webrsync` the live system needs at least 8 GiB free on its root.
If there is less space, enlarge the live partition or image.

Check the disks and choose the target:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS
```

Expected: a disk list; on T430 usually `/dev/sda` (or `/dev/nvme0n1`).
Do not select the disk the live system booted from.

### 2. Prepare the repository and files

On the live system go to the repository directory:

```sh
cd /path/to/gentoo-install
```

Download stage3 (the file name may be newer; then use it in the command below):

```sh
wget -O /root/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  https://distfiles.gentoo.org/releases/amd64/autobuilds/20261227T170109Z/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Put the NVIDIA driver file in `assets/T430/`:

```sh
ls -lh assets/T430/NVIDIA-Linux-x86_64-390.157.run
```

If the file is missing, download it from the NVIDIA site (driver 390.157
for Linux x86_64) and put it at this path. Without the file the NVIDIA build
stage will fail.

Check the profile `vmdemo-profile_T430.json`:

- `target.target_disk` — must match your disk (`/dev/sda` by default);
- `target.filesystem.root` — `ext4` or `btrfs`;
- `target.filesystem.swap` — `zram`;
- `target.boot_mode` — `uefi`.

For NVMe or another disk edit `target_disk`:

```sh
perl -MJSON::PP -e '
  local $/; my $f="vmdemo-profile_T430.json";
  open my $h,"<",$f or die; my $p=decode_json(<$h>); close $h;
  $p->{target}{target_disk}="/dev/nvme0n1";
  open my $o,">",$f or die; print $o JSON::PP->new->pretty->encode($p);
'
```

### 3. Stage 1: partitioning, file system, stage3, configs

#### 3.1 ext4 variant (default)

```sh
perl vm-demo/scripts/install_from_profile_T430.pl \
  vmdemo-profile_T430.json /root/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

#### 3.2 btrfs variant

```sh
perl vm-demo/scripts/install_from_profile_T430.pl \
  vmdemo-profile_T430.json /root/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  --fs=btrfs
```

You can also set `"root": "btrfs"` in the profile in advance.

For a trial run in QEMU add `--allow-vm`. On a real T430 the flag is not
needed: the script checks the model via DMI and refuses otherwise.

#### 3.3 What to expect

The script checks that the model is a ThinkPad T430 and refuses to work on
another machine (message `this is not a ThinkPad T430`).

Progress and key output lines:

```text
==> hardware check: ThinkPad T430 ... (T430)
==> target disk = /dev/sda (GPT: ESP 512 MiB + ext4 root, zram swap)
==> swap = zram in RAM (no swap partition/file)
### Partitioning /dev/sda (GPT)
==> partitions ready: /dev/sda1 (ESP), /dev/sda2 (ext4 root)
### Formatting filesystems
==> root UUID=...; ESP UUID=...; swap=zram
### Extracting stage3: /root/stage3-...
### Mounting /proc, /sys, /dev, /run for chroot
### Applying T430 profile values
...
### Unmounting and syncing
==> Stage 1 finished. Mount /mnt/gentoo again and run /root/real-install-chroot_T430.sh inside chroot.
```

For btrfs also:

```text
### Creating btrfs subvolumes @, @home, @snapshots, @var_log
```

The script creates:

- GPT: `/dev/sda1` — 512 MiB ESP, type `ef00`; `/dev/sda2` — root;
- ext4 partition with label `T430-root` or btrfs with subvolumes
  `@`, `@home`, `@snapshots`, `@var_log`;
- `/etc/fstab` without swap:
  - ext4: `/` and `/efi`;
  - btrfs: `/`, `/home`, `/.snapshots`, `/var/log` with `subvol=@...` and `/efi`;
- `/etc/hostname`, `/etc/conf.d/hostname`, `/etc/hosts` (chicagoist);
- time zone `Europe/Berlin`, locale `ru_RU.UTF-8`, `locale.gen`;
- keyboard `us,de,ru`, `grp:rctrl_rshift_toggle`, font `ter-v16n`;
- `/etc/portage/make.conf`, binhost, `/etc/portage/binrepos.conf/gentoo.conf`;
- copies of `assets/T430`, scripts and payload in `/mnt/gentoo/root/T430-payload`
  and `/mnt/gentoo/root/`.

Return code 0 and the last line `Stage 1 finished...` mean success.

### 4. Stage 2: chroot install

The stage 1 script unmounted the disk. Mount it again.

#### 4.1 ext4

```sh
mkdir -p /mnt/gentoo
mount /dev/sda2 /mnt/gentoo
mkdir -p /mnt/gentoo/efi
mount /dev/sda1 /mnt/gentoo/efi
```

#### 4.2 btrfs

```sh
mkdir -p /mnt/gentoo
O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -t btrfs -o "subvol=@,$O" /dev/sda2 /mnt/gentoo
mount -t btrfs -o "subvol=@home,$O" /dev/sda2 /mnt/gentoo/home
mount -t btrfs -o "subvol=@snapshots,$O" /dev/sda2 /mnt/gentoo/.snapshots
mount -t btrfs -o "subvol=@var_log,$O" /dev/sda2 /mnt/gentoo/var/log
mount /dev/sda1 /mnt/gentoo/efi
```

#### 4.3 Prepare chroot

```sh
mount --rbind /dev /mnt/gentoo/dev
mount --rbind /proc /mnt/gentoo/proc
mount --rbind /sys /mnt/gentoo/sys
mount --rbind /run /mnt/gentoo/run
cp -L /etc/resolv.conf /mnt/gentoo/etc/resolv.conf
chroot /mnt/gentoo /bin/bash
```

In chroot:

```sh
export PS1="(chroot) $PS1"
bash /root/real-install-chroot_T430.sh
```

#### 4.4 What the script does and what to expect

1. Runs `configure_T430_chroot.sh`: hostname, TZ, locale, console,
   keyboard, user `user` with temporary password `gentoo`,
   firmware, kernel 6.1.196, NVIDIA, thinkfan, zram, services.
   The script unmasks and adds `~amd64` for `~sys-kernel/gentoo-sources-6.1.196`
   (ebuild revision `-rN` is allowed, but upstream version is strictly 6.1.196)
   and masks all other kernel versions.
2. Syncs the Portage tree (`emerge-webrsync` or `emerge --sync`).
3. Selects the base OpenRC amd64 profile.
4. Sets the policy: `@system` from source, the rest from binhost.
5. Runs `emerge -vuDN @world`, installs `thinkfan`, `terminus-font`,
   `linux-firmware`, `zram-init` (runlevel `default`), `grub`, `dhcpcd`
   (for initial network), `dosfstools`, `dracut` (for initramfs),
   and `btrfs-progs` for btrfs.
6. Builds kernel `~sys-kernel/gentoo-sources-6.1.196` (upstream version
   pinned; ebuild revision may be `-rN`):

```sh
emerge --noreplace '~sys-kernel/gentoo-sources-6.1.196'
...
make -j4 bzImage modules
make modules_install
cp arch/x86/boot/bzImage /boot/vmlinuz-$(make -s kernelrelease)
dracut --force /boot/initramfs-$(make -s kernelrelease).img $(make -s kernelrelease)
```

Expected: `/boot/vmlinuz-6.1.196*`, `/boot/System.map-6.1.196*`,
`/boot/initramfs-6.1.196*.img` appear.

**Important:** the T430 kernel is frozen at version `6.1.196`. Updating to
another version is forbidden. File `/etc/portage/package.mask/T430_kernel_6_1_pin.conf`
blocks other `gentoo-sources` versions; do not delete it and do not change
`6.1.196`. The 6.1 branch no longer gets upstream fixes (EOL), but for T430
this is intentional: NVIDIA 390.157 works only with this kernel.

7. Builds `x11-drivers/nvidia-drivers-390.157` from
   `/var/cache/distfiles/NVIDIA-Linux-x86_64-390.157.run`.
8. Runs `install_desktop_T430.sh` — minimal XFCE, LightDM with
   `lightdm-gtk-greeter`, NetworkManager
   with `nm-applet`, BlueZ + Blueman, PulseAudio + `pavucontrol`, power,
   udisks/polkit, sudo, microcode, `linux-firmware`, zram, Ubuntu fonts.
   The script also installs the ready XFCE panel (`xfce4-xkb-plugin`,
   volume, network, Bluetooth, battery, clock) and the Vim wallpaper.
   It enables `dbus` in `default`, `elogind` in `boot`, `display-manager`
   (`lightdm`) in `default`, and `zram-init` in `default`.
   `sys-apps/dbus` is built with USE `X`: this installs
   `/etc/X11/xinit/xinitrc.d/80-dbus` and enables session bus autolaunch.
   `/etc/lightdm/lightdm.conf` has `session-wrapper=/etc/lightdm/Xsession`:
   Gentoo has no `lightdm-session`, and without this line LightDM ends the
   session at once and shows the login screen again.
   For `startx` login, `.xinitrc` uses `dbus-launch --exit-with-session startxfce4`;
   this fixes the old `xfce4-session: Failed to register: Timeout was reached`
   error. The script also installs `app-admin/sysklogd` (log `/var/log/messages`,
   `sysklogd` service in `default`), `app-portage/gentoolkit` (`eclean-dist`),
   writes `logind-check-graphical=false` for NVIDIA, and creates
   `/home/user/.ssh` with `authorized_keys`. `dracut` gets
   `/etc/dracut.conf.d/10-T430-i18n.conf` with `i18n_vars`, so there is no
   `i18n_vars not set!` warning.
   Expected: `T430_DESKTOP_INSTALL_OK`.
9. Installs GRUB UEFI:

```sh
grub-install --target=x86_64-efi --efi-directory=/efi --bootloader-id=gentoo --removable
grub-mkconfig -o /boot/grub/grub.cfg
```

In `grub.cfg` for the pinned kernel there is `mem_sleep_default=deep`,
and also `intel-uc.img` and `initramfs-6.1.196-gentoo.img` if present in
`/boot`.

10. Runs the final check and prints:

```text
T430_REAL_INSTALL_OK
```

Success — return code 0 and line `T430_REAL_INSTALL_OK` at the end. If the script
prints `ERROR:`, fix the cause (see [troubleshooting.md](troubleshooting.md))
and run it again: the script is designed for repeat runs.

### 5. Finish and reboot

Exit chroot and unmount the disk:

```sh
exit
umount -R /mnt/gentoo
sync
reboot
```

Remove the USB flash drive. In T430 firmware (UEFI) select boot from the
Gentoo disk. Press Enter in the GRUB menu.

### 6. First login

After boot, LightDM starts (`display-manager` in runlevel `default`). In the
login window choose user `user`, password `gentoo` — LightDM starts the XFCE
session.

Fallback console login: `user` / `gentoo`, then `startx`
(`.xinitrc` starts D-Bus and XFCE itself); or `root` / `gentoo`.

After login the panel has: menu, terminal, windows, network and
Bluetooth icons (`nm-applet`, `blueman-applet`), volume, layout, battery and
clock. Wallpaper — the English Vim cheat sheet.

Change passwords right away:

```sh
passwd root
passwd user
```

Check the system with the checklist [verification.md](verification.md).

### 7. btrfs: what to check

```sh
findmnt /
findmnt /home
findmnt /var/log
btrfs subvolume list /
btrfs subvolume show /
```

Expected:

- `/` mounted with `subvol=@`, `/home` — `subvol=@home`,
  `/var/log` — `subvol=@var_log`, `/.snapshots` — `subvol=@snapshots`;
- mount options include `noatime`, `compress=zstd:3`, `ssd`,
  `discard=async`, `space_cache=v2`.

Snapshots can be connected later via Snapper or Timeshift; subvolume
`@snapshots` is ready.

### 8. New packages and look

`install_desktop_T430.sh` installs:

- `media-sound/pavucontrol` — PulseAudio volume control;
- `xfce-extra/xfce4-xkb-plugin` — keyboard layout widget;
- `net-wireless/bluez`, `net-wireless/blueman` — Bluetooth and the manager
  with a tray icon; the `bluetooth` service is enabled in default;
- `gnome-extra/nm-applet` — network/Wi-Fi icon and connection editor;
- `media-fonts/ubuntu-font-family` — Ubuntu and Ubuntu Mono fonts;
- `x11-misc/lightdm`, `x11-misc/lightdm-gtk-greeter` — XFCE login via
  LightDM (`/etc/lightdm/lightdm.conf`, `/etc/conf.d/display-manager`);
- `sys-kernel/linux-firmware` — common firmware set for Wi-Fi, Bluetooth and GPU;
- `x11-apps/xrandr` — monitor detection for the wallpaper;
- development tools: `dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`,
  `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`.

Ready files are in `assets/T430/`: `xfce4-panel.xml`,
`xfce4-desktop.xml`, `xsettings.xml`, `set-wallpaper_T430.sh`,
`vim-cheatsheet.png`, `vim-cheatsheet-ru.png`, `fastfetch.jsonc`. Check after login:

```sh
command -v pavucontrol blueman-applet nm-applet bluetoothctl fastfetch lightdm
command -v ssh sshd ufw
git --version; vim --version | head -n 1; gdb --version | head -n 1
cmake --version | head -n 1; pkg-config --version; strace --version | head -n 1; lsof -v 2>&1 | head -n 1
rc-service display-manager status
rc-service dbus status
rc-service bluetooth status
rc-service sshd status
rc-service zram-init status
rc-update show | grep -E 'zram-init|display-manager'
ls /lib/firmware | head
ss -ltn | grep ':44 '
sudo ufw status verbose
groups | tr ' ' '\n' | grep -E 'bluetooth|wheel'
fastfetch
ls -l /etc/fastfetch/config.jsonc
fc-list | grep -i Ubuntu | head
```

Expected: commands exist, LightDM, `dbus`, `bluetooth` and `sshd` (port 44)
are running, `zram-init` and `display-manager` are enabled in runlevel
`default`, `/lib/firmware` is filled, `zram-init` created `/dev/zram0`,
UFW is active (incoming denied, outgoing allowed, only `44/tcp` open),
the panel has volume, layout, network and Bluetooth icons, Ubuntu fonts are installed.

### 9. Maintenance after install

Run after the first login and from time to time:

```sh
eselect news read          # read Portage news
eselect news count
dispatch-conf              # update configs with .cfg files
eclean-dist --deep         # clean old source archives and binary packages
rc-service sysklogd status # log /var/log/messages
ls -l /var/log/messages
```

SSH key (on the client, not on T430):

```sh
ssh-keygen -t ed25519
ssh-copy-id -p 44 user@<T430-IP>
ssh -p 44 user@<T430-IP>
```

btrfs snapshots (if the root is on btrfs):

```sh
btrfs subvolume snapshot -r / /.snapshots/$(date +%F)
btrfs subvolume list /
```

For automatic snapshots you can install Snapper or Timeshift.

Warnings that need no action:

- `dracut: i18n_vars not set!` — fixed by `/etc/dracut.conf.d/10-T430-i18n.conf`;
- `llvm-runtimes/libclc` conflict — Portage installs a compatible `libclc-22` itself;
- `wpa_supplicant: TKIP support disabled` — intentional (TKIP is insecure);
- `logind-check-graphical=false` for LightDM with NVIDIA is already in the config.

Do not update kernel `6.1.196`: it is the pinned version for T430.

### 10. What was not tested

Scripts `install_from_profile_T430.pl` and `real-install-chroot_T430.sh`
were checked for syntax and logic, but were not run on every real T430.
Before installing on an important disk, test the process in a VM first.

