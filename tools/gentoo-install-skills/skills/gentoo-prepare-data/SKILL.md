---
name: gentoo-prepare-data
description: Готовит входные данные для навыка gentoo-install-profile на базовой системе Gentoo с интернетом. Запускает collect_system_info.pl для system_info.json и fetch_gentoo_wiki.pl для локального снимка wiki.gentoo.org в gentoo_wiki_pl_md/, затем проверяет результат.
---

# Навык: подготовка данных для установки Gentoo

## Назначение

Навык готовит два входа для навыка `gentoo-install-profile`:

1. `system_info.json` — факты о компьютере через `collect_system_info.pl`.
2. `gentoo_wiki_pl_md/` — локальную копию wiki.gentoo.org через `fetch_gentoo_wiki.pl`.

Навык **ничего не устанавливает, не форматирует диски и не запускает emerge**. Он только собирает и проверяет данные в каталоге проекта.

Основной каталог работы — корень проекта (там лежат `scripts/`, `skills/`, `system_info.json`, `gentoo_wiki_pl_md/`).

## Жёсткие правила

- Perl: стабильный Perl из Portage, версия 5.36+. Для собственных проверок использовать только модули ядра (`JSON::PP`, `Getopt::Long`, `File::Spec`, `IO::Socket::INET`).
- Не пропускать ошибки самодиагностики. При ошибке остановиться и показать её пользователю.
- Не перезаписывать существующий `system_info.json` без явного подтверждения пользователя. Импортированный извне файл не пересобирать.
- `scripts/fetch_gentoo_wiki.pl` при первом запуске сам ставит нужные CPAN-модули в `scripts/local` через `cpanm`. Это единственное допустимое изменение окружения. Если `cpanm` не найден — остановиться и показать команду установки.
- Сетевой доступ к `wiki.gentoo.org:443` и `www.gentoo.org:443` обязателен.
- Не удалять и не перемещать `gentoo_wiki_pl_md/` без согласия пользователя. Скачивание и обновление статей выполняется только через `scripts/fetch_gentoo_wiki.pl`.
- Не включать в файлы и отчёт пароли, cookie и ключи. `GENTOO_COOKIE` передавать только через переменную окружения.

## Файлы

- `scripts/collect_system_info.pl` — сбор фактов о компьютере, пишет `system_info.json`.
- `scripts/fetch_gentoo_wiki.pl` — загрузка и актуализация локальной wiki.gentoo.org в `gentoo_wiki_pl_md/`.
- `system_info.json` — результат сбора фактов (или импортированный файл).
- `gentoo_wiki_pl_md/` — Markdown-статьи wiki.gentoo.org (около 3600+ файлов).
- `scripts/local/` — локальные CPAN-зависимости, которые ставит `scripts/fetch_gentoo_wiki.pl`.
- `skills/gentoo-install-profile/` — навык, который использует эти данные.

## Шаг 1. Самодиагностика перед началом

Проверить окружение и наличие файлов:

```sh
perl -v | head -2
perl -MJSON::PP -MGetopt::Long -MFile::Spec -MIO::Socket::INET -e 'print "core modules OK\n"'
test -f scripts/collect_system_info.pl && echo "collector OK" || echo "collector MISSING"
test -f scripts/fetch_gentoo_wiki.pl && echo "fetcher OK" || echo "fetcher MISSING"
test -w . && echo "cwd writable OK" || echo "cwd NOT writable"
perl -MIO::Socket::INET -e 'exit(IO::Socket::INET->new(PeerHost=>"wiki.gentoo.org",PeerPort=>443,Proto=>"tcp",Timeout=>5) ? 0 : 1)' \
  && echo "wiki.gentoo.org:443 OK" || echo "wiki.gentoo.org:443 FAIL"
perl -MIO::Socket::INET -e 'exit(IO::Socket::INET->new(PeerHost=>"www.gentoo.org",PeerPort=>443,Proto=>"tcp",Timeout=>5) ? 0 : 1)' \
  && echo "www.gentoo.org:443 OK" || echo "www.gentoo.org:443 FAIL"
```

Правила:

- `[ERROR]`: нет Perl 5.36+, нет скрипта, нет сети, каталог не доступен для записи — остановиться.
- `[WARN]`: уже есть `system_info.json` или `gentoo_wiki_pl_md/` — не перезаписывать, спросить пользователя.
- Перед запуском длинной загрузки wiki проверить, что `wiki.gentoo.org:443` доступен.

## Шаг 2. Факты о компьютере (`collect_system_info.pl`)

Если `system_info.json` уже есть (импортирован извне или собран ранее):

```sh
perl -MJSON::PP -e 'local $/; my $d = decode_json(<>); die "bad JSON/schema\n" unless ref $d eq "HASH" && ($d->{meta}{schema_version} // 0) == 1; print "system_info OK\n"' system_info.json
```

