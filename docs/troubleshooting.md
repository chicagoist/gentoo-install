# Ошибки и решения / Errors and solutions

[Русский](#ошибки-и-решения) | [English](#errors-and-solutions)

## Ошибки и решения

### VM и QEMU

| Симптом | Причина и решение |
|---|---|
| `Could not access KVM kernel module` | Нет прав на `/dev/kvm`. Добавьте пользователя в группу `kvm` или проверьте, что KVM включён в BIOS. |
| QEMU не стартует, нет файла ядра | В `run-interactive.sh`, `run-interactive_T430.sh`, `run-demo.sh` указано `/boot/vmlinuz-6.1.0-16-amd64` и `/boot/initrd.img-6.1.0-16-amd64`. Поправьте пути под ваше ядро. |
| В окне нет вопросов, пустой экран | Подождите 10–20 секунд: идёт подготовка сети и сбор фактов. Смотрите `vm-demo/vm/interactive-qemu.log`. |
| Нет сети в live-VM | Проверьте в команде QEMU `-netdev user,id=n0 -device virtio-net-pci,netdev=n0`; DNS `10.0.2.3`; интернет хоста должен работать. Остановите `dhcpcd` (он перезаписывает `resolv.conf`), затем выполните `printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf` и `ping -c1 distfiles.gentoo.org`. |
| `emerge-webrsync` или `emerge` не может скачать | Проверьте интернет, время и DNS. Остановите `dhcpcd`: `rc-service dhcpcd stop`, затем повторите `printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf`. |
| `No space left on device` в live-системе при `emerge-webrsync` | Live-образу нужно не меньше 8 GiB. Пересоберите его скриптом `prepare-interactive_T430.sh` или `prepare-interactive.sh` (они создают образ 8 GiB). |
| Пароль не виден при вводе | Так и должно быть: ввод пароля скрыт. Введите его два раза одинаково. |
| `PORTAGE_BINHOST ... Unset` в `emerge --info` | Нормально при использовании `binrepos.conf`. Ориентируйтесь на секцию `Binary Repositories:` и метку `[binary]` в `emerge -pv`. |
| `emerge --info` пусто после `sed` | После `Binary Repositories:` Portage печатает пустую строку. Используйте `emerge --info \| grep -A9 'Binary Repositories:'`. |
| Не хватает места на хосте | Удалите старые архивы и временные файлы. `prepare-interactive.sh` создаёт временный `base.raw` и удаляет его сам. |
| Вопрос про Desktop environment | Для консольной базы выберите `console`. XFCE добавляется позже скриптом `install_xfce_vm_T430.sh`. |
| `root` не пускает на tty1 live-образа | Вход root в live-образе настроен через autologin или serial (`s0`). Для установки XFCE используйте команду с `init=/bin/bash` из [install-vm.md](install-vm.md). |
| `VM error: Could not open '/dev/vdb'` | Проверьте, что в QEMU подключены два диска: `base.qcow2` (`vda`) и `target.qcow2` (`vdb`). |
| В логе QEMU предупреждения ACPI и `floppy` | Это артефакты QEMU и OVMF, не ошибки установленной системы. На реальном T430 их нет. |

## Нехватка места и пакеты

| Симптом | Причина и решение |
|---|---|
| `T430_DESKTOP_INSTALL_OK` не появляется, `emerge failed` | Не хватает места или конфликт USE. Очистите `/var/cache/binhost/gentoo/*` и `/var/tmp/portage/*`. Нужно 4–5 GiB свободного места на корне. Увеличьте `target.qcow2` (`qemu-img resize`) до 15–20 GiB до установки. |
| В текущей VM свободно ~1,7 GiB | Полная установка XFCE и 26 исходных пакетов не помещается. Требуется больше места или переустановка с большим диском. |
| USE-конфликты | Проверьте `emerge -puDN @world`. Файл `package.use/T430_xfce` уже согласует `libpulse`/`pulseaudio-daemon`, `gcr`, `wpa_supplicant` и XFCE. Не включайте PipeWire одновременно с PulseAudio. |
| `nvidia-drivers-390.157` не собирается | Проверьте, что `assets/T430/NVIDIA-Linux-x86_64-390.157.run` лежит в `/var/cache/distfiles/` и в `/root/T430-payload/assets/`. Файл не хранится в Git. |
| `btrfs: command not found` | Установите `sys-fs/btrfs-progs` в live-системе перед запуском `install_from_profile_T430.pl --fs=btrfs` (сначала `emerge-webrsync`, если дерева Portage нет). |
| `mkfs.vfat: command not found` | Установите `sys-fs/dosfstools` в live-системе. |
| `All ebuilds that could satisfy "sys-kernel/linux-firmware" have been masked ... linux-fw-redistributable license(s)` | Примите лицензию: `echo 'sys-kernel/linux-firmware linux-fw-redistributable' >> /etc/portage/package.license/T430_linux_firmware`. В установщике этот файл создаёт `configure_T430_chroot.sh`, а `install_desktop_T430.sh` пишет лицензию в `T430_intel_microcode`. |
| `thinkfan` падает в QEMU | В QEMU нет hwmon `thinkpad`. Это нормально; на реальном T430 датчик есть. |
| `emerge: there are no ebuilds to satisfy "=sys-kernel/gentoo-sources-6.1.196"` | В дереве Portage ebuild может иметь ревизию `gentoo-sources-6.1.196-r1`. Используйте атом `~sys-kernel/gentoo-sources-6.1.196` (он разрешает `-rN` той же upstream-версии 6.1.196). Проверьте `ls /var/db/repos/gentoo/sys-kernel/gentoo-sources/`. |
| `emerge: there are no ebuilds to satisfy "<пакет>"` (пакет не найден, например gdb) | Пакет переехал в другую категорию в текущем дереве Portage. Актуальные атомы: gdb — `dev-debug/gdb`, strace — `dev-debug/strace`, cmake — `dev-build/cmake`, lsof — `sys-process/lsof`. Свежие скрипты перед `emerge` сами проверяют атомы (`check_atoms`) и пишут правильный атом в ошибке. Проверить все файлы: `perl tools/gentoo-install-skills/scripts/check-package-atoms.pl --online README.md docs/*.md vm-demo/scripts/*.sh`. |
| В live-образе старая копия скрипта (например, нет лицензии `linux-firmware`) | Пересоберите образ: `vm-demo/scripts/prepare-interactive_T430.sh`. Установщик теперь сам создаёт `package.license/T430_linux_firmware` перед установкой helpers. |
| `dracut[E]: i18n_vars not set!` при сборке initramfs | Это предупреждение модуля `10i18n`; образ всё равно собирается. Скрипты пишут `/etc/dracut.conf.d/10-T430-i18n.conf` со строками `i18n_vars="/etc/conf.d/keymaps:keymap,windowkeys,extended_keymaps /etc/conf.d/consolefont:consolefont,consoletranslation"`. Если файла нет, создайте его и повторите `dracut --force /boot/initramfs-$(uname -r).img $(uname -r)`. |
| `llvm-runtimes/libclc-23` конфликтует с `=llvm-runtimes/libclc-22*`, нужным `dev-util/mesa_clc` | Portage сам выбирает совместимый `libclc-22` (в проверенной установке встал `libclc-22.1.8`). Ничего вручную менять не нужно. Если конфликт остался: `emerge -uDN @world` после `emerge --sync`/`emerge-webrsync`. |
| `wpa_supplicant`: `TKIP support disabled` | Так задумано: TKIP устарел и небезопасен, сети TKIP не видны. Если нужен старый роутер, добавьте `net-wireless/wpa_supplicant tkip` в `/etc/portage/package.use/T430_xfce` и пересоберите пакет. |
| Нет `/var/log/messages`, нет службы журнала | Установите `app-admin/sysklogd` (скрипт `install_desktop_T430.sh` теперь ставит его и включает в `default`). Проверка: `rc-service sysklogd status`, `ls -l /var/log/messages`. |
| Ядро 6.1 устарело (upstream EOL), но обновлять его нельзя | T430 закреплён на `6.1.196` ради NVIDIA 390.157. Версию не обновляйте; маску `/etc/portage/package.mask/T430_kernel_6_1_pin.conf` не удаляйте. Это осознанное решение для T430. |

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
| Ввожу пароль в LightDM, а снова появляется экран входа | Проверьте `/var/log/lightdm/lightdm.log`: если там `Running command lightdm-session ...`, в `/etc/lightdm/lightdm.conf` нет строки `session-wrapper=/etc/lightdm/Xsession` (в Gentoo нет `lightdm-session`). Добавьте её в секцию `[Seat:*]` и перезапустите `display-manager`. |
| XFCE запустился, но `xfce4-settings` пишет «Не удалось присоединиться к серверу настроек», в `~/.xsession-errors` — `unable to connect to D-Bus ... set your DBUS_SESSION_BUS_ADDRESS` | `sys-apps/dbus` собран без USE `X`: нет `/etc/X11/xinit/xinitrc.d/80-dbus` и автозапуска сессионной шины. Добавьте `sys-apps/dbus X` в `/etc/portage/package.use/T430_xfce`, выполните `emerge --oneshot sys-apps/dbus`, проверьте наличие `80-dbus` и перезапустите `display-manager`. |
| CapsLock LED | В настройках XFCE/ядре проверьте раскладку `us,de,ru` и `grp:rctrl_rshift_toggle`. В проверенной VM LED вёл себя правильно (выкл — 0, вкл — 1). |
| SSH не на порту 44 | Проверьте `sshd -T | grep -i '^port'`, `/etc/ssh/sshd_config.d/10-T430.conf`, `rc-service sshd status`, `ss -ltn | grep ':44 '`. Файл подключается строкой `Include /etc/ssh/sshd_config.d/*.conf` в `/etc/ssh/sshd_config`. |
| Firewall блокирует приложение | UFW по умолчанию разрешает все исходящие соединения (браузер, почта, торренты, мессенджеры, Zoom) и запрещает входящие, кроме SSH `44/tcp`. Проверьте `sudo ufw status verbose`. |
| Пользователь `user` не нужен | Это временное имя. Смените пароль и при желании создайте своего пользователя, добавив его в группы `wheel audio video cdrom usb input plugdev bluetooth`. |

## Обслуживание и безопасность

| Симптом / задача | Причина и решение |
|---|---|
| После `emerge`/`emerge-webrsync` пишется `news items need reading` | Прочитайте новости Portage: `eselect news read` (или `eselect news count`). Это не ошибка; новости могут содержать важные действия. |
| После обновления пакетов есть `.cfg` файлы (`._cfg0001_...`) | Выполните `dispatch-conf` и просмотрите изменения конфигов (`u` — обновить, `z` — оставить своё). |
| Мало места в `/var/cache` и `/var/tmp` | Установите `app-portage/gentoolkit` (ставится скриптом) и чистите: `eclean-dist --deep` (удаляет старые архивы исходников и бинарные пакеты; `--deep` может удалить нужное для отката — проверьте `eclean-dist --help`). Кеш binhost чистится отдельно. |
| Вход по SSH без пароля | Создайте ключ на клиенте: `ssh-keygen -t ed25519`, затем `ssh-copy-id -p 44 user@<IP-T430>`. Каталог `/home/user/.ssh` (`0700`) и `authorized_keys` (`0600`) создаёт скрипт. Проверка: `ssh -p 44 user@<IP-T430>`. |
| Нужны снимки btrfs | Подраздел `@snapshots` смонтирован в `/.snapshots`. Пример: `btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`; список: `btrfs subvolume list /`. Автоматизацию можно сделать через Snapper или Timeshift. |
| LightDM не запускает X на реальном T430 с NVIDIA | В `/etc/lightdm/lightdm.conf` должно быть `logind-check-graphical=false` (так пишет скрипт). Если стоит `true`, замените на `false` и перезапустите `display-manager`. |
| Bluetooth-наушники не работают с PulseAudio | Звук по умолчанию — PulseAudio без PipeWire. Если наушники работают только с PipeWire, замените стек вручную: `pipewire`, `wireplumber`, `pipewire-pulse` вместо `pulseaudio-daemon`. |

## zram и swap

| Симптом | Причина и решение |
|---|---|
| Нет `/dev/zram0` | `modprobe zram`, `rc-service zram-init status`, `dmesg \| grep -i zram`, `cat /etc/conf.d/zram-init`. Убедитесь, что `zram-init` в default. |
| Остался `/swapfile` или swap-раздел | `swapon --show`; удалите старую запись fstab и выполните `swapoff /swapfile && rm /swapfile`, затем перезагрузите систему. |
| После обновления конфигов появились `.cfg` файлы | Выполните `dispatch-conf`. |

## Логи

- `/tmp/t430-grub.log` — вывод `grub-mkconfig`.
- `/root/project/apply_T430.log` — применение T430 в live-VM.
- `/root/project/real-install.log` — chroot-установка демо-системы.
- `/root/project/install.log` — первый этап демо-установки.
- `dmesg`, `/var/log/messages`, `/var/log/rc.log` — системные ошибки.

---

## Errors and solutions

### VM and QEMU

| Symptom | Cause and solution |
|---|---|
| `Could not access KVM kernel module` | No permission for `/dev/kvm`. Add the user to group `kvm` or check that KVM is enabled in BIOS. |
| QEMU does not start, kernel file missing | `run-interactive.sh`, `run-interactive_T430.sh`, `run-demo.sh` use `/boot/vmlinuz-6.1.0-16-amd64` and `/boot/initrd.img-6.1.0-16-amd64`. Change the paths for your kernel. |
| No questions in the window, blank screen | Wait 10–20 seconds: network setup and fact collection are running. Check `vm-demo/vm/interactive-qemu.log`. |
| No network in the live VM | Check the QEMU command has `-netdev user,id=n0 -device virtio-net-pci,netdev=n0`; DNS `10.0.2.3`; host internet must work. Stop `dhcpcd` (it rewrites `resolv.conf`), then run `printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf` and `ping -c1 distfiles.gentoo.org`. |
| `emerge-webrsync` or `emerge` cannot download | Check host internet, time and DNS. Stop `dhcpcd`: `rc-service dhcpcd stop`, then repeat `printf 'nameserver 10.0.2.3\nnameserver 1.1.1.1\n' > /etc/resolv.conf`. |
| `No space left on device` in the live system during `emerge-webrsync` | The live image needs at least 8 GiB. Rebuild it with `prepare-interactive_T430.sh` or `prepare-interactive.sh` (they create an 8 GiB image). |
| Password is not shown while typing | This is normal: password input is hidden. Type it twice the same. |
| `PORTAGE_BINHOST ... Unset` in `emerge --info` | Normal with `binrepos.conf`. Look at the `Binary Repositories:` section and the `[binary]` mark in `emerge -pv`. |
| `emerge --info` shows nothing after `sed` | After `Binary Repositories:` Portage prints a blank line. Use `emerge --info \| grep -A9 'Binary Repositories:'`. |
| Not enough space on the host | Delete old archives and temporary files. `prepare-interactive.sh` creates a temporary `base.raw` and deletes it itself. |
| Question about Desktop environment | For a console base choose `console`. XFCE is added later by `install_xfce_vm_T430.sh`. |
| `root` is refused on tty1 of the live image | Root login in the live image is set via autologin or serial (`s0`). To install XFCE use the command with `init=/bin/bash` from [install-vm.md](install-vm.md). |
| `VM error: Could not open '/dev/vdb'` | Check that QEMU has two disks: `base.qcow2` (`vda`) and `target.qcow2` (`vdb`). |
| QEMU log has ACPI and `floppy` warnings | These are QEMU and OVMF artifacts, not errors of the installed system. A real T430 does not show them. |

### Disk space and packages

| Symptom | Cause and solution |
|---|---|
| `T430_DESKTOP_INSTALL_OK` does not appear, `emerge failed` | Not enough space or USE conflict. Clean `/var/cache/binhost/gentoo/*` and `/var/tmp/portage/*`. You need 4–5 GiB free on the root. Resize `target.qcow2` (`qemu-img resize`) to 15–20 GiB before install. |
| Current VM has ~1.7 GiB free | The full XFCE install and 26 source packages do not fit. You need more space or a reinstall with a larger disk. |
| USE conflicts | Check `emerge -puDN @world`. `package.use/T430_xfce` already resolves `libpulse`/`pulseaudio-daemon`, `gcr`, `wpa_supplicant` and XFCE. Do not enable PipeWire together with PulseAudio. |
| `nvidia-drivers-390.157` does not build | Check that `assets/T430/NVIDIA-Linux-x86_64-390.157.run` is in `/var/cache/distfiles/` and in `/root/T430-payload/assets/`. The file is not stored in Git. |
| `btrfs: command not found` | Install `sys-fs/btrfs-progs` in the live system before `install_from_profile_T430.pl --fs=btrfs` (run `emerge-webrsync` first if there is no Portage tree). |
| `mkfs.vfat: command not found` | Install `sys-fs/dosfstools` in the live system. |
| `All ebuilds that could satisfy "sys-kernel/linux-firmware" have been masked ... linux-fw-redistributable license(s)` | Accept the license: `echo 'sys-kernel/linux-firmware linux-fw-redistributable' >> /etc/portage/package.license/T430_linux_firmware`. The installer creates this file in `configure_T430_chroot.sh`, and `install_desktop_T430.sh` writes the license to `T430_intel_microcode`. |
| `thinkfan` fails in QEMU | QEMU has no `thinkpad` hwmon. This is normal; a real T430 has the sensor. |
| `emerge: there are no ebuilds to satisfy "=sys-kernel/gentoo-sources-6.1.196"` | The Portage tree ebuild may have revision `gentoo-sources-6.1.196-r1`. Use the atom `~sys-kernel/gentoo-sources-6.1.196` (it allows `-rN` of the same upstream version 6.1.196). Check `ls /var/db/repos/gentoo/sys-kernel/gentoo-sources/`. |
| `emerge: there are no ebuilds to satisfy "<package>"` (package not found, for example gdb) | The package moved to a new category in the current Portage tree. Current atoms: gdb — `dev-debug/gdb`, strace — `dev-debug/strace`, cmake — `dev-build/cmake`, lsof — `sys-process/lsof`. Current scripts check atoms before `emerge` (`check_atoms`) and print the correct atom in the error. Check all files: `perl tools/gentoo-install-skills/scripts/check-package-atoms.pl --online README.md docs/*.md vm-demo/scripts/*.sh`. |
| The live image has a stale copy of a script (for example no `linux-firmware` license) | Rebuild the image: `vm-demo/scripts/prepare-interactive_T430.sh`. The installer now writes `package.license/T430_linux_firmware` itself before installing helpers. |
| `dracut[E]: i18n_vars not set!` during initramfs build | This is a warning from the `10i18n` module; the image is still built. The scripts write `/etc/dracut.conf.d/10-T430-i18n.conf` with `i18n_vars="/etc/conf.d/keymaps:keymap,windowkeys,extended_keymaps /etc/conf.d/consolefont:consolefont,consoletranslation"`. If the file is missing, create it and run `dracut --force /boot/initramfs-$(uname -r).img $(uname -r)` again. |
| `llvm-runtimes/libclc-23` conflicts with `=llvm-runtimes/libclc-22*` needed by `dev-util/mesa_clc` | Portage itself selects a compatible `libclc-22` (the tested install got `libclc-22.1.8`). No manual change is needed. If the conflict remains, run `emerge -uDN @world` after `emerge --sync`/`emerge-webrsync`. |
| `wpa_supplicant`: `TKIP support disabled` | This is intentional: TKIP is old and insecure, TKIP networks are hidden. If you need an old router, add `net-wireless/wpa_supplicant tkip` to `/etc/portage/package.use/T430_xfce` and rebuild the package. |
| No `/var/log/messages`, no logging service | Install `app-admin/sysklogd` (`install_desktop_T430.sh` now installs it and enables it in `default`). Check: `rc-service sysklogd status`, `ls -l /var/log/messages`. |
| Kernel 6.1 is old (upstream EOL), but it must not be updated | T430 is pinned to `6.1.196` for NVIDIA 390.157. Do not update the version; do not delete the mask `/etc/portage/package.mask/T430_kernel_6_1_pin.conf`. This is intentional for T430. |

### Boot and GRUB

| Symptom | Cause and solution |
|---|---|
| `this is not a ThinkPad T430` | Do not run `install_from_profile_T430.pl` on another machine. For QEMU use `--allow-vm`; for another PC — [install-other-pc.md](install-other-pc.md). |
| `grub-install UEFI failed` | Check that the system booted in UEFI (`[ -d /sys/firmware/efi ]`) and that the ESP is mounted in `/efi`. Make sure `GRUB_PLATFORMS="efi-64"` is installed. |
| No `intel-uc.img` | Check USE `initramfs` on `sys-firmware/intel-microcode`, license `intel-ucode`, then run `grub-mkconfig -o /boot/grub/grub.cfg` and look at `/tmp/t430-grub.log`. |
| No new kernel entry in GRUB | Check `ls -lh /boot/vmlinuz-*` and run `grub-mkconfig -o /boot/grub/grub.cfg`. Make sure `/boot` is not a separate unmounted partition (in the T430 layout `/boot` is inside the root). |
| System does not boot after install | Boot from a live USB, mount root and `/efi`, check `chroot /mnt/gentoo grub-mkconfig -o /boot/grub/grub.cfg` and the UEFI entry in firmware. |

### Network, USB, sound, power

| Symptom | Cause and solution |
|---|---|
| No network | `rc-service NetworkManager status`, `nmcli device status`. `dhcpcd` is not needed in default. For Wi-Fi: `iw dev`, `rfkill list`, firmware in `/lib/firmware`, `nmcli device wifi list`. |
| No USB mounting | Check `rc-service dbus status`, `rc-service elogind status`, `pgrep -a polkitd` (new Gentoo has no OpenRC script for `polkitd`; it starts via D-Bus), `groups user` (must have `plugdev`, `usb`). Make sure Thunar is built with USE `udisks` and `gvfs` with `udisks`,`udev`. |
| No sound | `pavucontrol`, `alsamixer`, `xfce4-pulseaudio-plugin` icon, `pactl info`. Check that PipeWire and PulseAudio are not installed together. |
| No layout widget | Check that `xfce-extra/xfce4-xkb-plugin` is installed and `xfce4-panel.xml` has the `xkb` plugin; restart `xfce4-panel` or log in again. |
| No network or Bluetooth icons | The `nm-applet` and `blueman-applet` icons are in the `systray` plugin. Check `rc-service NetworkManager status`, `rc-service bluetooth status`, `pgrep -a nm-applet`, `pgrep -a blueman-applet`. |
| Bluetooth does not turn on | Check `rfkill list`, `rc-service bluetooth status`, `bluetoothctl show`; BCM20702 firmware is built into the T430 kernel. The user must be in group `bluetooth` (or have polkit permission). |
| No panel with widgets | The script writes `/home/user/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml`. Make sure the assets are copied to `/root/assets/T430` or `/root/T430-payload/assets`, and restart `install_desktop_T430.sh` or log in again. |
| Wallpaper did not apply | Check `/usr/share/backgrounds/T430/vim-cheatsheet.png`, `/usr/local/bin/T430-set-wallpaper` and `/etc/xdg/autostart/T430-wallpaper.desktop`. Run manually: `/usr/local/bin/T430-set-wallpaper` (or `T430-set-wallpaper ru` for the Russian wallpaper). |
| Laptop does not sleep on lid close | Check `xfce4-power-manager-settings`, `cat /etc/elogind/sleep.conf` (`SuspendMode=deep`), `grep mem_sleep_default /etc/default/grub`. |
| Hibernate does not work | By design: swap in RAM only (zram). Hibernate/resume was removed. |

### Desktop and permissions

| Symptom | Cause and solution |
|---|---|
| No X | `Xorg -logfile /var/log/Xorg.0.log`, check groups `video`,`input`, files `/etc/X11/xorg.conf.d/20-keyboard-T430.conf` and `20-video-T430.conf`, `modesetting`. |
| `sudo` does not work | Check `groups user` (must have `wheel`) and `/etc/sudoers.d/10-wheel` (`%wheel ALL=(ALL:ALL) ALL`, mode 0440). |
| I enter the password in LightDM and the login screen appears again | Check `/var/log/lightdm/lightdm.log`: if it says `Running command lightdm-session ...`, `/etc/lightdm/lightdm.conf` has no `session-wrapper=/etc/lightdm/Xsession` line (Gentoo has no `lightdm-session`). Add it to the `[Seat:*]` section and restart `display-manager`. |
| XFCE starts, but `xfce4-settings` says "Unable to contact settings server", `~/.xsession-errors` has `unable to connect to D-Bus ... set your DBUS_SESSION_BUS_ADDRESS` | `sys-apps/dbus` is built without USE `X`: there is no `/etc/X11/xinit/xinitrc.d/80-dbus` and no session bus autolaunch. Add `sys-apps/dbus X` to `/etc/portage/package.use/T430_xfce`, run `emerge --oneshot sys-apps/dbus`, check that `80-dbus` exists, then restart `display-manager`. |
| CapsLock LED | In XFCE/kernel settings check layout `us,de,ru` and `grp:rctrl_rshift_toggle`. In the tested VM the LED worked correctly (off — 0, on — 1). |
| SSH is not on port 44 | Check `sshd -T | grep -i '^port'`, `/etc/ssh/sshd_config.d/10-T430.conf`, `rc-service sshd status`, `ss -ltn | grep ':44 '`. The file is included by `Include /etc/ssh/sshd_config.d/*.conf` in `/etc/ssh/sshd_config`. |
| Firewall blocks an app | UFW allows all outgoing connections by default (browser, mail, torrents, messengers, Zoom) and blocks incoming except SSH `44/tcp`. Check `sudo ufw status verbose`. |
| User `user` is not needed | It is a temporary name. Change the password and create your own user if you want, adding it to groups `wheel audio video cdrom usb input plugdev bluetooth`. |

### Maintenance and security

| Symptom / task | Cause and solution |
|---|---|
| After `emerge`/`emerge-webrsync` it says `news items need reading` | Read the Portage news: `eselect news read` (or `eselect news count`). This is not an error; news may contain important actions. |
| After package updates there are `.cfg` files (`._cfg0001_...`) | Run `dispatch-conf` and review config changes (`u` — update, `z` — keep yours). |
| Low space in `/var/cache` and `/var/tmp` | Install `app-portage/gentoolkit` (installed by the script) and clean: `eclean-dist --deep` (removes old source archives and binary packages; `--deep` may remove packages needed for rollback — read `eclean-dist --help`). The binhost cache is cleaned separately. |
| SSH login without a password | Create a key on the client: `ssh-keygen -t ed25519`, then `ssh-copy-id -p 44 user@<T430-IP>`. The script creates `/home/user/.ssh` (`0700`) and `authorized_keys` (`0600`). Check: `ssh -p 44 user@<T430-IP>`. |
| Need btrfs snapshots | Subvolume `@snapshots` is mounted at `/.snapshots`. Example: `btrfs subvolume snapshot -r / /.snapshots/$(date +%F)`; list: `btrfs subvolume list /`. You can automate this with Snapper or Timeshift. |
| LightDM does not start X on a real T430 with NVIDIA | `/etc/lightdm/lightdm.conf` must have `logind-check-graphical=false` (the script writes this). If it is `true`, change it to `false` and restart `display-manager`. |
| Bluetooth headphones do not work with PulseAudio | Default sound is PulseAudio without PipeWire. If the headphones work only with PipeWire, replace the stack manually: `pipewire`, `wireplumber`, `pipewire-pulse` instead of `pulseaudio-daemon`. |

### zram and swap

| Symptom | Cause and solution |
|---|---|
| No `/dev/zram0` | `modprobe zram`, `rc-service zram-init status`, `dmesg \| grep -i zram`, `cat /etc/conf.d/zram-init`. Make sure `zram-init` is in default. |
| `/swapfile` or a swap partition remains | `swapon --show`; delete the old fstab entry and run `swapoff /swapfile && rm /swapfile`, then reboot. |
| `.cfg` files appear after config updates | Run `dispatch-conf`. |

### Logs

- `/tmp/t430-grub.log` — `grub-mkconfig` output.
- `/root/project/apply_T430.log` — T430 apply in the live VM.
- `/root/project/real-install.log` — chroot install of the demo system.
- `/root/project/install.log` — first stage of the demo install.
- `dmesg`, `/var/log/messages`, `/var/log/rc.log` — system errors.

