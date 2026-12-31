# Swap в ОЗУ через zram / Swap in RAM via zram

[Русский](#swap-в-озу-через-zram) | [English](#swap-in-ram-via-zram)

## Swap в ОЗУ через zram

Swap создаётся на лету при загрузке в оперативной памяти. Дискового swapfile
и swap-раздела нет. Это ускоряет работу на SSD и не занимает место на диске.
Минус: hibernate невозможен, потому что для него нужен дисковый swap.
Suspend-to-RAM (`deep`) работает.

## Установка и включение

Пакет: `sys-block/zram-init`.

Файл `/etc/conf.d/zram-init`:

```sh
# T430: swap in RAM via zram (created at boot, no disk swapfile/partition).
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
# 50% of RAM, clamped to 1024..8192 MB.
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
```

Служба `zram-init` добавлена в runlevel `default` (так советует postinst
пакета `sys-block/zram-init`). Служба `swap` из runlevel
удалена, `/swapfile` удалён, запись swap из `/etc/fstab` удалена.

Скрипт `install_desktop_T430.sh` записывает этот файл и включает службу.
В ручной установке на другой компьютер выполните те же шаги:

```sh
emerge --ask sys-block/zram-init
# создайте /etc/conf.d/zram-init (текст выше)
rc-update add zram-init default
```

## Размер

Размер = 50% от `MemTotal`, но не меньше 1024 MiB и не больше 8192 MiB.

| RAM | zram swap |
|---|---|
| 2 GiB | 1024 MiB |
| 3 GiB | 1536 MiB |
| 4 GiB | 2048 MiB |
| 16 GiB | 8192 MiB |

## Проверка

```sh
swapon --show
zramctl
cat /proc/swaps
free -m
```

Ожидается:

- `swapon --show` показывает только `/dev/zram0` с приоритетом `100`;
- `zramctl` показывает `zram0`, размер, алгоритм `zstd`;
- в `/proc/swaps` нет `/swapfile` и нет раздела `/dev/sdaX`;
- `free -m` показывает Swap в размере 50% RAM (в пределах 1024–8192 MiB).

Пример вывода `swapon --show`:

```text
NAME       TYPE      SIZE USED PRIO
/dev/zram0 partition 1.5G   0B  100
```

## Hibernate и suspend

- Hibernate/resume удалены: `/etc/dracut.conf.d/10-resume.conf` удалён,
  `resume=UUID=...` из GRUB не используется.
- Suspend-to-RAM сохранён: в `/etc/elogind/sleep.conf` задано
  `SuspendMode=deep`, в GRUB добавлен `mem_sleep_default=deep`.
- В `configure_T430_chroot.sh` пункт «suspend and hibernate configuration»
  остался в названии шага, но фактически настраивает только suspend.

## Если zram не поднялся

```sh
lsmod | grep zram
modprobe zram
rc-service zram-init status
rc-service zram-init start
dmesg | grep -i zram
cat /etc/conf.d/zram-init
```

Если модуль `zram` отсутствует, проверьте конфиг ядра:
`CONFIG_ZRAM=m`, `CONFIG_ZCRYPT`/`CONFIG_CRYPTO_ZSTD=m`, `CONFIG_ZSMALLOC=m`.
В ядре T430 6.1.196 эти параметры уже включены в `assets/T430/kernel.config`.

Временная проверка без перезагрузки:

```sh
modprobe zram
zramctl --find --size 1G --algorithm zstd
mkswap /dev/zram0
swapon -p 100 /dev/zram0
swapon --show
```

---

## Swap in RAM via zram

Swap is created on the fly at boot in RAM. There is no disk swapfile and no
swap partition. This speeds up work on SSD and takes no disk space.
The downside: hibernate is impossible because it needs disk swap.
Suspend-to-RAM (`deep`) works.

### Install and enable

Package: `sys-block/zram-init`.

File `/etc/conf.d/zram-init`:

```sh
# T430: swap in RAM via zram (created at boot, no disk swapfile/partition).
load_on_start=yes
unload_on_stop=no
num_devices=1
type0=swap
flag0=100
# 50% of RAM, clamped to 1024..8192 MB.
size0=$(awk '/^MemTotal:/ { m=int($2/1024/2); if (m>8192) m=8192; if (m<1024) m=1024; print m }' /proc/meminfo)
algo0=zstd
labl0=zram_swap
```

The `zram-init` service is in the `default` runlevel (the post-install
message of `sys-block/zram-init` advises this). The `swap` service was removed
from the runlevel, `/swapfile` was deleted and the swap entry in `/etc/fstab`
was removed.

`install_desktop_T430.sh` writes this file and enables the service.
For a manual install on another computer do the same steps:

```sh
emerge --ask sys-block/zram-init
# create /etc/conf.d/zram-init (text above)
rc-update add zram-init default
```

### Size

Size = 50% of `MemTotal`, but not less than 1024 MiB and not more than 8192 MiB.

| RAM | zram swap |
|---|---|
| 2 GiB | 1024 MiB |
| 3 GiB | 1536 MiB |
| 4 GiB | 2048 MiB |
| 16 GiB | 8192 MiB |

### Check

```sh
swapon --show
zramctl
cat /proc/swaps
free -m
```

Expected:

- `swapon --show` shows only `/dev/zram0` with priority `100`;
- `zramctl` shows `zram0`, size, algorithm `zstd`;
- `/proc/swaps` has no `/swapfile` and no `/dev/sdaX` partition;
- `free -m` shows Swap of 50% RAM (within 1024–8192 MiB).

Example `swapon --show` output:

```text
NAME       TYPE      SIZE USED PRIO
/dev/zram0 partition 1.5G   0B  100
```

### Hibernate and suspend

- Hibernate/resume was removed: `/etc/dracut.conf.d/10-resume.conf` was deleted,
  `resume=UUID=...` is not used in GRUB.
- Suspend-to-RAM is kept: `/etc/elogind/sleep.conf` sets
  `SuspendMode=deep`, and GRUB has `mem_sleep_default=deep`.
- In `configure_T430_chroot.sh` the step name still says
  "suspend and hibernate configuration", but it configures only suspend.

### If zram did not start

```sh
lsmod | grep zram
modprobe zram
rc-service zram-init status
rc-service zram-init start
dmesg | grep -i zram
cat /etc/conf.d/zram-init
```

If the `zram` module is missing, check the kernel config:
`CONFIG_ZRAM=m`, `CONFIG_ZCRYPT`/`CONFIG_CRYPTO_ZSTD=m`, `CONFIG_ZSMALLOC=m`.
In the T430 6.1.196 kernel these options are already set in
`assets/T430/kernel.config`.

Temporary check without reboot:

```sh
modprobe zram
zramctl --find --size 1G --algorithm zstd
mkswap /dev/zram0
swapon -p 100 /dev/zram0
swapon --show
```

