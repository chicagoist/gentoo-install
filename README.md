# Установка Gentoo: VM, ThinkPad T430 и другой компьютер

[![CI](https://github.com/chicagoist/gentoo-install/actions/workflows/ci.yml/badge.svg)](https://github.com/chicagoist/gentoo-install/actions/workflows/ci.yml)

Пошаговые инструкции, профили и скрипты для установки Gentoo Linux:

- в виртуальной машине QEMU;
- на ThinkPad T430 (UEFI, GPT, минимальный XFCE, zram);
- на другом amd64-компьютере (UEFI или BIOS, ручная установка по Handbook).

Документация написана для новичка: команды можно копировать в терминал,
для каждого этапа указано, что должно появиться на экране.

## С чего начать

| Задача | Инструкция | Результат |
|---|---|---|
| Попробовать установку в QEMU | [docs/install-vm.md](docs/install-vm.md) | Рабочая VM с Gentoo, минимальным XFCE, zram и Thunar |
| Установить систему силами AI-агента | [docs/install-with-ai-agent.md](docs/install-with-ai-agent.md) | Пошаговая инструкция от скачивания образа Gentoo до готового промпта для агента |
| Установить на реальный ThinkPad T430 | [docs/install-t430.md](docs/install-t430.md) | UEFI-система на GPT с ext4 или btrfs, ядром 6.1.196 (версия закреплена), NVIDIA 390.157 и XFCE |
| Установить на другой компьютер | [docs/install-other-pc.md](docs/install-other-pc.md) | Универсальные шаги, профиль и генератор полного комплекта скриптов/настроек под конкретное железо |
| Понять состав системы и отличия | [docs/overview.md](docs/overview.md) | Обзор трёх сценариев |
| Посмотреть карты дисков | [docs/disk-layout.md](docs/disk-layout.md) | Текущая VM, T430 ext4, T430 btrfs |
| Настроить swap в ОЗУ | [docs/zram.md](docs/zram.md) | zram-init без swapfile и swap-раздела |
| Разобраться в скриптах | [docs/scripts-reference.md](docs/scripts-reference.md) | Назначение, входы, выходные метки |
| Проверить систему после входа | [docs/verification.md](docs/verification.md) | Чек-лист проверки |
| Решить проблему | [docs/troubleshooting.md](docs/troubleshooting.md) | Частые ошибки и решения |

Полный указатель: [docs/README.md](docs/README.md).

## Что получится (сценарий T430)

![XFCE T430: fastfetch, панель с доком и обои Vim](docs/images/t430-xfce-fastfetch.png)

На скриншоте: установленная VM с минимальным XFCE, панелью и доком,
обоями `vim-cheatsheet.png` и командой `fastfetch` в терминале.

- OpenRC, hostname `chicagoist`, локаль `ru_RU.UTF-8`, часовой пояс `Europe/Berlin`.
- Ядро `~sys-kernel/gentoo-sources-6.1.196` (upstream-версия 6.1.196 закреплена, обновление на другую запрещено; ревизия ebuild `-rN` допускается), ручная сборка с прошивками Intel Wi-Fi 6000
  и Bluetooth BCM20702 внутри ядра.
- NVIDIA NVS 5400M: `x11-drivers/nvidia-drivers-390.157` из локального `.run`.
- Минимальный XFCE: `xfce4-session`, `xfwm4`, `xfce4-panel`, `xfce4-settings`,
  `xfce4-appfinder`, `xfce4-terminal`, `thunar`; запуск через `startx`, без LightDM.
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
- SSH: `net-misc/openssh`, порт 44 (`/etc/ssh/sshd_config.d/10-T430.conf`),
  вход по паролю для `user`, `PermitRootLogin no`, сервис `sshd` в `default`.
- Firewall: `net-firewall/ufw`, входящие запрещены, исходящие разрешены
  (браузер, почта, торренты, мессенджеры, Zoom и т.п.), открыт только SSH
  `44/tcp`; сервис `ufw` в `boot`.
- USB: udisks, polkit, `xfce4-polkit`, gvfs, `thunar-volman`, tumbler.
- Питание: `xfce4-power-manager`, upower, `xfce4-battery-plugin`,
  `xfce4-screensaver`; suspend-to-RAM (`deep`), без hibernate.
- Swap: только zram в ОЗУ (`sys-block/zram-init`, zstd, 50% RAM, 1024–8192 MiB).
- Пользователь `user` (временный пароль `gentoo`), root-пароль `gentoo`.
  После установки смените оба пароля.

Профиль T430: [`vmdemo-profile_T430.json`](vmdemo-profile_T430.json).
Файл USE-флагов: [`assets/T430/T430_xfce.use`](assets/T430/T430_xfce.use).

## Структура репозитория

```text
README.md                     главная страница
CONTRIBUTING.md               правила участия и проверки
LICENSE                       лицензия MIT
docs/                         полная документация по шагам
  overview.md                 обзор и отличия сценариев
  install-vm.md               установка в QEMU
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
  T430_xfce.use               USE-флаги XFCE и окружения
  xfce4-panel.xml             готовая панель XFCE с виджетами
  xfce4-desktop.xml, xsettings.xml  обои и шрифты Ubuntu
  set-wallpaper_T430.sh       установка обоев на все мониторы
  vim-cheatsheet.png          обои: шпаргалка команд Vim (English)
  vim-cheatsheet-ru.png       обои: шпаргалка команд Vim (русский)
  fastfetch.jsonc             конфиг fastfetch (логотип Gentoo)
  T430_xfce.use               USE-флаги XFCE, UFW и окружения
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

## Требования

- Linux x86_64, для VM — доступ к `/dev/kvm` и установленные `qemu-system-x86_64`,
  `qemu-img`, `fakeroot`, `e2fsprogs`, `perl`, `tar`, `xz`.
- Интернет: stage3, дерево Portage и бинарные пакеты скачиваются с
  `distfiles.gentoo.org`.
- Для реального T430 — загрузочная Gentoo live-система (amd64, OpenRC) и
  резервная копия данных: установщик полностью стирает выбранный диск.
- Свободное место: около 10 GiB для сборки VM-образов; для установки на T430
  нужно не меньше 4–5 GiB свободного места на целевом корне (часть пакетов
  собирается из исходников).

## Важно о безопасности

- `install_from_profile_T430.pl`, `install_from_profile.pl` и команды
  разметки **уничтожают данные** на выбранном диске. Проверьте имя диска
  командой `lsblk` перед запуском.
- Не запускайте скрипты T430 на другом компьютере: они проверяют модель
  ThinkPad T430 и содержат пакеты NVIDIA 390.157, thinkfan и microcode Intel.
  Для другого компьютера используйте [docs/install-other-pc.md](docs/install-other-pc.md).
- Пароли `gentoo` и пользователь `user` — временные. Смените их:
  `passwd root` и `passwd user`.
- Hibernate отключён: swap находится только в ОЗУ. Suspend-to-RAM работает.

## Проверка репозитория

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

## Лицензия

MIT. Автор: Valerii Dundukov aka chicagoist. См. [LICENSE](LICENSE).
