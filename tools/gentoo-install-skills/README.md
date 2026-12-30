# Gentoo install skills

[![CI](https://github.com/chicagoist/gentoo-install-skills/actions/workflows/ci.yml/badge.svg)](https://github.com/chicagoist/gentoo-install-skills/actions/workflows/ci.yml)

[Русский](#русский) | [English](#english)

## Русский

Набор навыков и Perl-скриптов для подготовки и генерации установки Gentoo:
сбор фактов о компьютере, локальная копия wiki.gentoo.org, интерактивный опрос,
проверенный JSON-профиль будущей системы и генерация полного установочного
комплекта (скрипты, минимальный XFCE, панель, шрифты, обои) под любой компьютер.

## Состав

```
skills/
  gentoo-install-profile/SKILL.md   профиль установки Gentoo
  gentoo-prepare-data/SKILL.md      сбор system_info.json и локальной wiki
  gentoo-install-generate/SKILL.md  генерация полного комплекта скриптов и настроек
scripts/
  gentoo_profile.pl                 самодиагностика, вопросы, сборка и проверка JSON
  gentoo_profile_T430.pl            вариант профиля с эталонными настройками T430
  collect_system_info.pl            факты о железе и системе
  fetch_gentoo_wiki.pl              локальная wiki.gentoo.org в gentoo_wiki_pl_md/
  gentoo_generate_install.pl        генератор установочного комплекта из профиля
  build-release.sh                  сборка релизного tar.gz и SHA256SUMS
tests/
  smoke.sh                          дымовые тесты
  fixtures/                         тестовые данные
overlay/                            шаблон Gentoo-оверлея (ebuild)
Dockerfile                          образ для CI и демонстрации
CHANGELOG.md
LICENSE
Makefile
```

## Требования

- Базовая система Gentoo с доступом к интернету (для `fetch_gentoo_wiki.pl`
  также нужен `cpanm`; скрипт сам ставит CPAN-модули в `scripts/local/`).
- Perl 5.36+. Рекомендуется свежая стабильная ветка из Portage (5.40/5.42+).
- Скрипты профиля и сбора фактов используют только модули ядра Perl.
- Root не нужен для планирования. Навык ничего не форматирует и не запускает
  `emerge`; он только создаёт проверенный JSON-план.

## Установка из релиза

Скачайте `gentoo-install-skills-1.0.0.tar.gz` и `SHA256SUMS` со страницы
релиза, проверьте сумму и распакуйте архив в корень каталога проекта:

```sh
sha256sum -c SHA256SUMS
mkdir my-gentoo-profile
tar -xzf gentoo-install-skills-1.0.0.tar.gz --strip-components=1 -C my-gentoo-profile
cd my-gentoo-profile
ls skills scripts
```

Распаковка `--strip-components=1` сразу даёт структуру `skills/` и `scripts/`.
Архив также можно распаковать обычным способом: появится каталог
`gentoo-install-skills-1.0.0/` с той же структурой.

## Быстрый старт

Запускать команды из корня проекта.

```sh
# 1. Самодиагностика навыка профиля
perl scripts/gentoo_profile.pl --check

# 2. Собрать факты о компьютере, если system_info.json ещё нет
perl scripts/collect_system_info.pl --out system_info.json

# 3. Скачать или обновить локальную wiki.gentoo.org
perl scripts/fetch_gentoo_wiki.pl
perl scripts/fetch_gentoo_wiki.pl --update

# 4. Задать вопросы и собрать профиль
perl scripts/gentoo_profile.pl --interactive --out gentoo_profile.json

# 5. Проверить готовый профиль
perl scripts/gentoo_profile.pl --validate gentoo_profile.json

# 6. Сгенерировать полный установочный комплект под этот компьютер
perl scripts/gentoo_generate_install.pl \
  --profile gentoo_profile.json \
  --system-info system_info.json \
  --out gentoo-install-bundle
```

Навыки `skills/gentoo-prepare-data/SKILL.md`,
`skills/gentoo-install-profile/SKILL.md` и
`skills/gentoo-install-generate/SKILL.md` описывают процесс для агента:
самодиагностика, вопросы через `ask_user`, проверка ошибок, сохранение JSON и
генерация скриптов/настроек (минимальный XFCE, панель, шрифты Ubuntu, обои Vim,
zram, NetworkManager, Bluetooth и т. п.).

## Скрипты

### `scripts/gentoo_profile.pl`

- `--check` — самодиагностика: Perl, модули, Gentoo, права, сеть, `system_info`
  и локальная wiki (`--wiki-dir DIR`, по умолчанию `gentoo_wiki_pl_md/`).
- `--interactive` — вопросы в терминале и запись JSON.
- `--answers FILE|-` — ответы в JSON из файла или STDIN.
- `--out FILE` — выходной профиль (по умолчанию `gentoo_profile.json`).
- `--system-info FILE` — импортированный `system_info.json`.
- `--collector FILE` — путь к `collect_system_info.pl`.
- `--wiki-dir DIR` — каталог локальной wiki (или `GENTOO_WIKI_DIR`).
- `--force` — перезаписать существующий профиль.
- `--force-collect` — пересобрать `system_info.json`.
- `--allow-offline` — не считать ошибкой недоступность сети (только планирование).
- `--validate FILE` — проверить существующий профиль.

### `scripts/collect_system_info.pl`

Собирает сведения о CPU, памяти, дисках, сети, прошивке и локали в JSON
(схема 1). Опции: `--out FILE`, `--stdout`, `--compact`, `--version`, `--help`.

### `scripts/fetch_gentoo_wiki.pl`

Пишет статьи wiki.gentoo.org в `gentoo_wiki_pl_md/` относительно текущего
каталога. Без опций догружает недостающие статьи. `--update` сверяет метки
времени статей с полем `updated` в локальных файлах и обновляет изменившиеся.
При первом запуске ставит зависимости в `scripts/local/` через `cpanm`.
При ответе `403` можно передать cookie браузера: `GENTOO_COOKIE='имя=значение'`.

## Проверка и разработка

```sh
make syntax      # perl -c для всех скриптов
make test        # smoke-тесты на фикстурах, сеть не нужна
make release     # собрать dist/gentoo-install-skills-1.0.0.tar.gz и SHA256SUMS
```

Docker-образ нужен только для CI и демонстрации: он не видит диски хоста и не
подходит для реальной установки Gentoo.

```sh
docker build -t gentoo-install-skills:ci .
docker run --rm gentoo-install-skills:ci
```

## Релиз

Версия хранится в теге `v1.0.0` (SemVer). GitHub Actions по тегу запускает
тесты, собирает архив и `SHA256SUMS`, затем создаёт GitHub Release с этими
файлами. Вручную:

```sh
sh scripts/build-release.sh v1.0.0
sha256sum -c dist/SHA256SUMS
```

Тег рекомендуется подписывать GPG-ключом (`git tag -s v1.0.0`). Секреты и
cookie в репозиторий и архив не попадают.

## Gentoo-оверлей

В `overlay/` лежит готовый шаблон оверлея с ebuild
`app-admin/gentoo-install-skills`. Он не входит в релизный архив. После
публикации релиза скопируйте `overlay/` в отдельный репозиторий и создайте
`Manifest` на Gentoo-системе командой из `overlay/README.md`.

## Лицензия

MIT. Автор: Valerii Dundukov aka chicagoist
&lt;chicagoist@users.noreply.github.com&gt;. См. `LICENSE`.

---

## English

A set of skills and Perl scripts to prepare and generate a Gentoo install:
collect computer facts, a local copy of wiki.gentoo.org, an interactive survey,
a validated JSON profile of the future system and generation of a full install
bundle (scripts, minimal XFCE, panel, fonts, wallpapers) for any computer.

### Contents

```
skills/
  gentoo-install-profile/SKILL.md   Gentoo install profile
  gentoo-prepare-data/SKILL.md      collect system_info.json and the local wiki
  gentoo-install-generate/SKILL.md  generate the full script/config bundle
scripts/
  gentoo_profile.pl                 self-check, questions, build and validate JSON
  gentoo_profile_T430.pl            profile variant with T430 reference settings
  collect_system_info.pl            hardware and system facts
  fetch_gentoo_wiki.pl              local wiki.gentoo.org in gentoo_wiki_pl_md/
  gentoo_generate_install.pl        install bundle generator from a profile
  build-release.sh                  build the release tar.gz and SHA256SUMS
tests/
  smoke.sh                          smoke tests
  fixtures/                         test data
overlay/                            Gentoo overlay template (ebuild)
Dockerfile                          image for CI and demos
CHANGELOG.md
LICENSE
Makefile
```

### Requirements

- A base Gentoo system with internet access (for `fetch_gentoo_wiki.pl`
  you also need `cpanm`; the script installs CPAN modules into `scripts/local/`
  itself).
- Perl 5.36+. A fresh stable branch from Portage (5.40/5.42+) is recommended.
- The profile and fact collection scripts use only Perl core modules.
- Root is not needed for planning. The skill formats nothing and runs no
  `emerge`; it only creates a validated JSON plan.

### Install from a release

Download `gentoo-install-skills-1.0.0.tar.gz` and `SHA256SUMS` from the
release page, check the sum and unpack the archive into the project root:

```sh
sha256sum -c SHA256SUMS
mkdir my-gentoo-profile
tar -xzf gentoo-install-skills-1.0.0.tar.gz --strip-components=1 -C my-gentoo-profile
cd my-gentoo-profile
ls skills scripts
```

Unpacking with `--strip-components=1` gives the `skills/` and `scripts/`
structure directly. You can also unpack the archive normally: a directory
`gentoo-install-skills-1.0.0/` with the same structure appears.

### Quick start

Run commands from the project root.

```sh
# 1. Profile skill self-check
perl scripts/gentoo_profile.pl --check

# 2. Collect computer facts if system_info.json is missing
perl scripts/collect_system_info.pl --out system_info.json

# 3. Download or update the local wiki.gentoo.org
perl scripts/fetch_gentoo_wiki.pl
perl scripts/fetch_gentoo_wiki.pl --update

# 4. Ask questions and build the profile
perl scripts/gentoo_profile.pl --interactive --out gentoo_profile.json

# 5. Validate the ready profile
perl scripts/gentoo_profile.pl --validate gentoo_profile.json

# 6. Generate a full install bundle for this computer
perl scripts/gentoo_generate_install.pl \
  --profile gentoo_profile.json \
  --system-info system_info.json \
  --out gentoo-install-bundle
```

The skills `skills/gentoo-prepare-data/SKILL.md`,
`skills/gentoo-install-profile/SKILL.md` and
`skills/gentoo-install-generate/SKILL.md` describe the process for an agent:
self-check, questions via `ask_user`, error handling, saving JSON and
generating scripts/settings (minimal XFCE, panel, Ubuntu fonts, Vim wallpapers,
zram, NetworkManager, Bluetooth, etc.).

### Scripts

#### `scripts/gentoo_profile.pl`

- `--check` — self-check: Perl, modules, Gentoo, permissions, network,
  `system_info` and the local wiki (`--wiki-dir DIR`, default `gentoo_wiki_pl_md/`).
- `--interactive` — terminal questions and JSON writing.
- `--answers FILE|-` — answers as JSON from a file or STDIN.
- `--out FILE` — output profile (default `gentoo_profile.json`).
- `--system-info FILE` — imported `system_info.json`.
- `--collector FILE` — path to `collect_system_info.pl`.
- `--wiki-dir DIR` — local wiki directory (or `GENTOO_WIKI_DIR`).
- `--force` — overwrite an existing profile.
- `--force-collect` — rebuild `system_info.json`.
- `--allow-offline` — do not treat missing network as an error (planning only).
- `--validate FILE` — validate an existing profile.

#### `scripts/collect_system_info.pl`

Collects CPU, memory, disk, network, firmware and locale data into JSON
(schema 1). Options: `--out FILE`, `--stdout`, `--compact`, `--version`, `--help`.

#### `scripts/fetch_gentoo_wiki.pl`

Writes wiki.gentoo.org articles to `gentoo_wiki_pl_md/` relative to the current
directory. Without options it downloads missing articles. `--update` compares
article timestamps with the `updated` field in local files and updates changed
pages. On first run it installs dependencies into `scripts/local/` via `cpanm`.
On `403` you can pass a browser cookie: `GENTOO_COOKIE='name=value'`.

### Checks and development

```sh
make syntax      # perl -c for all scripts
make test        # smoke tests on fixtures, no network needed
make release     # build dist/gentoo-install-skills-1.0.0.tar.gz and SHA256SUMS
```

The Docker image is only for CI and demos: it cannot see host disks and is
not suitable for a real Gentoo install.

```sh
docker build -t gentoo-install-skills:ci .
docker run --rm gentoo-install-skills:ci
```

### Release

The version is stored in tag `v1.0.0` (SemVer). GitHub Actions on a tag runs
tests, builds the archive and `SHA256SUMS`, then creates a GitHub Release with
these files. Manually:

```sh
sh scripts/build-release.sh v1.0.0
sha256sum -c dist/SHA256SUMS
```

Sign the tag with a GPG key (`git tag -s v1.0.0`). Secrets and cookies never
enter the repository or archive.

### Gentoo overlay

`overlay/` contains a ready overlay template with the ebuild
`app-admin/gentoo-install-skills`. It is not included in the release archive.
After publishing the release, copy `overlay/` to a separate repository and
create `Manifest` on a Gentoo system with the command from `overlay/README.md`.

### License

MIT. Author: Valerii Dundukov aka chicagoist
&lt;chicagoist@users.noreply.github.com&gt;. See `LICENSE`.

