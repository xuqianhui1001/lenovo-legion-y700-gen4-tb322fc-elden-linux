#!/bin/bash
# steam-arm64-restore.sh — 恢复设备侧原生 ARM64 Steam 树 + Proton-CachyOS 部署
# （G3-A/G3-B 前置；不启动 GUI、不登录 Steam；真登录/2FA 属人项）
#
# 由 dev-lease 包住调用（本脚本不自行取锁）：
#   dev-lease run gaming:steam-restore -s y700 -- \
#     bash gaming/steam-x86/scripts/steam-arm64-restore.sh [选项]
#
# 选项：
#   --user NAME       设备桌面用户（默认 xuqianhui1001）
#   --proton PATH     主机侧 Proton-CachyOS arm64 tar.xz（默认 out/g3-steam-dl/ 下最新）
#   --no-proton       只恢复 Steam 树，不推 Proton
#   --full-feed       设备侧拉全量 linuxarm64 feed（供 -overridepackageurl 本地更新）
#   --evidence DIR    主机侧证据目录（默认 .../reports/artifacts/steam-restore-<date>）
#   --out DIR         设备侧工作目录（默认 ~/g3-steam）
#   --dry-run         只打印将执行的步骤
#
# 设备侧落点（均在用户 home 内，删 ~/.local/share/Steam ~/.steam ~/g3-steam 即回退）：
#   ~/g3-steam/{work/feed/...,steam-runtime-steamrt-arm64.tar.xz,logs}
#   ~/.local/share/Steam/{steamrtarm64/steam,compatibilitytools.d/<proton>}
set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
TAB=${TAB:-root@192.168.7.1}
USR=xuqianhui1001
PROTON=""
NO_PROTON=0
FULL_FEED=0
OUT=""
EVID=""
DRY=0
while [ $# -gt 0 ]; do
	case "$1" in
	--user) USR=$2; shift 2 ;;
	--proton) PROTON=$2; shift 2 ;;
	--no-proton) NO_PROTON=1; shift ;;
	--full-feed) FULL_FEED=1; shift ;;
	--evidence) EVID=$2; shift 2 ;;
	--out) OUT=$2; shift 2 ;;
	--dry-run) DRY=1; shift ;;
	-h|--help) sed -n '2,22p' "$0"; exit 0 ;;
	*) echo "unknown arg: $1" >&2; exit 2 ;;
	esac
done
[ -n "$EVID" ] || EVID="$REPO_ROOT/gaming/steam-x86/reports/artifacts/steam-restore-$(date -u +%Y%m%d)"
mkdir -p "$EVID"
SSH="ssh -o BatchMode=yes -o ConnectTimeout=10 $TAB"
RT_TAR=steam-runtime-steamrt-arm64.tar.xz
MANIFEST_NAME=steam_client_steamdeck_stable_linuxarm64
CDN=https://client-update.steamstatic.com
RT_BASE=https://repo.steampowered.com/steamrt3c/images/latest-public-stable

if [ "$NO_PROTON" = 0 ] && [ -z "$PROTON" ]; then
	PROTON=$(ls -1t "$REPO_ROOT"/out/g3-steam-dl/proton-cachyos-*-arm64.tar.xz 2>/dev/null | head -1)
fi
PROTON_BASE=""
PROTON_SHA512=""
if [ "$NO_PROTON" = 0 ]; then
	[ -n "$PROTON" ] && [ -s "$PROTON" ] || { echo "MISSING Proton tar on host: $PROTON" >&2; exit 2; }
	PROTON_BASE=$(basename "$PROTON")
	PROTON_SHA512=$(sha512sum "$PROTON" | awk '{print $1}')
fi

