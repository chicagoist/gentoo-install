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
    scripts/gentoo_profile.pl \
    scripts/collect_system_info.pl \
    scripts/fetch_gentoo_wiki.pl
do
    test -f "$f" || fail "missing $f"
done

for s in gentoo_profile.pl collect_system_info.pl fetch_gentoo_wiki.pl; do
    perl -c "scripts/$s" >/dev/null 2>&1 || fail "syntax error in scripts/$s"
done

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

echo "All smoke tests passed."
