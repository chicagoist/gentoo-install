# Карты разбивки диска

## 1. Текущая VM (ext4)

Текущий виртуальный диск: `vm-demo/vm/target-console-installed-2026-12-29.qcow2`
(7 GiB). Таблица MBR (`dos`), загрузка через BIOS GRUB, один раздел ext4.

```text
Диск /dev/vda (в live-VM /dev/vdb): 7 GiB, 14680064 сектора по 512 байт
Тип таблицы: dos (MBR)
Раздел 1: /dev/vda1, начало 2048, конец 14680063, 7G, тип 83 Linux
ext4, метка gentoo_root, UUID 05095ea3-bde2-4ffe-b7b6-dba7abe4244f
Точка монтирования: /
```

Отдельного ESP, `/boot` и swap-раздела нет. Fstab содержит только корень:

```text
UUID=05095ea3-bde2-4ffe-b7b6-dba7abe4244f  /  ext4  defaults,noatime  0 1
```

Swap создаётся при загрузке в `/dev/zram0` (zram-init, zstd, 50% RAM).
Swapfile `/swapfile` удалён.

Проверка:

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,UUID,MOUNTPOINTS
fdisk -l /dev/vda
cat /etc/fstab
swapon --show
zramctl
```

Ожидается: один раздел `gentoo_root` типа ext4, в `swapon --show` только
`/dev/zram0`, в `zramctl` устройство `zram0` с алгоритмом `zstd`.

## 2. Реальный T430: ext4 + UEFI GPT (по умолчанию)

```text
GPT:
  /dev/sda1  512 MiB  FAT32 ESP  (/efi), флаг ef00, метка ESP
  /dev/sda2  остаток  ext4       (/), метка T430-root
swap: zram в ОЗУ (раздела и swapfile нет)
```

`/etc/fstab`:

```text
UUID=<root>  /     ext4  defaults,noatime         0 1
UUID=<esp>   /efi  vfat  defaults,noatime         0 2
```

Загрузчик: GRUB UEFI (`GRUB_PLATFORMS="efi-64"`), `mem_sleep_default=deep`.
Hibernate не используется: swap только в RAM.

## 3. Реальный T430: специальный вариант btrfs

GPT, без separate `/boot` и без swap-раздела (swap — zram):

```text
  /dev/sda1  512 MiB  FAT32 ESP  (/efi)
  /dev/sda2  остаток  btrfs      (метка T430-root)
```

Подразделы btrfs на `/dev/sda2`:

| Подраздел | Точка монтирования | Назначение |
|---|---|---|
| `@` | `/` | корень, подраздел по умолчанию |
| `@home` | `/home` | домашние каталоги |
| `@snapshots` | `/.snapshots` | снимки для Snapper/Timeshift |
| `@var_log` | `/var/log` | журналы вне снимков корня |

Опции монтирования:
`noatime,compress=zstd:3,ssd,discard=async,space_cache=v2`
плюс `subvol=@` для корня.

Ожидаемый `fstab`:

```text
UUID=<btrfs>  /             btrfs  noatime,compress=zstd:3,ssd,discard=async,space_cache=v2,subvol=@          0 0
UUID=<btrfs>  /home         btrfs  noatime,compress=zstd:3,ssd,discard=async,space_cache=v2,subvol=@home      0 0
UUID=<btrfs>  /.snapshots   btrfs  noatime,compress=zstd:3,ssd,discard=async,space_cache=v2,subvol=@snapshots 0 0
UUID=<btrfs>  /var/log      btrfs  noatime,compress=zstd:3,ssd,discard=async,space_cache=v2,subvol=@var_log   0 0
UUID=<esp>    /efi          vfat   defaults,noatime                                                           0 2
```

Подраздел `@` назначается по умолчанию командой:

```sh
btrfs subvolume set-default /mnt/gentoo/@
```

Установщик поддерживает вариант btrfs:

```sh
perl vm-demo/scripts/install_from_profile_T430.pl \
  vmdemo-profile_T430.json stage3-amd64-openrc-*.tar.xz --fs=btrfs
```

или в профиле: `"filesystem": {"root": "btrfs", "swap": "zram"}`.

В live-системе нужен `sys-fs/btrfs-progs`; в установленную систему его
добавляет `real-install-chroot_T430.sh`.

Создать вручную (для справки):

```sh
mkfs.btrfs -f -L T430-root /dev/sda2
mount /dev/sda2 /mnt/gentoo
for sv in @ @home @snapshots @var_log; do
  btrfs subvolume create "/mnt/gentoo/$sv"
done
btrfs subvolume set-default /mnt/gentoo/@
umount /mnt/gentoo
O="noatime,compress=zstd:3,ssd,discard=async,space_cache=v2"
mount -t btrfs -o "subvol=@,$O" /dev/sda2 /mnt/gentoo
# Каталоги создаются внутри подраздела @ после его монтирования.
mkdir -p /mnt/gentoo/{home,.snapshots,var/log,efi}
mount -t btrfs -o "subvol=@home,$O" /dev/sda2 /mnt/gentoo/home
mount -t btrfs -o "subvol=@snapshots,$O" /dev/sda2 /mnt/gentoo/.snapshots
mount -t btrfs -o "subvol=@var_log,$O" /dev/sda2 /mnt/gentoo/var/log
```

## 4. Другой компьютер

Для произвольного ПК используйте один из вариантов:

- UEFI GPT: ESP 512 MiB + ext4 (или btrfs) корень;
- BIOS MBR: один ext4-раздел;
- swap: zram в ОЗУ (как на T430) или свой swap-раздел/swapfile.

Команды разметки — в [install-other-pc.md](install-other-pc.md).

## 5. Как проверить карту диска

```sh
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,UUID,MOUNTPOINTS
sudo fdisk -l /dev/sda
blkid
findmnt -o TARGET,SOURCE,FSTYPE,OPTIONS
cat /etc/fstab
df -h
```

Для btrfs дополнительно:

```sh
btrfs subvolume list /
btrfs filesystem usage /
```

Ожидается: корень смонтирован с `subvol=@` и опциями сжатия; `/home`,
`/.snapshots`, `/var/log` — отдельные подразделы; `/efi` — vfat.
