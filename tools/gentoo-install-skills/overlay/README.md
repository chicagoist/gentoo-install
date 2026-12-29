# Gentoo overlay template

This directory is a ready overlay skeleton for the package
`app-admin/gentoo-install-skills`. It is not included in the upstream release
tarball.

## Use

1. Publish the GitHub repository and the `v1.0.0` release with the tarball
   `gentoo-install-skills-1.0.0.tar.gz`. The ebuild `SRC_URI` expects the URL
   `https://github.com/chicagoist/gentoo-install-skills/releases/download/v1.0.0/gentoo-install-skills-1.0.0.tar.gz`.
   Change the URL in the ebuild if your repository path differs.
2. Copy this directory to a separate repository (for example
   `chicagoist/gentoo-overlay`) and push it.
3. Generate the manifest on a Gentoo system:

   ```sh
   dev-util/pkgcheck --fix  # optional
   ebuild app-admin/gentoo-install-skills/gentoo-install-skills-1.0.0.ebuild manifest
   ```

4. Add the overlay on the target system:

   ```sh
   eselect repository add gentoo-install-skills git https://github.com/chicagoist/gentoo-overlay.git
   emerge --sync gentoo-install-skills
   emerge -a app-admin/gentoo-install-skills
   ```

The scripts are installed in `/usr/share/gentoo-install-skills/`. Run them from
the project directory that contains `system_info.json` and `gentoo_wiki_pl_md/`:

```sh
perl /usr/share/gentoo-install-skills/scripts/gentoo_profile.pl --check
```

`fetch_gentoo_wiki.pl` needs `dev-perl/HTTP-CookieJar` and
`Text::MediaWiki::Parser >= 0.002` in the system Perl (or run it from a writable
copy of the release archive so its `scripts/local` auto-install can work).
