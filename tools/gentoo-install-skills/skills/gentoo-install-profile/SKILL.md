---
name: gentoo-install-profile
description: Collects computer facts with collect_system_info.pl or a ready system_info.json, checks the local wiki.gentoo.org snapshot (gentoo_wiki_pl_md/) from fetch_gentoo_wiki.pl, interactively asks about the future Gentoo system and saves a validated install JSON profile. Run on a base Gentoo system with internet access.
---

# Skill: Gentoo install profile

## Purpose

The skill prepares a **plan for the future Gentoo system** in JSON:

1. Checks the environment (Perl, core modules, network, permissions, output location).
2. Checks the local wiki.gentoo.org snapshot (`gentoo_wiki_pl_md/`) that `fetch_gentoo_wiki.pl` downloaded or updated earlier.
3. Gets computer facts:
   - runs `collect_system_info.pl`, **or**
   - takes a ready `system_info.json` imported from outside.
4. Asks interactive questions about the future system.
5. Builds and validates `gentoo_profile.json`.

The skill **installs nothing, does not format disks and does not run emerge**. It only makes a validated JSON plan.

## Hard rules

- Perl: only stable Perl from Portage and core modules (`strict`, `warnings`, `JSON::PP`, `Getopt::Long`, `File::*`, `POSIX`, `Time::Piece`, `IO::Socket::INET`). Do not install CPAN modules. Perl 5.36+ is supported; in 2027 use the fresh stable branch from Portage (5.40/5.42+).
- Do not skip self-check errors. On any error, stop and show it to the user.
- Do not guess the user's answers. Ask questions and show sensible defaults.
- Do not overwrite existing `system_info.json` or `gentoo_profile.json` without explicit permission and the `--force` flag.
- Do not put passwords, keys, device serial numbers or other secrets in JSON.
- Network access is required. `--allow-offline` is allowed only for offline planning.
- Work with the local wiki.gentoo.org copy in `gentoo_wiki_pl_md/` (or the directory from `--wiki-dir` / `GENTOO_WIKI_DIR`). `fetch_gentoo_wiki.pl` (skill `gentoo-prepare-data`) must have downloaded or updated it. Check package names, Portage profiles, kernel options and install steps against these articles, not only against memory.
- Check all package paths, Portage profiles and binhost settings on the target system: package names and URLs can change.

## Skill files

- `scripts/gentoo_profile.pl` — self-check, questions, building and validating JSON.
- `scripts/collect_system_info.pl` — collects computer facts (searched in the current directory, next to the script and in parent directories; you can set `--collector FILE`).
- `system_info.json` — ready facts (external import or collection result).
- `gentoo_wiki_pl_md/` — local wiki.gentoo.org snapshot from `fetch_gentoo_wiki.pl` (in the project root).
- `scripts/fetch_gentoo_wiki.pl` — script that downloads and updates the local wiki.

Run all commands in this skill from the project root (the directory with `skills/` and `scripts/`).

## Step 1. Self-check before starting

Run:

```sh
perl scripts/gentoo_profile.pl --check
```

The script checks:

- the Perl version and core modules;
- whether this is a base Gentoo system (`/etc/gentoo-release`, `emerge`);
- root permissions (warning if not root);
- whether the output directory is available and whether `gentoo_profile.json` exists;
- internet access: TCP 443 to `www.gentoo.org`;
- local wiki snapshot: `gentoo_wiki_pl_md/` (or `--wiki-dir`) exists and is not empty; key pages are present; warning if the snapshot is older than 30 days;
- whether `system_info.json` or `collect_system_info.pl` exists and is valid;
- the `system_info` schema (`meta.schema_version == 1`).

Result codes:

- `[ERROR]` — stop, create nothing. Show the error and what to fix.
- `[WARN]` — you can continue, but you must show the warning to the user.
- `[OK]` — the check passed.

Useful options:

```sh
# Check a specific imported file
perl scripts/gentoo_profile.pl --check --system-info /path/system_info.json

# Check with an explicit collector path
perl scripts/gentoo_profile.pl --check --collector /path/collect_system_info.pl

# Check with an explicit local wiki directory
perl scripts/gentoo_profile.pl --check --wiki-dir /path/gentoo_wiki_pl_md
```

### Local wiki.gentoo.org

