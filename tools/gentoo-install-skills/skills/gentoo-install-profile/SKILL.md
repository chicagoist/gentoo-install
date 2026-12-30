---
name: gentoo-install-profile
description: Собирает факты о компьютере через collect_system_info.pl или готовый system_info.json, проверяет локальный снимок wiki.gentoo.org (gentoo_wiki_pl_md/) от fetch_gentoo_wiki.pl, интерактивно спрашивает о будущей Gentoo-системе и сохраняет проверенный JSON-профиль установки. Запускать на базовой системе Gentoo с доступом к интернету.
---

# Навык: профиль установки Gentoo

## Назначение

Навык готовит **план будущей Gentoo-системы** в JSON:

1. Проверяет окружение (Perl, модули ядра, сеть, права, место вывода).
2. Проверяет локальный снимок wiki.gentoo.org (`gentoo_wiki_pl_md/`), который заранее скачал или актуализировал `fetch_gentoo_wiki.pl`.
3. Получает факты о компьютере:
   - запускает `collect_system_info.pl`, **или**
   - берёт уже готовый `system_info.json`, импортированный извне.
4. Задаёт интерактивные вопросы о будущей системе.
5. Собирает и проверяет `gentoo_profile.json`.

Навык **ничего не устанавливает, не форматирует диски и не запускает emerge**. Он только делает проверенный JSON-план.

## Жёсткие правила

- Perl: только стабильный Perl из Portage и модули ядра (`strict`, `warnings`, `JSON::PP`, `Getopt::Long`, `File::*`, `POSIX`, `Time::Piece`, `IO::Socket::INET`). Не ставить CPAN-модули. Поддерживается Perl 5.36+; в 2027 году использовать свежую стабильную ветку из Portage (5.40/5.42+).
- Не пропускать ошибки самодиагностики. При любой ошибке остановиться и показать её пользователю.
- Не угадывать ответы пользователя. Задавать вопросы и показывать разумные значения по умолчанию.
- Не перезаписывать существующие `system_info.json` или `gentoo_profile.json` без явного разрешения и флага `--force`.
- Не включать в JSON пароли, ключи, серийные номера устройств и другие секреты.
- Сетевой доступ обязателен. `--allow-offline` разрешён только для офлайн-планирования.
- Работать с локальной версией wiki.gentoo.org в `gentoo_wiki_pl_md/` (или каталоге из `--wiki-dir` / `GENTOO_WIKI_DIR`). Её должен был скачать или актуализировать `fetch_gentoo_wiki.pl` (навык `gentoo-prepare-data`). Сверять имена пакетов, профили Portage, параметры ядра и шаги установки с этими статьями, а не только с памятью.
- Все пути к пакетам, профилям Portage и binhost проверять на целевой системе: имена пакетов и URL могут меняться.

## Файлы навыка

- `scripts/gentoo_profile.pl` — самодиагностика, вопросы, сборка и проверка JSON.
- `scripts/collect_system_info.pl` — сбор фактов о компьютере (ищется в текущем каталоге, рядом со скриптом и в родительских каталогах; можно указать `--collector FILE`).
- `system_info.json` — готовые факты (импорт извне или результат сбора).
- `gentoo_wiki_pl_md/` — локальный снимок wiki.gentoo.org от `fetch_gentoo_wiki.pl` (в корне проекта).
- `scripts/fetch_gentoo_wiki.pl` — скрипт загрузки и актуализации локальной wiki.

Все команды в этом навыке выполнять из корня проекта (каталога с `skills/` и `scripts/`).

## Шаг 1. Самодиагностика перед началом

Выполнить:

```sh
perl scripts/gentoo_profile.pl --check
```

Скрипт проверяет:

