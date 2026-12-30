# Отчёт по T430 / T430 report

[Русский](#отчёт-по-t430) | [English](#t430-report)

## Отчёт по T430

## Итог

Собран минимальный console-образ Gentoo для ThinkPad T430 из данных
`system_T430_info.json`. Старые скрипты не переименованы. Использован только
существующий виртуальный диск `vm-demo/vm/target-console-installed-2026-12-29.qcow2`.

## Что проверено

- `vmdemo-profile_T430.json`:
  - hostname `chicagoist`
  - locale `ru_RU.UTF-8`
  - раскладка `us,de,ru`, переключение `grp:rctrl_rshift_toggle`
  - `compile_from_source = ["@system"]`
  - `binary_install = ["@world"]`
  - binhost `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`
  - `video_cards = ["intel","nvidia"]`
  - `swap = partition 16 GiB` (профиль реального T430)
- Метаданные: поля `meta.hostname`, `platform.nodename` и
  `meta.source_system_info.hostname` исправлены на `chicagoist`.
- Загрузка целевого диска в QEMU:
  - GRUB загружает Gentoo
  - hostname `chicagoist`
  - ядро `6.1.159-nvidia-legacy-390xx-390.157`
  - шрифт `ter-v16n` загружен
  - вход `root/gentoo` работает
  - `locale` показывает `ru_RU.UTF-8`, кириллица отображается
- Конфигурация Portage:
  - `@system` исключён из бинарной установки: 50 атомов
  - `Portage @system check OK (exclusions valid)`
  - `NVIDIA 390.157 atom is visible`
- `qemu-img check vm-demo/vm/target-console-installed-2026-12-29.qcow2`:
  `No errors were found on the image.`
- Контрольная сумма обновлена:
  `81bfce2c52fa1ce4b0e99b2cf5d5cf6864d288fa6c941423e5b1cd0c2f66d67f  vm-demo/vm/target-console-installed-2026-12-29.qcow2`

## Что не проверено

- `install_from_profile_T430.pl` и `real-install-chroot_T430.sh` на реальном T430
  не запускались.
- Полная установка NVIDIA 390.157 из ebuild не выполнялась: проверено только,
  что Portage видит атом пакета; сам драйвер и модули уже лежат в образе.
- В QEMU thinkfan не стартует из-за отсутствия hwmon `thinkpad`; на реальном
  T430 этот датчик есть.

## Примечание

`user` в образе — временное имя пользователя, а не hostname. Hostname в
образе и профиле — `chicagoist`.

---

## T430 report

### Result

A minimal console Gentoo image for ThinkPad T430 was built from
`system_T430_info.json`. Old scripts were not renamed. Only the existing
virtual disk `vm-demo/vm/target-console-installed-2026-12-29.qcow2` was used.

### What was checked

- `vmdemo-profile_T430.json`:
  - hostname `chicagoist`
  - locale `ru_RU.UTF-8`
  - layout `us,de,ru`, switch `grp:rctrl_rshift_toggle`
  - `compile_from_source = ["@system"]`
  - `binary_install = ["@world"]`
  - binhost `https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64`
  - `video_cards = ["intel","nvidia"]`
  - `swap = partition 16 GiB` (real T430 profile)
- Metadata: fields `meta.hostname`, `platform.nodename` and
  `meta.source_system_info.hostname` fixed to `chicagoist`.
- Target disk boot in QEMU:
  - GRUB boots Gentoo
  - hostname `chicagoist`
  - kernel `6.1.159-nvidia-legacy-390xx-390.157`
  - font `ter-v16n` loaded
  - login `root/gentoo` works
  - `locale` shows `ru_RU.UTF-8`, Cyrillic is displayed
- Portage configuration:
  - `@system` excluded from binary install: 50 atoms
  - `Portage @system check OK (exclusions valid)`
  - `NVIDIA 390.157 atom is visible`
- `qemu-img check vm-demo/vm/target-console-installed-2026-12-29.qcow2`:
  `No errors were found on the image.`
- Checksum updated:
  `81bfce2c52fa1ce4b0e99b2cf5d5cf6864d288fa6c941423e5b1cd0c2f66d67f  vm-demo/vm/target-console-installed-2026-12-29.qcow2`

### What was not checked

- `install_from_profile_T430.pl` and `real-install-chroot_T430.sh` were not run
  on a real T430.
- Full install of NVIDIA 390.157 from the ebuild was not done: only checked that
  Portage sees the package atom; the driver and modules are already in the image.
- In QEMU thinkfan does not start because there is no `thinkpad` hwmon; a real
  T430 has this sensor.

### Note

`user` in the image is a temporary user name, not the hostname. The hostname in
the image and profile is `chicagoist`.

