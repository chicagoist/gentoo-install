# Справочник скриптов и результатов / Scripts and results reference

[Русский](#справочник-скриптов-и-результатов) | [English](#scripts-and-results-reference)

## Справочник скриптов и результатов

Все скрипты лежат в `vm-demo/scripts/`. Они не переименованы. Для T430
добавлены отдельные файлы с окончанием `_T430`. Ниже указано назначение,
как запускать, что скрипт меняет и что ожидать на экране.

**Общее:** скрипты установки стирают выбранный диск. Проверяйте `lsblk`
перед запуском. Скрипты печатают шаги `### ...`, сообщения `==> ...` и
предупреждения `WARN: ...`; ошибка завершает работу с кодом 1 и словом
`ERROR:`.

## 1. Основные установщики T430

| Скрипт | Где запускать | Что делает | Признак успеха |
|---|---|---|---|
| `install_from_profile_T430.pl` | Live-система на реальном T430 (или VM с `--allow-vm`) | Этап 1: GPT, 512 MiB ESP, ext4 или btrfs (`--fs=btrfs`), подразделы btrfs, stage3, hostname, TZ, локаль, клавиатура, make.conf, binhost, fstab без swap, копирует payload и скрипты в `/mnt/gentoo/root` | Код 0 и строка `==> Stage 1 finished. Mount /mnt/gentoo again and run /root/real-install-chroot_T430.sh inside chroot.` |
| `configure_T430_chroot.sh` | В chroot целевой системы | Hostname `chicagoist`, TZ, локаль, консольный шрифт, X11-раскладка, binhost, `@system` из исходников, NVIDIA 390.157, firmware, параметры thinkfan/suspend, `dracut.conf.d/10-T430-i18n.conf` (`i18n_vars`), пользователь `user` с паролем `gentoo`, утилиты разработки (`git`, `vim`, `gdb`, `cmake`, `pkgconf`, `strace`, `lsof`), zram, сервисы | Код 0 и строка `T430_CONFIGURE_OK` |
| `install_desktop_T430.sh` | В chroot целевой системы или через `install_xfce_vm_T430.sh` | Пишет USE-флаги и лицензии (`sys-apps/dbus X` — сессионная шина D-Bus), ставит минимальный XFCE и окружение (включая `pavucontrol`, `xfce4-xkb-plugin`, `bluez`, `blueman`, `ubuntu-font-family`, `app-admin/sysklogd`, `app-portage/gentoolkit`), утилиты разработки (`dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`), проверяет атомы пакетов (`check_atoms`), настраивает LightDM (`user-session=xfce`, `session-wrapper=/etc/lightdm/Xsession`, `logind-check-graphical=false`), панель XFCE, обои с командами Vim и шрифты Ubuntu, sudo, группы пользователя, `/home/user/.ssh` (`authorized_keys`), zram вместо swapfile, включает сервисы (включая `bluetooth`, `sysklogd`), GRUB c `intel-uc.img` | Код 0 и строка `T430_DESKTOP_INSTALL_OK` |
| `real-install-chroot_T430.sh` | В chroot `/mnt/gentoo` на T430 | Полная установка: `configure_T430_chroot.sh`, sync, профиль, обновление мира, ядро 6.1.196 (версия закреплена, не обновлять), NVIDIA 390.157, `dracut` с `i18n_vars`, `install_desktop_T430.sh`, GRUB UEFI, финальная проверка и напоминания (`eselect news read`, `dispatch-conf`, `eclean-dist`, SSH-ключи, снимки btrfs) | Код 0 и строка `T430_REAL_INSTALL_OK` |

### `install_from_profile_T430.pl`

```sh
perl vm-demo/scripts/install_from_profile_T430.pl \
  vmdemo-profile_T430.json stage3-amd64-openrc-*.tar.xz [--fs=btrfs]
```

Проверяет модель T430 по DMI; на другой машине откажется работать. Для QEMU
есть флаг `--allow-vm`, но он разрешён только в виртуальной машине. Профиль
по умолчанию — `vmdemo-profile_T430.json`, диск — из
`target.target_disk` (по умолчанию `/dev/sda`). При btrfs нужен `btrfs` в
`PATH` (`sys-fs/btrfs-progs`). Для FAT32 нужен `mkfs.vfat`.

Если файла `assets/T430/NVIDIA-Linux-x86_64-390.157.run` нет, этап 1 всё
равно пройдёт, но этап 2 не сможет собрать NVIDIA.

### `configure_T430_chroot.sh`

Обычно вызывается из `real-install-chroot_T430.sh`, но может запускаться
отдельно в chroot. Идемпотентен: повторный запуск обновляет конфиги.
Проверяет атомы Portage и печатает:

```text
Portage @system check OK (exclusions valid)
NVIDIA 390.157 atom is visible
```

В конце — `T430_CONFIGURE_OK`.

### `install_desktop_T430.sh`

Основные действия:

- создаёт `/etc/portage/package.use/T430_xfce` и
  `/etc/portage/package.license/T430_intel_microcode`;
- выполняет `emerge --getbinpkg --binpkg-respect-use=y` для списка пакетов
  (обычно большая часть ставится из binhost, часть собирается из исходников);
- удаляет `/swapfile`, чистит swap из fstab, пишет `/etc/conf.d/zram-init`;
- добавляет `user` в группы, создаёт `/etc/sudoers.d/10-wheel`;
- включает `dbus`, `elogind`, `NetworkManager`, `bluetooth`, `chronyd`,
  `thinkfan`, `local`, `zram-init` (в `default`), `display-manager`
  (`lightdm`); отключает `dhcpcd` и `swap`;
- ставит `media-sound/pavucontrol`, `xfce-extra/xfce4-xkb-plugin`,
  `net-wireless/bluez`, `net-wireless/blueman`, `media-fonts/ubuntu-font-family`;
- настраивает Ubuntu/Ubuntu Mono через `/etc/fonts/local.conf` и `xsettings.xml`;
- копирует `assets/T430/xfce4-panel.xml` в `user` (верхняя панель, виджеты
  сети `nm-applet`, Bluetooth `blueman-applet`, громкости, раскладки, батареи,
  часов и док); ставит `xfce-base/xfdesktop` (`X -wayland -libnotify`) и
  `app-misc/fastfetch` с `/etc/fastfetch/config.jsonc`;
- ставит обои `/usr/share/backgrounds/T430/vim-cheatsheet.png` (английские,
  по умолчанию) и `/usr/share/backgrounds/T430/vim-cheatsheet-ru.png` (русские),
  а также автозапуск `/usr/local/bin/T430-set-wallpaper`;
- ставит базовые утилиты разработки: `dev-vcs/git`, `app-editors/vim`,
  `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`,
  `sys-process/lsof`;
- ставит `net-misc/openssh` и `net-firewall/ufw`, настраивает SSH на порт 44
  (`sshd_config.d/10-T430.conf`) и firewall: входящие запрещены, исходящие
  разрешены, открыт только `44/tcp`; добавляет `sshd` в `default`, `ufw` в `boot`;
- пересобирает GRUB и проверяет `intel-uc.img`;
- чистит кеш binhost и `/var/tmp/portage`.

Лог GRUB: `/tmp/t430-grub.log`. Если `intel-uc.img` не найден, будет
`WARN`, но скрипт продолжит работу.

## 2. Скрипты VM

| Скрипт | Назначение | Что ожидать |
|---|---|---|
| `prepare-rootfs.sh` | Собирает `vm-demo/rootfs` из stage3, копирует скрипты, wiki, stage3, создаёт `base.img` 8 GiB и `target.qcow2` 8 GiB | `==> Creating empty 8 GiB target disk`, `Done.` |
| `prepare-interactive.sh` | Пересобирает live-образ `base.qcow2` 8 GiB и **удаляет/создаёт** `target.qcow2` 7 GiB | `==> Rebuilding live image (8 GiB) and fresh target disk`, `ls -lh` двух файлов |
| `prepare-interactive_T430.sh` | Пересобирает `base.qcow2` 8 GiB со скриптами T430; целевые диски не трогает | `Target disks were not modified or recreated.` |
| `run-interactive.sh` | Запускает live-VM с окном и вопросами | Окно `Gentoo install skills - interactive`; pid в `vm/interactive-qemu.pid`, лог `vm/interactive-qemu.log` |
| `run-interactive_T430.sh` | Запускает live-VM без окна, serial-лог в `vm/t430-serial.log`; нужен сервер payload | `QEMU started (pid ...)`; ждёт `/tmp/t430-payload.tar.gz` на `10.0.2.2:8000` |
| `run-target-gui_T430.sh` | Запускает установленный диск в QEMU с окном | `QEMU started (pid ...)`; диск задаётся `T430_TARGET_DISK`, по умолчанию архив `target-console-installed-2026-12-29.qcow2` |
| `run-demo.sh` | Автоматический прогон без окна через serial: сборка, live-этап, загрузка установленной системы | Файлы в `vm-demo/artifacts/`: `transcript-live.txt`, `transcript-installed.txt`, `system_info.json`, `gentoo_profile.json`, `install.log` |
| `install_xfce_vm_T430.sh` | В live-VM монтирует `/dev/vdb1`, настраивает Intel/modesetting, запускает `install_desktop_T430.sh` в chroot, размонтирует диск | `### minimal desktop install start ...`, `T430_DESKTOP_INSTALL_OK`, `### minimal desktop install done rc=0` |
| `apply_T430_live.sh` | В live-VM скачивает payload с хоста, монтирует `/dev/vdb1`, копирует payload и скрипты, запускает `configure_T430_chroot.sh`, размонтирует и выключает VM | Лог `/root/project/apply_T430.log`, строка `T430_APPLY_COMPLETE`, затем выключение |
| `install_from_profile.pl` | Демо-этап 1: MBR, один раздел ext4/xfs/btrfs, stage3, конфиги, swapfile/zram-заглушка, fstab | `==> Install finished. Target disk: ...` |
| `real-install-chroot.sh` | Демо-chroot: консольная система, `gentoo-kernel-bin`, GRUB BIOS на `/dev/vdb`, swapfile, пользователь | `REAL_INSTALL_OK` |
| `continue-real-install.sh` | В live-VM монтирует `/dev/vdb1`, запускает `real-install-chroot.sh`, размонтирует и выключает VM | Лог `/root/project/real-install.log`, строка `REAL INSTALL COMPLETE`, выключение через 10 секунд |
| `start-interactive.sh` | В live-VM запускает сбор фактов, вопросы, установку | `Result: PASS`, вопрос об установке, `install.log` |
| `run-live.sh` | Автоматический live-сценарий с ответами из `/root/answers.txt` | `LIVE PHASE DONE`, выключение |
| `verify-target.sh` | Проверка установленной демо-системы при загрузке | `INSTALLED PHASE DONE`, выключение |

### Важные замечания по VM-скриптам

- `install_from_profile.pl` и `real-install-chroot.sh` — демо-скрипты для
  VM. `real-install-chroot.sh` жёстко ставит GRUB BIOS на `/dev/vdb` и
  создаёт swapfile. Для реального компьютера они не подходят.
- `apply_T430_live.sh` ожидает файл `/tmp/t430-payload.tar.gz` на хосте,
  отдаваемый `serve_T430_payload.py` (порт 8000). Внутри архива должен быть
  каталог `t430-payload/` с `assets/`, `modules/`, `vmlinuz-*`,
  `config-*`, `System.map-*`, `initramfs-*.img`.
- `install_xfce_vm_T430.sh` ожидает уже установленную на `/dev/vdb1`
  консольную Gentoo (ext4 или btrfs). Скрипт копирует assets в
  `/root/assets/T430`, чтобы панель, шрифты и обои настроились в chroot.

## 3. Вспомогательные скрипты

| Скрипт | Назначение |
|---|---|
| `detect_T430.sh` | Обёртка над `tools/gentoo-install-skills/scripts/detect_T430.pl`; проверяет модель T430 по `system_T430_info.json` |
| `serve_T430_payload.py` | HTTP-сервер на порту 8000, отдаёт `/tmp` для `apply_T430_live.sh` |
| `probe_xfce_live_T430.sh` | Пробный запуск XFCE-пакетов в live-VM (диагностика) |
| `probe_xfce2_live_T430.sh` | Проверка USE-флагов и плана `emerge` для XFCE (диагностика) |
| `serial_T430.py`, `serial_cmd_T430.py`, `serial_daemon_T430.py` | Управление serial-консолью QEMU (разработка/отладка) |
| `vm_gui_ctl_T430.py` | Ввод и снимки окна QEMU через XTEST (отладка) |

## 4. Профили и вспомогательные файлы

| Файл | Содержание |
|---|---|
| `vmdemo-profile_T430.json` | Профиль T430: UEFI/GPT, ext4, zram, kernel 6.1.196 (закреплено), NVIDIA 390.157, XFCE |
| `vmdemo-profile.json` | Пример профиля для VM-демо: BIOS, `/dev/vdb`, ext4, swapfile |
| `system_T430_info.json` | Факты о железе T430 (CPU, память, диски, GPU, загрузка UEFI) |
| `vm-demo/scripts/answers_T430.json` | Ответы для генерации профиля T430 |
| `vm-demo/scripts/answers.txt` | Ответы для автоматического демо без окна |
| `assets/T430/T430_xfce.use` | Копия USE-флагов; основной файл пишет `install_desktop_T430.sh` |
| `assets/T430/xfce4-panel.xml` | Готовая панель XFCE: меню, терминал, окна, трей, громкость, раскладка, батарея, часы |
| `assets/T430/xfce4-desktop.xml`, `xsettings.xml` | Обои и шрифты Ubuntu для XFCE |
| `assets/T430/set-wallpaper_T430.sh` | Скрипт установки обоев на все мониторы (запускается из autostart) |
| `assets/T430/vim-cheatsheet.png` | Обои с читаемой шпаргалкой команд Vim на английском (по умолчанию) |
| `assets/T430/vim-cheatsheet-ru.png` | Обои с читаемой шпаргалкой команд Vim на русском |
| `assets/T430/fastfetch.jsonc` | Конфиг fastfetch (логотип Gentoo, сводка о системе) |
| `assets/T430/kernel.config` | Конфиг ядра 6.1.196 для T430 |
| `assets/T430/thinkfan.conf`, `10-thinkpad-fan.conf`, `10-nouveau-blacklist.conf` | Настройки охлаждения и видео |
| `assets/T430/firmware/` | Wi-Fi 6000 и Bluetooth BCM20702 |
| `tools/gentoo-install-skills/` | Навыки LLM, генератор профиля и установочного комплекта, сбор фактов, локальная wiki, тесты |
| `tools/gentoo-install-skills/scripts/gentoo_generate_install.pl` | Генератор полного комплекта под конкретный компьютер из `gentoo_profile.json` и `system_info.json`: разметка/ФС, stage3, chroot, GRUB, минимальный XFCE (панель, виджеты, шрифты Ubuntu, обои Vim), README. Сгенерированные скрипты перед `emerge` проверяют атомы пакетов (`check_atoms`) |
| `tools/gentoo-install-skills/scripts/check-package-atoms.pl` | Проверяет атомы `категория/пакет` в скриптах и документации по локальному дереву Portage (`--repo DIR`) или по `packages.gentoo.org` (`--online`). Находит переехавшие пакеты и выводит правильный атом. Код 1, если есть неверные атомы |
| `tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md` | Навык LLM: как сгенерировать и адаптировать комплект под железо (драйверы, ядро, сеть, Bluetooth, загрузка) |

## 5. Итоговые метки успеха

Ищите эти строки в выводе:

```text
T430_CONFIGURE_OK
T430_DESKTOP_INSTALL_OK
T430_REAL_INSTALL_OK
T430_APPLY_COMPLETE
REAL_INSTALL_OK
REAL INSTALL COMPLETE
```

Их отсутствие при коде возврата 0 означает, что скрипт не дошёл до конца.
Проверьте лог и шаг, на котором остановилась работа.

---

## Scripts and results reference

All scripts are in `vm-demo/scripts/`. They were not renamed. Separate files
with suffix `_T430` were added for T430. Below: purpose, how to run, what the
script changes and what to expect on screen.

**General:** install scripts erase the selected disk. Check `lsblk` before
running. Scripts print steps `### ...`, messages `==> ...` and
warnings `WARN: ...`; an error exits with code 1 and the word
`ERROR:`.

### 1. Main T430 installers

| Script | Where to run | What it does | Success sign |
|---|---|---|---|
| `install_from_profile_T430.pl` | Live system on a real T430 (or VM with `--allow-vm`) | Stage 1: GPT, 512 MiB ESP, ext4 or btrfs (`--fs=btrfs`), btrfs subvolumes, stage3, hostname, TZ, locale, keyboard, make.conf, binhost, fstab without swap, copies payload and scripts to `/mnt/gentoo/root` | Code 0 and line `==> Stage 1 finished. Mount /mnt/gentoo again and run /root/real-install-chroot_T430.sh inside chroot.` |
| `configure_T430_chroot.sh` | In the target system chroot | Hostname `chicagoist`, TZ, locale, console font, X11 layout, binhost, `@system` from source, NVIDIA 390.157, firmware, thinkfan/suspend settings, `dracut.conf.d/10-T430-i18n.conf` (`i18n_vars`), user `user` with password `gentoo`, development tools (`git`, `vim`, `gdb`, `cmake`, `pkgconf`, `strace`, `lsof`), zram, services | Code 0 and line `T430_CONFIGURE_OK` |
| `install_desktop_T430.sh` | In the target system chroot or via `install_xfce_vm_T430.sh` | Writes USE flags and licenses (`sys-apps/dbus X` — D-Bus session bus), installs minimal XFCE and environment (including `pavucontrol`, `xfce4-xkb-plugin`, `bluez`, `blueman`, `ubuntu-font-family`, `app-admin/sysklogd`, `app-portage/gentoolkit`), development tools (`dev-vcs/git`, `app-editors/vim`, `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`, `sys-process/lsof`), checks package atoms (`check_atoms`), configures LightDM (`user-session=xfce`, `session-wrapper=/etc/lightdm/Xsession`, `logind-check-graphical=false`), XFCE panel, Vim wallpaper and Ubuntu fonts, sudo, user groups, `/home/user/.ssh` (`authorized_keys`), zram instead of swapfile, enables services (including `bluetooth`, `sysklogd`), GRUB with `intel-uc.img` | Code 0 and line `T430_DESKTOP_INSTALL_OK` |
| `real-install-chroot_T430.sh` | In chroot `/mnt/gentoo` on T430 | Full install: `configure_T430_chroot.sh`, sync, profile, world update, kernel 6.1.196 (pinned, do not update), NVIDIA 390.157, `dracut` with `i18n_vars`, `install_desktop_T430.sh`, GRUB UEFI, final check and reminders (`eselect news read`, `dispatch-conf`, `eclean-dist`, SSH keys, btrfs snapshots) | Code 0 and line `T430_REAL_INSTALL_OK` |

#### `install_from_profile_T430.pl`

```sh
perl vm-demo/scripts/install_from_profile_T430.pl \
  vmdemo-profile_T430.json stage3-amd64-openrc-*.tar.xz [--fs=btrfs]
```

Checks the T430 model via DMI; on another machine it will refuse to work. For QEMU
there is the `--allow-vm` flag, but it is allowed only in a virtual machine. The
default profile is `vmdemo-profile_T430.json`, the disk comes from
`target.target_disk` (default `/dev/sda`). For btrfs you need `btrfs` in
`PATH` (`sys-fs/btrfs-progs`). For FAT32 you need `mkfs.vfat`.

If `assets/T430/NVIDIA-Linux-x86_64-390.157.run` is missing, stage 1 still
passes, but stage 2 cannot build NVIDIA.

#### `configure_T430_chroot.sh`

Usually called from `real-install-chroot_T430.sh`, but can run separately in
chroot. Idempotent: a second run updates configs.
Checks Portage atoms and prints:

```text
Portage @system check OK (exclusions valid)
NVIDIA 390.157 atom is visible
```

At the end — `T430_CONFIGURE_OK`.

#### `install_desktop_T430.sh`

Main actions:

- creates `/etc/portage/package.use/T430_xfce` and
  `/etc/portage/package.license/T430_intel_microcode`;
- runs `emerge --getbinpkg --binpkg-respect-use=y` for the package list
  (usually most packages come from binhost, some build from source);
- removes `/swapfile`, cleans swap from fstab, writes `/etc/conf.d/zram-init`;
- adds `user` to groups, creates `/etc/sudoers.d/10-wheel`;
- installs LightDM with `lightdm-gtk-greeter`, sets `DISPLAYMANAGER="lightdm"`
  (`/etc/lightdm/lightdm.conf`) and enables `display-manager` in `default`;
- enables `dbus`, `elogind`, `NetworkManager`, `bluetooth`, `chronyd`,
  `thinkfan`, `local`, `zram-init` in `default`; disables `dhcpcd` and `swap`;
- installs `media-sound/pavucontrol`, `xfce-extra/xfce4-xkb-plugin`,
  `net-wireless/bluez`, `net-wireless/blueman`, `media-fonts/ubuntu-font-family`;
- configures Ubuntu/Ubuntu Mono via `/etc/fonts/local.conf` and `xsettings.xml`;
- copies `assets/T430/xfce4-panel.xml` to `user` (top panel, widgets for
  network `nm-applet`, Bluetooth `blueman-applet`, volume, layout, battery,
  clock and dock); installs `xfce-base/xfdesktop` (`X -wayland -libnotify`) and
  `app-misc/fastfetch` with `/etc/fastfetch/config.jsonc`;
- installs wallpapers `/usr/share/backgrounds/T430/vim-cheatsheet.png` (English,
  default) and `/usr/share/backgrounds/T430/vim-cheatsheet-ru.png` (Russian),
  and autostart `/usr/local/bin/T430-set-wallpaper`;
- installs base development tools: `dev-vcs/git`, `app-editors/vim`,
  `dev-debug/gdb`, `dev-build/cmake`, `dev-util/pkgconf`, `dev-debug/strace`,
  `sys-process/lsof`;
- installs `net-misc/openssh` and `net-firewall/ufw`, configures SSH on port 44
  (`sshd_config.d/10-T430.conf`) and the firewall: incoming denied, outgoing
  allowed, only `44/tcp` open; adds `sshd` to `default`, `ufw` to `boot`;
- rebuilds GRUB and checks `intel-uc.img`;
- cleans the binhost cache and `/var/tmp/portage`.

GRUB log: `/tmp/t430-grub.log`. If `intel-uc.img` is not found, there is a
`WARN`, but the script continues.

### 2. VM scripts

| Script | Purpose | What to expect |
|---|---|---|
| `prepare-rootfs.sh` | Builds `vm-demo/rootfs` from stage3, copies scripts, wiki, stage3, creates `base.img` 8 GiB and `target.qcow2` 8 GiB | `==> Creating empty 8 GiB target disk`, `Done.` |
| `prepare-interactive.sh` | Rebuilds the 8 GiB live image `base.qcow2` and **deletes/creates** `target.qcow2` 7 GiB | `==> Rebuilding live image (8 GiB) and fresh target disk`, `ls -lh` of both files |
| `prepare-interactive_T430.sh` | Rebuilds the 8 GiB `base.qcow2` with T430 scripts; does not touch target disks | `Target disks were not modified or recreated.` |
| `run-interactive.sh` | Starts the live VM with a window and questions | Window `Gentoo install skills - interactive`; pid in `vm/interactive-qemu.pid`, log `vm/interactive-qemu.log` |
| `run-interactive_T430.sh` | Starts the live VM without a window, serial log in `vm/t430-serial.log`; needs a payload server | `QEMU started (pid ...)`; waits for `/tmp/t430-payload.tar.gz` on `10.0.2.2:8000` |
| `run-target-gui_T430.sh` | Starts the installed disk in QEMU with a window | `QEMU started (pid ...)`; disk set by `T430_TARGET_DISK`, default archive `target-console-installed-2026-12-29.qcow2` |
| `run-demo.sh` | Automatic run without a window via serial: build, live stage, boot of the installed system | Files in `vm-demo/artifacts/`: `transcript-live.txt`, `transcript-installed.txt`, `system_info.json`, `gentoo_profile.json`, `install.log` |
| `install_xfce_vm_T430.sh` | In the live VM mounts `/dev/vdb1`, sets Intel/modesetting, runs `install_desktop_T430.sh` in chroot, unmounts the disk | `### minimal desktop install start ...`, `T430_DESKTOP_INSTALL_OK`, `### minimal desktop install done rc=0` |
| `apply_T430_live.sh` | In the live VM downloads payload from host, mounts `/dev/vdb1`, copies payload and scripts, runs `configure_T430_chroot.sh`, unmounts and powers off the VM | Log `/root/project/apply_T430.log`, line `T430_APPLY_COMPLETE`, then power off |
| `install_from_profile.pl` | Demo stage 1: MBR, one ext4/xfs/btrfs partition, stage3, configs, swapfile/zram stub, fstab | `==> Install finished. Target disk: ...` |
| `real-install-chroot.sh` | Demo chroot: console system, `gentoo-kernel-bin`, GRUB BIOS on `/dev/vdb`, swapfile, user | `REAL_INSTALL_OK` |
| `continue-real-install.sh` | In the live VM mounts `/dev/vdb1`, runs `real-install-chroot.sh`, unmounts and powers off the VM | Log `/root/project/real-install.log`, line `REAL INSTALL COMPLETE`, power off in 10 seconds |
| `start-interactive.sh` | In the live VM runs fact collection, questions, install | `Result: PASS`, install question, `install.log` |
| `run-live.sh` | Automatic live scenario with answers from `/root/answers.txt` | `LIVE PHASE DONE`, power off |
| `verify-target.sh` | Checks the installed demo system at boot | `INSTALLED PHASE DONE`, power off |

#### Important notes on VM scripts

- `install_from_profile.pl` and `real-install-chroot.sh` are demo scripts for
  VM. `real-install-chroot.sh` hard-codes GRUB BIOS on `/dev/vdb` and
  creates a swapfile. They do not fit a real computer.
- `apply_T430_live.sh` expects `/tmp/t430-payload.tar.gz` on the host,
  served by `serve_T430_payload.py` (port 8000). The archive must contain
  a `t430-payload/` directory with `assets/`, `modules/`, `vmlinuz-*`,
  `config-*`, `System.map-*`, `initramfs-*.img`.
- `install_xfce_vm_T430.sh` expects an already installed console Gentoo
  on `/dev/vdb1` (ext4 or btrfs). The script copies assets to
  `/root/assets/T430` so the panel, fonts and wallpapers are set in chroot.

### 3. Helper scripts

| Script | Purpose |
|---|---|
| `detect_T430.sh` | Wrapper over `tools/gentoo-install-skills/scripts/detect_T430.pl`; checks the T430 model from `system_T430_info.json` |
| `serve_T430_payload.py` | HTTP server on port 8000, serves `/tmp` for `apply_T430_live.sh` |
| `probe_xfce_live_T430.sh` | Trial run of XFCE packages in the live VM (diagnostics) |
| `probe_xfce2_live_T430.sh` | Checks USE flags and the `emerge` plan for XFCE (diagnostics) |
| `serial_T430.py`, `serial_cmd_T430.py`, `serial_daemon_T430.py` | QEMU serial console control (development/debug) |
| `vm_gui_ctl_T430.py` | Input and screenshots of the QEMU window via XTEST (debug) |

### 4. Profiles and helper files

| File | Contents |
|---|---|
| `vmdemo-profile_T430.json` | T430 profile: UEFI/GPT, ext4, zram, kernel 6.1.196 (pinned), NVIDIA 390.157, XFCE |
| `vmdemo-profile.json` | Example profile for the VM demo: BIOS, `/dev/vdb`, ext4, swapfile |
| `system_T430_info.json` | T430 hardware facts (CPU, memory, disks, GPU, UEFI boot) |
| `vm-demo/scripts/answers_T430.json` | Answers for generating the T430 profile |
| `vm-demo/scripts/answers.txt` | Answers for the automatic demo without a window |
| `assets/T430/T430_xfce.use` | Copy of USE flags; the main file is written by `install_desktop_T430.sh` |
| `assets/T430/xfce4-panel.xml` | Ready XFCE panel: menu, terminal, windows, tray, volume, layout, battery, clock |
| `assets/T430/xfce4-desktop.xml`, `xsettings.xml` | Wallpaper and Ubuntu fonts for XFCE |
| `assets/T430/set-wallpaper_T430.sh` | Wallpaper setter for all monitors (runs from autostart) |
| `assets/T430/vim-cheatsheet.png` | Wallpaper with a readable English Vim command cheat sheet (default) |
| `assets/T430/vim-cheatsheet-ru.png` | Wallpaper with a readable Russian Vim command cheat sheet |
| `assets/T430/fastfetch.jsonc` | fastfetch config (Gentoo logo, system summary) |
| `assets/T430/kernel.config` | Kernel 6.1.196 config for T430 |
| `assets/T430/thinkfan.conf`, `10-thinkpad-fan.conf`, `10-nouveau-blacklist.conf` | Cooling and video settings |
| `assets/T430/firmware/` | Wi-Fi 6000 and Bluetooth BCM20702 |
| `tools/gentoo-install-skills/` | LLM skills, profile and bundle generator, fact collection, local wiki, tests |
| `tools/gentoo-install-skills/scripts/gentoo_generate_install.pl` | Generator of a full bundle for a specific computer from `gentoo_profile.json` and `system_info.json`: partitioning/FS, stage3, chroot, GRUB, minimal XFCE (panel, widgets, Ubuntu fonts, Vim wallpapers), README. Generated scripts check package atoms before `emerge` (`check_atoms`) |
| `tools/gentoo-install-skills/scripts/check-package-atoms.pl` | Checks `category/package` atoms in scripts and docs against the local Portage tree (`--repo DIR`) or `packages.gentoo.org` (`--online`). Finds moved packages and prints the correct atom. Exit code 1 on invalid atoms |
| `tools/gentoo-install-skills/skills/gentoo-install-generate/SKILL.md` | LLM skill: how to generate and adapt the bundle to the hardware (drivers, kernel, network, Bluetooth, boot) |

### 5. Final success markers

Look for these lines in the output:

```text
T430_CONFIGURE_OK
T430_DESKTOP_INSTALL_OK
T430_REAL_INSTALL_OK
T430_APPLY_COMPLETE
REAL_INSTALL_OK
REAL INSTALL COMPLETE
```

If they are missing with return code 0, the script did not reach the end.
Check the log and the step where it stopped.

