---
name: gentoo-install-generate
description: По проверенному gentoo_profile.json и system_info.json создаёт полный пакет скриптов, конфигов и ассетов для минимальной оптимизированной установки Gentoo на другом компьютере. Использовать после навыков gentoo-prepare-data и gentoo-install-profile, когда нужен готовый установочный комплект, а не только JSON-план.
---

# Навык: генерация установочного комплекта Gentoo

## Назначение

Навык превращает проверенный план (`gentoo_profile.json`) и факты о
компьютере (`system_info.json`) в **готовый каталог установки**:

- скрипты разметки/форматирования, stage3, chroot-установки и загрузчика;
- минимальный XFCE с готовой панелью, виджетами, шрифтами Ubuntu и обоями;
- конфиги Portage, systemd/OpenRC (базово OpenRC), zram/swap, сети, Bluetooth;
- README с командами и ожидаемыми строками успеха.

Эталонный результат — процесс T430 из `docs/install-t430.md`, но без
жёсткой привязки к ThinkPad T430. Скрипт генератора создаёт переносимый
каркас; LLM-агент обязан проверить и адаптировать аппаратные детали под
конкретный компьютер по `system_info.json`.

Навык **не форматирует диски и не запускает emerge** во время генерации.

## Жёсткие правила

- Сначала должны быть готовы `system_info.json` и проверенный
  `gentoo_profile.json` (навыки `gentoo-prepare-data` и
  `gentoo-install-profile`). Не выдумывать факты о железе.
- Не запускать сгенерированные скрипты на хосте, где идёт генерация.
  Установка выполняется только с live-носителя Gentoo на целевом компьютере
  (или в тестовой VM).
- Не пропускать предупреждения и ошибки генератора. При ошибке остановиться и
  показать пользователю причину.
- Не хранить реальные пароли, ключи и токены в профиле, бандле и git.
  Временный пароль `gentoo` из README надо сменить после первого входа.
- Всегда предупреждать, что `CONFIRM_WIPE=YES` и stage 1 полностью стирают
  выбранный диск.
- Проверять итоговые скрипты (`bash -n`), XML и отсутствие оставшихся
  плейсхолдеров `@@...@@` до передачи пользователю.
- Не оставлять в сгенерированном комплекте пути, имена и пакеты T430, если
  целевая машина — не T430. Исключение — если пользователь явно просит
  повторить именно конфигурацию T430.

## Файлы

- `scripts/gentoo_generate_install.pl` — генератор комплекта.
- `scripts/gentoo_profile.pl` — валидатор и сборщик профиля.
- `scripts/collect_system_info.pl` — сбор фактов о железе.
- `skills/gentoo-install-profile/SKILL.md` — как получить профиль.
- `assets/T430/` в корне репозитория — эталонные панель с доком, шрифты,
  обои `vim-cheatsheet.png` / `vim-cheatsheet-ru.png`, конфиг `fastfetch.jsonc`
  и скрипт установки обоев (генератор копирует их).

## Шаг 1. Генерация каркаса

Из корня проекта:

```sh
perl scripts/gentoo_generate_install.pl \
  --profile gentoo_profile.json \
  --system-info system_info.json \
  --out gentoo-install-bundle \
  --username user \
  --force
```

Полезные возможности:

- `--kernel-config FILE` — если выбран ручной сбор ядра (`manual`), положить
  готовый `.config` в `assets/kernel.config`;
- `--wallpaper FILE` — свои обои вместо встроенной английской шпаргалки Vim;
- `--password PASS` — временный пароль (по умолчанию `gentoo`);
- `--username NAME` — начальный пользователь (по умолчанию `user`).

Генератор поддерживает и проверяет:

- `boot_mode`: `uefi` или `bios`; загрузчик — GRUB;
- `filesystem.root`: `ext4`, `btrfs` (подразделы `@`, `@home`, `@snapshots`,
  `@var_log`), `xfs`;
- `filesystem.swap`: `zram` (по умолчанию), `swapfile`, `partition`, `none`;
- `kernel.build`: `binary` (`gentoo-kernel-bin`), `source` (`gentoo-kernel`),
  `manual` (`gentoo-sources` + ручная сборка);
- `desktop.environment`: `xfce` (полный минимальный набор и панель),
  `console` (без графики), остальные окружения — через `meta_packages`;
- OpenRC. Для systemd, Wayland-композиторов, `systemd-boot`/`refind`,
  LUKS и нестандартных раскладок генератор остановится с понятной ошибкой —
  адаптируйте скрипты по эталону T430 или расширьте генератор.

## Шаг 2. Проверка сгенерированного комплекта

Обязательно выполнить:

