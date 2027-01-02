#!/bin/bash
# hexagonrpcd-patched.sh — 重建 /usr/local/bin/hexagonrpcd-patched（SSC 传感器 served-root + 可写 overlay）
#
# 源   : 上游 linux-msm/hexagonrpc @ 3702396 + 5 枚 clean-rework 补丁
#        （kernel/hexagonrpc/sensors/drafts/hexagonrpc-pr31-rework-20261226/patch/，
#         等价 head 0caaeaa31937a8d00b4007464b22090920ed8e74 / tree a5d10ac…）
# 产物 : device/out/hexagonrpcd-patched/hexagonrpcd-patched.static
#        aarch64 release，静态链入 libhexagonrpc（仅在构建副本里 shared_library→library，不改补丁）
#        sha256 4bc00e33c03e67e3996eb55968dacd96fceff5e13b3b02536e8906a58d40a22b（151144 B）
# 依据 : kernel/sensors/reports/hexagonrpc-pr31-rework-device-20261226.md（attach/restore 已上机 PASS）
#
# 用法: bash packaging/elden-userland/build/hexagonrpcd-patched.sh [--dry-run]
#   HEXAGONRPC_SRC=<已克隆的上游 git 树> 可避免重新 clone（须含 base commit 3702396）
set -euo pipefail
. "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
parse_args "$@"
REPO=$(repo_root)
DEV=$(device_root)

BASE=${HEXAGONRPC_BASE:-3702396}
PATCHDIR="$REPO/../kernel/hexagonrpc/sensors/drafts/hexagonrpc-pr31-rework-20261226/patch"
CROSS="$REPO/packaging/elden-userland/build/hexagonrpcd-patched.aarch64.ini"
OUTROOT=$DEV/out/hexagonrpcd-patched
SRC=${HEXAGONRPC_SRC:-$OUTROOT/src}
URL=${HEXAGONRPC_URL:-https://github.com/linux-msm/hexagonrpc.git}

need_file "$CROSS"
need_file "$PATCHDIR/0001-hexagonrpcd-interface-apps_std-declare-the-file-meth.patch"
need_file "$PATCHDIR/0002-hexagonrpcd-listener-raise-the-encoded-input-buffer-.patch"
need_file "$PATCHDIR/0003-hexagonrpcd-listener-reply-to-invalid-requests-and-k.patch"
need_file "$PATCHDIR/0004-hexagonrpcd-host-the-writable-overlay-in-the-mapped-.patch"
need_file "$PATCHDIR/0005-hexagonrpcd-serve-undeclared-registry-entries-and-no.patch"
need meson meson
need ninja ninja-build
need aarch64-linux-gnu-gcc gcc-aarch64-linux-gnu

note "源 $SRC（base $BASE + 5 补丁）；产物 device/out/hexagonrpcd-patched/hexagonrpcd-patched.static（aarch64 static-lib）"
if [ ! -d "$SRC/.git" ]; then
	run git clone --no-checkout "$URL" "$SRC"
fi
run rm -rf "$OUTROOT/src-tree" "$OUTROOT/build"
run mkdir -p "$OUTROOT/src-tree"
run sh -c "git -C '$SRC' archive '$BASE' | tar -x -C '$OUTROOT/src-tree'"
# 注意：src-tree 位于父仓库工作树内，`git -C src-tree apply` 会按父仓根解析路径并静默跳过；
# 这里用 patch -p1 -d 直接打到 src-tree。
for _p in "$PATCHDIR"/000[1-5]-*.patch; do
	run sh -c "cd '$OUTROOT/src-tree' && patch -p1 --no-backup-if-mismatch < '$_p'"
done
# 上游把 libhexagonrpc 写成 shared_library()，-Ddefault_library=static 不影响它；
# 仅在构建副本里改成静态 library()（与上机验证件的构建方式逐字一致，不改补丁/提交）。
run sh -c "sed -i \"s/shared_library('hexagonrpc'/library('hexagonrpc'/\" '$OUTROOT/src-tree/libhexagonrpc/meson.build'"
run meson setup "$OUTROOT/build" "$OUTROOT/src-tree" \
	--cross-file "$CROSS" -Dbuildtype=release -Ddefault_library=static \
	-Dlibexecdir=lib -Dprefix=/usr
run ninja -C "$OUTROOT/build"
run install -D -m 755 "$OUTROOT/build/hexagonrpcd/hexagonrpcd" \
	"$OUTROOT/hexagonrpcd-patched.static"
if [ "$DRY_RUN" = 0 ]; then
	run sh -c "file '$OUTROOT/hexagonrpcd-patched.static'; sha256sum '$OUTROOT/hexagonrpcd-patched.static'; readelf -d '$OUTROOT/hexagonrpcd-patched.static' | grep NEEDED"
fi
finish hexagonrpcd-patched
