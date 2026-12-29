# Copyright 2026 Valerii Dundukov aka chicagoist
# Distributed under the terms of the MIT license

EAPI=8

DESCRIPTION="Skills and scripts for planning a Gentoo install profile"
HOMEPAGE="https://github.com/chicagoist/gentoo-install-skills"
SRC_URI="https://github.com/chicagoist/gentoo-install-skills/releases/download/v${PV}/${P}.tar.gz"

S="${WORKDIR}/${P}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"
IUSE=""

RDEPEND=">=dev-lang/perl-5.36"
BDEPEND=""

src_install() {
	insinto /usr/share/gentoo-install-skills
	doins -r skills scripts
	exeinto /usr/share/gentoo-install-skills/scripts
	doexe scripts/gentoo_profile.pl scripts/collect_system_info.pl scripts/fetch_gentoo_wiki.pl
	dodoc README.md CHANGELOG.md
}
