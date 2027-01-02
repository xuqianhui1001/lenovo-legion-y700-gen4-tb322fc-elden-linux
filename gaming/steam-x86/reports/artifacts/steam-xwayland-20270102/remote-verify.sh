set -u
USR=$1; SECS=$2; DISPN=$3; OUTPUT=$4; GEOMETRY=$5; DEV_OUT=$6
H=$(getent passwd "$USR" | cut -d: -f6)
UIDN=$(id -u "$USR")
XDG=/run/user/$UIDN
WL=wayland-0
STEAM=$H/.local/share/Steam
LOG=$DEV_OUT/run-logs
mkdir -p "$LOG"; chown -R "$USR:$USR" "$LOG"
asuser() { runuser -u "$USR" -- env HOME="$H" XDG_RUNTIME_DIR="$XDG" WAYLAND_DISPLAY="$WL" \
	DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG/bus" PATH=/usr/local/bin:/usr/bin:/bin "$@"; }
dpms() { cat /sys/class/drm/card0-DSI-1/dpms 2>/dev/null || true; }
blpow() { cat /sys/class/backlight/*/bl_power 2>/dev/null | tr '\n' ' '; }

echo "== 0. precheck =="
echo "screen_before dpms=$(dpms) bl_power=$(blpow)"
asuser timeout 8 gdbus call --session --dest org.gnome.ScreenSaver \
	--object-path /org/gnome/ScreenSaver --method org.gnome.ScreenSaver.SetActive false >/dev/null 2>&1 || true
sleep 4
echo "screen_wake dpms=$(dpms) bl_power=$(blpow)"
if [ "$(dpms)" != "On" ]; then
	echo "wake_failed=1"; exit 5
fi

# 清掉可能残留的旧进程
for p in steamwebhelper steam Xwayland; do pkill -u "$USR" -x "$p" 2>/dev/null || true; done
pkill -u "$USR" -f "http.server 8080" 2>/dev/null || true
rm -f /tmp/.X11-unix/X${DISPN#:} 2>/dev/null || true
sleep 1

# 本地 feed（Steam 自带 updater 直连 CDN 报 http error 0；已证本地 feed 路径）
FEED_DIR=$DEV_OUT/work/feed
FEED_URL=""
FEED_PID=""
if [ -f "$FEED_DIR/steam_client_steamdeck_stable_linuxarm64" ]; then
	setsid runuser -u "$USR" -- env HOME="$H" XDG_RUNTIME_DIR="$XDG" WAYLAND_DISPLAY="$WL" \
		python3 -m http.server 8080 --bind 127.0.0.1 --directory "$FEED_DIR" >"$LOG/feed.log" 2>&1 &
	FEED_PID=$!
	for i in $(seq 1 40); do
		curl -fsS -o /dev/null http://127.0.0.1:8080/ 2>/dev/null && break
		sleep 0.25
	done
	if curl -fsS -o /dev/null http://127.0.0.1:8080/ 2>/dev/null; then
		FEED_URL=http://127.0.0.1:8080
	else
		echo "feed_server_failed=1"
	fi
fi
echo "feed_url=$FEED_URL"

echo "== 1. launch =="
: > "$LOG/launcher.log"
if [ -n "$FEED_URL" ]; then
	setsid runuser -u "$USR" -- env HOME="$H" XDG_RUNTIME_DIR="$XDG" WAYLAND_DISPLAY="$WL" \
		DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG/bus" PATH=/usr/local/bin:/usr/bin:/bin \
		STEAM_XWAYLAND_LOG_DIR="$LOG" \
		bash "$DEV_OUT/steam-xwayland-launch.sh" --display "$DISPN" --output "$OUTPUT" \
		--geometry "$GEOMETRY" -- -console -overridepackageurl "$FEED_URL" >>"$LOG/launcher.log" 2>&1 &
else
	setsid runuser -u "$USR" -- env HOME="$H" XDG_RUNTIME_DIR="$XDG" WAYLAND_DISPLAY="$WL" \
		DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG/bus" PATH=/usr/local/bin:/usr/bin:/bin \
		STEAM_XWAYLAND_LOG_DIR="$LOG" \
		bash "$DEV_OUT/steam-xwayland-launch.sh" --display "$DISPN" --output "$OUTPUT" \
		--geometry "$GEOMETRY" -- -console >>"$LOG/launcher.log" 2>&1 &
fi
LPID=$!
echo "launcher_pid=$LPID start=$(date -u +%FT%TZ)"

wait_login=0; stable=0; t=0; shot=0
while [ "$t" -lt "$SECS" ]; do
	sleep 10; t=$((t + 10))
	s=$(pgrep -u "$USR" -c -x steam 2>/dev/null); s=${s:-0}
	w=$(pgrep -u "$USR" -c -x steamwebhelper 2>/dev/null); w=${w:-0}
	xl=$(pgrep -u "$USR" -c -x Xwayland 2>/dev/null); xl=${xl:-0}
	login=$(grep -c "WaitingForCredentials - OK" "$STEAM/logs/steamui_login.txt" 2>/dev/null); login=${login:-0}
	br=$(grep -c "BrowserReady" "$STEAM/logs/steamui_html.txt" 2>/dev/null); br=${br:-0}
	echo "-- t=$t steam=$s webhelper=$w xwayland=$xl waiting_login=$login browser_ready=$br"
	if [ "$shot" = 0 ] && [ "${login:-0}" -ge 1 ]; then
		asuser timeout 20 grim "$LOG/steam-shot.png" 2>"$LOG/grim.err" || true
		sz=$(stat -c%s "$LOG/steam-shot.png" 2>/dev/null || echo 0)
		echo "screenshot=$LOG/steam-shot.png bytes=$sz"
		shot=1
	fi
	if [ "${login:-0}" -ge 1 ] && [ "$w" -ge 3 ]; then
		stable=$((stable + 1))
		[ "$stable" -ge 2 ] && break
	else
		stable=0
	fi
done

echo "== 2. snapshots =="
asuser xwininfo -display "$DISPN" -root -tree >"$LOG/xwininfo.txt" 2>&1 || true
echo "windows_named_steam=$(grep -ci steam "$LOG/xwininfo.txt" 2>/dev/null || echo 0)"
if [ "$shot" = 0 ]; then
	asuser timeout 20 grim "$LOG/steam-shot.png" 2>"$LOG/grim.err" || true
	echo "screenshot_late bytes=$(stat -c%s "$LOG/steam-shot.png" 2>/dev/null || echo 0)"
fi
echo "-- login state tail:"
tail -3 "$STEAM/logs/steamui_login.txt" 2>/dev/null || true
echo "-- compat registration:"
grep -h "Registering tool\|Loaded manifest for tool" "$STEAM/logs/compat_log.txt" 2>/dev/null | tail -4 || true
echo "-- bootstrap log tail:"
tail -5 "$STEAM/logs/bootstrap_log.txt" 2>/dev/null || true
echo "-- crash matches:"
grep -rliE "sigsegv|core dumped" "$LOG/launcher.log" "$STEAM/logs/"*.txt 2>/dev/null | head -5 || echo 0
echo "steam_binary=$(stat -c%s "$STEAM/steamrtarm64/steam" 2>/dev/null || echo 0)"
du -sh "$STEAM" 2>/dev/null

echo "== 3. teardown =="
for p in steamwebhelper steam; do pkill -u "$USR" -x "$p" 2>/dev/null || true; done
sleep 2
pkill -u "$USR" -x Xwayland 2>/dev/null || true
pkill -u "$USR" -f "http.server 8080" 2>/dev/null || true
[ -n "$FEED_PID" ] && kill "$FEED_PID" 2>/dev/null || true
kill "$LPID" 2>/dev/null || true
sleep 1
asuser timeout 8 gdbus call --session --dest org.gnome.ScreenSaver \
	--object-path /org/gnome/ScreenSaver --method org.gnome.ScreenSaver.SetActive true >/dev/null 2>&1 || true
sleep 4
d=$(dpms); b=$(blpow)
echo "screen_after dpms=$d bl_power=$b"
if [ "$d" = "Off" ]; then echo "screen_teardown=PASS"; else echo "screen_teardown=FAIL"; fi