```sh
find gentoo-install-bundle -maxdepth 2 -type f | sort
for f in gentoo-install-bundle/scripts/*.sh; do bash -n "$f" || exit 1; done
grep -R '@@' gentoo-install-bundle --exclude='*.png' && echo 'PLACEHOLDERS FOUND'
python3 - <<'PY'
import xml.etree.ElementTree as ET
for f in ('xfce4-panel.xml', 'xfce4-desktop.xml', 'xsettings.xml'):
    ET.parse('gentoo-install-bundle/assets/' + f)
print('XML OK')
PY
```

Ожидается: ошибок нет, плейсхолдеров `@@...@@` нет, XML читается.

Проверить, что в скриптах нет случайных значений из примера/чужой машины:

```sh
grep -RInE 'T430|ThinkPad|NVIDIA|nvidia|/dev/sda|chicagoist' gentoo-install-bundle/scripts || true
```

Каждое совпадение должно быть объяснено: например, `/dev/sda` — если это
действительно целевой диск из профиля.

## Шаг 3. Адаптация под конкретное железо

Генератор даёт рабочий каркас «минимальная оптимизированная Gentoo». Перед
запуском на реальном компьютере LLM-агент обязан сверить его с
`system_info.json` и `gentoo_profile.json` и внести следующие правки.

### Ядро и драйверы

- `binary`: оставить `sys-kernel/gentoo-kernel-bin`, не создавать
  `assets/kernel.config`.
- `source`: `sys-kernel/gentoo-kernel` — ebuild сам собирает ядро и initramfs.
- `manual`: положить `assets/kernel.config` через `--kernel-config`. Если
  нужного конфига нет, взять `make defconfig` из сгенерированного скрипта и
  добавить драйверы под железо (диск, ФС, сеть, видео, ввод, USB).
- Старые NVIDIA (как NVS 5400M / Fermi / Kepler на T430): драйвер
  `nvidia-drivers-390.157` требует ядро 6.1 и локальный `.run`; версию ядра
  полезно закрепить маской и не обновлять. Для современных NVIDIA ставьте
  актуальный `x11-drivers/nvidia-drivers` и `VIDEO_CARDS="... nvidia"`.
- AMD/Intel: `VIDEO_CARDS` уже берётся из профиля (`amdgpu`, `intel`, `radeon`,
  `nouveau`); при необходимости добавьте `media-libs/mesa` USE и firmware.
- Wi-Fi/Bluetooth: проверьте `firmware_packages` в профиле и прошивки
  `/lib/firmware`; при отсутствии добавьте `sys-kernel/linux-firmware` или
  конкретные файлы.
- ThinkPad: генератор сам видит `ThinkPad` в `system_info.json` и добавляет
  единственный нужный для T430-класса ThinkPad-специфичный пакет
  `app-laptop/thinkfan`, настраивает `thinkpad_acpi fan_control=1`, сервис
  `thinkfan` и параметр GRUB `thinkpad_acpi.fan_control=1`. Устаревшие
  `tp_smapi`, `tpacpi-bat`, `tpb` для Ivy Bridge и новее не нужны и не
  ставятся. Для ноутбуков добавьте `mem_sleep_default=deep` в GRUB, если
  нужен suspend-to-RAM; конфиг вентилятора (`/etc/thinkfan.conf`) поправьте
  под датчики конкретной модели (`/sys/class/hwmon`).
- Микрокод: `sys-firmware/intel-microcode` (лицензия `intel-ucode`, USE
  `initramfs`) или `sys-firmware/amd-ucode`; добавьте пакет, лицензию и
  проверьте генерацию initramfs.
- Firmware-пакеты и дополнительные пакеты профиля уже подставляются в
  stage 2; пакеты с лицензиями (например, `intel-ucode`,
  `UbuntuFontLicense-1.0`) должны быть в `package.license/`.

### Загрузка, ФС и swap

- UEFI: ESP 512 MiB в `/efi`, `GRUB_PLATFORMS="efi-64"`, `grub-install
  --target=x86_64-efi --efi-directory=/efi --removable`.
- BIOS: MBR, `grub-install --target=i386-pc /dev/sdX`.
- ext4/btrfs/xfs и swap `zram`/`swapfile`/`partition`/`none` уже выбираются из
  профиля. Для btrfs проверьте опции `compress=zstd:3` и подразделы.
- Для hibernation нужен дисковый swap (`swapfile`/`partition`) и
  `resume=`; при `zram` hibernation отключается, suspend-to-RAM работает.

### Рабочий стол и панель

Если `desktop.environment=xfce`, сгенерированный `03-desktop-xfce.sh`
устанавливает эталонный минимальный XFCE:

- без LightDM: вход через `startx` из консоли;
- панель `assets/xfce4-panel.xml`: меню, терминал, окна, `systray`
  (`nm-applet`, `blueman-applet`), громкость (`pavucontrol`),
  раскладка (`xfce4-xkb-plugin`), батарея, часы и док;