- версию Perl и наличие модулей ядра;
- базовая ли это система Gentoo (`/etc/gentoo-release`, `emerge`);
- права root (предупреждение, если не root);
- доступность каталога для вывода и конфликт файла `gentoo_profile.json`;
- доступ к интернету: TCP 443 до `www.gentoo.org`;
- локальный снимок wiki: `gentoo_wiki_pl_md/` (или `--wiki-dir`) существует и не пуст; ключевые страницы на месте; предупреждение, если снимок старше 30 дней;
- наличие и корректность `system_info.json` или `collect_system_info.pl`;
- схему `system_info` (`meta.schema_version == 1`).

Коды результата:

- `[ERROR]` — остановиться, ничего не создавать. Показать ошибку и что исправить.
- `[WARN]` — можно продолжать, но обязательно показать предупреждение пользователю.
- `[OK]` — проверка пройдена.

Полезные варианты:

```sh
# Проверить конкретный импортированный файл
perl scripts/gentoo_profile.pl --check --system-info /path/system_info.json

# Проверить с явным путём к сборщику
perl scripts/gentoo_profile.pl --check --collector /path/collect_system_info.pl

# Проверить с явным каталогом локальной wiki
perl scripts/gentoo_profile.pl --check --wiki-dir /path/gentoo_wiki_pl_md
```

### Локальная wiki.gentoo.org

Если `gentoo_wiki_pl_md/` нет, пуст или устарел, остановиться и предложить пользователю подготовить данные навыком `gentoo-prepare-data` или выполнить в корне проекта:

```sh
perl scripts/fetch_gentoo_wiki.pl          # докачать недостающие статьи
perl scripts/fetch_gentoo_wiki.pl --update # актуализировать изменившиеся статьи
```

При планировании открывать и сверять локальные страницы: `Handbook_AMD64.md`, `Installation.md`, `Binary package guide.md`, `Portage.md`, `Power management.md`, страницы ядра, локализации и выбранного окружения. Не выдумывать имена пакетов и пути, если статью можно проверить локально.

## Шаг 2. Выбор источника фактов о компьютере

Порядок поиска (реализован в скрипте):

1. `--system-info FILE` или переменная окружения `GENTOO_SYSTEM_INFO` — импортированный файл, сбор не выполняется.
2. `./system_info.json` — используется как готовый импортированный файл.
3. Иначе ищется `collect_system_info.pl` и запускается:
   ```sh
   perl scripts/collect_system_info.pl --out system_info.json
   ```

Если нет ни `system_info.json`, ни `collect_system_info.pl`, навык останавливается с ошибкой. Нужно положить один из файлов в текущий каталог или указать путь.

Проверка `system_info.json`:

- это JSON-объект;
- есть разделы `meta`, `platform`, `cpu`;
- `meta.schema_version` поддерживается (сейчас `1`);
- при отсутствии `gentoo_hints` выдаётся предупреждение, часть значений по умолчанию берётся из `cpu`/`platform`.

## Шаг 3. Интерактивные вопросы

Вопросы задавать **пакетами** (по 4–6 за один вызов `ask_user`, с вариантами и разумным значением по умолчанию). Показывать пользователю факты из `system_info` и предлагать их как значения по умолчанию. Пропускать вопросы, на которые пользователь уже ответил в исходном запросе.

Полный список ключей ответов и вопросов — в разделе «Банк вопросов» ниже. Ответы можно передать скрипту как JSON:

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

Или напрямую в STDIN:

```sh
perl scripts/gentoo_profile.pl --answers - --out gentoo_profile.json < answers.json
```

Или вручную в терминале:

```sh
perl scripts/gentoo_profile.pl --interactive --out gentoo_profile.json
```

Для агента рекомендуется путь `ask_user` → временный JSON ответов → `--answers`. Временный файл удалить после сборки. Пустые или пропущенные ответы заменяются значениями по умолчанию из `system_info`.

## Банк вопросов

Значения по умолчанию выводятся из `system_info`; ниже указаны типовые.

### 1. База и диск

