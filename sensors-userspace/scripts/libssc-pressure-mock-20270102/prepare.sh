#!/bin/bash
# Host-only preparation for the pressure reclose mock A/B. No device access.
# Required env:
#   LIBSSC_SRC  local libssc clone containing commit cbc7175
#   WORK        new empty work directory (arms/builds/guest root go here)
#   PKG_CONFIG_PATH, PATH  host glib/qmi-glib/libprotobuf-c dev packages (protoc-c)
set -euo pipefail
export LC_ALL=C.UTF-8
sc=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$sc/../../.." && pwd)
src=${LIBSSC_SRC:?path to local libssc git clone}
work=$(realpath -m "${WORK:?new work directory}")
base_commit=cbc717593c6f7b8c3c1c8cf7530803e750ed3e65
[[ ! -e $work ]]
mkdir -p "$work"

git -c advice.detachedHead=false clone -qn --no-local "$src" "$work/base"
git -C "$work/base" checkout -q --detach "$base_commit"
git -C "$work/base" apply "$sc/mock-pressure.patch"
cp -a "$work/base" "$work/clear"
git -C "$work/clear" update-index --refresh
git -C "$work/clear" apply --index --whitespace=error \
    "$repo/sensors-userspace/patches/libssc-close-retry-20270102/clear-report-id.patch"

for arm in base clear; do
    meson setup "$work/build-$arm" "$work/$arm" -Dwerror=true > "$work/$arm.log" 2>&1
    ninja -C "$work/build-$arm" >> "$work/$arm.log" 2>&1
done

cc_flags=$(pkg-config --cflags glib-2.0 gio-2.0 gobject-2.0 qmi-glib libprotobuf-c)
# Link against the base arm's library, then override via LD_LIBRARY_PATH per run.
libdir=$(pkg-config --variable=libdir qmi-glib)
gcc -O2 -Wall -Wextra -Werror \
    -I"$work/base/src" -I"$work/base/data" -I"$work/build-base/data" \
    $cc_flags "-Wl,-rpath-link,$libdir" "$sc/probe.c" "$work/build-base/src/libssc.so.2" \
    $(pkg-config --libs qmi-glib glib-2.0 gobject-2.0 gio-2.0) -ldl -o "$work/probe"

{
    echo "# libssc pressure reclose mock build $(date -u +%FT%TZ)"
    echo "upstream commit: $base_commit"
    echo "clear-report-id patch sha256: $(sha256sum "$repo/sensors-userspace/patches/libssc-close-retry-20270102/clear-report-id.patch" | cut -d' ' -f1)"
    echo "mock-pressure patch sha256: $(sha256sum "$sc/mock-pressure.patch" | cut -d' ' -f1)"
    echo "probe source sha256: $(sha256sum "$sc/probe.c" | cut -d' ' -f1)"
    echo "job.sh sha256: $(sha256sum "$sc/job.sh" | cut -d' ' -f1)"
    echo "base libssc.so.2 sha256: $(sha256sum "$work/build-base/src/libssc.so.2" | cut -d' ' -f1)"
    echo "clear libssc.so.2 sha256: $(sha256sum "$work/build-clear/src/libssc.so.2" | cut -d' ' -f1)"
    echo "probe sha256: $(sha256sum "$work/probe" | cut -d' ' -f1)"
    echo "packages:"
    pkg-config --modversion glib-2.0 qmi-glib libprotobuf-c qrtr-glib
} > "$work/build-info.txt"
cat "$work/build-info.txt"
