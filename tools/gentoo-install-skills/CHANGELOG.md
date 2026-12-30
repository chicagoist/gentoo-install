# Changelog

All notable changes to this project are documented in this file.
The format is based on Keep a Changelog, and the project uses Semantic Versioning.

## [Unreleased]

### Added

- Skill `gentoo-install-generate` and `scripts/gentoo_generate_install.pl`:
  generate a complete install bundle (partition/format, stage3, chroot,
  bootloader, desktop, assets and README) from a validated profile.
- Minimal XFCE preset without a display manager (`startx`), ready panel with
  dock, `nm-applet`, `blueman-applet`, `pavucontrol`, `xfce4-xkb-plugin`,
  battery and clock; Ubuntu fonts; English Vim cheat-sheet wallpaper.
- `xfce-base/xfdesktop` with `USE="X -wayland -libnotify"`; wallpapers are
  stretched (`image-style=3`) and desktop icons are hidden.
- English (`vim-cheatsheet.png`, default) and Russian
  (`vim-cheatsheet-ru.png`, `gentoo-set-wallpaper ru`) Vim cheat-sheet
  wallpapers with window-splitting commands; `SPLITS`/`РАЗБИВКА` section.
- `app-misc/fastfetch` with `/etc/fastfetch/config.jsonc` (Gentoo logo).
- `net-misc/openssh` configured on port 44 with `PermitRootLogin no`, and
  `net-firewall/ufw` home firewall (deny incoming, allow outgoing for browser,
  mail, torrents, messengers, Zoom, etc.; allow only SSH `44/tcp`).
- Default desktop username is now `user` (no personal login name).
- `assets/T430/vim-cheatsheet.png`, `vim-cheatsheet-ru.png` and
  `fastfetch.jsonc` bundled in the skills package.
- `scripts/gentoo_profile_T430.pl` and OpenRC GRUB bundle smoke tests.

### Changed

- XFCE profile preset now uses minimal XFCE, `xfce4-terminal` and
  `display_manager=none`; default swap is `zram`; Ubuntu font, Bluetooth,
  NetworkManager and XFCE widget packages included.
- Generated T430 kernel atom now uses `~sys-kernel/gentoo-sources-6.1.196`
  so ebuild revision `-rN` installs while the kernel stays 6.1.196.

## [1.0.0] - 2026-12-28

### Added

- Skill `gentoo-install-profile`: self-check, interactive questions and validated
  JSON install profile.
- Skill `gentoo-prepare-data`: system facts collection and local Gentoo Wiki
  mirror preparation.
- `scripts/gentoo_profile.pl`: profile builder and validator.
- `scripts/collect_system_info.pl`: hardware and system facts collector.
- `scripts/fetch_gentoo_wiki.pl`: local wiki.gentoo.org downloader with
  `--update` mode.
- Release tarball builder, SHA256 checksums, smoke tests, Docker CI image and
  Gentoo overlay ebuild template.
