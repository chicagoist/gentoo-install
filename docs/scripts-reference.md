# Справочник скриптов и результатов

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
| `configure_T430_chroot.sh` | В chroot целевой системы | Hostname `chicagoist`, TZ, локаль, консольный шрифт, X11-раскладка, binhost, `@system` из исходников, NVIDIA 390.157, firmware, параметры thinkfan/suspend, пользователь `user` с паролем `gentoo`, утилиты разработки (`git`, `vim`, `gdb`, `cmake`, `pkgconf`, `strace`, `lsof`), zram, сервисы | Код 0 и строка `T430_CONFIGURE_OK` |
| `install_desktop_T430.sh` | В chroot целевой системы или через `install_xfce_vm_T430.sh` | Пишет USE-флаги и лицензии, ставит минимальный XFCE и окружение (включая `pavucontrol`, `xfce4-xkb-plugin`, `bluez`, `blueman`, `ubuntu-font-family`), утилиты разработки (`dev-vcs/git`, `app-editors/vim`, `dev-util/gdb`, `dev-util/cmake`, `dev-util/pkgconf`, `dev-util/strace`, `dev-util/lsof`), настраивает панель XFCE, обои с командами Vim и шрифты Ubuntu, sudo, группы пользователя, zram вместо swapfile, включает сервисы (включая `bluetooth`), GRUB c `intel-uc.img` | Код 0 и строка `T430_DESKTOP_INSTALL_OK` |
| `real-install-chroot_T430.sh` | В chroot `/mnt/gentoo` на T430 | Полная установка: `configure_T430_chroot.sh`, sync, профиль, обновление мира, ядро 6.1.196 (версия закреплена), NVIDIA 390.157, `install_desktop_T430.sh`, GRUB UEFI, финальная проверка | Код 0 и строка `T430_REAL_INSTALL_OK` |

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
  `thinkfan`, `local`, `zram-init`; отключает `dhcpcd` и `swap`;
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
  `dev-util/gdb`, `dev-util/cmake`, `dev-util/pkgconf`, `dev-util/strace`,
  `dev-util/lsof`;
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
| `prepare-rootfs.sh` | Собирает `vm-demo/rootfs` из stage3, копирует скрипты, wiki, stage3, создаёт `base.img` 6 GiB и `target.qcow2` 8 GiB | `==> Creating empty 8 GiB target disk`, `Done.` |
| `prepare-interactive.sh` | Пересобирает `base.qcow2` и **удаляет/создаёт** `target.qcow2` 7 GiB | `==> Rebuilding live image and fresh target disk`, `ls -lh` двух файлов |
| `prepare-interactive_T430.sh` | Пересобирает `base.qcow2` со скриптами T430; целевые диски не трогает | `Target disks were not modified or recreated.` |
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
| `tools/gentoo-install-skills/scripts/gentoo_generate_install.pl` | Генератор полного комплекта под конкретный компьютер из `gentoo_profile.json` и `system_info.json`: разметка/ФС, stage3, chroot, GRUB, минимальный XFCE (панель, виджеты, шрифты Ubuntu, обои Vim), README |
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
