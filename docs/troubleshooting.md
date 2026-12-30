# Ошибки и решения

## VM и QEMU

| Симптом | Причина и решение |
|---|---|
| `Could not access KVM kernel module` | Нет прав на `/dev/kvm`. Добавьте пользователя в группу `kvm` или проверьте, что KVM включён в BIOS. |
| QEMU не стартует, нет файла ядра | В `run-interactive.sh`, `run-interactive_T430.sh`, `run-demo.sh` указано `/boot/vmlinuz-6.1.0-16-amd64` и `/boot/initrd.img-6.1.0-16-amd64`. Поправьте пути под ваше ядро. |
| В окне нет вопросов, пустой экран | Подождите 10–20 секунд: идёт подготовка сети и сбор фактов. Смотрите `vm-demo/vm/interactive-qemu.log`. |
| Нет сети в live-VM | Проверьте в команде QEMU `-netdev user,id=n0 -device virtio-net-pci,netdev=n0`; DNS `10.0.2.3`; интернет хоста должен работать. Выполните `printf 'nameserver 10.0.2.3\n' > /etc/resolv.conf` и `ping -c1 distfiles.gentoo.org`. |
| `emerge-webrsync` или `emerge` не может скачать | Проверьте интернет, время и DNS. Повторите `printf 'nameserver 10.0.2.3\n' > /etc/resolv.conf`. |
| Пароль не виден при вводе | Так и должно быть: ввод пароля скрыт. Введите его два раза одинаково. |
| `PORTAGE_BINHOST ... Unset` в `emerge --info` | Нормально при использовании `binrepos.conf`. Ориентируйтесь на секцию `Binary Repositories:` и метку `[binary]` в `emerge -pv`. |
| `emerge --info` пусто после `sed` | После `Binary Repositories:` Portage печатает пустую строку. Используйте `emerge --info \| grep -A9 'Binary Repositories:'`. |
| Не хватает места на хосте | Удалите старые архивы и временные файлы. `prepare-interactive.sh` создаёт временный `base.raw` и удаляет его сам. |
| Вопрос про Desktop environment | Для консольной базы выберите `console`. XFCE добавляется позже скриптом `install_xfce_vm_T430.sh`. |
| `root` не пускает на tty1 live-образа | Вход root в live-образе настроен через autologin или serial (`s0`). Для установки XFCE используйте команду с `init=/bin/bash` из [install-vm.md](install-vm.md). |
| `VM error: Could not open '/dev/vdb'` | Проверьте, что в QEMU подключены два диска: `base.qcow2` (`vda`) и `target.qcow2` (`vdb`). |

## Нехватка места и пакеты

| Симптом | Причина и решение |
|---|---|
| `T430_DESKTOP_INSTALL_OK` не появляется, `emerge failed` | Не хватает места или конфликт USE. Очистите `/var/cache/binhost/gentoo/*` и `/var/tmp/portage/*`. Нужно 4–5 GiB свободного места на корне. Увеличьте `target.qcow2` (`qemu-img resize`) до 15–20 GiB до установки. |
| В текущей VM свободно ~1,7 GiB | Полная установка XFCE и 26 исходных пакетов не помещается. Требуется больше места или переустановка с большим диском. |
| USE-конфликты | Проверьте `emerge -puDN @world`. Файл `package.use/T430_xfce` уже согласует `libpulse`/`pulseaudio-daemon`, `gcr`, `wpa_supplicant` и XFCE. Не включайте PipeWire одновременно с PulseAudio. |
| `nvidia-drivers-390.157` не собирается | Проверьте, что `assets/T430/NVIDIA-Linux-x86_64-390.157.run` лежит в `/var/cache/distfiles/` и в `/root/T430-payload/assets/`. Файл не хранится в Git. |
| `btrfs: command not found` | Установите `sys-fs/btrfs-progs` в live-системе перед запуском `install_from_profile_T430.pl --fs=btrfs`. |
| `mkfs.vfat: command not found` | Установите `sys-fs/dosfstools` в live-системе. |
| `thinkfan` падает в QEMU | В QEMU нет hwmon `thinkpad`. Это нормально; на реальном T430 датчик есть. |
| `emerge: there are no ebuilds to satisfy "=sys-kernel/gentoo-sources-6.1.196"` | В дереве Portage ebuild может иметь ревизию `gentoo-sources-6.1.196-r1`. Используйте атом `~sys-kernel/gentoo-sources-6.1.196` (он разрешает `-rN` той же upstream-версии 6.1.196). Проверьте `ls /var/db/repos/gentoo/sys-kernel/gentoo-sources/`. |

## Загрузка и GRUB

| Симптом | Причина и решение |
|---|---|
| `this is not a ThinkPad T430` | Запускать `install_from_profile_T430.pl` на другой машине нельзя. Для QEMU используйте `--allow-vm`, для другого ПК — [install-other-pc.md](install-other-pc.md). |
| `grub-install UEFI failed` | Проверьте, что система загружена в UEFI (`[ -d /sys/firmware/efi ]`), а ESP смонтирован в `/efi`. Убедитесь, что установлен `GRUB_PLATFORMS="efi-64"`. |
| Нет `intel-uc.img` | Проверьте USE `initramfs` у `sys-firmware/intel-microcode`, лицензию `intel-ucode`, затем выполните `grub-mkconfig -o /boot/grub/grub.cfg` и посмотрите `/tmp/t430-grub.log`. |
| Нет новой записи ядра в GRUB | Проверьте `ls -lh /boot/vmlinuz-*` и `grub-mkconfig -o /boot/grub/grub.cfg`. Убедитесь, что `/boot` не отдельный незамонтированный раздел (в T430-схеме `/boot` входит в корень). |
| Не загружается после установки | Загрузитесь с live-USB, смонтируйте корень и `/efi`, проверьте `chroot /mnt/gentoo grub-mkconfig -o /boot/grub/grub.cfg` и наличие записи UEFI в firmware. |

