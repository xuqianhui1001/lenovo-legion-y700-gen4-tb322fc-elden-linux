#!/usr/bin/env bash
# fetch-proton-arm64.sh — 主机侧取 Proton-CachyOS arm64（SHA512 校验）
# 用法: bash gaming/steam-x86/scripts/fetch-proton-arm64.sh
# 落点: PROTON_DIR（默认 <repo>/out/g3-steam-dl，已被 .gitignore 排除）
# 覆盖: PROTON_TAG / PROTON_ASSET 可切版本（默认见下）
# 注意: 单连接慢，优先 aria2c 16 连接；Steam CDN 物料由 steam-arm64-restore.sh 在设备侧拉取。
set -eu
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
DIR="${PROTON_DIR:-$REPO_ROOT/out/g3-steam-dl}"
mkdir -p "$DIR"
cd "$DIR"

PROTON_TAG="${PROTON_TAG:-cachyos-11.0-20261221-nightly}"
PROTON_ASSET="${PROTON_ASSET:-proton-cachyos-11.0-20261221-base-263-g9eafa992-arm64.tar.xz}"
base="https://github.com/CachyOS/proton-cachyos/releases/download/$PROTON_TAG"
sumfile="${PROTON_ASSET%.tar.xz}.sha512sum"

if [ ! -s "$sumfile" ]; then
	curl -fL --retry 5 --connect-timeout 20 --max-time 120 -o "$sumfile" "$base/$sumfile"
fi
if [ -s "$PROTON_ASSET" ] && sha512sum -c "$sumfile" >/dev/null 2>&1; then
	echo "cached $PROTON_ASSET"
else
	if command -v aria2c >/dev/null 2>&1; then
		aria2c --continue=true -x16 -s16 -k1M --max-connection-per-server=16 \
			--all-proxy="${HTTPS_PROXY:-${https_proxy:-}}" \
			-o "$PROTON_ASSET" "$base/$PROTON_ASSET"
	else
		curl -fL --retry 5 --retry-delay 2 --connect-timeout 20 --max-time 3600 \
			-C - -o "$PROTON_ASSET" "$base/$PROTON_ASSET"
	fi
	sha512sum -c "$sumfile"
fi
ls -lh "$PROTON_ASSET" "$sumfile"
echo "proton_tag=$PROTON_TAG" > proton.version
echo "proton_asset=$PROTON_ASSET" >> proton.version
cat proton.version
printf 'screen_teardown=N/A\nscreen_teardown_reason=host-only asset fetch（不碰设备/无 Linux 面板）\n'