if [ "$DRY" = 1 ]; then
	echo "[dry] device downloads on $TAB as $USR:"
	echo "[dry]   $CDN/$MANIFEST_NAME -> ~/g3-steam/work/feed/"
	echo "[dry]   seed package from manifest -> ~/g3-steam/work/feed/"
	echo "[dry]   $RT_BASE/$RT_TAR -> ~/g3-steam/$RT_TAR"
	echo "[dry] bootstrap: HOME=/home/$USR bash ~/g3-steam/bootstrap-user.sh ~/g3-steam/work ~/g3-steam/$RT_TAR"
	[ "$FULL_FEED" = 1 ] && echo "[dry] full feed: python3 ~/g3-steam/fetch-feed.py ~/g3-steam/work (≈1.6 GB)"
	[ "$NO_PROTON" = 0 ] && echo "[dry] push $PROTON_BASE -> ~/g3-steam/ and extract into ~/.local/share/Steam/compatibilitytools.d/"
	echo "[dry] evidence=$EVID"
	printf 'screen_teardown=N/A\nscreen_teardown_reason=dry-run（不碰设备）\n'
	exit 0
fi

H=$($SSH "getent passwd $USR | cut -d: -f6" 2>/dev/null)
[ -n "$H" ] || { echo "cannot resolve home for $USR on $TAB" >&2; exit 2; }
DEV_OUT=${OUT:-$H/g3-steam}
timeout -k 5 60 $SSH "mkdir -p '$DEV_OUT/work/feed' '$DEV_OUT/logs' && chown -R $USR:$USR '$DEV_OUT'" ||
	{ echo "prepare $DEV_OUT FAILED" >&2; exit 3; }

timeout -k 5 60 scp -q -o BatchMode=yes "$SCRIPT_DIR/steam/bootstrap-user.sh" \
	"$TAB:$DEV_OUT/bootstrap-user.sh" || { echo "push bootstrap FAILED" >&2; exit 3; }
if [ "$FULL_FEED" = 1 ]; then
	timeout -k 5 60 scp -q -o BatchMode=yes "$SCRIPT_DIR/steam/fetch-feed.py" \
		"$TAB:$DEV_OUT/fetch-feed.py" || { echo "push fetch-feed FAILED" >&2; exit 3; }
fi
if [ "$NO_PROTON" = 0 ]; then
	echo "== push $PROTON_BASE ($(stat -c%s "$PROTON") B) =="
	timeout -k 10 600 scp -q -o BatchMode=yes "$PROTON" "$TAB:$DEV_OUT/$PROTON_BASE" ||
		{ echo "push Proton FAILED" >&2; exit 3; }
fi
$SSH "chown -R $USR:$USR '$DEV_OUT'"

cat > "$EVID/remote-restore.sh" <<'REMOTE'
set -u
USR=$1; DEV_OUT=$2; PROTON_BASE=$3; PROTON_SHA512=$4; FULL_FEED=$5
RT_TAR=steam-runtime-steamrt-arm64.tar.xz
MANIFEST_NAME=steam_client_steamdeck_stable_linuxarm64
CDN=https://client-update.steamstatic.com
RT_BASE=https://repo.steampowered.com/steamrt3c/images/latest-public-stable
H=$(getent passwd "$USR" | cut -d: -f6)
UIDN=$(id -u "$USR")
asuser() { runuser -u "$USR" -- env HOME="$H" XDG_RUNTIME_DIR="/run/user/$UIDN" "$@"; }

echo "== 1. device-side fetch (Steam CDN) =="
asuser env DEV_OUT="$DEV_OUT" RT_TAR="$RT_TAR" MANIFEST_NAME="$MANIFEST_NAME" CDN="$CDN" RT_BASE="$RT_BASE" \
	bash -s <<'FETCH'
set -eu
cd "$DEV_OUT"
[ -s "work/feed/$MANIFEST_NAME" ] || curl -fsSL --retry 5 --retry-delay 2 --max-time 120 -o "work/feed/$MANIFEST_NAME" "$CDN/$MANIFEST_NAME"
python3 - "work/feed/$MANIFEST_NAME" <<'PY' > seed.info
import re, sys
text = open(sys.argv[1], errors="ignore").read()
m = re.search(r'"bins_linuxarm64_linuxarm64"\s*\{([^}]*)\}', text)
b = m.group(1)
f = lambda k: (re.search(r'"' + k + r'"\s+"([^"]+)"', b) or [None, ""])[1]
print(f("file"), f("sha2"), f("size"))
PY
read -r seed sha size < seed.info
echo "seed=$seed size=$size"
if [ -s "work/feed/$seed" ] && echo "$sha  work/feed/$seed" | sha256sum -c - >/dev/null 2>&1; then
	echo "cached work/feed/$seed"
