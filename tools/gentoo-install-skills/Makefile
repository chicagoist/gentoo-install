VERSION ?= 1.0.0

.PHONY: test syntax release

syntax:
	perl -c scripts/gentoo_profile.pl
	perl -c scripts/collect_system_info.pl
	perl -c scripts/fetch_gentoo_wiki.pl

test:
	sh tests/smoke.sh

release:
	sh scripts/build-release.sh v$(VERSION)