| Ключ | Вопрос | Значения |
|---|---|---|
| `hostname` | Имя компьютера | из `meta.hostname` |
| `timezone` | Часовой пояс | из `locale.timezone`, иначе `UTC` |
| `form_factor` | Тип компьютера | `laptop`, `desktop`, `server`, `vm` |
| `init_system` | Система инициализации | `openrc` (по умолчанию), `systemd` |
| `multilib` | Включить multilib (amd64)? | `true` для amd64, иначе `false` |
| `target_disk` | Диск для чистой установки | первый найденный диск; подтвердить у пользователя |
| `bootloader` | Загрузчик | `grub`, `systemd-boot`, `refind`; последние два требуют UEFI |
| `kernel_build` | Ядро | `binary` (`gentoo-kernel-bin`), `source` (`gentoo-kernel`), `manual` (`gentoo-sources`) |
| `root_filesystem` | Корневая ФС | `ext4` (по умолчанию), `btrfs`, `xfs` |
| `luks` | Шифровать корень LUKS? | `false` по умолчанию |
| `swap` | Swap | `swapfile` (по умолчанию), `partition`, `zram`, `none` |
| `swap_size_gb` | Размер swap, GiB | `4` для swapfile/partition, иначе `0` |

### 2. Компиляция, бинарные пакеты и производительность

| Ключ | Вопрос | Значения |
|---|---|---|
| `tuning_goal` | Акцент: энергия или скорость? | `powersave`, `balanced` (по умолчанию), `performance` |
| `power_tool` | Инструмент управления питанием | `auto` (по умолчанию), `power-profiles-daemon`, `tlp`, `tuned`, `none` |
| `source_strategy` | Политика сборки | `compile_core_binary_heavy` (по умолчанию), `all_source`, `all_binary`, `custom` |
| `compile_from_source` | Что компилировать из исходников | массив атомов, например `["@system", "sys-kernel/gentoo-kernel"]` |
| `binary_install` | Что ставить сразу бинарным | массив атомов, например тяжёлые пакеты |
| `binary_source` | Откуда брать бинарные пакеты | `official+local` (по умолчанию), `official`, `local`, `none` |
| `makeopts` | `MAKEOPTS` | из `gentoo_hints.makeopts.suggested`, например `-j4` |
| `emerge_jobs` | Параллельные задачи emerge | число потоков CPU |
| `video_cards` | Видеокарты (необязательный вопрос) | из `gentoo_hints.video_cards_candidates` |

По умолчанию для `compile_core_binary_heavy`:

- **собирать**: `@system`, ядро (если `kernel_build` не `binary`);
- **бинарно**: `app-office/libreoffice`, `dev-lang/rust`, `llvm-core/llvm`, `dev-qt/qtwebengine`, `www-client/firefox`, `www-client/chromium`, `net-libs/webkit-gtk`, ядро `gentoo-kernel-bin` (если `binary`).

`all_source` — `@world` из исходников. `all_binary` — `@world` бинарно (ядро по выбору `kernel_build`). `custom` — списки задаёт пользователь.

### 3. Локализация и клавиатура

| Ключ | Вопрос | Значения |
|---|---|---|
| `locale` | Основная локаль UTF-8 | из `locale.locale.LANG`, например `en_US.UTF-8` |
| `locales` | Какие локали генерировать | массив, по умолчанию `[locale]` |
| `linguas` | `LINGUAS` | код языка из локали, например `en`, `ru` |
| `console_keymap` | Раскладка консоли | из `vconsole.KEYMAP` или первый язык X11 |
| `console_font` | Шрифт консоли | `default` или `ter-v16n` (кириллица) |
| `keyboard_layout` | Раскладка X11/Wayland | из `keyboard_config.XKBLAYOUT`, например `us,ru` |
| `keyboard_variant` | Вариант раскладки | из `XKBVARIANT`, может быть пустым |
| `x11_options` | Опции переключения раскладки | например `grp:alt_shift_toggle` |

