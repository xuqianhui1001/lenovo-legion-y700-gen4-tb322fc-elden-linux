#!/usr/bin/env bash
# Usage: run-boundary.sh LOCAL_LIBSSC_GIT UNPACKED_DEV_USR_INCLUDE [PIN]
# Extracts two files from a pinned libssc commit and runs boundary probes for
# arm A (original FALSE) and arm B (0003 patch, TRUE). Host-only, no device.
set -euo pipefail
repo=$(realpath "${1:?pass a libssc git checkout}")
inc=${2:-/usr/include}
pin=${3:-${LIBSSC_PIN:-cbc717593c6f7b8c3c1c8cf7530803e750ed3e65}}
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
patchfile=$root/kernel/sensors/patches/libssc-20261221/0003-common-block-in-main-context-while-waiting.patch
probe=$here/probe.c
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/A"
git -C "$repo" archive "$pin" src/libssc-common{.c,-private.h} | tar -xf - -C "$work/A"
cp -a "$work/A" "$work/B"
patch --batch --fuzz=0 -d "$work/B" -p1 < "$patchfile"
flags=$(pkg-config --cflags --libs gio-2.0)
read -ra gio <<< "$flags"
echo "source=$pin host=$(uname -m) gio=$(pkg-config --modversion gio-2.0)"
sha256sum "$patchfile" "$probe"
for name in A B; do
    src=$work/$name/src
    cc -O2 -Wall -Wextra -Wno-unused-parameter -I"$src" -I"$inc/libqmi-glib" -I"$inc/libqrtr-glib" \
        -I"$inc/libmbim-glib" "$probe" "$src/libssc-common.c" "${gio[@]}" -o "$work/run$name"
    echo "$name common_sha256=$(sha256sum < "$src/libssc-common.c" | cut -d' ' -f1)"
done
for mode in delayed thread early nested occupied; do
    for name in A B; do
        printf 'mode=%s arm=%s ' "$mode" "$name"
        timeout 5 "$work/run$name" "$mode"
        printf 'mode=%s arm=%s rc=%d\n' "$mode" "$name" "$?"
    done
done
