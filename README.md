# Установка Gentoo: VM, ThinkPad T430 и другой компьютер / Gentoo installation: VM, ThinkPad T430 and another computer

[![CI](https://github.com/chicagoist/gentoo-install/actions/workflows/ci.yml/badge.svg)](https://github.com/chicagoist/gentoo-install/actions/workflows/ci.yml)

[Русский](#русский) | [English](#english)

## Русский

Пошаговые инструкции, профили и скрипты для установки Gentoo Linux:

- в виртуальной машине QEMU;
- на ThinkPad T430 (UEFI, GPT, минимальный XFCE, zram);
- на другом amd64-компьютере (UEFI или BIOS, ручная установка по Handbook);
- силами AI-агента (примеры для VM, T430 и другого компьютера).

Документация написана для новичка: команды можно копировать в терминал,
для каждого этапа указано, что должно появиться на экране.

### С чего начать

| Задача | Инструкция | Результат |
|---|---|---|
| Попробовать установку в QEMU | [docs/install-vm.md](docs/install-vm.md) | Рабочая VM с Gentoo, минимальным XFCE, zram и Thunar |
| Установить систему силами AI-агента | [docs/install-with-ai-agent.md](docs/install-with-ai-agent.md) | Пошаговая инструкция и готовые промпты для VM, T430 и другого ПК |
| Установить на реальный ThinkPad T430 | [docs/install-t430.md](docs/install-t430.md) | UEFI-система на GPT с ext4 или btrfs, ядром 6.1.196 (версия закреплена), NVIDIA 390.157 и XFCE |
| Установить на другой компьютер | [docs/install-other-pc.md](docs/install-other-pc.md) | Универсальные шаги, профиль и генератор полного комплекта скриптов/настроек под конкретное железо |
| Понять состав системы и отличия | [docs/overview.md](docs/overview.md) | Обзор трёх сценариев |
| Посмотреть карты дисков | [docs/disk-layout.md](docs/disk-layout.md) | Текущая VM, T430 ext4, T430 btrfs |
| Настроить swap в ОЗУ | [docs/zram.md](docs/zram.md) | zram-init без swapfile и swap-раздела |
| Разобраться в скриптах | [docs/scripts-reference.md](docs/scripts-reference.md) | Назначение, входы, выходные метки |
| Проверить систему после входа | [docs/verification.md](docs/verification.md) | Чек-лист проверки |
| Решить проблему | [docs/troubleshooting.md](docs/troubleshooting.md) | Частые ошибки и решения |

Полный указатель: [docs/README.md](docs/README.md).

### Что получится (сценарий T430)

![XFCE T430: fastfetch, панель с доком и обои Vim](docs/images/t430-xfce-fastfetch.png)

На скриншоте: установленная VM с минимальным XFCE, панелью и доком,
обоями `vim-cheatsheet.png` и командой `fastfetch` в терминале.

- OpenRC, hostname `chicagoist`, локаль `ru_RU.UTF-8`, часовой пояс `Europe/Berlin`.
- Ядро `~sys-kernel/gentoo-sources-6.1.196` (upstream-версия 6.1.196 закреплена, обновление на другую запрещено; ревизия ebuild `-rN` допускается), ручная сборка с прошивками Intel Wi-Fi 6000
  и Bluetooth BCM20702 внутри ядра. Ветка 6.1 устарела (EOL), но для T430 версию не обновляем: NVIDIA 390.157 работает только с ней.
- NVIDIA NVS 5400M: `x11-drivers/nvidia-drivers-390.157` из локального `.run`.
- Минимальный XFCE: `xfce4-session`, `xfwm4`, `xfce4-panel`, `xfce4-settings`,
  `xfce4-appfinder`, `xfce4-terminal`, `thunar`; вход через LightDM
  (`lightdm-gtk-greeter`, в `/etc/lightdm/lightdm.conf` задан
  `session-wrapper=/etc/lightdm/Xsession`, `sys-apps/dbus` с USE `X`),
  запасной запуск — `startx` (`.xinitrc` запускает D-Bus).
- Сеть: NetworkManager + `nm-applet` (настройка Wi-Fi и Ethernet) + `wpa_supplicant` + `iw`.
- Bluetooth: BlueZ + Blueman (`bluetoothctl`, `blueman-applet` в панели).
- Звук: PulseAudio (`pulseaudio-daemon`, `alsa-utils`, `xfce4-pulseaudio-plugin`,
  `pavucontrol`), Bluetooth-аудио через PulseAudio.
- Шрифты Ubuntu (`media-fonts/ubuntu-font-family`): интерфейс XFCE и терминал
  используют Ubuntu и Ubuntu Mono.
- Готовая панель XFCE: меню, терминал, список окон, системный трей
  (`nm-applet`, `blueman-applet`), громкость, раскладка `us,de,ru`, батарея,
  часы.
- Обои: читаемая шпаргалка команд Vim на английском (`assets/T430/vim-cheatsheet.png`)
  по умолчанию; русская версия — `assets/T430/vim-cheatsheet-ru.png`,
  переключение: `T430-set-wallpaper en` или `T430-set-wallpaper ru`.
- `app-misc/fastfetch`: красивая сводка о системе в терминале (`fastfetch`),
  конфиг `assets/T430/fastfetch.jsonc` ставится в `/etc/fastfetch/config.jsonc`.
- Базовые утилиты разработки: `dev-vcs/git`, `app-editors/vim`,
  `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`,
  `sys-process/lsof`.
- SSH: `net-misc/openssh`, порт 44 (`/etc/ssh/sshd_config.d/10-T430.conf`),
  вход по паролю для `user`, `PermitRootLogin no`, сервис `sshd` в `default`;
  для ключей создан `/home/user/.ssh` (`authorized_keys`).
- Журнал и обслуживание: `app-admin/sysklogd` (`/var/log/messages`),
  `app-portage/gentoolkit` (`eclean-dist`), новости `eselect news read`,
  конфиги `dispatch-conf`, снимки btrfs в `/.snapshots`.
- LightDM: `logind-check-graphical=false` (нужно для NVIDIA на T430).
- Firewall: `net-firewall/ufw`, входящие запрещены, исходящие разрешены
  (браузер, почта, торренты, мессенджеры, Zoom и т.п.), открыт только SSH
  `44/tcp`; сервис `ufw` в `boot`.
- USB: udisks, polkit, `xfce4-polkit`, gvfs, `thunar-volman`, tumbler.
- Питание: `xfce4-power-manager`, upower, `xfce4-battery-plugin`,
  `xfce4-screensaver`; suspend-to-RAM (`deep`), без hibernate.
- Swap: только zram в ОЗУ (`sys-block/zram-init` в runlevel `default`, zstd, 50% RAM, 1024–8192 MiB).
- Пользователь `user` (временный пароль `gentoo`), root-пароль `gentoo`.
  После установки смените оба пароля.

Профиль T430: [`vmdemo-profile_T430.json`](vmdemo-profile_T430.json).
Файл USE-флагов: [`assets/T430/T430_xfce.use`](assets/T430/T430_xfce.use).

### Структура репозитория

```text
README.md                     главная страница (RU + EN)
CONTRIBUTING.md               правила участия и проверки
LICENSE                       лицензия MIT
docs/                         полная документация по шагам
  overview.md                 обзор и отличия сценариев
  install-vm.md               установка в QEMU
  install-with-ai-agent.md    установка силами AI-агента (VM, T430, другой ПК)
  install-t430.md             установка на ThinkPad T430
  install-other-pc.md         установка на другой компьютер
  disk-layout.md              карты разделов и файловых систем
  zram.md                     swap в ОЗУ
  scripts-reference.md        справочник скриптов и выходных меток
  verification.md             проверка после установки
  troubleshooting.md          ошибки и решения
vm-demo/
  README.md                   подробная инструкция по VM-стенду
  GUIDE_XFCE_T430.md          заметки по XFCE и карте диска T430
  README_T430.md              состав и ограничения образа T430
  scripts/
    prepare-rootfs.sh         сборка live-rootfs из stage3
    prepare-interactive.sh    пересборка live-образа и чистого target.qcow2
    prepare-interactive_T430.sh  пересборка live-образа со скриптами T430
    run-interactive.sh        запуск live-VM с окном и вопросами
    run-interactive_T430.sh   запуск live-VM для T430 через serial
    run-target-gui_T430.sh    запуск установленного диска T430 в QEMU
    install_from_profile.pl   демо-установщик: разметка MBR, stage3, конфиги
    real-install-chroot.sh    chroot-установка консольной системы (демо)
    install_from_profile_T430.pl  GPT + ESP + ext4/btrfs для T430
    configure_T430_chroot.sh  настройка T430 в chroot
    real-install-chroot_T430.sh   полная установка T430 в chroot
    install_desktop_T430.sh   минимальный XFCE, сервисы, zram, microcode
    install_xfce_vm_T430.sh   установка XFCE в существующую VM-систему
    apply_T430_live.sh        применение T430-настроек к диску VM
    ...
assets/T430/
  kernel.config               конфиг ядра 6.1.196 для T430
  T430_xfce.use               USE-флаги XFCE, UFW и окружения
  xfce4-panel.xml             готовая панель XFCE с виджетами
  xfce4-desktop.xml, xsettings.xml  обои и шрифты Ubuntu
  set-wallpaper_T430.sh       установка обоев на все мониторы
  vim-cheatsheet.png          обои: шпаргалка команд Vim (English)
  vim-cheatsheet-ru.png       обои: шпаргалка команд Vim (русский)
  fastfetch.jsonc             конфиг fastfetch (логотип Gentoo)
  thinkfan.conf, 10-thinkpad-fan.conf
  firmware/                   Wi-Fi и Bluetooth прошивки
vmdemo-profile_T430.json      профиль установки T430
system_T430_info.json         факты о железе T430
tools/gentoo-install-skills/  навыки LLM: сбор фактов, профиль, локальная wiki,
                              генератор установочного комплекта (gentoo-install-generate)
```

Обратите внимание: файл `assets/T430/NVIDIA-Linux-x86_64-390.157.run`
(82 MiB) не хранится в Git. Скачайте его отдельно перед установкой на
реальный T430 — порядок описан в [docs/install-t430.md](docs/install-t430.md).

### Требования

- Linux x86_64, для VM — доступ к `/dev/kvm` и установленные `qemu-system-x86_64`,
  `qemu-img`, `fakeroot`, `e2fsprogs`, `perl`, `tar`, `xz`.
- Интернет: stage3, дерево Portage и бинарные пакеты скачиваются с
  `distfiles.gentoo.org`.
- Для реального T430 — загрузочная Gentoo live-система (amd64, OpenRC) и
  резервная копия данных: установщик полностью стирает выбранный диск.
- Свободное место: около 10 GiB для сборки VM-образов; для установки на T430
  нужно не меньше 4–5 GiB свободного места на целевом корне (часть пакетов
  собирается из исходников).

### Важно о безопасности

- `install_from_profile_T430.pl`, `install_from_profile.pl` и команды
  разметки **уничтожают данные** на выбранном диске. Проверьте имя диска
  командой `lsblk` перед запуском.
- Не запускайте скрипты T430 на другом компьютере: они проверяют модель
  ThinkPad T430 и содержат пакеты NVIDIA 390.157, thinkfan и microcode Intel.
  Для другого компьютера используйте [docs/install-other-pc.md](docs/install-other-pc.md).
- Пароли `gentoo` и пользователь `user` — временные. Смените их:
  `passwd root` и `passwd user`.
- Hibernate отключён: swap находится только в ОЗУ. Suspend-to-RAM работает.

### Проверка репозитория

Локальные проверки (те же, что в CI):

```sh
for f in vm-demo/scripts/*.sh; do bash -n "$f" || exit 1; done
for f in vm-demo/scripts/*.pl collect_system_info.pl \
    tools/gentoo-install-skills/scripts/gentoo_profile.pl \
    tools/gentoo-install-skills/scripts/gentoo_profile_T430.pl \
    tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
    tools/gentoo-install-skills/scripts/collect_system_info.pl; do
    perl -c "$f" || exit 1
done
sh tools/gentoo-install-skills/tests/smoke.sh
```

### Лицензия

MIT. Автор: Valerii Dundukov aka chicagoist. См. [LICENSE](LICENSE).

## English

Step-by-step instructions, profiles and scripts for installing Gentoo Linux:

- in a QEMU virtual machine;
- on a ThinkPad T430 (UEFI, GPT, minimal XFCE, zram);
- on another amd64 computer (UEFI or BIOS, manual install from the Handbook);
- with an AI agent (examples for a VM, T430 and another computer).

The documentation is written for a beginner: you can copy commands into a
terminal, and each step shows what you should see on the screen.

### Where to start

| Task | Guide | Result |
|---|---|---|
| Try an install in QEMU | [docs/install-vm.md](docs/install-vm.md) | Working VM with Gentoo, minimal XFCE, zram and Thunar |
| Install with an AI agent | [docs/install-with-ai-agent.md](docs/install-with-ai-agent.md) | Step-by-step guide and ready prompts for a VM, T430 and another PC |
| Install on a real ThinkPad T430 | [docs/install-t430.md](docs/install-t430.md) | UEFI system on GPT with ext4 or btrfs, kernel 6.1.196 (pinned version), NVIDIA 390.157 and XFCE |
| Install on another computer | [docs/install-other-pc.md](docs/install-other-pc.md) | Generic steps, a profile and a generator for a full script/config bundle for your hardware |
| Understand the system and differences | [docs/overview.md](docs/overview.md) | Overview of the three scenarios |
| View disk layouts | [docs/disk-layout.md](docs/disk-layout.md) | Current VM, T430 ext4, T430 btrfs |
| Set up swap in RAM | [docs/zram.md](docs/zram.md) | zram-init without a swapfile or swap partition |
| Understand the scripts | [docs/scripts-reference.md](docs/scripts-reference.md) | Purpose, inputs, output markers |
| Check the system after login | [docs/verification.md](docs/verification.md) | Verification checklist |
| Solve a problem | [docs/troubleshooting.md](docs/troubleshooting.md) | Common errors and solutions |

Full index: [docs/README.md](docs/README.md).

### What you get (T430 scenario)

![XFCE T430: fastfetch, panel with dock and Vim wallpaper](docs/images/t430-xfce-fastfetch.png)

The screenshot shows the installed VM with minimal XFCE, a panel and dock,
the `vim-cheatsheet.png` wallpaper and the `fastfetch` command in a terminal.

- OpenRC, hostname `chicagoist`, locale `ru_RU.UTF-8`, timezone `Europe/Berlin`.
- Kernel `~sys-kernel/gentoo-sources-6.1.196` (upstream version 6.1.196 is pinned; updates to another version are forbidden; ebuild revision `-rN` is allowed), manual build with Intel Wi-Fi 6000 and Bluetooth BCM20702 firmware built into the kernel. Branch 6.1 is old (EOL), but for T430 we do not update it: NVIDIA 390.157 works only with it.
- NVIDIA NVS 5400M: `x11-drivers/nvidia-drivers-390.157` from the local `.run` file.
- Minimal XFCE: `xfce4-session`, `xfwm4`, `xfce4-panel`, `xfce4-settings`,
  `xfce4-appfinder`, `xfce4-terminal`, `thunar`; login via LightDM
  (`lightdm-gtk-greeter`, `/etc/lightdm/lightdm.conf` sets
  `session-wrapper=/etc/lightdm/Xsession`, `sys-apps/dbus` with USE `X`),
  fallback `startx` (`.xinitrc` starts D-Bus).
- Network: NetworkManager + `nm-applet` (Wi-Fi and Ethernet setup) + `wpa_supplicant` + `iw`.
- Bluetooth: BlueZ + Blueman (`bluetoothctl`, `blueman-applet` in the panel).
- Sound: PulseAudio (`pulseaudio-daemon`, `alsa-utils`, `xfce4-pulseaudio-plugin`,
  `pavucontrol`), Bluetooth audio through PulseAudio.
- Ubuntu fonts (`media-fonts/ubuntu-font-family`): the XFCE interface and terminal
  use Ubuntu and Ubuntu Mono.
- Ready XFCE panel: menu, terminal, window list, system tray
  (`nm-applet`, `blueman-applet`), volume, keyboard layout `us,de,ru`, battery,
  clock.
- Wallpaper: a readable English Vim cheat sheet (`assets/T430/vim-cheatsheet.png`)
  by default; the Russian version is `assets/T430/vim-cheatsheet-ru.png`,
  switch with `T430-set-wallpaper en` or `T430-set-wallpaper ru`.
- `app-misc/fastfetch`: a nice system summary in the terminal (`fastfetch`),
  the `assets/T430/fastfetch.jsonc` config is installed to `/etc/fastfetch/config.jsonc`.
- Base development tools: `dev-vcs/git`, `app-editors/vim`,
  `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`,
  `sys-process/lsof`.
- SSH: `net-misc/openssh`, port 44 (`/etc/ssh/sshd_config.d/10-T430.conf`),
  password login for `user`, `PermitRootLogin no`, `sshd` service in `default`;
  `/home/user/.ssh` (`authorized_keys`) is created for SSH keys.
- Logging and maintenance: `app-admin/sysklogd` (`/var/log/messages`),
  `app-portage/gentoolkit` (`eclean-dist`), news `eselect news read`,
  configs `dispatch-conf`, btrfs snapshots in `/.snapshots`.
- LightDM: `logind-check-graphical=false` (needed for NVIDIA on T430).
- Firewall: `net-firewall/ufw`, incoming denied, outgoing allowed
  (browser, mail, torrents, messengers, Zoom, etc.), only SSH
  `44/tcp` is open; `ufw` service in `boot`.
- USB: udisks, polkit, `xfce4-polkit`, gvfs, `thunar-volman`, tumbler.
- Power: `xfce4-power-manager`, upower, `xfce4-battery-plugin`,
  `xfce4-screensaver`; suspend-to-RAM (`deep`), no hibernate.
- Swap: zram in RAM only (`sys-block/zram-init` in runlevel `default`, zstd, 50% RAM, 1024–8192 MiB).
- User `user` (temporary password `gentoo`), root password `gentoo`.
  Change both passwords after installation.

T430 profile: [`vmdemo-profile_T430.json`](vmdemo-profile_T430.json).
USE flags file: [`assets/T430/T430_xfce.use`](assets/T430/T430_xfce.use).

### Repository structure

```text
README.md                     main page (RU + EN)
CONTRIBUTING.md               contribution rules and checks
LICENSE                       MIT license
docs/                         full step-by-step documentation
  overview.md                 overview and scenario differences
  install-vm.md               install in QEMU
  install-with-ai-agent.md    install with an AI agent (VM, T430, another PC)
  install-t430.md             install on a ThinkPad T430
  install-other-pc.md         install on another computer
  disk-layout.md              partition and filesystem layouts
  zram.md                     swap in RAM
  scripts-reference.md        script and output marker reference
  verification.md             verification after installation
  troubleshooting.md          errors and solutions
vm-demo/
  README.md                   detailed VM stand guide
  GUIDE_XFCE_T430.md          XFCE notes and T430 disk layout
  README_T430.md              T430 image contents and limits
  scripts/
    prepare-rootfs.sh         build live rootfs from stage3
    prepare-interactive.sh    rebuild live image and clean target.qcow2
    prepare-interactive_T430.sh  rebuild live image with T430 scripts
    run-interactive.sh        start live VM with a window and questions
    run-interactive_T430.sh   start live VM for T430 over serial
    run-target-gui_T430.sh    start the installed T430 disk in QEMU
    install_from_profile.pl   demo installer: MBR layout, stage3, configs
    real-install-chroot.sh    chroot install of the console system (demo)
    install_from_profile_T430.pl  GPT + ESP + ext4/btrfs for T430
    configure_T430_chroot.sh  configure T430 in chroot
    real-install-chroot_T430.sh   full T430 install in chroot
    install_desktop_T430.sh   minimal XFCE, services, zram, microcode
    install_xfce_vm_T430.sh   install XFCE into an existing VM system
    apply_T430_live.sh        apply T430 settings to the VM disk
    ...
assets/T430/
  kernel.config               kernel 6.1.196 config for T430
  T430_xfce.use               USE flags for XFCE, UFW and environment
  xfce4-panel.xml             ready XFCE panel with widgets
  xfce4-desktop.xml, xsettings.xml  wallpaper and Ubuntu fonts
  set-wallpaper_T430.sh       set the wallpaper on all monitors
  vim-cheatsheet.png          wallpaper: Vim command cheat sheet (English)
  vim-cheatsheet-ru.png       wallpaper: Vim command cheat sheet (Russian)
  fastfetch.jsonc             fastfetch config (Gentoo logo)
  thinkfan.conf, 10-thinkpad-fan.conf
  firmware/                   Wi-Fi and Bluetooth firmware
vmdemo-profile_T430.json      T430 installation profile
system_T430_info.json         T430 hardware facts
tools/gentoo-install-skills/  LLM skills: data collection, profile, local wiki,
                              install bundle generator (gentoo-install-generate)
```

Note: the file `assets/T430/NVIDIA-Linux-x86_64-390.157.run`
(82 MiB) is not stored in Git. Download it separately before installing on a
real T430 — the steps are in [docs/install-t430.md](docs/install-t430.md).

### Requirements

- Linux x86_64; for a VM: access to `/dev/kvm` and installed `qemu-system-x86_64`,
  `qemu-img`, `fakeroot`, `e2fsprogs`, `perl`, `tar`, `xz`.
- Internet: stage3, the Portage tree and binary packages are downloaded from
  `distfiles.gentoo.org`.
- For a real T430: a bootable Gentoo live system (amd64, OpenRC) and a backup
  of your data: the installer completely wipes the selected disk.
- Free space: about 10 GiB to build VM images; for a T430 install you need at
  least 4–5 GiB free on the target root (some packages are built from source).

### Security notes

- `install_from_profile_T430.pl`, `install_from_profile.pl` and partitioning
  commands **destroy data** on the selected disk. Check the disk name with
  `lsblk` before running.
- Do not run T430 scripts on another computer: they check for a ThinkPad T430
  model and contain NVIDIA 390.157, thinkfan and Intel microcode packages.
  For another computer use [docs/install-other-pc.md](docs/install-other-pc.md).
- Passwords `gentoo` and user `user` are temporary. Change them:
  `passwd root` and `passwd user`.
- Hibernate is disabled: swap is in RAM only. Suspend-to-RAM works.

### Repository checks

Local checks (the same as in CI):

```sh
for f in vm-demo/scripts/*.sh; do bash -n "$f" || exit 1; done
for f in vm-demo/scripts/*.pl collect_system_info.pl \
    tools/gentoo-install-skills/scripts/gentoo_profile.pl \
    tools/gentoo-install-skills/scripts/gentoo_profile_T430.pl \
    tools/gentoo-install-skills/scripts/gentoo_generate_install.pl \
    tools/gentoo-install-skills/scripts/collect_system_info.pl; do
    perl -c "$f" || exit 1
done
sh tools/gentoo-install-skills/tests/smoke.sh
```

### License

MIT. Author: Valerii Dundukov aka chicagoist. See [LICENSE](LICENSE).
