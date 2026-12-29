# Changelog

All notable changes to this project are documented in this file.
The format is based on Keep a Changelog, and the project uses Semantic Versioning.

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
