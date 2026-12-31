# Установка Gentoo в виртуальной машине (версия VM) / Gentoo install in a virtual machine (VM version)

[Русский](#установка-gentoo-в-виртуальной-машине-версия-vm) | [English](#gentoo-install-in-a-virtual-machine-vm-version)

## Установка Gentoo в виртуальной машине (версия VM)

> Актуальная документация проекта: [../README.md](../README.md) и
> [../docs/install-vm.md](../docs/install-vm.md). В новом процессе T430
> swapfile заменён на zram (swap в ОЗУ), а минимальный XFCE ставится
> скриптом `install_xfce_vm_T430.sh`. Разделы ниже про swapfile описывают
> базовый консольный демо-стенд.

Это пошаговая инструкция для новичка в Gentoo. Она описывает демонстрационный
стенд `vm-demo`: live-образ Gentoo в QEMU, опрос и установку системы на второй
виртуальный диск, первый запуск и проверку binhost.

Если вы никогда не ставили Gentoo, просто выполняйте шаги по порядку и
копируйте команды в терминал. Все команды на хосте выполняются из корня
проекта:

```sh
cd /home/user/Documents/GentooWiKi_en
```

## 1. Что получится в итоге

- `vm-demo/vm/base.qcow2` — маленький live-образ Gentoo (около 0,85 GiB).
  Он загружается в окне QEMU, сам запускает опрос и показывает установку.
- `vm-demo/vm/target.qcow2` — виртуальный жёсткий диск 7 GiB, на который
  ставится Gentoo.
- В окне VM вы отвечаете на вопросы профиля. Затем скрипты сами:
  1. размечают `/dev/vdb` и создают ext4;
  2. распаковывают stage3;
  3. настраивают hostname, время, локаль, клавиатуру, `make.conf`;
  4. настраивают официальный binhost (`/etc/portage/binrepos.conf/gentoo.conf`);
  5. обновляют `@world` и ставят `gentoo-kernel-bin`, GRUB и `dhcpcd`;
  6. создают вашего пользователя и пароль;
  7. создают swapfile, ставят GRUB и выключают live-VM.
- После установки `target.qcow2` можно загрузить ОТДЕЛЬНО как обычный диск с
  Gentoo: GRUB → консольный вход.

Устанавливается только консольный вариант: без Xorg, LightDM и Xfce.
Тяжёлые программы из профиля (firefox, chromium, libreoffice, rust, llvm и
другие) не устанавливаются.

## 2. Что нужно на компьютере

- Linux x86_64 с включённым KVM (`/dev/kvm` существует).
- QEMU (`qemu-system-x86_64`, `qemu-img`), `fakeroot`, `mke2fs` (e2fsprogs),
  `perl`, `sha256sum`, `tar`, `xz`.
- Интернет: live-VM скачивает дерево Portage и бинарные пакеты с
  `distfiles.gentoo.org` через NAT QEMU.
- Ядро и initrd хоста для запуска live-образа:
  `/boot/vmlinuz-6.1.0-16-amd64` и `/boot/initrd.img-6.1.0-16-amd64`.
  Если у вас другая версия ядра, поправьте пути в `vm-demo/scripts/run-interactive.sh`
  и `vm-demo/scripts/run-demo.sh` (см. раздел 10).
- Свободное место на разделе с проектом: около 10 ГБ на время сборки
  (rootfs ~2,4 ГБ, временный raw-образ 8 ГБ, live-образ ~2 ГБ,
  target ~6 ГБ, архив ~2 ГБ). После сборки временный raw удаляется.
- Модули ядра хоста `/lib/modules/6.1.0-16-amd64` должны существовать:
  скрипт копирует их в live-образ для сети virtio.

Проверка инструментов:

```sh
command -v qemu-system-x86_64 qemu-img fakeroot mke2fs perl
ls -l /dev/kvm
ls -l /boot/vmlinuz-6.1.0-16-amd64 /boot/initrd.img-6.1.0-16-amd64
ls -d /lib/modules/6.1.0-16-amd64
```

## 3. Состав каталога `vm-demo`

```
vm-demo/
  README.md                  эта инструкция
  REPORT-2026-12-29.md      отчёт о работе за 29.12.2026
  cache/
    stage3-amd64-openrc-20261227T170109Z.tar.xz   stage3 (267 МиБ)
    stage3.sha256
  rootfs/                    распакованный stage3 + скрипты (строится скриптом)
  vm/
    base.qcow2               live-образ (собран заново 29.12.2026)
    target.qcow2             чистый целевой диск 7 GiB для новой установки
    target-console-installed-2026-12-29.qcow2   архив установленной системы
    target-console-installed-2026-12-29.qcow2.sha256
  artifacts/                 логи и скриншоты прошлых запусков
  scripts/
    prepare-rootfs.sh        распаковывает stage3, наполняет rootfs, делает base.img
    prepare-interactive.sh   обновляет скрипты в rootfs, пересобирает base.qcow2
                             и создаёт новый пустой target.qcow2
    run-interactive.sh       запускает live-VM с окном на рабочем столе
    start-interactive.sh     запускается внутри live-VM: опрос и установка
    continue-real-install.sh запускается внутри live-VM: реальная установка в chroot
    real-install-chroot.sh   шаги установки внутри chroot целевой системы
    install_from_profile.pl  демо-установщик: разметка, ext4, stage3, конфиги
    bash_profile.txt         профиль shell в live-VM (сеть, автозапуск сценария)
    answers.txt              ответы для автоматического демо без окна
    run-live.sh              автоматический сценарий без окна (serial)
    run-demo.sh              автоматический прогон: сборка + live + проверка
    verify-target.sh         проверка установленной системы (только демо)
```

Основные скрипты проекта (опрос, профиль, wiki) лежат в
`/home/user/Documents/GentooWiKi_en/gentoo-install-skills/scripts`.
`prepare-interactive.sh` копирует их в rootfs live-образа.

## 4. Чистая сборка live-образа с нуля

### 4.1 Проверьте stage3 и wiki

stage3 уже лежит в `vm-demo/cache`:

```sh
ls -lh vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
sha256sum vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Ожидаемая сумма:
`d2839cc3e4063f5233d517fef6a4afc91cc39cdf6bcc1e51f70e904865fb1aec`.

Если файла нет, скачайте его (дата в имени может быть свежее; тогда поменяйте
имя файла и переменную `STAGE3` в `prepare-rootfs.sh`):

```sh
mkdir -p vm-demo/cache
wget -O vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  https://distfiles.gentoo.org/releases/amd64/autobuilds/20261227T170109Z/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Локальная wiki для вопросов профиля: `gentoo_wiki_pl_md/` в корне проекта.
Если её нет, выполните в корне проекта:

```sh
perl gentoo-install-skills/scripts/fetch_gentoo_wiki.pl
```

### 4.2 Соберите rootfs и live-образ

Если каталог `vm-demo/rootfs` ещё не существует (первая сборка или полная
пересборка), выполните:

```sh
sh vm-demo/scripts/prepare-rootfs.sh
```

Скрипт распакует stage3, скопирует проект, wiki, stage3-архив внутрь rootfs и
сделает `vm-demo/vm/base.img` (8 ГиБ, для автоматического демо). Это занимает
несколько минут.

Затем соберите загрузочный live-образ `base.qcow2` и свежий `target.qcow2`:

```sh
sh vm-demo/scripts/prepare-interactive.sh
```

Внимание: этот скрипт УДАЛЯЕТ старый `vm-demo/vm/target.qcow2` и создаёт
новый пустой диск 7 GiB. Если на старом диске есть установленная система,
сначала сохраните архив (раздел 7).

Если `rootfs` уже есть, а вы поменяли только скрипты, достаточно выполнить
один `prepare-interactive.sh`: он заново скопирует скрипты в rootfs и
пересоберёт `base.qcow2` и `target.qcow2`.

## 5. Запуск live-VM и установка

Запустите VM с окном:

```sh
DISPLAY=:0 XAUTHORITY=$HOME/.Xauthority sh vm-demo/scripts/run-interactive.sh
```

Появится окно с заголовком `Gentoo install skills - interactive`. Внутри
автоматически войдёт root на tty1, подготовит сеть и начнёт сценарий.

### 5.1 Сбор фактов и вопросы профиля

Сначала скрипт сам соберёт `system_info.json` и покажет краткие факты о VM.
Затем начнутся вопросы. Правила ответов:

- Enter без текста — принять значение в квадратных скобках `[значение]`.
- Для выбора из списка введите одно слово из скобок, например `openrc`.
- Для `yes/no` введите `yes` или `no`.
- Списки пакетов вводятся через запятую или пробел. Enter — оставить
  предложенный список. `-` — пустой список.
- Hostname: пробелы автоматически заменяются на `-`. Допустимы латинские
  буквы, цифры, `-` и `.`. При ошибке скрипт повторит вопрос.
- В конце будет экран `Review of answers`. Нажмите Enter, чтобы принять все
  ответы. Если хотите изменить строку, введите её номер и ответьте заново.
  `q` + Enter отменяет создание профиля.

Рекомендуемые ответы для консольной установки в этой VM:

| Вопрос | Ответ |
|---|---|
| Hostname | `gentoo-vm` |
| Timezone | `Europe/Berlin` |
| Computer form factor | `vm` |
| Init system | `openrc` |
| Enable multilib (amd64 only) | `yes` |
| Target disk for Gentoo | `/dev/vdb` |
| Bootloader | `grub` |
| Kernel mode | `binary` (пакет `gentoo-kernel-bin`) |
| Root filesystem | `ext4` |
| Encrypt root with LUKS | `no` |
| Swap type | `swapfile` |
| Swap size in GiB | `1` (можно `4`; на диске 7 GiB установщик ограничит до 1 GiB) |
| Power goal | `balanced` |
| Power tool | `none` |
| Package build policy | `compile_core_binary_heavy` |
| Packages compiled from source | Enter (список по умолчанию) |
| Packages installed as binary | Enter (список по умолчанию) |
| Binary package source | `official` (или `official+local`) |
| MAKEOPTS | `-j4` |
| Parallel emerge jobs | `4` |
| System locale UTF-8 | `ru_RU.UTF-8` (или `en_US.UTF-8`) |
| LINGUAS | `ru` (или `en`) |
| Locales to generate | `ru_RU.UTF-8` |
| X11/Wayland keyboard layouts | `us,ru` |
| Keyboard variant | Enter (пусто) |
| X11 keyboard options | Enter (пусто) |
| Console keymap | `us` |
| Console font | `default` |
| Desktop environment / compositor | **`console`** |
| Login shell | `bash` |
| Extra packages to install | Enter (или `-`) |
| Extra global USE flags | Enter (или `-`) |

Важно: для консольного варианта выберите `Desktop environment: console`.
Тогда вопросы про display server и оконный менеджер не задаются, а Xorg и
Xfce не попадут в установку.

После принятия ответов скрипт проверит профиль (`Result: PASS`) и спросит:
`Install Gentoo on /dev/vdb using this profile?` Нажмите Enter (или введите
что-то и Enter), чтобы запустить демо-установщик.

### 5.2 Первый этап установки (без chroot)

`install_from_profile.pl`:
- удалит старую таблицу разделов на `/dev/vdb` и создаст один раздел
  `/dev/vdb1`;
- создаст ext4, смонтирует в `/mnt/gentoo`, распакует stage3;
- запишет hostname, timezone, locale, keymap, `make.conf`;
- создаст `/mnt/gentoo/etc/portage/binrepos.conf/gentoo.conf` с официальным
  binhost для amd64:
  `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`;
- создаст swapfile 1 GiB и запишет `/etc/fstab`.

Затем автоматически запустится `continue-real-install.sh`. Он покажет план
следующих шагов. У вас есть 20 секунд: нажмите Enter, чтобы начать сразу.
Если ничего не нажимать, установка начнётся сама.

### 5.3 Второй этап: установка в chroot

Скрипт проверит сеть, смонтирует диск, выполнит `emerge-webrsync`, выберет
консольный профиль `default/linux/amd64/23.0`, обновит `@world` и установит
`sys-kernel/gentoo-kernel-bin`, `sys-boot/grub`, `net-misc/dhcpcd`.
Бинарные пакеты скачиваются с binhost (флаги `--getbinpkg --binpkg-respect-use=y`).

Затем скрипт попросит создать пользователя. Это два разных шага:

1. **LOGIN NAME** — только имя для входа. Пример: `user`. Требования:
   строчные латинские буквы, цифры, `_` и `-`; начинается с буквы или `_`.
   Пароль здесь вводить НЕ нужно. После ввода скрипт покажет
   `Login name read: '...'` и спросит `Is this login name correct? [Y/n]`.
   Нажмите Enter или `y`. Если ошиблись — `n` и введите заново.
2. **PASSWORD** — пароль для этого пользователя. Символы не видны на экране.
   Введите пароль один раз, затем тот же пароль ещё раз. При пустом пароле
   или несовпадении скрипт попросит повторить.

После успеха появится `Password accepted for user '...'`. Пользователь
добавляется в группы `wheel`, `audio`, `video`, `cdrom`, `usb` (если они есть).
Пароль root в этой демо-системе: `gentoo`.

Далее скрипт включит сервисы, создаст swapfile, установит GRUB в MBR диска
`/dev/vdb`, проверит `/etc/fstab` и напечатает `REAL_INSTALL_OK`. После этого
`continue-real-install.sh` напечатает `REAL INSTALL COMPLETE`, размонтирует
диск и выключит live-VM (через 10 секунд или сразу по Enter).

Не закрывайте окно QEMU вручную во время установки. Дождитесь
`REAL INSTALL COMPLETE` и выключения VM.

## 6. Первый запуск установленной Gentoo

Убедитесь, что старая live-VM уже выключена (PID `vm-demo/vm/target-qemu.pid`
не существует или процесс завершён). Запустите только установленный диск:

```sh
cd /home/user/Documents/GentooWiKi_en
DISPLAY=:0 XAUTHORITY=$HOME/.Xauthority qemu-system-x86_64 \
  -enable-kvm -cpu host -smp 4 -m 4096 \
  -drive "file=$PWD/vm-demo/vm/target.qcow2,if=virtio,format=qcow2" \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -vga std -display sdl -name "Gentoo install skills - target boot" \
  -monitor "unix:$PWD/vm-demo/vm/target-monitor.sock,server=on,wait=off" \
  -serial none -no-reboot -pidfile "$PWD/vm-demo/vm/target-qemu.pid"
```

В окне появится меню GRUB. Нажмите Enter (или подождите), Gentoo загрузится.
Войдите:

- `root` / пароль `gentoo`;
- или ваш логин и пароль, которые вы задали в шаге 5.3.

Проверка binhost после входа:

```sh
cat /etc/portage/binrepos.conf/gentoo.conf
emerge --info | grep -A9 'Binary Repositories:'
emerge -pv -g --binpkg-respect-use=y app-misc/tmux
```

Ожидаемый результат:

- в файле `gentoo.conf` адрес
  `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`;
- в выводе `emerge --info` секция `Binary Repositories:` с репозиторием
  `gentoo`, `location: /var/cache/binhost/gentoo`, `priority: 1`,
  `sync-uri: https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`,
  `verify-signature: True`;
- в выводе `emerge -pv` пакеты помечены `[binary]`, внизу
  `Size of downloads: ...`.

Важно: строка `PORTAGE_BINHOST ... Unset` в `emerge --info` — это НОРМАЛЬНО.
Современный Portage читает binhost из `/etc/portage/binrepos.conf/gentoo.conf`
и не записывает его в старую переменную `PORTAGE_BINHOST`. Ориентируйтесь на
секцию `Binary Repositories:` и пометку `[binary]` в `emerge -pv`.

Чтобы использовать binhost вручную, запускайте emerge с флагами
`--getbinpkg --binpkg-respect-use=y` (или `--usepkg`). Обычный `emerge` без
флагов собирает пакет из исходников.

Выключение VM: внутри системы выполните `poweroff` (из-под root) или
закройте окно QEMU.

## 7. Архив установленной системы и повторная чистая установка

### 7.1 Сохранить текущую установленную систему в архив

Сначала выключите VM. Затем сожмите диск:

```sh
cd /home/user/Documents/GentooWiKi_en
qemu-img convert -O qcow2 -c \
  vm-demo/vm/target.qcow2 \
  vm-demo/vm/target-console-installed-$(date +%F).qcow2
sha256sum vm-demo/vm/target-console-installed-$(date +%F).qcow2 \
  > vm-demo/vm/target-console-installed-$(date +%F).qcow2.sha256
```

Сжатый qcow2 можно запускать в QEMU напрямую как target-диск. Проверить
целостность перед запуском:

```sh
qemu-img check vm-demo/vm/target-console-installed-2026-12-29.qcow2
```

Уже сохранённый архив от 29.12.2026:

- файл: `vm-demo/vm/target-console-installed-2026-12-29.qcow2` (1,9 GiB);
- SHA-256:
  `3ec799f8aa626103469d2cb84f781b9078ed77a03f7b9ed0af8179c5abe1fa40`;
- внутри: консольная Gentoo, установленная на `/dev/vdb1`, GRUB (BIOS),
  ядро `gentoo-kernel-bin`, `dhcpcd`, пользователь `gentoo` (тестовый вход),
  root/пароль `gentoo`.

### 7.2 Начать установку заново с чистого диска

```sh
sh vm-demo/scripts/prepare-interactive.sh
sh vm-demo/scripts/run-interactive.sh
```

`prepare-interactive.sh` удалит `target.qcow2` и создаст новый пустой диск
7 GiB, а также пересоберёт `base.qcow2` с актуальными скриптами. Архив,
созданный в шаге 7.1, не удаляется. Дальше повторите раздел 5.

### 7.3 Полная пересборка с нуля (если изменён stage3 или wiki)

```sh
sh vm-demo/scripts/prepare-rootfs.sh
sh vm-demo/scripts/prepare-interactive.sh
```

### 7.4 Автоматическое демо без окна (для проверки скриптов)

```sh
sh vm-demo/scripts/run-demo.sh
```

Оно использует `answers.txt`, serial-консоль и создаёт
`artifacts/transcript-live.txt`, `artifacts/gentoo_profile.json` и другие
файлы. Это отдельный старый сценарий; для обычной установки с вопросами в
окне используйте разделы 4–5.

## 8. Где искать логи и что проверить при ошибке

Внутри live-VM (если установка остановилась и вы оказались в shell):

- `/root/project/gentoo_profile.json` — ответы профиля;
- `/root/project/install.log` — лог первого этапа;
- `/root/project/real-install.log` — полный лог chroot-установки;
- `cat /root/project/real-install.log | tail -50` — последние строки.

На хосте:

- `vm-demo/artifacts/interactive-real-console/real-install-run*.log` — логи
  прошлых консольных установок;
- `vm-demo/vm/interactive-qemu.log` — лог QEMU live-запуска;
- `vm-demo/vm/*.sha256` — контрольные суммы архивов;
- `vm-demo/REPORT-2026-12-29.md` — отчёт о проверках.

Если chroot-установка упала, цель остаётся смонтированной в `/mnt/gentoo`,
а вы остаётесь в shell live-VM. Можно посмотреть логи и повторить
`bash /root/continue-real-install.sh` или начать заново с чистого диска
через `prepare-interactive.sh`.

Частые проблемы:

| Симптом | Причина и решение |
|---|---|
| `Could not access KVM kernel module` | Нет прав на `/dev/kvm`. Добавьте пользователя в группу `kvm` или запускайте с правами, дающими доступ к KVM. |
| QEMU не стартует, нет файла ядра | В `run-interactive.sh` указан `/boot/vmlinuz-6.1.0-16-amd64`. Если у вас другое ядро, исправьте путь к `vmlinuz` и `initrd` в скрипте. |
| В окне нет вопросов, пустой экран | Подождите 10–20 секунд: идёт подготовка сети и сбор фактов. Проверьте `vm-demo/vm/interactive-qemu.log`. |
| Нет сети в live-VM | Проверьте в QEMU, что есть `-netdev user,id=n0 -device virtio-net-pci,netdev=n0`; DNS `10.0.2.3`; интернет хоста должен работать. |
| `emerge-webrsync` или `emerge` не может скачать | Проверьте интернет хоста, время и DNS. Остановите `dhcpcd`: `rc-service dhcpcd stop`, затем повторите `printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf` и проверьте `ping -c1 distfiles.gentoo.org`. |
| `No space left on device` в live-VM при `emerge-webrsync` | Live-образ должен быть не меньше 8 GiB. Пересоберите его: `prepare-interactive.sh` или `prepare-interactive_T430.sh`. |
| Пароль не виден при вводе | Так и должно быть: ввод пароля скрыт. Введите его два раза одинаково. |
| `PORTAGE_BINHOST ... Unset` | Нормально при `binrepos.conf`. Проверяйте `Binary Repositories:` и `[binary]` в `emerge -pv -g`. |
| В `emerge --info` пусто после `sed` | После строки `Binary Repositories:` Portage печатает пустую строку. Используйте `emerge --info \| grep -A9 'Binary Repositories:'`. |
| Не хватает места на хосте | Удалите старые архивы или временные файлы. `prepare-interactive.sh` создаёт временный `base.raw` 8 GiB и сам удаляет его после сборки. |
| Вопрос про Desktop environment | Для консоли обязательно выберите `console`. Иначе будет предложен рабочий стол и другие вопросы. |

## 9. Проверка скриптов после изменений

Перед пересборкой образа после правки Perl-скриптов:

```sh
cd /home/user/Documents/GentooWiKi_en/gentoo-install-skills
sh tests/smoke.sh
perl -c scripts/gentoo_profile.pl
cd ..
bash -n vm-demo/scripts/real-install-chroot.sh
perl -c vm-demo/scripts/install_from_profile.pl
```

После правки скриптов обязательно пересоберите образ:
`sh vm-demo/scripts/prepare-interactive.sh`. Иначе внутри live-VM останутся
старые версии скриптов.

## 10. Если проект лежит в другом месте или другое ядро

В скриптах подготовки прописаны абсолютные пути. Замените:

- в `vm-demo/scripts/prepare-rootfs.sh` и `prepare-interactive.sh`:
  `PROJECT_SRC`, `WIKI_SRC` — пути к проекту;
- в `prepare-rootfs.sh`: `KERNEL_MODULES=/lib/modules/<версия вашего ядра>`;
- в `prepare-interactive.sh`: `ROOT`, `VM`, `PROJECT_SRC`, `WIKI_SRC`
  считаются от расположения скрипта, менять их не нужно;
- в `run-interactive.sh` и `run-demo.sh`: пути
  `/boot/vmlinuz-...` и `/boot/initrd.img-...`.

Проверьте после правки: `sh -n vm-demo/scripts/prepare-rootfs.sh` и
`sh -n vm-demo/scripts/prepare-interactive.sh`.

---

## Gentoo install in a virtual machine (VM version)

> Current project documentation: [../README.md](../README.md) and
> [../docs/install-vm.md](../docs/install-vm.md). In the new T430 process
> swapfile is replaced by zram (swap in RAM), and minimal XFCE is installed
> by `install_xfce_vm_T430.sh`. The sections below about swapfile describe
> the base console demo stand.

This is a step-by-step guide for a Gentoo beginner. It describes the `vm-demo`
demo stand: a Gentoo live image in QEMU, a survey and system install onto a second
virtual disk, the first boot and binhost checks.

If you have never installed Gentoo, just follow the steps in order and
copy commands into the terminal. All host commands run from the project root:

```sh
cd /home/user/Documents/GentooWiKi_en
```

### 1. What you get

- `vm-demo/vm/base.qcow2` — small Gentoo live image (about 0.85 GiB).
  It boots in a QEMU window, starts the survey and shows the install.
- `vm-demo/vm/target.qcow2` — virtual hard disk 7 GiB for Gentoo.
- In the VM window you answer profile questions. Then the scripts:
  1. partition `/dev/vdb` and create ext4;
  2. unpack stage3;
  3. set hostname, time, locale, keyboard, `make.conf`;
  4. set up the official binhost (`/etc/portage/binrepos.conf/gentoo.conf`);
  5. update `@world` and install `gentoo-kernel-bin`, GRUB and `dhcpcd`;
  6. create your user and password;
  7. create a swapfile, install GRUB and power off the live VM.
- After install `target.qcow2` can be booted SEPARATELY as a normal Gentoo disk:
  GRUB -> console login.

Only the console variant is installed: no Xorg, LightDM or Xfce.
Heavy programs from the profile (firefox, chromium, libreoffice, rust, llvm and
others) are not installed.

### 2. What you need on the computer

- Linux x86_64 with KVM enabled (`/dev/kvm` exists).
- QEMU (`qemu-system-x86_64`, `qemu-img`), `fakeroot`, `mke2fs` (e2fsprogs),
  `perl`, `sha256sum`, `tar`, `xz`.
- Internet: the live VM downloads the Portage tree and binary packages from
  `distfiles.gentoo.org` via QEMU NAT.
- Host kernel and initrd to boot the live image:
  `/boot/vmlinuz-6.1.0-16-amd64` and `/boot/initrd.img-6.1.0-16-amd64`.
  If your kernel version is different, change the paths in `vm-demo/scripts/run-interactive.sh`
  and `vm-demo/scripts/run-demo.sh` (see section 10).
- Free space on the project partition: about 10 GB while building
  (rootfs ~2.4 GB, temporary raw 8 GB, live image ~2 GB,
  target ~6 GB, archive ~2 GB). The temporary raw is deleted after the build.
- Host modules `/lib/modules/6.1.0-16-amd64` must exist:
  the script copies them into the live image for virtio network.

Check tools:

```sh
command -v qemu-system-x86_64 qemu-img fakeroot mke2fs perl
ls -l /dev/kvm
ls -l /boot/vmlinuz-6.1.0-16-amd64 /boot/initrd.img-6.1.0-16-amd64
ls -d /lib/modules/6.1.0-16-amd64
```

### 3. Contents of `vm-demo`

```
vm-demo/
  README.md                  this guide
  REPORT-2026-12-29.md      work report for 29.12.2026
  cache/
    stage3-amd64-openrc-20261227T170109Z.tar.xz   stage3 (267 MiB)
    stage3.sha256
  rootfs/                    unpacked stage3 + scripts (built by a script)
  vm/
    base.qcow2               live image (rebuilt 29.12.2026)
    target.qcow2             clean 7 GiB target disk for a new install
    target-console-installed-2026-12-29.qcow2   archive of the installed system
    target-console-installed-2026-12-29.qcow2.sha256
  artifacts/                 logs and screenshots of past runs
  scripts/
    prepare-rootfs.sh        unpacks stage3, fills rootfs, makes base.img
    prepare-interactive.sh   updates scripts in rootfs, rebuilds base.qcow2
                             and creates a new empty target.qcow2
    run-interactive.sh       starts the live VM with a desktop window
    start-interactive.sh     runs inside the live VM: survey and install
    continue-real-install.sh runs inside the live VM: real chroot install
    real-install-chroot.sh   install steps inside the target chroot
    install_from_profile.pl  demo installer: partitioning, ext4, stage3, configs
    bash_profile.txt         live VM shell profile (network, scenario autostart)
    answers.txt              answers for the automatic demo without a window
    run-live.sh              automatic scenario without a window (serial)
    run-demo.sh              automatic run: build + live + check
    verify-target.sh         check of the installed system (demo only)
```

The main project scripts (survey, profile, wiki) are in
`/home/user/Documents/GentooWiKi_en/gentoo-install-skills/scripts`.
`prepare-interactive.sh` copies them into the live image rootfs.

### 4. Clean build of the live image from scratch

#### 4.1 Check stage3 and wiki

stage3 is already in `vm-demo/cache`:

```sh
ls -lh vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
sha256sum vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Expected sum:
`d2839cc3e4063f5233d517fef6a4afc91cc39cdf6bcc1e51f70e904865fb1aec`.

If the file is missing, download it (the date in the name may be newer; then change
the file name and `STAGE3` in `prepare-rootfs.sh`):

```sh
mkdir -p vm-demo/cache
wget -O vm-demo/cache/stage3-amd64-openrc-20261227T170109Z.tar.xz \
  https://distfiles.gentoo.org/releases/amd64/autobuilds/20261227T170109Z/stage3-amd64-openrc-20261227T170109Z.tar.xz
```

Local wiki for profile questions: `gentoo_wiki_pl_md/` in the project root.
If missing, run in the project root:

```sh
perl gentoo-install-skills/scripts/fetch_gentoo_wiki.pl
```

#### 4.2 Build rootfs and the live image

If `vm-demo/rootfs` does not exist yet (first build or full rebuild), run:

```sh
sh vm-demo/scripts/prepare-rootfs.sh
```

The script unpacks stage3, copies the project, wiki, stage3 archive into rootfs and
makes `vm-demo/vm/base.img` (8 GiB, for the automatic demo). It takes a few minutes.

Then build the bootable live image `base.qcow2` and a fresh `target.qcow2`:

```sh
sh vm-demo/scripts/prepare-interactive.sh
```

Warning: this script DELETES the old `vm-demo/vm/target.qcow2` and creates
a new empty 7 GiB disk. If the old disk has an installed system,
save the archive first (section 7).

If `rootfs` already exists and you changed only scripts, one run of
`prepare-interactive.sh` is enough: it copies scripts into rootfs again and
rebuilds `base.qcow2` and `target.qcow2`.

### 5. Start the live VM and install

Start the VM with a window:

```sh
DISPLAY=:0 XAUTHORITY=$HOME/.Xauthority sh vm-demo/scripts/run-interactive.sh
```

A window titled `Gentoo install skills - interactive` appears. Inside,
root logs in automatically on tty1, prepares the network and starts the scenario.

#### 5.1 Fact collection and profile questions

First the script collects `system_info.json` and shows brief VM facts.
Then questions start. Answer rules:

- Enter without text — accept the value in square brackets `[value]`.
- To choose from a list type one word from the brackets, for example `openrc`.
- For `yes/no` type `yes` or `no`.
- Package lists are comma- or space-separated. Enter — keep
  the offered list. `-` — empty list.
- Hostname: spaces become `-`. Latin letters, digits, `-` and `.` allowed.
  On error the script asks again.
- At the end there is a `Review of answers` screen. Press Enter to accept all
  answers. To change a line, type its number and answer again.
  `q` + Enter cancels profile creation.

Recommended answers for console install in this VM:

| Question | Answer |
|---|---|
| Hostname | `gentoo-vm` |
| Timezone | `Europe/Berlin` |
| Computer form factor | `vm` |
| Init system | `openrc` |
| Enable multilib (amd64 only) | `yes` |
| Target disk for Gentoo | `/dev/vdb` |
| Bootloader | `grub` |
| Kernel mode | `binary` (package `gentoo-kernel-bin`) |
| Root filesystem | `ext4` |
| Encrypt root with LUKS | `no` |
| Swap type | `swapfile` |
| Swap size in GiB | `1` (can be `4`; on a 7 GiB disk the installer limits it to 1 GiB) |
| Power goal | `balanced` |
| Power tool | `none` |
| Package build policy | `compile_core_binary_heavy` |
| Packages compiled from source | Enter (default list) |
| Packages installed as binary | Enter (default list) |
| Binary package source | `official` (or `official+local`) |
| MAKEOPTS | `-j4` |
| Parallel emerge jobs | `4` |
| System locale UTF-8 | `ru_RU.UTF-8` (or `en_US.UTF-8`) |
| LINGUAS | `ru` (or `en`) |
| Locales to generate | `ru_RU.UTF-8` |
| X11/Wayland keyboard layouts | `us,ru` |
| Keyboard variant | Enter (empty) |
| X11 keyboard options | Enter (empty) |
| Console keymap | `us` |
| Console font | `default` |
| Desktop environment / compositor | **`console`** |
| Login shell | `bash` |
| Extra packages to install | Enter (or `-`) |
| Extra global USE flags | Enter (or `-`) |

Important: for the console variant choose `Desktop environment: console`.
Then display server and window manager questions are not asked, and Xorg and
Xfce do not enter the install.

After accepting answers the script validates the profile (`Result: PASS`) and asks:
`Install Gentoo on /dev/vdb using this profile?` Press Enter (or type
something and Enter) to start the demo installer.

#### 5.2 Stage one of the install (no chroot)

`install_from_profile.pl`:
- deletes the old partition table on `/dev/vdb` and creates one partition
  `/dev/vdb1`;
- creates ext4, mounts in `/mnt/gentoo`, unpacks stage3;
- writes hostname, timezone, locale, keymap, `make.conf`;
- creates `/mnt/gentoo/etc/portage/binrepos.conf/gentoo.conf` with the official
  amd64 binhost:
  `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`;
- creates a 1 GiB swapfile and writes `/etc/fstab`.

Then `continue-real-install.sh` starts automatically. It shows the plan
of next steps. You have 20 seconds: press Enter to start now.
If you press nothing, the install starts by itself.

#### 5.3 Stage two: chroot install

The script checks the network, mounts the disk, runs `emerge-webrsync`, selects
the console profile `default/linux/amd64/23.0`, updates `@world` and installs
`sys-kernel/gentoo-kernel-bin`, `sys-boot/grub`, `net-misc/dhcpcd`.
Binary packages come from binhost (flags `--getbinpkg --binpkg-respect-use=y`).

Then the script asks to create a user. These are two separate steps:

1. **LOGIN NAME** — login name only. Example: `user`. Requirements:
   lowercase Latin letters, digits, `_` and `-`; starts with a letter or `_`.
   Do not type a password here. After input the script shows
   `Login name read: '...'` and asks `Is this login name correct? [Y/n]`.
   Press Enter or `y`. If wrong — `n` and type again.
2. **PASSWORD** — password for this user. Characters are not visible.
   Type the password once, then the same password again. If empty
   or different, the script asks again.

After success you see `Password accepted for user '...'`. The user
is added to groups `wheel`, `audio`, `video`, `cdrom`, `usb` (if present).
Root password in this demo system: `gentoo`.

Next the script enables services, creates a swapfile, installs GRUB in the MBR of
`/dev/vdb`, checks `/etc/fstab` and prints `REAL_INSTALL_OK`. Then
`continue-real-install.sh` prints `REAL INSTALL COMPLETE`, unmounts
the disk and powers off the live VM (after 10 seconds or on Enter).

Do not close the QEMU window by hand during the install. Wait for
`REAL INSTALL COMPLETE` and VM power off.

### 6. First boot of installed Gentoo

Make sure the old live VM is off (PID `vm-demo/vm/target-qemu.pid`
does not exist or the process ended). Start only the installed disk:

```sh
cd /home/user/Documents/GentooWiKi_en
DISPLAY=:0 XAUTHORITY=$HOME/.Xauthority qemu-system-x86_64 \
  -enable-kvm -cpu host -smp 4 -m 4096 \
  -drive "file=$PWD/vm-demo/vm/target.qcow2,if=virtio,format=qcow2" \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -vga std -display sdl -name "Gentoo install skills - target boot" \
  -monitor "unix:$PWD/vm-demo/vm/target-monitor.sock,server=on,wait=off" \
  -serial none -no-reboot -pidfile "$PWD/vm-demo/vm/target-qemu.pid"
```

A GRUB menu appears in the window. Press Enter (or wait), Gentoo boots.
Log in:

- `root` / password `gentoo`;
- or your login and password from step 5.3.

Check binhost after login:

```sh
cat /etc/portage/binrepos.conf/gentoo.conf
emerge --info | grep -A9 'Binary Repositories:'
emerge -pv -g --binpkg-respect-use=y app-misc/tmux
```

Expected result:

- `gentoo.conf` has address
  `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`;
- `emerge --info` has section `Binary Repositories:` with repository
  `gentoo`, `location: /var/cache/binhost/gentoo`, `priority: 1`,
  `sync-uri: https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`,
  `verify-signature: True`;
- `emerge -pv` marks packages `[binary]`, and at the bottom
  `Size of downloads: ...`.

Important: line `PORTAGE_BINHOST ... Unset` in `emerge --info` is NORMAL.
Modern Portage reads binhost from `/etc/portage/binrepos.conf/gentoo.conf`
and does not write it to the old `PORTAGE_BINHOST` variable. Look at the
`Binary Repositories:` section and the `[binary]` mark in `emerge -pv`.

To use binhost manually, run emerge with flags
`--getbinpkg --binpkg-respect-use=y` (or `--usepkg`). Plain `emerge` without
flags builds the package from source.

Power off the VM: inside the system run `poweroff` (as root) or
close the QEMU window.

### 7. Archive of the installed system and a new clean install

#### 7.1 Save the current installed system to an archive

First power off the VM. Then compress the disk:

```sh
cd /home/user/Documents/GentooWiKi_en
qemu-img convert -O qcow2 -c \
  vm-demo/vm/target.qcow2 \
  vm-demo/vm/target-console-installed-$(date +%F).qcow2
sha256sum vm-demo/vm/target-console-installed-$(date +%F).qcow2 \
  > vm-demo/vm/target-console-installed-$(date +%F).qcow2.sha256
```

A compressed qcow2 can be started in QEMU directly as a target disk. Check
integrity before boot:

```sh
qemu-img check vm-demo/vm/target-console-installed-2026-12-29.qcow2
```

Existing archive from 29.12.2026:

- file: `vm-demo/vm/target-console-installed-2026-12-29.qcow2` (1.9 GiB);
- SHA-256:
  `3ec799f8aa626103469d2cb84f781b9078ed77a03f7b9ed0af8179c5abe1fa40`;
- inside: console Gentoo installed on `/dev/vdb1`, GRUB (BIOS),
  kernel `gentoo-kernel-bin`, `dhcpcd`, user `gentoo` (test login),
  root password `gentoo`.

#### 7.2 Start a new install from a clean disk

```sh
sh vm-demo/scripts/prepare-interactive.sh
sh vm-demo/scripts/run-interactive.sh
```

`prepare-interactive.sh` deletes `target.qcow2` and creates a new empty 7 GiB
disk, and rebuilds `base.qcow2` with current scripts. The archive
from step 7.1 is not deleted. Then repeat section 5.

#### 7.3 Full rebuild from scratch (if stage3 or wiki changed)

```sh
sh vm-demo/scripts/prepare-rootfs.sh
sh vm-demo/scripts/prepare-interactive.sh
```

#### 7.4 Automatic demo without a window (for script checks)

```sh
sh vm-demo/scripts/run-demo.sh
```

It uses `answers.txt`, the serial console and creates
`artifacts/transcript-live.txt`, `artifacts/gentoo_profile.json` and other
files. This is a separate old scenario; for a normal install with questions
in a window use sections 4–5.

### 8. Where to find logs and what to check on error

Inside the live VM (if the install stopped and you are in a shell):

- `/root/project/gentoo_profile.json` — profile answers;
- `/root/project/install.log` — stage one log;
- `/root/project/real-install.log` — full chroot install log;
- `cat /root/project/real-install.log | tail -50` — last lines.

On the host:

- `vm-demo/artifacts/interactive-real-console/real-install-run*.log` — logs
  of past console installs;
- `vm-demo/vm/interactive-qemu.log` — QEMU live run log;
- `vm-demo/vm/*.sha256` — archive checksums;
- `vm-demo/REPORT-2026-12-29.md` — check report.

If the chroot install failed, the target stays mounted in `/mnt/gentoo`,
and you stay in the live VM shell. You can read the logs and repeat
`bash /root/continue-real-install.sh` or start again from a clean disk
via `prepare-interactive.sh`.

Common problems:

| Symptom | Cause and solution |
|---|---|
| `Could not access KVM kernel module` | No permission for `/dev/kvm`. Add the user to group `kvm` or run with rights that give KVM access. |
| QEMU does not start, kernel file missing | `run-interactive.sh` uses `/boot/vmlinuz-6.1.0-16-amd64`. If you have another kernel, fix the `vmlinuz` and `initrd` paths in the script. |
| No questions in the window, blank screen | Wait 10–20 seconds: network setup and fact collection run. Check `vm-demo/vm/interactive-qemu.log`. |
| No network in the live VM | Check in QEMU that `-netdev user,id=n0 -device virtio-net-pci,netdev=n0` is present; DNS `10.0.2.3`; host internet must work. |
| `emerge-webrsync` or `emerge` cannot download | Check host internet, time and DNS. Stop `dhcpcd`: `rc-service dhcpcd stop`, then repeat `printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf` and check `ping -c1 distfiles.gentoo.org`. |
| `No space left on device` in the live VM during `emerge-webrsync` | The live image must be at least 8 GiB. Rebuild it: `prepare-interactive.sh` or `prepare-interactive_T430.sh`. |
| Password is not visible while typing | This is normal: password input is hidden. Type it twice the same. |
| `PORTAGE_BINHOST ... Unset` | Normal with `binrepos.conf`. Check `Binary Repositories:` and `[binary]` in `emerge -pv -g`. |
| `emerge --info` empty after `sed` | After `Binary Repositories:` Portage prints a blank line. Use `emerge --info \| grep -A9 'Binary Repositories:'`. |
| Host disk space low | Delete old archives or temporary files. `prepare-interactive.sh` creates a temporary `base.raw` 8 GiB and deletes it after build. |
| Question about Desktop environment | For console always choose `console`. Otherwise a desktop and other questions are offered. |

### 9. Check scripts after changes

Before rebuilding the image after editing Perl scripts:

```sh
cd /home/user/Documents/GentooWiKi_en/gentoo-install-skills
sh tests/smoke.sh
perl -c scripts/gentoo_profile.pl
cd ..
bash -n vm-demo/scripts/real-install-chroot.sh
perl -c vm-demo/scripts/install_from_profile.pl
```

After script changes always rebuild the image:
`sh vm-demo/scripts/prepare-interactive.sh`. Otherwise the live VM keeps
old script versions.

### 10. If the project is in another place or another kernel

Prepare scripts contain absolute paths. Replace:

- in `vm-demo/scripts/prepare-rootfs.sh` and `prepare-interactive.sh`:
  `PROJECT_SRC`, `WIKI_SRC` — project paths;
- in `prepare-rootfs.sh`: `KERNEL_MODULES=/lib/modules/<your kernel version>`;
- in `prepare-interactive.sh`: `ROOT`, `VM`, `PROJECT_SRC`, `WIKI_SRC`
  are relative to the script location, no need to change them;
- in `run-interactive.sh` and `run-demo.sh`: paths
  `/boot/vmlinuz-...` and `/boot/initrd.img-...`.

Check after the change: `sh -n vm-demo/scripts/prepare-rootfs.sh` and
`sh -n vm-demo/scripts/prepare-interactive.sh`.