Для кириллической раскладки консоли нужен шрифт с кириллицей; по умолчанию подставляется `ter-v16n` (пакет `media-fonts/terminus-font`).

### 4. Графическое окружение, WM, DM

| Ключ | Вопрос | Значения |
|---|---|---|
| `desktop_environment` | Окружение/композитор | `kde`, `gnome`, `xfce`, `sway`, `hyprland`, `niri`, `i3`, `console`, `custom` |
| `display_server` | Графический сервер | `wayland`, `x11`, `none` |
| `window_manager` | WM/композитор | `kwin`, `mutter`, `xfwm4`, `sway`, `hyprland`, `niri`, `i3`, `none`, другой |
| `display_manager` | Менеджер входа | `greetd`, `ly`, `sddm`, `gdm`, `lightdm`, `none` |
| `shell` | Оболочка входа | `bash` (по умолчанию), `zsh`, `fish` |
| `terminal` | Терминал | `foot`, `kitty`, `alacritty`, `konsole`, `gnome-terminal`, `xterm`, `none` |
| `extra_packages` | Дополнительные пакеты | массив атомов |
| `extra_use_flags` | Дополнительные глобальные USE-флаги | массив, например `["wayland"]` |

Разумные пары по умолчанию (2027, Wayland в приоритете):

- KDE Plasma → Wayland, `kwin`, `sddm`, `konsole`, `kde-plasma/plasma-meta`;
- GNOME → Wayland, `mutter`, `gdm`, `gnome-terminal`, `gnome-base/gnome` (лучше с systemd);
- Xfce → X11, `xfwm4`, `display_manager=none` (вход через `startx`), терминал
  `xfce4-terminal`; минимальный набор пакетов без `xfce4-meta`/LightDM: сессия,
  панель, настройки, Thunar, NetworkManager + `nm-applet`, BlueZ + Blueman,
  PulseAudio + `pavucontrol` + `xfce4-pulseaudio-plugin`, `xfce4-xkb-plugin`,
  `media-fonts/ubuntu-font-family`. Стиль эталонной системы T430 — OpenRC,
  swap `zram`, готовая панель, шрифты Ubuntu и английская шпаргалка Vim на обоях.
- Sway/Hyprland/Niri → Wayland, `greetd`, `gui-wm/sway`/`gui-wm/hyprland`/`gui-wm/niri`;
- i3 → X11, `i3`, `lightdm`, `x11-wm/i3`;
- `console` → без графики, без DM, `shell` и консоль.

## Шаг 4. Сборка и проверка профиля

Скрипт `--answers` / `--interactive`:

1. повторяет самодиагностику и при ошибке останавливается;
2. подставляет значения по умолчанию из `system_info`;
3. проверяет ответы и профиль;
4. записывает `gentoo_profile.json` атомарно (временный файл + `rename`);
5. печатает предупреждения проверки.

Проверить готовый профиль отдельно:

```sh
perl scripts/gentoo_profile.pl --validate gentoo_profile.json
```

После успешной проверки передать профиль в навык `gentoo-install-generate`:
он создаст полный установочный комплект (скрипты разметки, chroot-установки,
минимальный XFCE, панель, шрифты, обои и README) под конкретный компьютер.
Для большинства новых компьютеров подходит стиль T430: `init_system=openrc`,
`swap=zram`, `kernel_build=binary` (или `source`), `bootloader=grub`,
UEFI, минимальный рабочий стол. Для ноутбуков с кириллицей добавьте
`console_font=ter-v16n`, для старых NVIDIA — ручное ядро и закреплённую
версию драйвера (см. `gentoo-install-generate`).

## Структура `gentoo_profile.json`

Версия схемы: `meta.schema_version = 1`.

