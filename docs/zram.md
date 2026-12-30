# Swap в ОЗУ через zram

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

Служба `zram-init` добавлена в runlevel `boot`. Служба `swap` из runlevel
удалена, `/swapfile` удалён, запись swap из `/etc/fstab` удалена.

Скрипт `install_desktop_T430.sh` записывает этот файл и включает службу.
В ручной установке на другой компьютер выполните те же шаги:

```sh
emerge --ask sys-block/zram-init
# создайте /etc/conf.d/zram-init (текст выше)
rc-update add zram-init boot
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