If `gentoo_wiki_pl_md/` is missing, empty or outdated, stop and offer the user to prepare the data with the `gentoo-prepare-data` skill or run from the project root:

```sh
perl scripts/fetch_gentoo_wiki.pl          # download missing articles
perl scripts/fetch_gentoo_wiki.pl --update # update changed articles
```

When planning, open and check local pages: `Handbook_AMD64.md`, `Installation.md`, `Binary package guide.md`, `Portage.md`, `Power management.md`, kernel, localization and desktop pages. Do not invent package names or paths when the article can be checked locally.

## Step 2. Choose the computer facts source

Search order (implemented in the script):

1. `--system-info FILE` or the `GENTOO_SYSTEM_INFO` environment variable — imported file, no collection.
2. `./system_info.json` — used as a ready imported file.
3. Otherwise find `collect_system_info.pl` and run:
   ```sh
   perl scripts/collect_system_info.pl --out system_info.json
   ```

If neither `system_info.json` nor `collect_system_info.pl` exists, the skill stops with an error. Put one of the files in the current directory or set a path.

Check of `system_info.json`:

- it is a JSON object;
- it has `meta`, `platform`, `cpu` sections;
- `meta.schema_version` is supported (currently `1`);
- a missing `gentoo_hints` gives a warning; some defaults come from `cpu`/`platform`.

## Step 3. Interactive questions

Ask questions in **batches** (4–6 per `ask_user` call, with options and a sensible default). Show the user facts from `system_info` and offer them as defaults. Skip questions the user has already answered in the original request.

The full list of answer keys and questions is in the "Question bank" section below. You can pass answers to the script as JSON:

```sh
python3 - <<'PY' > /tmp/gentoo_answers.json
import json
print(json.dumps({
  "hostname": "workstation",
  "timezone": "Europe/Berlin"
}, ensure_ascii=False))
PY

perl scripts/gentoo_profile.pl \
  --answers /tmp/gentoo_answers.json \
  --out gentoo_profile.json
```

Or directly on STDIN:

```sh
perl scripts/gentoo_profile.pl --answers - --out gentoo_profile.json < answers.json
```

Or manually in a terminal:

```sh
perl scripts/gentoo_profile.pl --interactive --out gentoo_profile.json
```

For an agent, the recommended path is `ask_user` → temporary answers JSON → `--answers`. Delete the temporary file after building. Empty or missing answers are replaced by defaults from `system_info`.

## Question bank

Defaults come from `system_info`; typical values are shown below.

### 1. Base system and disk

| Key | Question | Values |
|---|---|---|
| `hostname` | Computer name | from `meta.hostname` |
| `timezone` | Time zone | from `locale.timezone`, otherwise `UTC` |
| `form_factor` | Computer type | `laptop`, `desktop`, `server`, `vm` |
| `init_system` | Init system | `openrc` (default), `systemd` |
| `multilib` | Enable multilib (amd64)? | `true` for amd64, otherwise `false` |
| `target_disk` | Disk for a clean install | first disk found; confirm with the user |
| `bootloader` | Boot loader | `grub`, `systemd-boot`, `refind`; the last two need UEFI |
| `kernel_build` | Kernel | `binary` (`gentoo-kernel-bin`), `source` (`gentoo-kernel`), `manual` (`gentoo-sources`) |
| `root_filesystem` | Root file system | `ext4` (default), `btrfs`, `xfs` |
| `luks` | Encrypt root with LUKS? | `false` by default |
| `swap` | Swap | `swapfile` (default), `partition`, `zram`, `none` |
| `swap_size_gb` | Swap size, GiB | `4` for swapfile/partition, otherwise `0` |

### 2. Compilation, binary packages and performance

| Key | Question | Values |
|---|---|---|
| `tuning_goal` | Focus: power or speed? | `powersave`, `balanced` (default), `performance` |
| `power_tool` | Power management tool | `auto` (default), `power-profiles-daemon`, `tlp`, `tuned`, `none` |
| `source_strategy` | Build policy | `compile_core_binary_heavy` (default), `all_source`, `all_binary`, `custom` |
| `compile_from_source` | What to compile from source | array of atoms, for example `["@system", "sys-kernel/gentoo-kernel"]` |
| `binary_install` | What to install as binary | array of atoms, for example heavy packages |
| `binary_source` | Where to get binary packages | `official+local` (default), `official`, `local`, `none` |
| `makeopts` | `MAKEOPTS` | from `gentoo_hints.makeopts.suggested`, for example `-j4` |
| `emerge_jobs` | Parallel emerge jobs | number of CPU threads |
| `video_cards` | Video cards (optional question) | from `gentoo_hints.video_cards_candidates` |

