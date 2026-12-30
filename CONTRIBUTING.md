# Как участвовать в проекте / How to contribute

[Русский](#как-участвовать-в-проекте) | [English](#how-to-contribute)

## Как участвовать в проекте

### Документация

- Пишите на русском языке простыми предложениями.
- Каждая инструкция должна начинаться с требований и заканчиваться
  проверкой результата.
- Для команд указывайте, что должно появиться на экране. Если точный вывод
  зависит от версии, опишите признак успеха словами.
- Не обещайте поведение, которое не проверялось. Если шаг не проверен на
  реальном компьютере, напишите об этом прямо.
- Ссылки на файлы делайте относительными и проверяйте после перемещения
  файлов.

## Скрипты

- Не переименовывайте существующие скрипты без необходимости: на их имена
  ссылаются документация и другие скрипты.
- Новые скрипты для T430 называйте с окончанием `_T430.sh` или `_T430.pl`.
- Проверяйте синтаксис перед коммитом:

```sh
for f in vm-demo/scripts/*.sh; do bash -n "$f" || exit 1; done
for f in vm-demo/scripts/*.pl collect_system_info.pl \
    tools/gentoo-install-skills/scripts/gentoo_profile.pl \
    tools/gentoo-install-skills/scripts/collect_system_info.pl; do
    perl -c "$f" || exit 1
done
sh tools/gentoo-install-skills/tests/smoke.sh
```

- Скрипты, которые меняют диск, должны:
  - проверять, что диск не смонтирован;
  - печатать понятные шаги `### ...` и `==> ...`;
  - завершаться кодом 1 при ошибке;
  - печатать итоговую метку успеха (`T430_DESKTOP_INSTALL_OK`,
    `T430_REAL_INSTALL_OK` и т. п.).

## Коммиты и pull request

- Один коммит — одно логическое изменение.
- В сообщении коммита коротко объясните, зачем изменение.
- Приложите к pull request описание проверок: какие команды запускали и что
  увидели. Если проверка не выполнялась, укажите это.

## Безопасность

Не добавляйте в репозиторий пароли, ключи, токены, большие образы дисков и
архивы кеша. Большие сторонние файлы храните отдельно (например, в GitHub
Releases) и описывайте их загрузку в документации.

---

## How to contribute

### Documentation

- Write in simple sentences. Keep Russian and English versions in sync.
- Each guide must start with requirements and end with a result check.
- For commands, state what should appear on the screen. If the exact output
  depends on the version, describe the success sign in words.
- Do not promise behavior that was not tested. If a step was not checked on
  a real computer, say so directly.
- Use relative links to files and check them after moving files.

### Scripts

- Do not rename existing scripts without a reason: documentation and other
  scripts refer to their names.
- Name new T430 scripts with the suffix `_T430.sh` or `_T430.pl`.
- Check syntax before a commit:

```sh
for f in vm-demo/scripts/*.sh; do bash -n "$f" || exit 1; done
for f in vm-demo/scripts/*.pl collect_system_info.pl \
    tools/gentoo-install-skills/scripts/gentoo_profile.pl \
    tools/gentoo-install-skills/scripts/collect_system_info.pl; do
    perl -c "$f" || exit 1
done
sh tools/gentoo-install-skills/tests/smoke.sh
```

- Scripts that change a disk must:
  - check that the disk is not mounted;
  - print clear steps `### ...` and `==> ...`;
  - exit with code 1 on error;
  - print a final success marker (`T430_DESKTOP_INSTALL_OK`,
    `T430_REAL_INSTALL_OK`, etc.).

### Commits and pull requests

- One commit — one logical change.
- In the commit message, briefly explain why the change is needed.
- In a pull request, describe the checks: which commands you ran and what
  you saw. If a check was not run, say so.

### Security

Do not add passwords, keys, tokens, large disk images or cache archives to
this repository. Store large third-party files separately (for example in GitHub
Releases) and describe their download in the documentation.