## Сеть, USB, звук, питание

| Симптом | Причина и решение |
|---|---|
| Нет сети | `rc-service NetworkManager status`, `nmcli device status`. `dhcpcd` в default не нужен. Для Wi-Fi: `iw dev`, `rfkill list`, firmware в `/lib/firmware`, `nmcli device wifi list`. |
| Нет USB-монтирования | Проверьте `rc-service dbus status`, `rc-service elogind status`, `pgrep -a polkitd` (в новом Gentoo `polkitd` без OpenRC-скрипта и запускается через D-Bus), `groups user` (должны быть `plugdev`, `usb`). Убедитесь, что Thunar собран с USE `udisks`, а `gvfs` — с `udisks`,`udev`. |
| Нет звука | `pavucontrol`, `alsamixer`, значок `xfce4-pulseaudio-plugin`, `pactl info`. Проверьте, что не установлены одновременно PipeWire и PulseAudio. |
| Нет виджета раскладки | Проверьте, что установлен `xfce-extra/xfce4-xkb-plugin`, а в `xfce4-panel.xml` есть плагин `xkb`; перезапустите `xfce4-panel` или войдите заново. |
| Нет значков сети или Bluetooth | Значки `nm-applet` и `blueman-applet` находятся в плагине `systray`. Проверьте `rc-service NetworkManager status`, `rc-service bluetooth status`, `pgrep -a nm-applet`, `pgrep -a blueman-applet`. |
| Bluetooth не включается | Проверьте `rfkill list`, `rc-service bluetooth status`, `bluetoothctl show`; прошивка BCM20702 встроена в ядро T430. Пользователь должен быть в группе `bluetooth` (или иметь права через polkit). |
| Нет панели с виджетами | Скрипт пишет `/home/user/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml`. Убедитесь, что assets скопированы в `/root/assets/T430` или `/root/T430-payload/assets`, и перезапустите `install_desktop_T430.sh` или войдите заново. |
| Обои не применились | Проверьте `/usr/share/backgrounds/T430/vim-cheatsheet.png`, `/usr/local/bin/T430-set-wallpaper` и `/etc/xdg/autostart/T430-wallpaper.desktop`. Запустите вручную: `/usr/local/bin/T430-set-wallpaper` (или `T430-set-wallpaper ru` для русских обоев). |
| Не уходит в сон при закрытии крышки | Проверьте `xfce4-power-manager-settings`, `cat /etc/elogind/sleep.conf` (`SuspendMode=deep`), `grep mem_sleep_default /etc/default/grub`. |
| Hibernate не работает | Так задумано: swap только в ОЗУ (zram). Hibernate/resume удалены. |

## Рабочий стол и права

| Симптом | Причина и решение |
|---|---|
| Нет X | `Xorg -logfile /var/log/Xorg.0.log`, проверьте группы `video`,`input`, файлы `/etc/X11/xorg.conf.d/20-keyboard-T430.conf` и `20-video-T430.conf`, `modesetting`. |
| `sudo` не работает | Проверьте `groups user` (должна быть `wheel`) и `/etc/sudoers.d/10-wheel` (`%wheel ALL=(ALL:ALL) ALL`, права 0440). |
| CapsLock LED | В настройках XFCE/ядре проверьте раскладку `us,de,ru` и `grp:rctrl_rshift_toggle`. В проверенной VM LED вёл себя правильно (выкл — 0, вкл — 1). |
| SSH не на порту 44 | Проверьте `sshd -T | grep -i '^port'`, `/etc/ssh/sshd_config.d/10-T430.conf`, `rc-service sshd status`, `ss -ltn | grep ':44 '`. Файл подключается строкой `Include /etc/ssh/sshd_config.d/*.conf` в `/etc/ssh/sshd_config`. |
| Firewall блокирует приложение | UFW по умолчанию разрешает все исходящие соединения (браузер, почта, торренты, мессенджеры, Zoom) и запрещает входящие, кроме SSH `44/tcp`. Проверьте `sudo ufw status verbose`. |
| Пользователь `user` не нужен | Это временное имя. Смените пароль и при желании создайте своего пользователя, добавив его в группы `wheel audio video cdrom usb input plugdev bluetooth`. |

## zram и swap

| Симптом | Причина и решение |
|---|---|
| Нет `/dev/zram0` | `modprobe zram`, `rc-service zram-init status`, `dmesg \| grep -i zram`, `cat /etc/conf.d/zram-init`. Убедитесь, что `zram-init` в boot. |
| Остался `/swapfile` или swap-раздел | `swapon --show`; удалите старую запись fstab и выполните `swapoff /swapfile && rm /swapfile`, затем перезагрузите систему. |
| После обновления конфигов появились `.cfg` файлы | Выполните `dispatch-conf`. |

## Логи

- `/tmp/t430-grub.log` — вывод `grub-mkconfig`.
- `/root/project/apply_T430.log` — применение T430 в live-VM.
- `/root/project/real-install.log` — chroot-установка демо-системы.
- `/root/project/install.log` — первый этап демо-установки.
- `dmesg`, `/var/log/messages`, `/var/log/rc.log` — системные ошибки.