Defaults for `compile_core_binary_heavy`:

- **compile**: `@system`, the kernel (if `kernel_build` is not `binary`);
- **binary**: `app-office/libreoffice`, `dev-lang/rust`, `llvm-core/llvm`, `dev-qt/qtwebengine`, `www-client/firefox`, `www-client/chromium`, `net-libs/webkit-gtk`, the kernel `gentoo-kernel-bin` (if `binary`).

`all_source` — `@world` from source. `all_binary` — `@world` as binary (kernel per `kernel_build`). `custom` — the user sets the lists.

### 3. Localization and keyboard

| Key | Question | Values |
|---|---|---|
| `locale` | Main UTF-8 locale | from `locale.locale.LANG`, for example `en_US.UTF-8` |
| `locales` | Locales to generate | array, default `[locale]` |
| `linguas` | `LINGUAS` | language code from the locale, for example `en`, `ru` |
| `console_keymap` | Console keymap | from `vconsole.KEYMAP` or the first X11 language |
| `console_font` | Console font | `default` or `ter-v16n` (Cyrillic) |
| `keyboard_layout` | X11/Wayland layout | from `keyboard_config.XKBLAYOUT`, for example `us,ru` |
| `keyboard_variant` | Layout variant | from `XKBVARIANT`, can be empty |
| `x11_options` | Layout switch options | for example `grp:alt_shift_toggle` |

A Cyrillic console layout needs a font with Cyrillic; `ter-v16n` is set by default (package `media-fonts/terminus-font`).

### 4. Desktop environment, WM, DM

| Key | Question | Values |
|---|---|---|
| `desktop_environment` | Environment/compositor | `kde`, `gnome`, `xfce`, `sway`, `hyprland`, `niri`, `i3`, `console`, `custom` |
| `display_server` | Display server | `wayland`, `x11`, `none` |
| `window_manager` | WM/compositor | `kwin`, `mutter`, `xfwm4`, `sway`, `hyprland`, `niri`, `i3`, `none`, other |
| `display_manager` | Display manager | `greetd`, `ly`, `sddm`, `gdm`, `lightdm`, `none` |
| `shell` | Login shell | `bash` (default), `zsh`, `fish` |
| `terminal` | Terminal | `foot`, `kitty`, `alacritty`, `konsole`, `gnome-terminal`, `xterm`, `none` |
| `extra_packages` | Extra packages | array of atoms |
| `extra_use_flags` | Extra global USE flags | array, for example `["wayland"]` |

Sensible default pairs (2027, Wayland first):

- KDE Plasma → Wayland, `kwin`, `sddm`, `konsole`, `kde-plasma/plasma-meta`;
- GNOME → Wayland, `mutter`, `gdm`, `gnome-terminal`, `gnome-base/gnome` (better with systemd);
- Xfce → X11, `xfwm4`, `display_manager=none` (login via `startx`), terminal
  `xfce4-terminal`; a minimal package set without `xfce4-meta`/LightDM: session,
  panel, settings, Thunar, NetworkManager + `nm-applet`, BlueZ + Blueman,
  PulseAudio + `pavucontrol` + `xfce4-pulseaudio-plugin`, `xfce4-xkb-plugin`,
  `media-fonts/ubuntu-font-family`. The reference T430 system style: OpenRC,
  `zram` swap, a ready panel, Ubuntu fonts and an English Vim cheat-sheet wallpaper.
- Sway/Hyprland/Niri → Wayland, `greetd`, `gui-wm/sway`/`gui-wm/hyprland`/`gui-wm/niri`;
- i3 → X11, `i3`, `lightdm`, `x11-wm/i3`;
- `console` → no graphics, no DM, `shell` and console.

## Step 4. Build and validate the profile

The `--answers` / `--interactive` script:

