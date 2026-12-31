# Установка Gentoo с помощью AI-агента / Gentoo install with an AI agent

[Русский](#установка-gentoo-с-помощью-ai-агента) | [English](#gentoo-install-with-an-ai-agent)

## Установка Gentoo с помощью AI-агента

Эта инструкция описывает установку системы целиком силами AI-агента с
доступом к терминалу. Человек скачивает образ Gentoo, поднимает live-среду
и даёт агенту доступ к ней. Дальше агент сам собирает данные о железе,
готовит профиль, генерирует установочный комплект, устанавливает систему и
проверяет результат.

В документе три готовых примера:

- **Пример A** — установка в виртуальную машину QEMU;
- **Пример B** — установка на реальный ThinkPad T430;
- **Пример C** — установка на любой другой компьютер (UEFI или BIOS).

> **Внимание:** установка стирает выбранный диск. Агент должен получить
> явное подтверждение целевого диска от пользователя перед форматированием.

## 0. Что понадобится

- Компьютер-хост с интернетом и 20–25 GiB свободного места.
- Для виртуальной установки: `qemu-system-x86_64`, `qemu-img` и доступ к
  `/dev/kvm` (при необходимости подойдут VirtualBox или VMware).
- Для установки на реальный компьютер: загрузочная USB-флешка 2 GiB+.
- AI-агент с доступом к терминалу и файлам, например Codex, Claude Code,
  Codebuff или другой агент, который умеет выполнять команды в оболочке.
- Копия этого репозитория: `git clone https://github.com/chicagoist/gentoo-install.git`
  (или архив репозитория).

Базовые пакеты во всех сценариях включают утилиты разработки:
`dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`, `dev-build/cmake`,
`dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`.

## 1. Скачать образ Gentoo и stage3 (для всех сценариев)

Откройте страницу загрузок <https://www.gentoo.org/downloads/> и выберите
архитектуру **amd64**. Нужны два файла:

- установочный образ `install-amd64-minimal-<ДАТА>.iso`;
- stage3 `stage3-amd64-openrc-<ДАТА>.tar.xz` (OpenRC, amd64).

Имена файлов меняются с датами. Ниже пример для текущего каталога
autobuilds; фактические имена возьмите со страницы загрузок или из
каталогов `current-install-amd64-minimal/` и `current-stage3-amd64-openrc/`.

```sh
mkdir -p ~/gentoo-ai/iso ~/gentoo-ai/stage3 ~/gentoo-ai/work
cd ~/gentoo-ai/iso

# Пример: подставьте актуальные имена файлов со страницы загрузок.
BASE=https://distfiles.gentoo.org/releases/amd64/autobuilds
curl -LO "$BASE/current-install-amd64-minimal/install-amd64-minimal-<ДАТА>.iso"
curl -LO "$BASE/current-install-amd64-minimal/install-amd64-minimal-<ДАТА>.iso.DIGESTS.asc"
```

Проверьте контрольную сумму и подпись:

```sh
sha256sum install-amd64-minimal-*.iso
gpg --verify install-amd64-minimal-*.iso.DIGESTS.asc
```

Сравните вывод `sha256sum` с подписанным значением SHA256 в `.DIGESTS.asc`.
Ключ Gentoo и порядок проверки подписи описаны на
<https://www.gentoo.org/downloads/signatures/>.

Скачайте stage3:

```sh
cd ~/gentoo-ai/stage3
curl -LO "$BASE/current-stage3-amd64-openrc/stage3-amd64-openrc-<ДАТА>.tar.xz"
curl -LO "$BASE/current-stage3-amd64-openrc/stage3-amd64-openrc-<ДАТА>.tar.xz.DIGESTS.asc"
sha256sum stage3-amd64-openrc-*.tar.xz
gpg --verify stage3-amd64-openrc-*.tar.xz.DIGESTS.asc
```

## 2. Пример A. Установка в VM QEMU

### A.1 Создать диск и загрузить live-образ

Создайте пустой диск и запустите VM с загрузкой с ISO:

```sh
cd ~/gentoo-ai
qemu-img create -f qcow2 gentoo.qcow2 25G

qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 4096 \
  -drive file=$HOME/gentoo-ai/gentoo.qcow2,if=virtio,format=qcow2 \
  -cdrom $HOME/gentoo-ai/iso/install-amd64-minimal-*.iso \
  -boot d \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-net-pci,netdev=n0 \
  -vga std
```

При такой команде QEMU использует BIOS (SeaBIOS), поэтому в профиле
выберите `boot_mode=bios`, `filesystem.root=ext4`, `filesystem.swap=zram`,
целевой диск `/dev/vda`. Для UEFI добавьте прошивку OVMF (`-bios
/usr/share/OVMF/OVMF_CODE.fd`) и выберите `boot_mode=uefi`.

### A.2 Дать агенту доступ к live-системе

В консоли live-системы включите сеть, задайте временный пароль root и
запустите SSH:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
passwd root
rc-service sshd start
```

Проверьте вход с хоста (порт 2222 перенаправлен на 22 внутри VM):

```sh
ssh -p 2222 root@127.0.0.1
```

Скопируйте репозиторий и stage3 внутрь VM:

```sh
scp -P 2222 -r ~/gentoo-install root@127.0.0.1:/root/
scp -P 2222 ~/gentoo-ai/stage3/stage3-amd64-openrc-*.tar.xz root@127.0.0.1:/root/
```

В live-системе должен быть `perl`, `tar`, `xz`, `curl` или `wget`. Для
`fetch_gentoo_wiki.pl` нужен `cpanm`:

```sh
emerge --ask dev-perl/App-cpanminus
```

### A.3 Готовый промпт для VM

Передайте агенту этот промпт. Он сам установит систему в QEMU, создаст
пользователя `user`, установит XFCE, fastfetch, SSH на порту 44, UFW,
zram и утилиты разработки.

```text
Ты — AI-агент, который полностью устанавливает Gentoo Linux в виртуальную
машину QEMU. Работай самостоятельно, выполняй команды в терминале, проверяй
результат каждой команды и не скрывай ошибки.

Исходные данные:
- Репозиторий: /root/gentoo-install
- Сценарий установки: VM QEMU
- Целевой диск: /dev/vda (виртуальный диск QEMU, 25 GiB)
- Stage3 tarball: /root/stage3-amd64-openrc-*.tar.xz
- Загрузка: BIOS (MBR), если VM запущена без OVMF; UEFI — если использует
  OVMF
- Файловая система: ext4; swap: только zram
- Пользователь: user (временный пароль gentoo, потом его нужно сменить)
- Hostname: chicagoist
- Язык и часовой пояс: ru_RU.UTF-8, Europe/Berlin
- Сеть: virtio-net, NetworkManager
- Видео: виртуальный адаптер QEMU; VIDEO_CARDS="intel", драйвер modesetting
- Рабочий стол: минимальный XFCE с LightDM (вход через `lightdm-gtk-greeter`,
  `session-wrapper=/etc/lightdm/Xsession` и `sys-apps/dbus X` — обязательно,
  иначе сессия XFCE не стартует; запасной вход — `startx` с `dbus-launch`),
  панель с доком и виджетами,
  шрифты Ubuntu, обои Vim (английские по умолчанию, русские по
  gentoo-set-wallpaper ru), fastfetch.
- SSH: openssh, порт 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, входящие запрещены, исходящие разрешены, открыт только
  44/tcp.
- Swap: только zram (zram-init, zstd, 50% RAM, 1024–8192 MiB), без
  swap-раздела и swapfile.
- Базовые утилиты разработки: dev-vcs/git, app-editors/vim, dev-debug/gdb,
  dev-build/cmake, dev-util/pkgconf, dev-debug/strace, sys-process/lsof.

Обязательно используй все навыки из репозитория:
1. Сбор информации — навык gentoo-prepare-data
   (tools/gentoo-install-skills/skills/gentoo-prepare-data/SKILL.md):
   - запусти collect_system_info.pl для system_info.json;
   - запусти fetch_gentoo_wiki.pl для локальной wiki.gentoo.org
     (при необходимости установи cpanm);
   - проверь оба результата и не перезаписывай готовые файлы без
     подтверждения пользователя.
2. Сборка профиля — навык gentoo-install-profile
   (tools/gentoo-install-skills/skills/gentoo-install-profile/SKILL.md):
   - выполни самодиагностику gentoo_profile.pl --check;
   - заполни профиль значениями из задания (можно через --answers или
     --interactive), сохрани gentoo_profile.json;
   - проверь профиль командой gentoo_profile.pl --validate;
   - для VM укажи target_disk=/dev/vda, boot_mode=bios (или uefi для OVMF),
     filesystem.root=ext4, filesystem.swap=zram, desktop.environment=xfce.
3. Сборка установочного комплекта — навык gentoo-install-generate
   (tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md):
   - сгенерируй комплект:
     perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
       --profile gentoo_profile.json \
       --system-info system_info.json \
       --out gentoo-install-bundle --username user --force;
   - проверь и адаптируй под VM всё, что генератор не может определить сам
     (GRUB для BIOS или UEFI, VIDEO_CARDS, режим modesetting, отсутствие
     NVIDIA/thinkfan/microcode хоста);
   - проверь синтаксис всех сгенерированных shell-скриптов.
4. Установка:
   - следуй docs/install-vm.md и сгенерированному README комплекта;
   - перед форматированием покажи пользователю целевой диск /dev/vda и
     получи подтверждение; только потом запускай установку:
     cd gentoo-install-bundle
     CONFIRM_WIPE=YES bash scripts/run-install.sh \
       /root/stage3-amd64-openrc-*.tar.xz;
   - проверяй ожидаемые маркеры STAGE1_OK, GENTOO_INSTALL_OK,
     XFCE_DESKTOP_OK;
   - при ошибке остановись, покажи причину, исправь и повтори.
5. Тестирование результата:
   - до перезагрузки проверь синтаксис и smoke-тесты репозитория:
     sh tools/gentoo-install-skills/tests/smoke.sh;
   - после перезагрузки VM войди в систему (user / gentoo) и выполни
     проверки из docs/verification.md:
     hostname, /etc/os-release, locale, timezone, uname -r;
     lsblk, /etc/fstab без swap, swapon --show/zramctl (только zram);
     LightDM и вход в XFCE, панель XFCE с доком и виджетами, обои Vim без
     значков рабочего стола, fastfetch;
     Thunar/udisks/polkit/gvfs, nm-applet, blueman-applet, pavucontrol,
     xfce4-xkb-plugin, шрифты Ubuntu;
     git --version, vim --version, gdb --version, cmake --version,
     pkg-config --version, strace --version, lsof -v;
     rc-service sshd status, ss -ltn | grep ':44 ',
     ssh -p 44 user@localhost;
     sudo ufw status verbose (default deny incoming, allow outgoing,
     разрешён только 44/tcp);
     gentoo-set-wallpaper ru и gentoo-set-wallpaper en;
   - для VM можно использовать материалы vm-demo/README.md;
   - запиши краткий отчёт: что проверено, что прошло, что не прошло, какие
     команды проверки выполнял.

Ограничения:
- не форматируй диски, кроме явно подтверждённого /dev/vda;
- не делай git commit/push без явной просьбы пользователя;
- не оставляй в файлах персональные данные — используй имя пользователя
  user;
- не устанавливай Snap и Flatpak и не ставь пакеты T430 (NVIDIA 390.157,
  thinkfan, microcode хоста) без реальной необходимости;
- после установки напомни сменить временные пароли (passwd root и
  passwd user) и проверить SSH на порту 44.
```

### A.4 Первый запуск установленной VM

Остановите live-VM и запустите только целевой диск:

```sh
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 3072 \
  -drive file=$HOME/gentoo-ai/gentoo.qcow2,if=virtio,format=qcow2 \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:4444-:44 \
  -device virtio-net-pci,netdev=n0 \
  -vga std
```

Войдите как `user` / `gentoo` в окне LightDM — запустится XFCE. Запасной
вход: `startx` из консоли. Подробный чек-лист — в [verification.md](verification.md).

Если нужно повторить именно стенд репозитория с двумя дисками
`base.qcow2` и `target.qcow2`, используйте [install-vm.md](install-vm.md) и
скрипты `vm-demo/scripts/`; агент может выполнять их по этому документу.

## 3. Пример B. Установка на ThinkPad T430

### B.1 Загрузить live-систему и дать доступ агенту

1. Запишите ISO на USB-флешку (замените `/dev/sdX` на флешку, не на
   системный диск):

```sh
sudo dd if=$HOME/gentoo-ai/iso/install-amd64-minimal-*.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

2. Загрузитесь с USB в UEFI и проверьте режим:

```sh
[ -d /sys/firmware/efi ] && echo "UEFI OK" || echo "BIOS mode"
```

3. Настройте сеть, задайте временный пароль root и запустите SSH:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
passwd root
rc-service sshd start
```

4. С хоста скопируйте репозиторий, stage3 и драйвер NVIDIA:

```sh
scp -r ~/gentoo-install root@<IP-T430>:/root/
scp ~/gentoo-ai/stage3/stage3-amd64-openrc-*.tar.xz root@<IP-T430>:/root/
scp ~/gentoo-install/assets/T430/NVIDIA-Linux-x86_64-390.157.run \
  root@<IP-T430>:/root/gentoo-install/assets/T430/
```

5. В live-системе установите недостающие инструменты:

```sh
# Если дерева Portage нет (минимальный stage3):
emerge-webrsync
emerge --ask dev-perl/App-cpanminus sys-fs/dosfstools sys-apps/util-linux
# только для btrfs:
emerge --ask sys-fs/btrfs-progs
```

Для `emerge-webrsync` нужно не меньше 8 GiB свободного места на корне
live-системы. Если скачивание не работает из-за DNS, остановите `dhcpcd`
(`rc-service dhcpcd stop`) и задайте в `/etc/resolv.conf` строки
`nameserver 10.0.2.3` и `nameserver 1.1.1.1`.

Профиль T430: `vmdemo-profile_T430.json`. Ядро закреплено на
`~sys-kernel/gentoo-sources-6.1.196`, драйвер NVIDIA — 390.157 из локального
`.run`.

### B.2 Готовый промпт для T430

```text
Ты — AI-агент, который полностью устанавливает Gentoo Linux на ThinkPad
T430. Работай самостоятельно, выполняй команды в терминале, проверяй
результат каждой команды и не скрывай ошибки.

Исходные данные:
- Репозиторий: /root/gentoo-install
- Сценарий установки: ThinkPad T430
- Целевой диск: /dev/sda (или /dev/nvme0n1; проверь lsblk)
- Stage3 tarball: /root/stage3-amd64-openrc-*.tar.xz
- Драйвер NVIDIA: assets/T430/NVIDIA-Linux-x86_64-390.157.run
- Загрузка: UEFI, GPT, ESP 512 MiB в /efi, GRUB UEFI
- Файловая система: ext4 (или btrfs по запросу пользователя); swap: zram
- Пользователь: user (временный пароль gentoo, потом его нужно сменить)
- Hostname: chicagoist
- Язык и часовой пояс: ru_RU.UTF-8, Europe/Berlin
- Сеть: NetworkManager, Wi-Fi/Ethernet
- Рабочий стол: минимальный XFCE с LightDM (вход через `lightdm-gtk-greeter`,
  `session-wrapper=/etc/lightdm/Xsession` и `sys-apps/dbus X` — обязательно,
  иначе сессия XFCE не стартует; запасной вход — `startx` с `dbus-launch`),
  панель с доком и виджетами,
  шрифты Ubuntu, обои Vim (английские по умолчанию, русские по
  T430-set-wallpaper ru), fastfetch.
- SSH: openssh, порт 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, входящие запрещены, исходящие разрешены, открыт только
  44/tcp.
- Swap: только zram (zram-init, zstd, 50% RAM, 1024–8192 MiB), без
  swap-раздела и swapfile.
- Базовые утилиты разработки: dev-vcs/git, app-editors/vim, dev-debug/gdb,
  dev-build/cmake, dev-util/pkgconf, dev-debug/strace, sys-process/lsof.

Обязательно используй все навыки из репозитория:
1. Сбор информации — навык gentoo-prepare-data
   (tools/gentoo-install-skills/skills/gentoo-prepare-data/SKILL.md):
   - запусти collect_system_info.pl для system_info.json;
   - запусти fetch_gentoo_wiki.pl для локальной wiki.gentoo.org
     (при необходимости установи cpanm);
   - проверь оба результата и не перезаписывай готовые файлы без
     подтверждения пользователя.
2. Сборка профиля — навык gentoo-install-profile
   (tools/gentoo-install-skills/skills/gentoo-install-profile/SKILL.md):
   - выполни detect_T430.pl и gentoo_profile_T430.pl --check;
   - собери и проверь профиль T430 (gentoo_profile_T430.pl --validate),
     используя vmdemo-profile_T430.json как эталон;
   - проверь target_disk, root=ext4 или btrfs, swap=zram, boot_mode=uefi.
3. Сборка установочного комплекта — навык gentoo-install-generate
   (tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md):
   - сгенерируй комплект:
     perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
       --profile gentoo_profile.json \
       --system-info system_info.json \
       --out gentoo-install-bundle --username user --force;
   - проверь его как контроль полноты и адаптируй под T430 по
     docs/install-t430.md: ядро ~sys-kernel/gentoo-sources-6.1.196
     (версия закреплена), NVIDIA 390.157 из локального .run, thinkfan,
     прошивки Wi-Fi 6000 и Bluetooth BCM20702;
   - проверь синтаксис всех сгенерированных shell-скриптов.
4. Установка:
   - основной путь для T430 — docs/install-t430.md и скрипты T430:
     perl vm-demo/scripts/install_from_profile_T430.pl \
       vmdemo-profile_T430.json /root/stage3-amd64-openrc-*.tar.xz \
       [--fs=btrfs];
     затем смонтируй /dev/sda2 (и /dev/sda1 в /efi), войди в chroot и
     выполни bash /root/real-install-chroot_T430.sh;
   - перед форматированием покажи пользователю целевой диск и получи
     подтверждение;
   - проверяй ожидаемые маркеры Stage 1 finished, T430_DESKTOP_INSTALL_OK,
     T430_REAL_INSTALL_OK;
   - при ошибке остановись, покажи причину, исправь и повтори.
5. Тестирование результата:
   - до перезагрузки проверь синтаксис и smoke-тесты репозитория:
     sh tools/gentoo-install-skills/tests/smoke.sh;
   - после перезагрузки войди в систему (user / gentoo) и выполни
     проверки из docs/verification.md:
     hostname, /etc/os-release, locale, timezone, uname -r (ядро 6.1.196);
     lsblk, /etc/fstab без swap, swapon --show/zramctl (только zram);
     LightDM и вход в XFCE, панель XFCE с доком и виджетами, обои Vim без
     значков рабочего стола, fastfetch;
     Thunar/udisks/polkit/gvfs, nm-applet, blueman-applet, pavucontrol,
     xfce4-xkb-plugin, шрифты Ubuntu;
     git --version, vim --version, gdb --version, cmake --version,
     pkg-config --version, strace --version, lsof -v;
     rc-service sshd status, ss -ltn | grep ':44 ',
     ssh -p 44 user@localhost;
     sudo ufw status verbose (default deny incoming, allow outgoing,
     разрешён только 44/tcp);
     T430-set-wallpaper ru и T430-set-wallpaper en;
     lsmod | grep -E 'i915|nvidia', rc-service thinkfan status;
   - запиши краткий отчёт: что проверено, что прошло, что не прошло, какие
     команды проверки выполнял.

Ограничения:
- не форматируй диски, кроме явно подтверждённого целевого диска;
- не делай git commit/push без явной просьбы пользователя;
- не оставляй в файлах персональные данные — используй имя пользователя
  user;
- не устанавливай Snap и Flatpak;
- ядро T430 не обновляй: версия 6.1.196 закреплена (ветка 6.1 EOL, но нужна для NVIDIA 390.157); не удаляй маску версии ядра;
- после установки напомни сменить временные пароли (passwd root и
  passwd user), проверить SSH на порту 44 и выполнить обслуживание:
  `eselect news read`, `dispatch-conf`, `eclean-dist --deep`, SSH-ключи,
  снимки btrfs (`btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`).
```

После установки выньте USB и загрузитесь с диска Gentoo. В меню GRUB
нажмите Enter. Войдите как `user` / `gentoo` в окне LightDM (запасной
вход — `startx` из консоли).

## 4. Пример C. Установка на любой другой компьютер

### C.1 Загрузить live-систему и дать доступ агенту

1. Запишите ISO на USB-флешку (замените `/dev/sdX` на флешку):

```sh
sudo dd if=$HOME/gentoo-ai/iso/install-amd64-minimal-*.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

2. Загрузитесь с USB. Включите UEFI в firmware, если нужна UEFI-загрузка.
   Проверьте режим:

```sh
[ -d /sys/firmware/efi ] && echo "UEFI" || echo "BIOS"
```

3. Настройте сеть, задайте временный пароль root и запустите SSH:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
passwd root
rc-service sshd start
```

4. С хоста скопируйте репозиторий и stage3:

```sh
scp -r ~/gentoo-install root@<IP-ПК>:/root/
scp ~/gentoo-ai/stage3/stage3-amd64-openrc-*.tar.xz root@<IP-ПК>:/root/
```

5. В live-системе установите `cpanm` и инструменты для разметки:

```sh
# Если дерева Portage нет (минимальный stage3):
emerge-webrsync
emerge --ask dev-perl/App-cpanminus sys-fs/dosfstools sys-apps/util-linux
# только для btrfs:
emerge --ask sys-fs/btrfs-progs
# только для xfs:
emerge --ask sys-fs/xfsprogs
```

Для `emerge-webrsync` нужно не меньше 8 GiB свободного места на корне
live-системы. Если DNS не работает, остановите `dhcpcd` и задайте в
`/etc/resolv.conf` `nameserver 10.0.2.3` и `nameserver 1.1.1.1`.

6. Определите имя целевого диска и передайте его агенту:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS
```

### C.2 Готовый промпт для другого компьютера

Замените значения в квадратных скобках перед передачей агенту.

```text
Ты — AI-агент, который полностью устанавливает Gentoo Linux на обычный
amd64-компьютер. Работай самостоятельно, выполняй команды в терминале,
проверяй результат каждой команды и не скрывай ошибки.

Исходные данные:
- Репозиторий: /root/gentoo-install
- Сценарий установки: другой компьютер (не T430, не стенд vm-demo)
- Целевой диск: [ДИСК, например /dev/sda или /dev/nvme0n1]
- Stage3 tarball: /root/stage3-amd64-openrc-*.tar.xz
- Загрузка: [UEFI или BIOS; проверь /sys/firmware/efi]
- Файловая система: [ext4, btrfs или xfs]; swap: zram
- Пользователь: user (временный пароль gentoo, потом его нужно сменить)
- Hostname: chicagoist
- Язык и часовой пояс: ru_RU.UTF-8, Europe/Berlin
- Сеть: NetworkManager, [Ethernet и/или Wi-Fi]
- Видео: [amd64 gpu: intel, amdgpu, nouveau или nvidia; укажи VIDEO_CARDS]
- Рабочий стол: [xfce или console]; для xfce — минимальный XFCE без
  LightDM (вход через lightdm-gtk-greeter), панель с доком и виджетами, шрифты Ubuntu,
  обои Vim, fastfetch.
- SSH: openssh, порт 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, входящие запрещены, исходящие разрешены, открыт только
  44/tcp.
- Swap: только zram (zram-init, zstd, 50% RAM, 1024–8192 MiB), без
  swap-раздела и swapfile.
- Драйверы и прошивки: определи по system_info.json и добавь только нужное
  для этого компьютера (Wi-Fi/Bluetooth firmware, microcode Intel или AMD,
  видеодрайвер). Не ставь thinkfan, NVIDIA 390.157 и T430-прошивки без
  подтверждения.
- Базовые утилиты разработки: dev-vcs/git, app-editors/vim, dev-debug/gdb,
  dev-build/cmake, dev-util/pkgconf, dev-debug/strace, sys-process/lsof.

Обязательно используй все навыки из репозитория:
1. Сбор информации — навык gentoo-prepare-data
   (tools/gentoo-install-skills/skills/gentoo-prepare-data/SKILL.md):
   - запусти collect_system_info.pl для system_info.json;
   - запусти fetch_gentoo_wiki.pl для локальной wiki.gentoo.org
     (при необходимости установи cpanm);
   - проверь оба результата и не перезаписывай готовые файлы без
     подтверждения пользователя.
2. Сборка профиля — навык gentoo-install-profile
   (tools/gentoo-install-skills/skills/gentoo-install-profile/SKILL.md):
   - выполни самодиагностику gentoo_profile.pl --check;
   - задай вопросы пользователю (через ask_user или --interactive) и
     сохрани gentoo_profile.json;
   - проверь профиль командой gentoo_profile.pl --validate;
   - для своего компьютера создай отдельный профиль, не переписывая
     vmdemo-profile_T430.json и vmdemo-profile.json.
3. Сборка установочного комплекта — навык gentoo-install-generate
   (tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md):
   - сгенерируй комплект:
     perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
       --profile gentoo_profile.json \
       --system-info system_info.json \
       --out gentoo-install-bundle --username user --force;
   - проверь и адаптируй под конкретное железо всё, что генератор не может
     определить сам: видеодрайвер, прошивки, Wi-Fi/Bluetooth, ядро,
     микрокод, загрузчик, питание;
   - проверь синтаксис всех сгенерированных shell-скриптов.
4. Установка:
   - следуй docs/install-other-pc.md и сгенерированному README комплекта;
   - перед форматированием покажи пользователю целевой диск и получи
     подтверждение; проверь, что диск не смонтирован;
   - выполни установку:
     cd gentoo-install-bundle
     CONFIRM_WIPE=YES bash scripts/run-install.sh \
       /root/stage3-amd64-openrc-*.tar.xz;
   - проверяй ожидаемые маркеры STAGE1_OK, GENTOO_INSTALL_OK,
     XFCE_DESKTOP_OK (если выбран XFCE);
   - при ошибке остановись, покажи причину, исправь и повтори.
5. Тестирование результата:
   - до перезагрузки проверь синтаксис и smoke-тесты репозитория:
     sh tools/gentoo-install-skills/tests/smoke.sh;
   - после перезагрузки войди в систему (user / gentoo) и выполни
     проверки из docs/verification.md:
     hostname, /etc/os-release, locale, timezone, uname -r;
     lsblk, /etc/fstab без swap, swapon --show/zramctl (только zram);
     git --version, vim --version, gdb --version, cmake --version,
     pkg-config --version, strace --version, lsof -v;
     если выбран XFCE: LightDM и вход в XFCE, панель с доком и виджетами, обои Vim,
     fastfetch, Thunar/udisks/polkit/gvfs, nm-applet, blueman-applet,
     pavucontrol, xfce4-xkb-plugin, шрифты Ubuntu;
     rc-service sshd status, ss -ltn | grep ':44 ',
     ssh -p 44 user@localhost;
     sudo ufw status verbose (default deny incoming, allow outgoing,
     разрешён только 44/tcp);
   - проверь загрузку и видеодрайвер по system_info.json (lsmod, lspci -k);
   - запиши краткий отчёт: что проверено, что прошло, что не прошло, какие
     команды проверки выполнял; сделай скриншот рабочего стола, если
     система графическая.

Ограничения:
- не форматируй диски, кроме явно подтверждённого целевого диска;
- не делай git commit/push без явной просьбы пользователя;
- не оставляй в файлах персональные данные — используй имя пользователя
  user;
- не устанавливай Snap и Flatpak;
- не запускай скрипты T430 на другом компьютере;
- после установки напомни сменить временные пароли (passwd root и
  passwd user) и проверить SSH на порту 44.
```

## 5. Что делает агент дальше

Агент проходит пять этапов: сбор данных (`gentoo-prepare-data`), профиль
(`gentoo-install-profile`), генерация комплекта (`gentoo-install-generate`),
установка по выбранному документу и проверка по `docs/verification.md`.
Он сам задаёт вопросы о профиле, поэтому заранее подготовьте ответы:
имя диска, файловая система (ext4 или btrfs), загрузчик, параметры сети и
пользователя.

Если агент остановился на этапе самодиагностики или установка вернула
ошибку, передайте ему текст ошибки и укажите, что нужно исправить; после
исправления попросите повторить проверку и продолжить с того же этапа.

Агент должен проверять атомы пакетов перед установкой и после правки
списков пакетов или документации:
`perl tools/gentoo-install-skills/scripts/check-package-atoms.pl --online README.md docs/*.md vm-demo/scripts/*.sh`.
Пакеты иногда переезжают в другие категории Portage (например, gdb сейчас
`dev-debug/gdb`, cmake — `dev-build/cmake`, lsof — `sys-process/lsof`).
Сами установочные скрипты тоже проверяют атомы (`check_atoms`) до `emerge`.

---

## Gentoo install with an AI agent

This guide describes a full system install done by an AI agent with terminal
access. The human downloads the Gentoo image, brings up the live environment
and gives the agent access to it. Then the agent collects hardware data,
prepares the profile, generates the install bundle, installs the system and
checks the result.

This document has three ready examples:

- **Example A** — install into a QEMU virtual machine;
- **Example B** — install on a real ThinkPad T430;
- **Example C** — install on any other computer (UEFI or BIOS).

> **Warning:** the install erases the selected disk. The agent must get
explicit confirmation of the target disk from the user before formatting.

### 0. What you need

- A host computer with internet and 20–25 GiB free space.
- For a virtual install: `qemu-system-x86_64`, `qemu-img` and access to
  `/dev/kvm` (VirtualBox or VMware also work if needed).
- For install on a real computer: a bootable USB flash drive 2 GiB+.
- An AI agent with terminal and file access, for example Codex, Claude Code,
  Codebuff or another agent that can run shell commands.
- A copy of this repository: `git clone https://github.com/chicagoist/gentoo-install.git`
  (or the repository archive).

Base packages in all scenarios include development tools:
`dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`, `dev-build/cmake`,
`dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`.

### 1. Download the Gentoo image and stage3 (all scenarios)

Open <https://www.gentoo.org/downloads/> and choose architecture **amd64**.
You need two files:

- install image `install-amd64-minimal-<DATE>.iso`;
- stage3 `stage3-amd64-openrc-<DATE>.tar.xz` (OpenRC, amd64).

File names change with dates. Below is an example for the current autobuilds
directory; take the actual names from the download page or from the
directories `current-install-amd64-minimal/` and `current-stage3-amd64-openrc/`.

```sh
mkdir -p ~/gentoo-ai/iso ~/gentoo-ai/stage3 ~/gentoo-ai/work
cd ~/gentoo-ai/iso

# Example: put the current file names from the download page.
BASE=https://distfiles.gentoo.org/releases/amd64/autobuilds
curl -LO "$BASE/current-install-amd64-minimal/install-amd64-minimal-<DATE>.iso"
curl -LO "$BASE/current-install-amd64-minimal/install-amd64-minimal-<DATE>.iso.DIGESTS.asc"
```

Check the checksum and signature:

```sh
sha256sum install-amd64-minimal-*.iso
gpg --verify install-amd64-minimal-*.iso.DIGESTS.asc
```

Compare the `sha256sum` output with the signed SHA256 value in `.DIGESTS.asc`.
The Gentoo key and signature check steps are at
<https://www.gentoo.org/downloads/signatures/>.

Download stage3:

```sh
cd ~/gentoo-ai/stage3
curl -LO "$BASE/current-stage3-amd64-openrc/stage3-amd64-openrc-<DATE>.tar.xz"
curl -LO "$BASE/current-stage3-amd64-openrc/stage3-amd64-openrc-<DATE>.tar.xz.DIGESTS.asc"
sha256sum stage3-amd64-openrc-*.tar.xz
gpg --verify stage3-amd64-openrc-*.tar.xz.DIGESTS.asc
```

### 2. Example A. Install in a QEMU VM

#### A.1 Create the disk and boot the live image

Create an empty disk and start the VM booting from the ISO:

```sh
cd ~/gentoo-ai
qemu-img create -f qcow2 gentoo.qcow2 25G

qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 4096 \
  -drive file=$HOME/gentoo-ai/gentoo.qcow2,if=virtio,format=qcow2 \
  -cdrom $HOME/gentoo-ai/iso/install-amd64-minimal-*.iso \
  -boot d \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2222-:22 \
  -device virtio-net-pci,netdev=n0 \
  -vga std
```

With this command QEMU uses BIOS (SeaBIOS), so in the profile choose
`boot_mode=bios`, `filesystem.root=ext4`, `filesystem.swap=zram`,
target disk `/dev/vda`. For UEFI add the OVMF firmware (`-bios
/usr/share/OVMF/OVMF_CODE.fd`) and choose `boot_mode=uefi`.

#### A.2 Give the agent access to the live system

In the live system console enable the network, set a temporary root password
and start SSH:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
passwd root
rc-service sshd start
```

Check the login from the host (port 2222 is forwarded to 22 inside the VM):

```sh
ssh -p 2222 root@127.0.0.1
```

Copy the repository and stage3 into the VM:

```sh
scp -P 2222 -r ~/gentoo-install root@127.0.0.1:/root/
scp -P 2222 ~/gentoo-ai/stage3/stage3-amd64-openrc-*.tar.xz root@127.0.0.1:/root/
```

The live system must have `perl`, `tar`, `xz`, `curl` or `wget`. For
`fetch_gentoo_wiki.pl` you need `cpanm`:

```sh
emerge --ask dev-perl/App-cpanminus
```

#### A.3 Ready prompt for the VM

Give this prompt to the agent. It installs the system in QEMU itself, creates
user `user`, installs XFCE, fastfetch, SSH on port 44, UFW,
zram and development tools.

```text
You are an AI agent that fully installs Gentoo Linux into a virtual
QEMU machine. Work on your own, run commands in the terminal, check the
result of each command and do not hide errors.

Input:
- Repository: /root/gentoo-install
- Install scenario: QEMU VM
- Target disk: /dev/vda (QEMU virtual disk, 25 GiB)
- Stage3 tarball: /root/stage3-amd64-openrc-*.tar.xz
- Boot: BIOS (MBR) if the VM runs without OVMF; UEFI if it uses OVMF
- File system: ext4; swap: zram only
- User: user (temporary password gentoo, change it later)
- Hostname: chicagoist
- Language and time zone: ru_RU.UTF-8, Europe/Berlin
- Network: virtio-net, NetworkManager
- Video: QEMU virtual adapter; VIDEO_CARDS="intel", modesetting driver
- Desktop: minimal XFCE without LightDM (login via startx),
  panel with dock and widgets, Ubuntu fonts, Vim wallpapers (English by
  default, Russian with gentoo-set-wallpaper ru), fastfetch.
- SSH: openssh, port 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, incoming denied, outgoing allowed, only 44/tcp open.
- Swap: zram only (zram-init, zstd, 50% RAM, 1024–8192 MiB), no
  swap partition and no swapfile.
- Base development tools: dev-vcs/git, app-editors/vim, dev-debug/gdb,
  dev-build/cmake, dev-util/pkgconf, dev-debug/strace, sys-process/lsof.

You must use all skills from the repository:
1. Collect information — skill gentoo-prepare-data
   (tools/gentoo-install-skills/skills/gentoo-prepare-data/SKILL.md):
   - run collect_system_info.pl for system_info.json;
   - run fetch_gentoo_wiki.pl for the local wiki.gentoo.org
     (install cpanm if needed);
   - check both results and do not overwrite ready files without
     user confirmation.
2. Build the profile — skill gentoo-install-profile
   (tools/gentoo-install-skills/skills/gentoo-install-profile/SKILL.md):
   - run self-check gentoo_profile.pl --check;
   - fill the profile with values from the task (via --answers or
     --interactive), save gentoo_profile.json;
   - validate the profile with gentoo_profile.pl --validate;
   - for the VM set target_disk=/dev/vda, boot_mode=bios (or uefi for OVMF),
     filesystem.root=ext4, filesystem.swap=zram, desktop.environment=xfce.
3. Build the install bundle — skill gentoo-install-generate
   (tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md):
   - generate the bundle:
     perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
       --profile gentoo_profile.json \
       --system-info system_info.json \
       --out gentoo-install-bundle --username user --force;
   - check and adapt for the VM everything the generator cannot decide itself
     (GRUB for BIOS or UEFI, VIDEO_CARDS, modesetting mode, no host
     NVIDIA/thinkfan/microcode);
   - check the syntax of all generated shell scripts.
4. Install:
   - follow docs/install-vm.md and the generated bundle README;
   - before formatting show the user the target disk /dev/vda and
     get confirmation; only then start the install:
     cd gentoo-install-bundle
     CONFIRM_WIPE=YES bash scripts/run-install.sh \
       /root/stage3-amd64-openrc-*.tar.xz;
   - check the expected markers STAGE1_OK, GENTOO_INSTALL_OK,
     XFCE_DESKTOP_OK;
   - on error stop, show the cause, fix it and run again.
5. Test the result:
   - before reboot check syntax and repository smoke tests:
     sh tools/gentoo-install-skills/tests/smoke.sh;
   - after VM reboot log in (user / gentoo) and run the checks from
     docs/verification.md:
     hostname, /etc/os-release, locale, timezone, uname -r;
     lsblk, /etc/fstab without swap, swapon --show/zramctl (zram only);
     LightDM and XFCE login, XFCE panel with dock and widgets, Vim wallpaper
     without desktop icons, fastfetch;
     Thunar/udisks/polkit/gvfs, nm-applet, blueman-applet, pavucontrol,
     xfce4-xkb-plugin, Ubuntu fonts;
     git --version, vim --version, gdb --version, cmake --version,
     pkg-config --version, strace --version, lsof -v;
     rc-service sshd status, ss -ltn | grep ':44 ',
     ssh -p 44 user@localhost;
     sudo ufw status verbose (default deny incoming, allow outgoing,
     only 44/tcp allowed);
     gentoo-set-wallpaper ru and gentoo-set-wallpaper en;
   - for the VM you can use the materials in vm-demo/README.md;
   - write a short report: what was checked, what passed, what failed, which
     check commands you ran.

Limits:
- do not format disks other than the explicitly confirmed /dev/vda;
- do not git commit/push without an explicit user request;
- do not leave personal data in files — use user name user;
- do not install Snap or Flatpak and do not install T430 packages (NVIDIA 390.157,
  thinkfan, host microcode) without a real need;
- after install remind to change temporary passwords (passwd root and
  passwd user) and check SSH on port 44.
```

#### A.4 First boot of the installed VM

Stop the live VM and start only the target disk:

```sh
qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 3072 \
  -drive file=$HOME/gentoo-ai/gentoo.qcow2,if=virtio,format=qcow2 \
  -netdev user,id=n0,hostfwd=tcp:127.0.0.1:4444-:44 \
  -device virtio-net-pci,netdev=n0 \
  -vga std
```

Log in as `user` / `gentoo` in the LightDM window (fallback: `startx` from
the console). Full checklist — in [verification.md](verification.md).

If you need to repeat the repository stand with two disks
`base.qcow2` and `target.qcow2`, use [install-vm.md](install-vm.md) and
the `vm-demo/scripts/` scripts; the agent can run them per that document.

### 3. Example B. Install on a ThinkPad T430

#### B.1 Boot the live system and give the agent access

1. Write the ISO to a USB flash drive (replace `/dev/sdX` with the flash drive,
   not the system disk):

```sh
sudo dd if=$HOME/gentoo-ai/iso/install-amd64-minimal-*.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

2. Boot from the USB drive in UEFI and check the mode:

```sh
[ -d /sys/firmware/efi ] && echo "UEFI OK" || echo "BIOS mode"
```

3. Set up the network, set a temporary root password and start SSH:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
passwd root
rc-service sshd start
```

4. From the host copy the repository, stage3 and NVIDIA driver:

```sh
scp -r ~/gentoo-install root@<T430-IP>:/root/
scp ~/gentoo-ai/stage3/stage3-amd64-openrc-*.tar.xz root@<T430-IP>:/root/
scp ~/gentoo-install/assets/T430/NVIDIA-Linux-x86_64-390.157.run \
  root@<T430-IP>:/root/gentoo-install/assets/T430/
```

5. In the live system install missing tools:

```sh
# If there is no Portage tree (minimal stage3):
emerge-webrsync
emerge --ask dev-perl/App-cpanminus sys-fs/dosfstools sys-apps/util-linux
# btrfs only:
emerge --ask sys-fs/btrfs-progs
```

`emerge-webrsync` needs at least 8 GiB free on the live root. If the download
fails because of DNS, stop `dhcpcd` (`rc-service dhcpcd stop`) and set
`nameserver 10.0.2.3` and `nameserver 1.1.1.1` in `/etc/resolv.conf`.

T430 profile: `vmdemo-profile_T430.json`. Kernel is pinned to
`~sys-kernel/gentoo-sources-6.1.196`, NVIDIA driver — 390.157 from a local
`.run` file.

#### B.2 Ready prompt for the T430

```text
You are an AI agent that fully installs Gentoo Linux on a ThinkPad
T430. Work on your own, run commands in the terminal, check the
result of each command and do not hide errors.

Input:
- Repository: /root/gentoo-install
- Install scenario: ThinkPad T430
- Target disk: /dev/sda (or /dev/nvme0n1; check lsblk)
- Stage3 tarball: /root/stage3-amd64-openrc-*.tar.xz
- NVIDIA driver: assets/T430/NVIDIA-Linux-x86_64-390.157.run
- Boot: UEFI, GPT, 512 MiB ESP in /efi, GRUB UEFI
- File system: ext4 (or btrfs on user request); swap: zram
- User: user (temporary password gentoo, change it later)
- Hostname: chicagoist
- Language and time zone: ru_RU.UTF-8, Europe/Berlin
- Network: NetworkManager, Wi-Fi/Ethernet
- Desktop: minimal XFCE without LightDM (login via startx),
  panel with dock and widgets, Ubuntu fonts, Vim wallpapers (English by
  default, Russian with T430-set-wallpaper ru), fastfetch.
- SSH: openssh, port 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, incoming denied, outgoing allowed, only 44/tcp open.
- Swap: zram only (zram-init, zstd, 50% RAM, 1024–8192 MiB), no
  swap partition and no swapfile.
- Base development tools: dev-vcs/git, app-editors/vim, dev-debug/gdb,
  dev-build/cmake, dev-util/pkgconf, dev-debug/strace, sys-process/lsof.

You must use all skills from the repository:
1. Collect information — skill gentoo-prepare-data
   (tools/gentoo-install-skills/skills/gentoo-prepare-data/SKILL.md):
   - run collect_system_info.pl for system_info.json;
   - run fetch_gentoo_wiki.pl for the local wiki.gentoo.org
     (install cpanm if needed);
   - check both results and do not overwrite ready files without
     user confirmation.
2. Build the profile — skill gentoo-install-profile
   (tools/gentoo-install-skills/skills/gentoo-install-profile/SKILL.md):
   - run detect_T430.pl and gentoo_profile_T430.pl --check;
   - build and validate the T430 profile (gentoo_profile_T430.pl --validate),
     using vmdemo-profile_T430.json as a reference;
   - check target_disk, root=ext4 or btrfs, swap=zram, boot_mode=uefi.
3. Build the install bundle — skill gentoo-install-generate
   (tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md):
   - generate the bundle:
     perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
       --profile gentoo_profile.json \
       --system-info system_info.json \
       --out gentoo-install-bundle --username user --force;
   - check it as a completeness check and adapt for T430 per
     docs/install-t430.md: kernel ~sys-kernel/gentoo-sources-6.1.196
     (pinned version), NVIDIA 390.157 from the local .run, thinkfan,
     Wi-Fi 6000 and Bluetooth BCM20702 firmware;
   - check the syntax of all generated shell scripts.
4. Install:
   - the main path for T430 is docs/install-t430.md and the T430 scripts:
     perl vm-demo/scripts/install_from_profile_T430.pl \
       vmdemo-profile_T430.json /root/stage3-amd64-openrc-*.tar.xz \
       [--fs=btrfs];
     then mount /dev/sda2 (and /dev/sda1 in /efi), enter chroot and
     run bash /root/real-install-chroot_T430.sh;
   - before formatting show the user the target disk and get
     confirmation;
   - check the expected markers Stage 1 finished, T430_DESKTOP_INSTALL_OK,
     T430_REAL_INSTALL_OK;
   - on error stop, show the cause, fix it and run again.
5. Test the result:
   - before reboot check syntax and repository smoke tests:
     sh tools/gentoo-install-skills/tests/smoke.sh;
   - after reboot log in (user / gentoo) and run the checks from
     docs/verification.md:
     hostname, /etc/os-release, locale, timezone, uname -r (kernel 6.1.196);
     lsblk, /etc/fstab without swap, swapon --show/zramctl (zram only);
     LightDM and XFCE login, XFCE panel with dock and widgets, Vim wallpaper
     without desktop icons, fastfetch;
     Thunar/udisks/polkit/gvfs, nm-applet, blueman-applet, pavucontrol,
     xfce4-xkb-plugin, Ubuntu fonts;
     git --version, vim --version, gdb --version, cmake --version,
     pkg-config --version, strace --version, lsof -v;
     rc-service sshd status, ss -ltn | grep ':44 ',
     ssh -p 44 user@localhost;
     sudo ufw status verbose (default deny incoming, allow outgoing,
     only 44/tcp allowed);
     T430-set-wallpaper ru and T430-set-wallpaper en;
     lsmod | grep -E 'i915|nvidia', rc-service thinkfan status;
   - write a short report: what was checked, what passed, what failed, which
     check commands you ran.

Limits:
- do not format disks other than the explicitly confirmed target disk;
- do not git commit/push without an explicit user request;
- do not leave personal data in files — use user name user;
- do not install Snap or Flatpak;
- do not update the T430 kernel: version 6.1.196 is pinned (branch 6.1 is EOL, but needed for NVIDIA 390.157); do not delete the kernel mask;
- after install remind to change temporary passwords (passwd root and
  passwd user), check SSH on port 44, and do maintenance:
  `eselect news read`, `dispatch-conf`, `eclean-dist --deep`, SSH keys,
  btrfs snapshots (`btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`).
```

After install remove the USB drive and boot from the Gentoo disk. Press Enter
in the GRUB menu. Log in as `user` / `gentoo` in the LightDM window (fallback:
`startx` from the console).

### 4. Example C. Install on any other computer

#### C.1 Boot the live system and give the agent access

1. Write the ISO to a USB flash drive (replace `/dev/sdX` with the flash drive):

```sh
sudo dd if=$HOME/gentoo-ai/iso/install-amd64-minimal-*.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

2. Boot from the USB drive. Enable UEFI in firmware if UEFI boot is needed.
   Check the mode:

```sh
[ -d /sys/firmware/efi ] && echo "UEFI" || echo "BIOS"
```

3. Set up the network, set a temporary root password and start SSH:

```sh
ip -brief addr
ping -c 1 distfiles.gentoo.org
passwd root
rc-service sshd start
```

4. From the host copy the repository and stage3:

```sh
scp -r ~/gentoo-install root@<PC-IP>:/root/
scp ~/gentoo-ai/stage3/stage3-amd64-openrc-*.tar.xz root@<PC-IP>:/root/
```

5. In the live system install `cpanm` and partitioning tools:

```sh
# If there is no Portage tree (minimal stage3):
emerge-webrsync
emerge --ask dev-perl/App-cpanminus sys-fs/dosfstools sys-apps/util-linux
# btrfs only:
emerge --ask sys-fs/btrfs-progs
# xfs only:
emerge --ask sys-fs/xfsprogs
```

`emerge-webrsync` needs at least 8 GiB free on the live root. If DNS does not
work, stop `dhcpcd` and set `nameserver 10.0.2.3` and `nameserver 1.1.1.1` in
`/etc/resolv.conf`.

6. Find the target disk name and give it to the agent:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MOUNTPOINTS
```

#### C.2 Ready prompt for another computer

Replace the values in square brackets before giving it to the agent.

```text
You are an AI agent that fully installs Gentoo Linux on a common
amd64 computer. Work on your own, run commands in the terminal,
check the result of each command and do not hide errors.

Input:
- Repository: /root/gentoo-install
- Install scenario: another computer (not T430, not the vm-demo stand)
- Target disk: [DISK, for example /dev/sda or /dev/nvme0n1]
- Stage3 tarball: /root/stage3-amd64-openrc-*.tar.xz
- Boot: [UEFI or BIOS; check /sys/firmware/efi]
- File system: [ext4, btrfs or xfs]; swap: zram
- User: user (temporary password gentoo, change it later)
- Hostname: chicagoist
- Language and time zone: ru_RU.UTF-8, Europe/Berlin
- Network: NetworkManager, [Ethernet and/or Wi-Fi]
- Video: [amd64 GPU: intel, amdgpu, nouveau or nvidia; set VIDEO_CARDS]
- Desktop: [xfce or console]; for xfce — minimal XFCE without
  LightDM (login via lightdm-gtk-greeter), panel with dock and widgets, Ubuntu fonts,
  Vim wallpapers, fastfetch.
- SSH: openssh, port 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, incoming denied, outgoing allowed, only 44/tcp open.
- Swap: zram only (zram-init, zstd, 50% RAM, 1024–8192 MiB), no
  swap partition and no swapfile.
- Drivers and firmware: determine from system_info.json and add only what
  this computer needs (Wi-Fi/Bluetooth firmware, Intel or AMD microcode,
  video driver). Do not install thinkfan, NVIDIA 390.157 and T430 firmware
  without confirmation.
- Base development tools: dev-vcs/git, app-editors/vim, dev-debug/gdb,
  dev-build/cmake, dev-util/pkgconf, dev-debug/strace, sys-process/lsof.

You must use all skills from the repository:
1. Collect information — skill gentoo-prepare-data
   (tools/gentoo-install-skills/skills/gentoo-prepare-data/SKILL.md):
   - run collect_system_info.pl for system_info.json;
   - run fetch_gentoo_wiki.pl for the local wiki.gentoo.org
     (install cpanm if needed);
   - check both results and do not overwrite ready files without
     user confirmation.
2. Build the profile — skill gentoo-install-profile
   (tools/gentoo-install-skills/skills/gentoo-install-profile/SKILL.md):
   - run self-check gentoo_profile.pl --check;
   - ask the user questions (via ask_user or --interactive) and
     save gentoo_profile.json;
   - validate the profile with gentoo_profile.pl --validate;
   - for your computer create a separate profile and do not overwrite
     vmdemo-profile_T430.json and vmdemo-profile.json.
3. Build the install bundle — skill gentoo-install-generate
   (tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md):
   - generate the bundle:
     perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
       --profile gentoo_profile.json \
       --system-info system_info.json \
       --out gentoo-install-bundle --username user --force;
   - check and adapt for the specific hardware everything the generator cannot
     decide itself: video driver, firmware, Wi-Fi/Bluetooth, kernel,
     microcode, boot loader, power;
   - check the syntax of all generated shell scripts.
4. Install:
   - follow docs/install-other-pc.md and the generated bundle README;
   - before formatting show the user the target disk and get
     confirmation; check that the disk is not mounted;
   - run the install:
     cd gentoo-install-bundle
     CONFIRM_WIPE=YES bash scripts/run-install.sh \
       /root/stage3-amd64-openrc-*.tar.xz;
   - check the expected markers STAGE1_OK, GENTOO_INSTALL_OK,
     XFCE_DESKTOP_OK (if XFCE is selected);
   - on error stop, show the cause, fix it and run again.
5. Test the result:
   - before reboot check syntax and repository smoke tests:
     sh tools/gentoo-install-skills/tests/smoke.sh;
   - after reboot log in (user / gentoo) and run the checks from
     docs/verification.md:
     hostname, /etc/os-release, locale, timezone, uname -r;
     lsblk, /etc/fstab without swap, swapon --show/zramctl (zram only);
     git --version, vim --version, gdb --version, cmake --version,
     pkg-config --version, strace --version, lsof -v;
     if XFCE is selected: LightDM and XFCE login, panel with dock and widgets,
     Vim wallpaper, fastfetch, Thunar/udisks/polkit/gvfs, nm-applet, blueman-applet,
     pavucontrol, xfce4-xkb-plugin, Ubuntu fonts;
     rc-service sshd status, ss -ltn | grep ':44 ',
     ssh -p 44 user@localhost;
     sudo ufw status verbose (default deny incoming, allow outgoing,
     only 44/tcp allowed);
   - check boot and the video driver per system_info.json (lsmod, lspci -k);
   - write a short report: what was checked, what passed, what failed, which
     check commands you ran; take a desktop screenshot if the system is graphical.

Limits:
- do not format disks other than the explicitly confirmed target disk;
- do not git commit/push without an explicit user request;
- do not leave personal data in files — use user name user;
- do not install Snap or Flatpak;
- do not run T430 scripts on another computer;
- after install remind to change temporary passwords (passwd root and
  passwd user) and check SSH on port 44.
```

### 5. What the agent does next

The agent goes through five stages: data collection (`gentoo-prepare-data`), profile
(`gentoo-install-profile`), bundle generation (`gentoo-install-generate`),
install per the chosen document and check per `docs/verification.md`.
It asks profile questions itself, so prepare the answers in advance:
disk name, file system (ext4 or btrfs), boot loader, network and
user settings.

If the agent stopped at the self-check stage or the install returned
an error, give it the error text and say what to fix; after the
fix ask it to repeat the check and continue from the same stage.

The agent must check package atoms before install and after editing package
lists or documentation:
`perl tools/gentoo-install-skills/scripts/check-package-atoms.pl --online README.md docs/*.md vm-demo/scripts/*.sh`.
Packages sometimes move to new Portage categories (for example, gdb is now
`dev-debug/gdb`, cmake — `dev-build/cmake`, lsof — `sys-process/lsof`).
The install scripts also check atoms (`check_atoms`) before `emerge`.

