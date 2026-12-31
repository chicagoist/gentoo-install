#!/bin/sh
# Smoke tests for gentoo-install-skills. Network is optional: --allow-offline
# keeps the check mode working in CI containers.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

for f in \
    skills/gentoo-install-profile/SKILL.md \
    skills/gentoo-prepare-data/SKILL.md \
    skills/gentoo-install-generate/SKILL.md \
    scripts/gentoo_profile.pl \
    scripts/gentoo_profile_T430.pl \
    scripts/collect_system_info.pl \
    scripts/fetch_gentoo_wiki.pl \
    scripts/gentoo_generate_install.pl \
    scripts/check-package-atoms.pl \
    assets/T430/vim-cheatsheet.png
do
    test -f "$f" || fail "missing $f"
done

for s in gentoo_profile.pl gentoo_profile_T430.pl collect_system_info.pl fetch_gentoo_wiki.pl gentoo_generate_install.pl check-package-atoms.pl; do
    perl -c "scripts/$s" >/dev/null 2>&1 || fail "syntax error in scripts/$s"
done
perl scripts/check-package-atoms.pl --help >/dev/null 2>&1 \
    || fail "check-package-atoms.pl --help failed"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT INT TERM

# collect_system_info.pl must produce a valid schema 1 object.
perl scripts/collect_system_info.pl --stdout > "$TMP/system_info.json" \
    || fail "collect_system_info.pl --stdout failed"
