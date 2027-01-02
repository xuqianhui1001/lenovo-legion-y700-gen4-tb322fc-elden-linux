#!/bin/sh
# Offline source-package preparation and static verification for
# phosh-mobile-settings 0.59.0-1 with gcc-panels enabled.
#
# Usage:
#   sh prepare-source.sh <stage-dir> [--subprojects-from <dir>] [--force]
#
# Uses only device/out/pms-ime-20270102/{orig,debian}.tar.xz, applies Debian
# patch series, then our debian/rules patch.  Never touches a device.
set -eu

SELF_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$SELF_DIR/../../../.." && pwd)
SRC_OUT="${PMS_SRC_OUT:-$ROOT/device/out/pms-ime-20270102}"
PATCH="$SELF_DIR/0001-debian-rules-enable-gcc-panels.patch"
ORIG="$SRC_OUT/phosh-mobile-settings_0.59.0.orig.tar.xz"
DEBIAN="$SRC_OUT/phosh-mobile-settings_0.59.0-1.debian.tar.xz"
ORIG_SHA="7cc9ab37efa218f392f3bc3b02ef621049eb69c6efeba2cb7f4e236c4ab79b89"
DEBIAN_SHA="fa472565ceef0092702fdc78ce6a94d506b4d75db5b359a782197635b78be23e"

say() { printf '%s\n' "$*"; }
die() { printf '!! %s\n' "$*" >&2; exit 1; }

[ $# -ge 1 ] || die "usage: $0 <stage-dir> [--subprojects-from <dir>] [--force]"
STAGE=$1; shift
SUBPROJECTS_FROM=""
FORCE=0
while [ $# -gt 0 ]; do
    case "$1" in
        --subprojects-from) shift; [ $# -ge 1 ] || die "--subprojects-from needs a directory"; SUBPROJECTS_FROM=$1 ;;
        --force) FORCE=1 ;;
        *) die "unknown argument: $1" ;;
    esac
    shift
done

case "$STAGE" in
    /*) ;;
    *) STAGE="$ROOT/$STAGE" ;;
esac

[ -f "$ORIG" ] || die "missing $ORIG (run the Debian source download first)"
[ -f "$DEBIAN" ] || die "missing $DEBIAN"
printf '%s  %s\n' "$ORIG_SHA" "$ORIG" | sha256sum -c - >/dev/null || die "orig tarball sha mismatch"
printf '%s  %s\n' "$DEBIAN_SHA" "$DEBIAN" | sha256sum -c - >/dev/null || die "debian tarball sha mismatch"
say "ok   source tarballs sha256 match Debian 0.59.0-1"

if [ -e "$STAGE" ]; then
    [ "$FORCE" = 1 ] || die "stage dir exists: $STAGE (use --force to recreate)"
    case "$STAGE" in
        "$ROOT"/device/out/pms-ime-20270102/*) rm -rf "$STAGE" ;;
        *) die "refusing to remove stage outside device/out/pms-ime-20270102: $STAGE" ;;
    esac
fi
mkdir -p "$STAGE"
tar -xJf "$ORIG" -C "$STAGE"
SRC="$STAGE/phosh-mobile-settings-0.59.0"
TMPD="$STAGE/.debian-tar"
mkdir -p "$TMPD"
tar -xJf "$DEBIAN" -C "$TMPD"
rm -rf "$SRC/debian"
mv "$TMPD/debian" "$SRC/debian"
rmdir "$TMPD"
[ -d "$SRC/debian/patches" ] || die "stage missing Debian debian/patches/"
say "ok   staged orig + Debian packaging at $SRC"

# Apply Debian's own patch series (0.59.0-1: Disable-language-panel.patch).
SERIES="$SRC/debian/patches/series"
[ -f "$SERIES" ] || die "missing debian/patches/series"
while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    patchfile="$SRC/debian/patches/$line"
    [ -f "$patchfile" ] || die "missing Debian patch $patchfile"
    (cd "$SRC" && patch -p1 --batch --forward < "$patchfile") >/dev/null
    say "ok   applied Debian patch $line"
done < "$SERIES"

# Apply our packaging patch to debian/rules.
(cd "$SRC" && patch -p1 --batch --forward < "$PATCH") >/dev/null
say "ok   applied $(basename "$PATCH")"

# Optional offline subproject vendor copy (g-c-c subproject and its local
# subprojects from an existing T138 build cache).
if [ -n "$SUBPROJECTS_FROM" ]; then
    [ -d "$SUBPROJECTS_FROM/subprojects" ] || die "no subprojects/ under $SUBPROJECTS_FROM"
    for name in g-c-c blueprint-compiler libgxdp gvdb libcellbroadcast; do
        src="$SUBPROJECTS_FROM/subprojects/$name"
        if [ -d "$src" ]; then
            cp -a "$src" "$SRC/subprojects/$name"
            say "ok   vendored subproject $name from $src"
        elif [ "$name" = "g-c-c" ]; then
            die "g-c-c subproject missing under $SUBPROJECTS_FROM/subprojects"
        else
            say "note $name not found in cache (may be optional)"
        fi
    done
fi

# Static acceptance gates.
grep -q -- '-Dgcc-panels=true' "$SRC/debian/rules" || die "debian/rules missing -Dgcc-panels=true"
grep -q "pkg.phosh-mobile-settings.no-gcc-panels" "$SRC/debian/rules" || die "debian/rules missing escape profile"
grep -q "option('gcc-panels', type: 'boolean', value: false" "$SRC/meson.options" || die "unexpected meson.options gcc-panels default"
grep -q "option('gcc-po', type: 'boolean', value: false" "$SRC/meson.options" || die "unexpected meson.options gcc-po default"
grep -q 'MOBILE_SETTINGS_HAVE_GCC_PANELS' "$SRC/meson.build" || die "missing gcc-panels config define"
grep -q 'ms_cc_panels_add_all' "$SRC/src/ms-cc-panels.c" || die "missing ms_cc_panels_add_all"

# Verify Debian #1133781 language panel stays disabled in the patched UI XML.
python3 -I -B - "$SRC/src/ui/ms-window.ui" <<'PY'
import sys, xml.etree.ElementTree as ET
raw = open(sys.argv[1], encoding='utf-8').read()
assert 'https://bugs.debian.org/1133781' in raw, 'missing #1133781 marker'
tree = ET.parse(sys.argv[1])
lang = None
for obj in tree.iter('object'):
    if obj.attrib.get('class') == 'MsLangPanel':
        lang = obj
        break
assert lang is not None, 'MsLangPanel not found'
enabled = lang.findtext('property[@name="enabled"]')
assert enabled == 'False', f'language panel not disabled: {enabled!r}'
print('ok   language panel remains enabled=False with #1133781 marker')
PY

say ""
say "RESULT: PASS"
say "staged tree: $SRC"
say "next (clean Debian arm64 chroot with Build-Depends + gcc-panels deps):"
say "  cd $SRC && DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -us -uc -aarm64"
say "or with existing T138 chroot helper (point --subprojects-from at a T138 cache):"
say "  sudo -n /usr/local/sbin/elden-chroot-build $SRC --name pms-059-gcc-panels --subprojects-from <T138-cache> -- --native-file /build-pms-059-gcc-panels/src/_buildenv/native-pms.ini -Dintrospection=false -Dman=false"
