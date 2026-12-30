# Установка Gentoo только с помощью AI-агента

Эта инструкция описывает установку системы целиком силами AI-агента с
доступом к терминалу. Человек скачивает образ Gentoo, поднимает live-среду
и даёт агенту доступ к ней. Дальше агент сам собирает данные о железе,
готовит профиль, генерирует установочный комплект, устанавливает систему и
проверяет результат.

> **Внимание:** установка стирает выбранный диск. Агент должен получить
> явное подтверждение целевого диска от пользователя перед форматированием.

## 0. Что понадобится

- Компьютер-хост с интернетом и 20–25 GiB свободного места.
- Для виртуальной установки: `qemu-system-x86_64`, `qemu-img` и доступ к
  `/dev/kvm` (подойдут также VirtualBox или VMware).
- Для установки на реальный компьютер: загрузочная USB-флешка 2 GiB+.
- AI-агент с доступом к терминалу и файлам, например Codex, Claude Code,
  Codebuff или другой агент, который умеет выполнять команды в оболочке.
- Копия этого репозитория: `git clone https://github.com/chicagoist/gentoo-install.git`
  (или архив репозитория).

## 1. Скачать образ Gentoo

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

## 2. Подготовить live-среду и дать агенту доступ

### Вариант A. Виртуальная машина QEMU (рекомендуется для первого запуска)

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

### Вариант B. Реальный компьютер

Запишите ISO на USB-флешку:

```sh
sudo dd if=$HOME/gentoo-ai/iso/install-amd64-minimal-*.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

Замените `/dev/sdX` на флешку (не на системный диск). Загрузитесь с неё в
UEFI-режиме. В live-системе настройте сеть, задайте временный пароль root и
запустите SSH, как в варианте A; агент подключится по адресу машины.

### Копирование репозитория и stage3 в live-среду

Агент может работать прямо в live-системе. Скопируйте туда репозиторий и
stage3:

```sh
scp -P 2222 -r ~/gentoo-install root@127.0.0.1:/root/
scp -P 2222 ~/gentoo-ai/stage3/stage3-amd64-openrc-*.tar.xz root@127.0.0.1:/root/
```

Если используется реальный компьютер, скопируйте те же файлы на live-систему
любым способом (USB, `scp`, `rsync`). В live-системе должен быть `perl`,
`tar`, `xz`, `curl` или `wget`. Для `fetch_gentoo_wiki.pl` нужен `cpanm`:

```sh
emerge --ask dev-perl/App-cpanminus
```

## 3. Передать агенту готовый промпт

Откройте AI-агента в терминале на live-системе (или подключите агента к
ней по SSH) и передайте ему промпт ниже. Замените значения в квадратных
скобках: путь к репозиторию, целевой диск, сценарий и параметры.

```text
Ты — AI-агент, который полностью устанавливает Gentoo Linux на целевую
машину. Работай самостоятельно, выполняй команды в терминале, проверяй
результат каждой команды и не скрывай ошибки.

Исходные данные:
- Репозиторий: [ПУТЬ, например /root/gentoo-install]
- Сценарий установки: [VM | T430 | ДРУГОЙ ПК]
- Целевой диск: [ДИСК, например /dev/vda; для VM это виртуальный диск]
- Stage3 tarball: [ПУТЬ, например /root/stage3-amd64-openrc-*.tar.xz]
- Пользователь: user (временный пароль gentoo, потом его нужно сменить)
- Hostname: chicagoist
- Язык и часовой пояс: ru_RU.UTF-8, Europe/Berlin
- Сеть: NetworkManager, Wi-Fi/Ethernet
- Рабочий стол: минимальный XFCE без LightDM (вход через startx),
  панель с доком, виджеты, шрифты Ubuntu, обои Vim (английские по умолчанию,
  русские по T430-set-wallpaper ru), fastfetch.
- SSH: openssh, порт 44, PermitRootLogin no, PasswordAuthentication yes.
- Firewall: UFW, входящие запрещены, исходящие разрешены (браузер, почта,
  торренты, мессенджеры, Zoom и т.п.), открыт только 44/tcp.