- `meta` — генератор, время, источник `system_info`.
- `target` — хост, часовой пояс, форма-фактор, init, архитектура, multilib, диск, загрузчик, ядро, ФС/LUKS/swap.
- `keyboard` — консольная раскладка/шрифт, X11/Wayland раскладка и опции.
- `locale` — `lang`, `locales`, `linguas`.
- `desktop` — окружение, Wayland/X11, WM, DM, shell, terminal, мета-пакеты.
- `performance` — цель питания, целевой governor, `MAKEOPTS`, `emerge` jobs, CPU-флаги, видеокарты, инструмент питания и конфликты.
- `packages` — стратегия сборки, compile/binary списки, источник бинарных пакетов, firmware, ядро.
- `portage` — архитектура, init, makeopts, USE-подсказки, подсказка по binpkg.
- `system_facts` — снимок ключевых фактов из `system_info` (платформа, CPU, память, прошивка, `gentoo_hints`).
- `meta_warnings` — предупреждения проверки.

## Проверки и ошибки

Скрипт сам проверяет:

- Perl 5.36+ и модули ядра;
- сеть и каталог вывода;
- корректность `system_info.json` и его схему;
- обязательные поля и допустимые значения профиля;
- `systemd-boot`/`refind` только при UEFI;
- соответствие WM и графического сервера (sway/hyprland/niri — Wayland, i3/xfwm4 — X11);
- консольная цель без GUI и DM;
- отсутствие пересечений `compile_from_source` и `binary_install`;
- совпадение `target.init_system` и `portage.init_system`;
- наличие локали в `locales`;
- наличие часового пояса в `/usr/share/zoneinfo`;
- допустимый формат атомов пакетов и `MAKEOPTS`;
- предупреждения: GNOME/GDM на OpenRC, кириллица в консоли без шрифта.

Типовые ошибки и действия:

| Ошибка | Что делать |
|---|---|
| `Perl ... is older than 5.036` | обновить `dev-lang/perl` в Gentoo |
| `Network check failed` | проверить DNS/прокси/фаервол; для планирования — `--allow-offline` |
| `No system_info.json and collect_system_info.pl not found` | передать `--system-info FILE` или `--collector FILE` |
| `invalid JSON in ...` | исправить файл или пересобрать `system_info.json` |
| `Output file exists` | попросить пользователя подтвердить перезапись и передать `--force` |
| `unknown answer key(s)` | исправить ключи в JSON ответов по банку вопросов |
| ошибки валидации профиля | исправить ответы и пересобрать, не писать файл вручную |

## Лучшие практики 2027

- Wayland в приоритете для новых графических систем; X11 — только осознанный выбор. Исключение — эталонная минимальная XFCE-конфигурация T430: X11, `startx`, без LightDM, лёгкая панель и виджеты сети/Bluetooth/звука/раскладки.
- Бинарные пакеты: официальный Gentoo binhost + локальный кэш (`FEATURES="buildpkg"`, `PKGDIR`), флаг `--binpkg-respect-use=y`; URL binrepos проверять по актуальной документации Gentoo.
- Тяжёлые пакеты (LLVM, Rust, LibreOffice, браузеры, QtWebEngine) ставить бинарно, ядро и систему — по выбранной стратегии.
- Питание: не ставить одновременно `power-profiles-daemon` и `tlp`; для ноутбука с экономией — TLP, для рабочего стола/KDE/GNOME — PPD, для сервера/консоли — tuned.
- Локаль только UTF-8; для консоли с кириллицей — шрифт `ter-v16n` (`media-fonts/terminus-font`).
- Профиль Portage выбирать по актуальному списку `eselect profile list`, а не по устаревшему пути из памяти.
- Проверять имена пакетов перед `emerge`; профиль — это план, а не команда установки.
- JSON детерминированный (`canonical`), с версией схемы; запись атомарная; секреты не сохранять.
- Итоговый `gentoo_profile.json` показать пользователю перед любыми действиями с дисками или Portage.