1. repeats the self-check and stops on error;
2. fills defaults from `system_info`;
3. validates answers and the profile;
4. writes `gentoo_profile.json` atomically (temporary file + `rename`);
5. prints validation warnings.

Validate a ready profile separately:

```sh
perl scripts/gentoo_profile.pl --validate gentoo_profile.json
```

After a successful validation, pass the profile to the `gentoo-install-generate` skill:
it will create a full install bundle (partitioning scripts, chroot install, minimal
XFCE, panel, fonts, wallpapers and README) for the specific computer. For most new
computers the T430 style fits: `init_system=openrc`, `swap=zram`,
`kernel_build=binary` (or `source`), `bootloader=grub`, UEFI, minimal desktop.
For laptops with Cyrillic add `console_font=ter-v16n`; for old NVIDIA use a manual
kernel and a pinned driver version (see `gentoo-install-generate`).

## Structure of `gentoo_profile.json`

Schema version: `meta.schema_version = 1`.

- `meta` — generator, time, `system_info` source.
- `target` — host, time zone, form factor, init, architecture, multilib, disk, boot loader, kernel, FS/LUKS/swap.
- `keyboard` — console layout/font, X11/Wayland layout and options.
- `locale` — `lang`, `locales`, `linguas`.
- `desktop` — environment, Wayland/X11, WM, DM, shell, terminal, meta packages.
- `performance` — power goal, target governor, `MAKEOPTS`, `emerge` jobs, CPU flags, video cards, power tool and conflicts.
- `packages` — build strategy, compile/binary lists, binary package source, firmware, kernel.
- `portage` — architecture, init, makeopts, USE hints, binpkg hint.
- `system_facts` — snapshot of key facts from `system_info` (platform, CPU, memory, firmware, `gentoo_hints`).
- `meta_warnings` — validation warnings.

## Checks and errors

The script checks:

- Perl 5.36+ and core modules;
- network and output directory;
- validity of `system_info.json` and its schema;
- required fields and allowed profile values;
- `systemd-boot`/`refind` only with UEFI;
- WM and display server match (sway/hyprland/niri — Wayland, i3/xfwm4 — X11);
- console target without GUI and DM;
- `compile_from_source` and `binary_install` do not overlap;
- `target.init_system` matches `portage.init_system`;
- the locale is in `locales`;
- the time zone exists in `/usr/share/zoneinfo`;
- valid package atom and `MAKEOPTS` format;
- warnings: GNOME/GDM on OpenRC, Cyrillic console without a font.

Typical errors and actions:

| Error | What to do |
|---|---|
| `Perl ... is older than 5.036` | update `dev-lang/perl` in Gentoo |
| `Network check failed` | check DNS/proxy/firewall; for planning use `--allow-offline` |
| `No system_info.json and collect_system_info.pl not found` | pass `--system-info FILE` or `--collector FILE` |
| `invalid JSON in ...` | fix the file or rebuild `system_info.json` |
| `Output file exists` | ask the user to confirm overwrite and pass `--force` |
| `unknown answer key(s)` | fix answer keys in JSON using the question bank |
| profile validation errors | fix answers and rebuild; do not edit the file by hand |

## 2027 best practices

- Wayland first for new graphical systems; X11 only by deliberate choice. Exception: the reference minimal T430 XFCE setup — X11, `startx`, no LightDM, a light panel and network/Bluetooth/sound/layout widgets.
- Binary packages: official Gentoo binhost + local cache (`FEATURES="buildpkg"`, `PKGDIR`), flag `--binpkg-respect-use=y`; check binrepo URLs in current Gentoo documentation.
- Heavy packages (LLVM, Rust, LibreOffice, browsers, QtWebEngine) as binary; kernel and system per the chosen strategy.
- Power: do not install `power-profiles-daemon` and `tlp` together; for a power-saving laptop use TLP, for desktop/KDE/GNOME — PPD, for server/console — tuned.
- Locale: UTF-8 only; for a Cyrillic console use `ter-v16n` (`media-fonts/terminus-font`).
- Choose the Portage profile from the current `eselect profile list`, not from an old path in memory.
- Check package names before `emerge`; the profile is a plan, not an install command.
- Deterministic JSON (`canonical`), with a schema version; atomic write; no secrets.
- Show the final `gentoo_profile.json` to the user before any disk or Portage action.