Такой файл не пересобирать. Если пользователь просит пересобрать — предупредить о перезаписи и получить подтверждение.

Если `system_info.json` нет:

```sh
perl scripts/collect_system_info.pl --out system_info.json
```

Затем проверить файл:

```sh
perl -MJSON::PP -e 'local $/; my $d = decode_json(<>); die "bad JSON/schema\n" unless ref $d eq "HASH" && ($d->{meta}{schema_version} // 0) == 1; print "system_info OK: " . ($d->{meta}{hostname} // "?") . "\n"' system_info.json
```

Для пересборки в другой файл без перезаписи использовать `--out system_info.new.json`, затем передать его навыку `gentoo-install-profile` через `--system-info`.

## Шаг 3. Локальная wiki.gentoo.org (`fetch_gentoo_wiki.pl`)

Скрипт читает wiki.gentoo.org и пишет Markdown в `gentoo_wiki_pl_md/` относительно текущего каталога. Запускать из корня проекта:

```sh
perl scripts/fetch_gentoo_wiki.pl
```

Поведение:

- по умолчанию скачивает только недостающие статьи, уже скачанные пропускает;
- если нужны свежие версии статей, запустить обновление по датам:

```sh
perl scripts/fetch_gentoo_wiki.pl --update
```

`--update` запрашивает у wiki метки времени статей, сравнивает их с полем `updated` в локальных файлах и перезаписывает изменившиеся страницы.

- при первом запуске скрипт ставит модули в `scripts/local`; это может занять время;
- при ответе `403 Access denied` остановиться и попросить пользователя передать cookie браузера через `GENTOO_COOKIE='имя=значение'`;
- загрузка тысяч статей идёт долго: при необходимости запускать в фоне и следить за логом;
- не прерывать запись без нужды; повторный запуск докачает оставшееся.

Проверка локального снимка:

```sh
test -d gentoo_wiki_pl_md && echo "wiki dir OK" || echo "wiki dir MISSING"
ls gentoo_wiki_pl_md/*.md | wc -l
find gentoo_wiki_pl_md -name '*.md' -printf '%T@ %p\n' | sort -n | tail -1
for f in "Handbook_AMD64.md" "Installation.md" "Binary package guide.md" "Portage.md" "Power management.md"; do
  test -f "gentoo_wiki_pl_md/$f" && echo "OK   $f" || echo "MISS $f"
done
```

Ожидаемый результат:

- каталог есть, файлов несколько тысяч;
- ключевые страницы на месте;
- самый свежий файл не старше 30 дней. Если старше — это предупреждение; предложить `--update`, но выполнять только с согласия пользователя.

Если каталога нет или он пуст — запустить `perl scripts/fetch_gentoo_wiki.pl`. Если сеть недоступна — остановиться с ошибкой.

## Шаг 4. Проверка связки и передача навыку `gentoo-install-profile`

После сбора обоих входов выполнить проверку навыка профиля:

```sh
perl scripts/gentoo_profile.pl --check
```

Он проверяет Perl, сеть, `system_info.json` и локальную wiki (`gentoo_wiki_pl_md/`, можно задать `--wiki-dir DIR` или `GENTOO_WIKI_DIR`). При `ERROR` локальной wiki нет или она пуста — вернуться к Шагу 3. При `PASS` (с предупреждениями или без) передать управление навыку `gentoo-install-profile` и указать пути:

- `system_info.json` — факты о компьютере;
- `gentoo_wiki_pl_md/` — локальная wiki для сверки пакетов, профилей, ядра и шагов установки.

Итоговый отчёт пользователю: версия Perl, наличие сети, источник `system_info.json` (импорт или сбор), число статей wiki, возраст самого свежего файла, отсутствующие ключевые страницы, результат `--check`.

## Типовые ошибки

| Ошибка | Что делать |
|---|---|
| `Perl ... is older than 5.036` | обновить `dev-lang/perl` |
| `wiki.gentoo.org:443 FAIL` | проверить DNS, прокси, firewall; без сети остановиться |
| `collect_system_info.pl not found` | вернуться в корень проекта или указать `--collector` |
| `invalid JSON in system_info.json` | не использовать файл; пересобрать сборщиком или взять другой импорт |
| `Не найден cpanm` | установить `App::cpanminus` или поставить модули по показанной команде |
| `403 Access denied` | передать `GENTOO_COOKIE='имя=значение'` из браузера |
| `Local wiki mirror is missing or empty` | запустить `perl scripts/fetch_gentoo_wiki.pl` из корня проекта |
| предупреждение об устаревшей wiki | предложить `perl scripts/fetch_gentoo_wiki.pl --update`; выполнять с согласия пользователя |