else
	curl -fsSL --retry 5 --retry-delay 2 --max-time 900 -o "work/feed/$seed" "$CDN/$seed"
fi
echo "$sha  work/feed/$seed" | sha256sum -c -
curl -fsSL --retry 5 --max-time 60 -o rt.tag "$RT_BASE/../latest-public-stable.txt"
curl -fsSL --retry 5 --max-time 60 -o rt.SHA256SUMS "$RT_BASE/SHA256SUMS"
exp=$(awk -v f="$RT_TAR" '$2==f || $2=="*"f {print $1}' rt.SHA256SUMS)
if [ -s "$RT_TAR" ] && echo "$exp  $RT_TAR" | sha256sum -c - >/dev/null 2>&1; then
	echo "cached $RT_TAR"
else
	curl -fsSL --retry 5 --retry-delay 2 --max-time 600 -o "$RT_TAR" "$RT_BASE/$RT_TAR"
fi
[ -n "$exp" ] || { echo "runtime not in SHA256SUMS" >&2; exit 1; }
echo "$exp  $RT_TAR" | sha256sum -c -
FETCH

if [ "$FULL_FEED" = 1 ]; then
	echo "== 1b. full feed fetch (device) =="
	asuser timeout -k 10 1200 python3 "$DEV_OUT/fetch-feed.py" "$DEV_OUT/work"
	echo "feed_bytes=$(du -sb "$DEV_OUT/work/feed" | cut -f1)"
fi

echo "== 2. bootstrap ~/.local/share/Steam =="
asuser timeout -k 10 900 bash "$DEV_OUT/bootstrap-user.sh" "$DEV_OUT/work" "$DEV_OUT/$RT_TAR"

STEAM="$H/.local/share/Steam"
echo "== 3. verify tree =="
ls -l "$STEAM/steamrtarm64/steam"
du -sh "$STEAM"
sha256sum "$STEAM/steamrtarm64/steam" "$DEV_OUT/$RT_TAR" "$DEV_OUT/work/feed"/bins_linuxarm64_linuxarm64.zip.*

if [ -n "$PROTON_BASE" ]; then
	echo "== 4. deploy Proton =="
	echo "$PROTON_SHA512  $DEV_OUT/$PROTON_BASE" | sha512sum -c -
	mkdir -p "$STEAM/compatibilitytools.d"
	tar -xJf "$DEV_OUT/$PROTON_BASE" -C "$STEAM/compatibilitytools.d"
	chown -R "$USR:$USR" "$STEAM/compatibilitytools.d"
	vdf=$(find "$STEAM/compatibilitytools.d" -maxdepth 2 -name compatibilitytool.vdf | head -1)
	[ -n "$vdf" ] || { echo "ERROR: compatibilitytool.vdf missing" >&2; exit 1; }
	echo "proton_vdf=$vdf"
	ls -la "$STEAM/compatibilitytools.d"
	du -sh "$STEAM/compatibilitytools.d"
else
	echo "== 4. Proton skipped =="
fi
echo "restore_ok=1"
REMOTE

echo "== run restore on $TAB as $USR =="
timeout -k 10 1800 $SSH "bash -s -- '$USR' '$DEV_OUT' '$PROTON_BASE' '$PROTON_SHA512' '$FULL_FEED'" \
	< "$EVID/remote-restore.sh" 2>&1 | tee "$EVID/run.log"
rc=${PIPESTATUS[0]}
if [ "$rc" -ne 0 ] || ! grep -q '^restore_ok=1$' "$EVID/run.log"; then
	echo "remote restore FAILED rc=$rc (see $EVID/run.log)" >&2
	exit 4
fi
{
	echo "host_utc=$(date -u +%FT%TZ)"
	echo "device_target=$TAB user=$USR dev_out=$DEV_OUT"
	grep -E '^(seed=|feed_bytes=|proton_vdf=|restore_ok=|packages=)' "$EVID/run.log" || true
} > "$EVID/summary.txt"
printf 'screen_teardown=N/A\nscreen_teardown_reason=chroot/user home restore（未启动 GUI、未切屏、无屏态变更）\n'