perl -MJSON::PP -e '
    local $/;
    my $d = decode_json(<>);
    die "not an object\n" unless ref $d eq "HASH";
    die "bad schema_version\n" unless ($d->{meta}{schema_version} // 0) == 1;
' "$TMP/system_info.json" || fail "collect_system_info.pl output is invalid JSON/schema"

# Preflight check with fixture inputs.
perl scripts/gentoo_profile.pl --check \
    --system-info tests/fixtures/system_info.json \
    --wiki-dir tests/fixtures/wiki \
    --allow-offline \
    --out "$TMP/profile.json" > "$TMP/check.out" 2>&1 \
    || { cat "$TMP/check.out"; fail "preflight check failed"; }

# Build and validate a profile from fixture answers.
perl scripts/gentoo_profile.pl --answers tests/fixtures/answers.json \
    --system-info tests/fixtures/system_info.json \
    --wiki-dir tests/fixtures/wiki \
    --allow-offline \
    --out "$TMP/profile.json" > "$TMP/build.out" 2>&1 \
    || { cat "$TMP/build.out"; fail "profile build failed"; }

perl scripts/gentoo_profile.pl --validate "$TMP/profile.json" \
    > "$TMP/validate.out" 2>&1 \
    || { cat "$TMP/validate.out"; fail "profile validation failed"; }

# Generate an install bundle from the fixture profile.
perl scripts/gentoo_generate_install.pl --help >/dev/null \
    || fail "gentoo_generate_install.pl --help failed"
perl scripts/gentoo_generate_install.pl \
    --profile "$TMP/profile.json" \
    --system-info tests/fixtures/system_info.json \
    --out "$TMP/bundle" > "$TMP/generate.out" 2>&1 \
    || { cat "$TMP/generate.out"; fail "install bundle generation failed"; }
for f in README.md profile.json scripts/01-partition-format.sh \
    scripts/02-chroot-install.sh scripts/03-desktop-xfce.sh \
    scripts/run-install.sh assets/xfce4-panel.xml assets/xfce4-desktop.xml \
    assets/xsettings.xml assets/ubuntu-fonts.conf assets/set-wallpaper.sh \
    assets/vim-cheatsheet.png assets/vim-cheatsheet-ru.png assets/fastfetch.jsonc
do
    test -f "$TMP/bundle/$f" || fail "bundle is missing $f"
done
for pkg in dev-vcs/git app-editors/vim dev-debug/gdb dev-build/cmake \
    dev-util/pkgconf dev-debug/strace sys-process/lsof; do
    grep -q "$pkg" "$TMP/bundle/scripts/02-chroot-install.sh" \
        || fail "bundle does not install base development tool $pkg"
done
for f in "$TMP/bundle/scripts/"*.sh; do
    bash -n "$f" || fail "generated script has a syntax error: $f"
done
if grep -R '@@' "$TMP/bundle/scripts" "$TMP/bundle/README.md" >/dev/null 2>&1; then
    fail "generated bundle contains unresolved @@ placeholders"
fi

# Generate the XFCE variant and check the required panel packages/assets.
perl -MJSON::PP -e '
    local $/;
    my $p = decode_json(do { open my $fh, "<", $ARGV[0] or die $!; <$fh> });
    $p->{desktop}{environment} = "xfce";
    $p->{desktop}{display_server} = "x11";
    $p->{desktop}{window_manager} = "xfwm4";
    $p->{desktop}{display_manager} = "none";
    $p->{desktop}{terminal} = "xfce4-terminal";
    $p->{desktop}{meta_packages} = [qw(
        xfce-base/xfce4-session xfce-base/xfwm4 xfce-base/xfce4-panel
        xfce-base/xfce4-settings xfce-base/xfce4-appfinder xfce-base/thunar
        x11-terms/xfce4-terminal gnome-extra/nm-applet
        xfce-extra/xfce4-pulseaudio-plugin xfce-extra/xfce4-xkb-plugin
        media-sound/pavucontrol net-wireless/bluez net-wireless/blueman
        media-fonts/ubuntu-font-family
    )];
    open my $out, ">", $ARGV[1] or die $!;
    print {$out} encode_json($p);
' "$TMP/profile.json" "$TMP/xfce-profile.json" \
    || fail "cannot prepare XFCE fixture profile"
perl scripts/gentoo_generate_install.pl \
    --profile "$TMP/xfce-profile.json" \
    --out "$TMP/xfce-bundle" > "$TMP/generate-xfce.out" 2>&1 \
    || { cat "$TMP/generate-xfce.out"; fail "XFCE bundle generation failed"; }
for pkg in media-sound/pavucontrol xfce-extra/xfce4-xkb-plugin \
    net-wireless/blueman gnome-extra/nm-applet media-fonts/ubuntu-font-family \
    xfce-base/xfdesktop app-misc/fastfetch
 do
    grep -q "$pkg" "$TMP/xfce-bundle/scripts/03-desktop-xfce.sh" \
        || fail "XFCE bundle does not install $pkg"
done
grep -q 'systray' "$TMP/xfce-bundle/assets/xfce4-panel.xml" \
    || fail "XFCE panel asset has no systray (network/Bluetooth icons)"
bash -n "$TMP/xfce-bundle/scripts/03-desktop-xfce.sh" \
    || fail "XFCE generated script has a syntax error"

# ThinkPad in system_info must add app-laptop/thinkfan; generic must not.
perl -MJSON::PP -e '
    local $/;
    my $s = decode_json(do { open my $fh, "<", $ARGV[0] or die $!; <$fh> });
    $s->{motherboard} = { product_version => "ThinkPad T430", board_vendor => "LENOVO" };
    open my $out, ">", $ARGV[1] or die $!;
    print {$out} encode_json($s);
' tests/fixtures/system_info.json "$TMP/tp-info.json" \
    || fail "cannot prepare ThinkPad fixture"
perl scripts/gentoo_generate_install.pl \
    --profile "$TMP/xfce-profile.json" \
    --system-info "$TMP/tp-info.json" \
    --out "$TMP/tp-bundle" > "$TMP/generate-tp.out" 2>&1 \
    || { cat "$TMP/generate-tp.out"; fail "ThinkPad bundle generation failed"; }
grep -q 'app-laptop/thinkfan' "$TMP/tp-bundle/scripts/02-chroot-install.sh" \
    || fail "ThinkPad bundle does not install app-laptop/thinkfan"
grep -q "THINKPAD_PKGS=''" "$TMP/xfce-bundle/scripts/02-chroot-install.sh" \
    || fail "non-ThinkPad bundle must leave THINKPAD_PKGS empty"
bash -n "$TMP/tp-bundle/scripts/02-chroot-install.sh" \
    || fail "ThinkPad generated script has a syntax error"

# Missing local wiki must be an error.
if perl scripts/gentoo_profile.pl --check \
    --system-info tests/fixtures/system_info.json \
    --wiki-dir "$TMP/no_such_wiki" \
    --allow-offline \
    --out "$TMP/other.json" >/dev/null 2>&1
then
    fail "check must fail when the local wiki is missing"
fi

# The wiki fetcher must answer --help without network access.
perl scripts/fetch_gentoo_wiki.pl --help >/dev/null \
    || fail "fetch_gentoo_wiki.pl --help failed"

# check-package-atoms.pl must detect a moved package atom (offline fake repo).
mkdir -p "$TMP/repo/dev-debug/gdb" "$TMP/repo/dev-util/pkgconf" "$TMP/repo/profiles" "$TMP/repo/metadata"
printf 'dev-util/gdb dev-util/pkgconf\n' > "$TMP/atoms.txt"
if perl scripts/check-package-atoms.pl --repo "$TMP/repo" "$TMP/atoms.txt" > "$TMP/atoms.out" 2>&1; then
    fail "check-package-atoms.pl must fail on a moved atom"
fi
grep -q 'dev-debug/gdb' "$TMP/atoms.out" \
    || fail "check-package-atoms.pl must suggest the new atom"
printf 'dev-debug/gdb dev-util/pkgconf\n' > "$TMP/atoms-ok.txt"
perl scripts/check-package-atoms.pl --repo "$TMP/repo" "$TMP/atoms-ok.txt" >/dev/null 2>&1 \
    || fail "check-package-atoms.pl must pass on valid atoms"

echo "All smoke tests passed."
