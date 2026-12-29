# Установка Gentoo в виртуальной машине (версия VM)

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
cd /home/legioner/Documents/GentooWiKi_en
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
  (rootfs ~2,4 ГБ, временный raw-образ 4 ГБ, live-образ ~0,85 ГБ,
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
`/home/legioner/Documents/GentooWiKi_en/gentoo-install-skills/scripts`.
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
сделает `vm-demo/vm/base.img` (6 ГиБ, для автоматического демо). Это занимает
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

1. **LOGIN NAME** — только имя для входа. Пример: `legioner`. Требования:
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
cd /home/legioner/Documents/GentooWiKi_en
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
cd /home/legioner/Documents/GentooWiKi_en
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
| `emerge-webrsync` или `emerge` не может скачать | Проверьте интернет хоста, время и DNS. В live-VM повторите `printf 'nameserver 10.0.2.3\n' > /etc/resolv.conf` и проверьте `ping -c1 distfiles.gentoo.org`. |
| Пароль не виден при вводе | Так и должно быть: ввод пароля скрыт. Введите его два раза одинаково. |
| `PORTAGE_BINHOST ... Unset` | Нормально при `binrepos.conf`. Проверяйте `Binary Repositories:` и `[binary]` в `emerge -pv -g`. |
| В `emerge --info` пусто после `sed` | После строки `Binary Repositories:` Portage печатает пустую строку. Используйте `emerge --info \| grep -A9 'Binary Repositories:'`. |
| Не хватает места на хосте | Удалите старые архивы или временные файлы. `prepare-interactive.sh` создаёт временный `base.raw` 4 GiB и сам удаляет его после сборки. |
| Вопрос про Desktop environment | Для консоли обязательно выберите `console`. Иначе будет предложен рабочий стол и другие вопросы. |

## 9. Проверка скриптов после изменений

Перед пересборкой образа после правки Perl-скриптов:

```sh
cd /home/legioner/Documents/GentooWiKi_en/gentoo-install-skills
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
