# Установка Gentoo с помощью AI-агента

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
`dev-vcs/git`, `app-editors/vim`, `dev-util/gdb`, `dev-util/cmake`,
`dev-util/pkgconf`, `dev-util/strace`, `dev-util/lsof`.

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
- Рабочий стол: минимальный XFCE без LightDM (вход через startx),
  панель с доком и виджетами, шрифты Ubuntu, обои Vim (английские по
  умолчанию, русские по gentoo-set-wallpaper ru), fastfetch.
- SSH: openssh, порт 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, входящие запрещены, исходящие разрешены, открыт только
  44/tcp.
- Swap: только zram (zram-init, zstd, 50% RAM, 1024–8192 MiB), без
  swap-раздела и swapfile.
- Базовые утилиты разработки: dev-vcs/git, app-editors/vim, dev-util/gdb,
  dev-util/cmake, dev-util/pkgconf, dev-util/strace, dev-util/lsof.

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
     startx, панель XFCE с доком и виджетами, обои Vim без значков
     рабочего стола, fastfetch;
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

Войдите как `user` / `gentoo`, затем выполните `startx`. Подробный чек-лист
— в [verification.md](verification.md).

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
emerge --ask dev-perl/App-cpanminus sys-fs/dosfstools sys-apps/util-linux
# только для btrfs:
emerge --ask sys-fs/btrfs-progs
```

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
- Рабочий стол: минимальный XFCE без LightDM (вход через startx),
  панель с доком и виджетами, шрифты Ubuntu, обои Vim (английские по
  умолчанию, русские по T430-set-wallpaper ru), fastfetch.
- SSH: openssh, порт 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, входящие запрещены, исходящие разрешены, открыт только
  44/tcp.
- Swap: только zram (zram-init, zstd, 50% RAM, 1024–8192 MiB), без
  swap-раздела и swapfile.
- Базовые утилиты разработки: dev-vcs/git, app-editors/vim, dev-util/gdb,
  dev-util/cmake, dev-util/pkgconf, dev-util/strace, dev-util/lsof.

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
     startx, панель XFCE с доком и виджетами, обои Vim без значков
     рабочего стола, fastfetch;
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
- ядро T430 не обновляй выше 6.1.196; не удаляй маску версии ядра;
- после установки напомни сменить временные пароли (passwd root и
  passwd user) и проверить SSH на порту 44.
```

После установки выньте USB и загрузитесь с диска Gentoo. В меню GRUB
нажмите Enter. Войдите как `user` / `gentoo` и запустите `startx`.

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
emerge --ask dev-perl/App-cpanminus sys-fs/dosfstools sys-apps/util-linux
# только для btrfs:
emerge --ask sys-fs/btrfs-progs
# только для xfs:
emerge --ask sys-fs/xfsprogs
```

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
  LightDM (вход через startx), панель с доком и виджетами, шрифты Ubuntu,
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
- Базовые утилиты разработки: dev-vcs/git, app-editors/vim, dev-util/gdb,
  dev-util/cmake, dev-util/pkgconf, dev-util/strace, dev-util/lsof.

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
     если выбран XFCE: startx, панель с доком и виджетами, обои Vim,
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