- `xfce-base/xfdesktop` (`X -wayland -libnotify`), обои растянуты
  (`image-style=3`), значки рабочего стола скрыты;
- `media-fonts/ubuntu-font-family`, `/etc/fonts/local.conf` и `xsettings.xml`
  (`Ubuntu`, `Ubuntu Mono`);
- обои `vim-cheatsheet.png` (английская шпаргалка Vim, по умолчанию) и
  `vim-cheatsheet-ru.png` (русская, `gentoo-set-wallpaper ru`), автозапуск
  `gentoo-set-wallpaper`;
- `app-misc/fastfetch` и `/etc/fastfetch/config.jsonc` (логотип Gentoo);
- `net-misc/openssh` на порту 44 (`/etc/ssh/sshd_config.d/10-gentoo.conf`,
  `PermitRootLogin no`) и `net-firewall/ufw`: входящие запрещены, исходящие
  разрешены (браузер, почта, торренты, мессенджеры, Zoom и т.п.), открыт толькo
  SSH `44/tcp`;
- NetworkManager + `nm-applet` (Wi-Fi/Ethernet и редактор подключений),
  BlueZ + Blueman, PulseAudio с Bluetooth, `pavucontrol`, `alsa-utils`.

Если нужен другой DE (KDE/GNOME/Sway/Hyprland/Niri/i3), генератор только
поставит `meta_packages` из профиля; настройте display manager, сессии,
панель/виджеты и autostart вручную по соответствующим wiki-страницам.
Wayland требует `USE=wayland`, `elogind`/seatd и проверки видеодрайвера.

### Сеть и DNS

- В live-среде нужен интернет и DNS. Если DNS в QEMU slirp отдаёт только
  IPv6 или не резолвит distfiles, временно добавьте IPv4-адрес
  `distfiles.gentoo.org` в `/etc/hosts` live- и целевой системы. Это
  обходной путь для теста, не постоянная настройка.
- `nm-applet` работает через NetworkManager; `dhcpcd` в default не нужен.
- Wi-Fi: `wpa_supplicant` с USE `dbus`, `iw`, прошивка адаптера.

### Проверка в VM перед реальным диском

- В QEMU диск обычно `/dev/vda`/`/dev/vdb`; отредактируйте
  `target.target_disk` или `--out`-профиль на время теста.
- Для T430-подобных скриптов проверка DMI разрешает VM только с флагом
  `--allow-vm`. В сгенерированном комплекте проверьте, что диск не смонтирован
  и что выбран правильный раздел (`/dev/vdb2` при UEFI GPT, `/dev/vdb1` при
  BIOS/MBR).
- После установки проверьте: `findmnt`, `fstab`, `swapon --show`,
  `rc-update show`, `startx`, панель и виджеты, `nmcli`, `bluetoothctl`,
  `pactl info`, `fc-list | grep -i Ubuntu`, обои.

## Шаг 4. Запуск на целевом компьютере

Скопировать `gentoo-install-bundle` и stage3 на live-систему Gentoo.
Загрузиться в нужном режиме (UEFI для UEFI-профиля), проверить `lsblk` и
выполнить:

```sh
cd gentoo-install-bundle
CONFIRM_WIPE=YES bash scripts/run-install.sh /root/stage3-amd64-openrc-*.tar.xz
```

Ожидаемые строки:

- `STAGE1_OK` — разметка, ФС, stage3 и конфиги записаны;
- `XFCE_DESKTOP_OK` — если выбран XFCE;
- `GENTOO_INSTALL_OK` — chroot-этап и GRUB завершены;
- `INSTALL COMPLETE` — можно вынуть live-носитель и перезагрузиться.

При ошибке остановиться, прочитать шаг `### ...` и строку `ERROR:`, исправить
причину в сгенерированном скрипте (и, если ошибка общая, в генераторе или
навыке) и повторить запуск. Stage 1 стирает диск заново.

После входа сменить пароли:

```sh
passwd root
passwd user
```

## Чек-лист качества генерации

- [ ] Профиль прошёл `gentoo_profile.pl --validate`.
- [ ] Генератор завершился без ошибок, каталог содержит `README.md`,
      `profile.json`, `scripts/`, `assets/`.
- [ ] Все `scripts/*.sh` прошли `bash -n`; XML валиден; плейсхолдеров нет.
- [ ] Указаны правильные `target_disk`, `boot_mode`, `root_fs`, `swap`.
- [ ] Учтены видео, Wi-Fi/Bluetooth firmware, микрокод, питание и ноутбучные
      особенности целевого компьютера.
- [ ] Для XFCE на панели есть сеть, Bluetooth, громкость, раскладка, батарея,
      часы; шрифты Ubuntu и обои Vim установлены.
- [ ] Пользователь предупреждён о полном стирании диска и временном пароле.
- [ ] Рекомендована проверка в VM, если есть сомнения в драйверах/загрузке.
