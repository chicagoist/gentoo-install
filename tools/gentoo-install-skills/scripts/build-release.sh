#!/bin/sh
# Build a release tarball and SHA256SUMS from tracked files.
# Usage: scripts/build-release.sh [v1.0.0]
set -eu

VERSION_ARG="${1:-${VERSION:-1.0.0}}"
VERSION="${VERSION_ARG#v}"
NAME="gentoo-install-skills-$VERSION"
TAG="v$VERSION"

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null 2>&1; then
    SRC="$TAG"
    EPOCH="${SOURCE_DATE_EPOCH:-$(git log -1 --format=%ct "$TAG")}"
else
    SRC="HEAD"
    EPOCH="${SOURCE_DATE_EPOCH:-$(git log -1 --format=%ct HEAD)}"
fi

OUT="$ROOT/dist"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT INT TERM

mkdir -p "$OUT" "$TMP/$NAME"

# Include only tracked release files. The overlay and dist are not part of the
# upstream tarball: the overlay references the tarball hash.
git ls-files | while IFS= read -r f; do
    case "$f" in
        overlay/*|dist/*) continue ;;
    esac
    mkdir -p "$TMP/$NAME/$(dirname "$f")"
    cp -p "$f" "$TMP/$NAME/$f"
done

find "$TMP/$NAME" -type f -exec chmod 0644 {} +
chmod 0755 "$TMP/$NAME/scripts/gentoo_profile.pl" \
    "$TMP/$NAME/scripts/gentoo_profile_T430.pl" \
    "$TMP/$NAME/scripts/gentoo_generate_install.pl" \
    "$TMP/$NAME/scripts/collect_system_info.pl" \
    "$TMP/$NAME/scripts/fetch_gentoo_wiki.pl" \
    "$TMP/$NAME/scripts/build-release.sh" \
    "$TMP/$NAME/tests/smoke.sh"

rm -f "$OUT/$NAME.tar.gz" "$OUT/SHA256SUMS"
tar --sort=name --owner=0 --group=0 --numeric-owner \
    --mtime="@$EPOCH" -C "$TMP" -cf - "$NAME" | gzip -n -9 > "$OUT/$NAME.tar.gz"

(
    cd "$OUT"
    sha256sum "$NAME.tar.gz" > SHA256SUMS
)

echo "Built $OUT/$NAME.tar.gz ($SRC)"
cat "$OUT/SHA256SUMS"