- Swap: только zram (zram-init, zstd, 50% RAM, 1024–8192 MiB), без
  swap-раздела и swapfile.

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
   - для T430 используй gentoo_profile_T430.pl и detect_T430.pl.
3. Сборка установочного комплекта — навык gentoo-install-generate
   (tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md):
   - сгенерируй комплект:
     perl tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
       --profile gentoo_profile.json \
       --system-info system_info.json \
       --out gentoo-install-bundle;
   - проверь и адаптируй под конкретное железо всё, что генератор не может
     определить сам (видеодрайвер, прошивки, Wi-Fi/Bluetooth, NVIDIA и т.п.);
   - проверь синтаксис всех сгенерированных shell-скриптов.
4. Установка:
   - следуй выбранному документу:
     VM — docs/install-vm.md, T430 — docs/install-t430.md,
     другой ПК — docs/install-other-pc.md;
   - перед форматированием покажи пользователю целевой диск и получи
     подтверждение; только потом запускай установку с CONFIRM_WIPE=YES;
   - выполни stage 1 (разметка, форматирование, stage3), chroot-установку,
     сборку/установку ядра и драйверов, установку загрузчика GRUB,
     настройку XFCE, fastfetch, SSH на порту 44 и UFW;
   - проверяй ожидаемые маркеры (STAGE1_OK, GENTOO_INSTALL_OK,
     XFCE_DESKTOP_OK и др. из README комплекта);
   - при ошибке остановись, покажи причину, исправь и повтори.
5. Тестирование результата:
   - до перезагрузки проверь синтаксис и smoke-тесты репозитория:
     sh tools/gentoo-install-skills/tests/smoke.sh;
   - после перезагрузки войди в установленную систему (user / gentoo) и
     выполни проверки из docs/verification.md:
     hostname, /etc/os-release, locale, timezone, uname -r;
     lsblk, /etc/fstab без swap, swapon --show/zramctl (только zram);
     startx, панель XFCE с доком и виджетами, обои Vim без значков
     рабочего стола, fastfetch;
     Thunar/udisks/polkit/gvfs, nm-applet, blueman-applet, pavucontrol,
     xfce4-xkb-plugin, шрифты Ubuntu;
     rc-service sshd status, ss -ltn | grep ':44 ', ssh -p 44 user@localhost,
     sudo ufw status verbose (default deny incoming, allow outgoing,
     разрешён только 44/tcp);
     T430-set-wallpaper ru и T430-set-wallpaper en.
   - для VM/T430, если есть скрипты стенда, используй vm-demo/README.md,
     vm-demo/README_T430.md и vm-demo/GUIDE_XFCE_T430.md;
   - запиши краткий отчёт: что проверено, что прошло, что не прошло,
     какие команды проверки выполнял; сделай скриншот рабочего стола,
     если система графическая.

Ограничения:
- не форматируй диски, кроме явно подтверждённого целевого диска;
- не делай git commit/push без явной просьбы пользователя;
- не оставляй в файлах персональные данные — используй имя пользователя
  user;
- не устанавливай Snap и Flatpak;
- после установки напомни пользователю сменить временные пароли
  (passwd root и passwd user) и проверить вход по SSH на порту 44.
```

## 4. Что делает агент дальше

Агент проходит пять этапов: сбор данных (`gentoo-prepare-data`), профиль
(`gentoo-install-profile`), генерация комплекта (`gentoo-install-generate`),
установка по выбранному документу и проверка по `docs/verification.md`.
Он сам задаёт вопросы о профиле, поэтому заранее подготовьте ответы:
имя диска, файловая система (ext4 или btrfs), загрузчик, параметры сети и
пользователя.

Если агент остановился на этапе самодиагностики или установка вернула
ошибку, передайте ему текст ошибки и укажите, что нужно исправить; после
исправления попросите повторить проверку и продолжить с того же этапа.
