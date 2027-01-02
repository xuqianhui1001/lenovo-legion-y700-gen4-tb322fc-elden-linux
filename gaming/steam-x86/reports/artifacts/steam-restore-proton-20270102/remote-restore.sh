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
