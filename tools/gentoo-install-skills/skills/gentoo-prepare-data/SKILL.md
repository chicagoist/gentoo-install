---
name: gentoo-prepare-data
description: Prepares input data for the gentoo-install-profile skill on a base Gentoo system with internet access. Runs collect_system_info.pl for system_info.json and fetch_gentoo_wiki.pl for a local wiki.gentoo.org snapshot in gentoo_wiki_pl_md/, then checks the result.
---

# Skill: prepare data for Gentoo installation

## Purpose

The skill prepares two inputs for the `gentoo-install-profile` skill:

1. `system_info.json` — computer facts via `collect_system_info.pl`.
2. `gentoo_wiki_pl_md/` — a local copy of wiki.gentoo.org via `fetch_gentoo_wiki.pl`.

The skill **installs nothing, does not format disks and does not run emerge**. It only collects and checks data in the project directory.

The main working directory is the project root (it contains `scripts/`, `skills/`, `system_info.json`, `gentoo_wiki_pl_md/`).

## Hard rules

- Perl: stable Perl from Portage, version 5.36+. For own checks use only core modules (`JSON::PP`, `Getopt::Long`, `File::Spec`, `IO::Socket::INET`).
- Do not skip self-check errors. On error, stop and show it to the user.
- Do not overwrite an existing `system_info.json` without explicit user confirmation. Do not rebuild an externally imported file.
- On first launch `scripts/fetch_gentoo_wiki.pl` installs the needed CPAN modules into `scripts/local` via `cpanm`. This is the only allowed environment change. If `cpanm` is not found, stop and show the install command.
- Network access to `wiki.gentoo.org:443` and `www.gentoo.org:443` is required.
- Do not delete or move `gentoo_wiki_pl_md/` without user consent. Download and update articles only through `scripts/fetch_gentoo_wiki.pl`.
- Do not put passwords, cookies or keys in files or the report. Pass `GENTOO_COOKIE` only through an environment variable.

## Files

- `scripts/collect_system_info.pl` — collects computer facts and writes `system_info.json`.
- `scripts/fetch_gentoo_wiki.pl` — downloads and updates the local wiki.gentoo.org in `gentoo_wiki_pl_md/`.
- `system_info.json` — collection result (or an imported file).
- `gentoo_wiki_pl_md/` — Markdown articles from wiki.gentoo.org (about 3600+ files).
- `scripts/local/` — local CPAN dependencies installed by `scripts/fetch_gentoo_wiki.pl`.
- `skills/gentoo-install-profile/` — the skill that uses this data.

## Step 1. Self-check before starting

Check the environment and files:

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

Rules:

- `[ERROR]`: no Perl 5.36+, no script, no network, directory not writable — stop.
- `[WARN]`: `system_info.json` or `gentoo_wiki_pl_md/` already exists — do not overwrite, ask the user.
- Before a long wiki download, check that `wiki.gentoo.org:443` is reachable.

## Step 2. Computer facts (`collect_system_info.pl`)

If `system_info.json` already exists (imported from outside or collected earlier):

```sh
perl -MJSON::PP -e 'local $/; my $d = decode_json(<>); die "bad JSON/schema\n" unless ref $d eq "HASH" && ($d->{meta}{schema_version} // 0) == 1; print "system_info OK\n"' system_info.json
```

Do not rebuild this file. If the user asks to rebuild, warn about overwrite and get confirmation.

If `system_info.json` is missing:

```sh
perl scripts/collect_system_info.pl --out system_info.json
```

Then check the file:

```sh
perl -MJSON::PP -e 'local $/; my $d = decode_json(<>); die "bad JSON/schema\n" unless ref $d eq "HASH" && ($d->{meta}{schema_version} // 0) == 1; print "system_info OK: " . ($d->{meta}{hostname} // "?") . "\n"' system_info.json
```

To rebuild into another file without overwriting, use `--out system_info.new.json`, then pass it to the `gentoo-install-profile` skill via `--system-info`.

## Step 3. Local wiki.gentoo.org (`fetch_gentoo_wiki.pl`)

The script reads wiki.gentoo.org and writes Markdown to `gentoo_wiki_pl_md/` relative to the current directory. Run it from the project root:

```sh
perl scripts/fetch_gentoo_wiki.pl
```

Behavior:

- by default it downloads only missing articles and skips already downloaded ones;
- for fresh article versions, run the date-based update:

```sh
perl scripts/fetch_gentoo_wiki.pl --update
```

`--update` asks the wiki for article timestamps, compares them with the `updated` field in local files and rewrites changed pages.

- on first launch the script installs modules in `scripts/local`; this can take time;
- on `403 Access denied`, stop and ask the user to pass a browser cookie via `GENTOO_COOKIE='name=value'`;
- downloading thousands of articles takes long: if needed, run in the background and watch the log;
- do not stop the write without a reason; a second run downloads the rest.

Check the local snapshot:

```sh
test -d gentoo_wiki_pl_md && echo "wiki dir OK" || echo "wiki dir MISSING"
ls gentoo_wiki_pl_md/*.md | wc -l
find gentoo_wiki_pl_md -name '*.md' -printf '%T@ %p\n' | sort -n | tail -1
for f in "Handbook_AMD64.md" "Installation.md" "Binary package guide.md" "Portage.md" "Power management.md"; do
  test -f "gentoo_wiki_pl_md/$f" && echo "OK   $f" || echo "MISS $f"
done
```

Expected result:

- the directory exists with several thousand files;
- key pages are present;
- the newest file is not older than 30 days. If older — this is a warning; offer `--update`, but run it only with user consent.

If the directory is missing or empty — run `perl scripts/fetch_gentoo_wiki.pl`. If the network is unavailable — stop with an error.

## Step 4. Check the link and pass to `gentoo-install-profile`

After collecting both inputs, run the profile skill check:

```sh
perl scripts/gentoo_profile.pl --check
```

It checks Perl, network, `system_info.json` and the local wiki (`gentoo_wiki_pl_md/`; you can set `--wiki-dir DIR` or `GENTOO_WIKI_DIR`). On `ERROR` (local wiki missing or empty) — return to Step 3. On `PASS` (with or without warnings), hand over to the `gentoo-install-profile` skill and give the paths:

- `system_info.json` — computer facts;
- `gentoo_wiki_pl_md/` — local wiki for checking packages, profiles, kernel and install steps.

Final report to the user: Perl version, network availability, `system_info.json` source (import or collection), wiki article count, age of the newest file, missing key pages, `--check` result.

## Typical errors

| Error | What to do |
|---|---|
| `Perl ... is older than 5.036` | update `dev-lang/perl` |
| `wiki.gentoo.org:443 FAIL` | check DNS, proxy, firewall; without network, stop |
| `collect_system_info.pl not found` | return to the project root or set `--collector` |
| `invalid JSON in system_info.json` | do not use the file; rebuild with the collector or get another import |
| `cpanm not found` | install `App::cpanminus` or install modules with the shown command |
| `403 Access denied` | pass `GENTOO_COOKIE='name=value'` from a browser |
| `Local wiki mirror is missing or empty` | run `perl scripts/fetch_gentoo_wiki.pl` from the project root |
| outdated wiki warning | offer `perl scripts/fetch_gentoo_wiki.pl --update`; run only with user consent |
