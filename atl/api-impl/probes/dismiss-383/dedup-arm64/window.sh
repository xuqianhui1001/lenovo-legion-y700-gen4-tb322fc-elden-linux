#!/bin/bash
set -euo pipefail
umask 077
. device/scripts/lib-ssh.sh
. device/scripts/lib-device-lock.sh
[[ $DEV_LEASE_MODE == critical && $DEVICE_LOCK_HELD == 1 && $DEVICE_LOCK == "$(unset DEVICE_LOCK; device_lock_path)" && /proc/self/fd/9 -ef "$DEVICE_LOCK" ]]
grep -Eq 'lock:.*FLOCK.*ADVISORY.*WRITE' /proc/self/fdinfo/9
for t in y700 elden "$TAB"; do [[ $(dev-lease serial "$t") == "$DEV_LEASE_SERIAL" && $ELDEN_SERIAL == "$DEV_LEASE_SERIAL" ]]; done
w=$(dirname "$(realpath "$0")")
export DEVICE_CTL_OUT=$w/ctl FB_BIN=/bin/false
[[ ! -e $w/pre && ! -e $w/result ]]
c=device/scripts/device-ctl
base=kernel/build/reports/artifacts/daily-elden-20261231T090126Z/D00/window-baseline.tsv
uts=$(awk '$1=="UTS"{print $2}' "$base")
root=$(awk '$1=="ROOT"{print $2}' "$base")
[[ $uts == *-g0c176e8fd5eb && $root =~ ^/dev/sd[a-z]+[0-9]+$ ]]
digest(){ sha256sum "$1" | cut -c1-64; }
jar=$w/put/api-impl.jar
apk=$w/put/probe.apk
lib=$w/put/candidate-lib.so
stage=$w/put/stage.sh
headless=$w/put/headless.sh
collect=$w/put/collect.awk
[[ $(digest "$jar") == 6a5ddd815abfd2d6241982a5a1d31e3c83551f8d6d39f1e8b89569bb092fb181 ]]
[[ $(digest "$apk") == 38d5ac05389a039652e316377b512d044a59e89cbc3ad8deae6ad4b8344132f4 ]]
[[ $(digest "$lib") == 40eba90f32989cda5138142c88fa804a78c3316271f5a77ad36c5ccaafc390d9 ]]
echo "local_hashes jar=$(digest "$jar") apk=$(digest "$apk") lib=$(digest "$lib") stage=$(digest "$stage") headless=$(digest "$headless") collect=$(digest "$collect")"
who=$($c who)
[[ $who == *'TB322FC/elden'* && $who == *"ssh 目标 : $TAB（"* && $who == *"在线（Linux）  内核=$uts  host=elden"* && $who == *'active槽 : _b'* ]]
printf 'who=TB322FC/elden Linux _b %s\n' "$uts"
readback(){
    "$c" ssh 'set -eu; test "$(tr "\000" " " < /proc/device-tree/compatible)" = "lenovo,elden qcom,sm8750 "; uname -r; uname -m; hostname; head -1 /proc/sys/kernel/random/boot_id; findmnt -nro SOURCE /; head -1 /sys/class/drm/card0-DSI-1/dpms; head -1 /sys/class/backlight/aw99706-backlight/bl_power; sha256sum /opt/atl-arm64/lib/aarch64-linux-gnu/java/dex/android_translation_layer/api-impl.jar | cut -c1-64; sha256sum /opt/atl-arm64/lib/aarch64-linux-gnu/java/dex/android_translation_layer/natives/libtranslation_layer_main.so | cut -c1-64; sha256sum /opt/atl-arm64/bin/android-translation-layer | cut -c1-64; ps -eo comm | grep -cx weston || :; ps -eo comm | grep -cx android-transla || :; ps -eo comm | grep -cx phoc; ps -eo comm | grep -cx phosh; qbootctl -a | head -1; ps -eo pid=,comm= | awk "\$2==\"phoc\" || \$2==\"phosh\" {print \$1}"'
}
readback >"$w/pre"
mapfile -t state <"$w/pre"
boot=${state[3]}
[[ ${#state[@]} == 17 && $boot =~ ^[a-f0-9-]{36}$ && ${state[*]:0:14} == "$uts aarch64 elden $boot $root Off 4 f5f765df9c46a773ca70b9cdc6253c6f2540b6b0724ab040d45bc965b6ad8057 4e950ce5d3326817a2a917ce01213391f74e2773874fab5c760fe5a0af610645 6e4a8bf37a450127e58455ed2a1a60181390f599a74b9bebd4a012636d65eabc 0 0 1 1" && ${state[14]} == *_b* && ${state[15]} =~ ^[0-9]+$ && ${state[16]} =~ ^[0-9]+$ ]]
echo "pre=stock_f5f7/Off4 weston_atl_phoc_phosh=0/0/1/1 boot=$boot slot=${state[14]} pids=${state[15]},${state[16]}"
rc=0
"$c" ssh 'set -eu; test "$(id -u)" = 0; for cmd in weston dbus-run-session runuser timeout stdbuf readelf; do command -v "$cmd" >/dev/null || exit 42; done; test -x /opt/atl-arm64/bin/android-translation-layer || exit 42; cd /opt/atl-arm64/lib/aarch64-linux-gnu/java/dex/android_translation_layer; for f in framework-res.apk ghax.jar gstub.jar natives/libtranslation_layer_main.so; do test -r "$f" || exit 42; printf "resource %s ok\n" "$f"; done; sz=$(stat -c %u /run/user/$(ps -eo uid=,comm= | awk "\$2 == \"phoc\" {print \$1}")/wayland-0 2>/dev/null || :); test -n "$sz"; printf "phoc_socket_owner=%s\n" "$sz"' || rc=$?
if [[ $rc == 42 ]]; then
    echo 'resource_missing before any writes' > "$w/result"
    readback >"$w/end"
    cmp "$w/pre" "$w/end"
    echo no_writes > "$w/restored"
    exit 0
fi
[[ $rc == 0 ]]
read -r d inode < <("$c" ssh 'set -eu; umask 077; d=$(mktemp -d /tmp/d383.XXXXXXXXXXXX); stat -c "%n %d:%i" "$d"')
[[ $d =~ ^/tmp/d383[.][a-zA-Z0-9]{12}$ && $inode =~ ^[0-9]+:[0-9]+$ ]]
printf '%s %s\n' "$d" "$inode" > "$w/tmpdir"
for pair in "$stage:stage.sh" "$headless:headless.sh" "$collect:collect.awk" "$jar:api-impl.jar" "$apk:probe.apk" "$lib:candidate-lib.so"; do
    "$c" put "${pair%:*}" "$d/${pair#*:}" --mode 600
done
rc=0
"$c" ssh "set -eu; test \"\$(stat -c %d:%i $d)\" = '$inode'; cd $d; printf '%s\n' '6a5ddd815abfd2d6241982a5a1d31e3c83551f8d6d39f1e8b89569bb092fb181  api-impl.jar' '38d5ac05389a039652e316377b512d044a59e89cbc3ad8deae6ad4b8344132f4  probe.apk' '40eba90f32989cda5138142c88fa804a78c3316271f5a77ad36c5ccaafc390d9  candidate-lib.so' '$(digest "$stage")  stage.sh' '$(digest "$headless")  headless.sh' '$(digest "$collect")  collect.awk' | sha256sum -c -; LC_ALL=C readelf -h candidate-lib.so | grep -q 'AArch64'; LC_ALL=C readelf -Ws candidate-lib.so | grep -q 'Java_android_app_Dialog_nativeClose'; LC_ALL=C readelf -d candidate-lib.so | grep -q 'RUNPATH.*/opt/atl-arm64/lib/aarch64-linux-gnu/art'; test -x /usr/bin/stdbuf; echo 'native=aarch64 symbol=nativeClose rpath_ok=1 stdbuf=unbuffered' " || rc=$?
[[ $rc == 0 ]] || { echo "preflight_rc=$rc" > "$w/result"; }
if [[ $rc == 0 ]]; then
    echo 'begin stage'
    S_TIMEOUT=70 "$c" ssh "test \"\$(stat -c %d:%i $d)\" = '$inode' && cd $d && sh ./stage.sh $boot $(digest "$apk") $(digest "$headless") $(digest "$collect")" >"$w/events" 2>"$w/stderr" || rc=$?
    echo "stage_rc=$rc" | tee "$w/result"
    case $rc in 0|66|67|68|69) ;; *) echo "unexpected_stage_rc=$rc";; esac
else
    echo "stage_rc=$rc (skipped after preflight failure)" | tee "$w/result"
fi
readback >"$w/post"
cmp "$w/pre" "$w/post"
echo 'post snapshot matches pre'
# Fetch the stopped process's ATL log for independent recount and late-event accounting.
rc_get=0
"$c" get "$d/work/atl.log" "$w/atl.log" >/dev/null 2>"$w/get.stderr" || rc_get=$?
if [[ $rc_get == 0 ]]; then
    LC_ALL=C awk -f "$collect" "$w/atl.log" > "$w/recount"
    if cmp -s "$w/recount" "$w/events"; then
        echo 'recount=stopped-atl-log-equals-fd3-receipt'
    else
        echo 'recount=DIFFERS'
    fi
    LC_ALL=C python3 - "$w/atl.log" "$w/events" <<'PY'
import sys
from pathlib import Path
raw = Path(sys.argv[1]).read_bytes()
rec = Path(sys.argv[2]).read_bytes()
lines = raw.splitlines()
markers = [i for i, l in enumerate(lines, 1) if l.startswith(b'T383 ') or l == b'on_close_request']
end = [i for i, l in enumerate(lines, 1) if l.startswith(b'T383 3 ') and l.endswith(b' end')]
end_at = end[-1] if end else 0
late = sum(1 for l in lines[end_at:] if l.startswith(b'T383 ') or l == b'on_close_request')
fatal_kw = (b'JNI DETECTED', b'NoSuchMethod', b'Fatal signal', b'SIGABRT', b'SIGSEGV', b'Exception in thread')
fatal = sum(1 for l in lines if any(k in l for k in fatal_kw))
nul = sum(1 for l in raw.splitlines() if b'\x00' in l)
print(f'lines={len(lines)} markers={len(markers)} end_at={end_at} tail={len(lines)-end_at} late_markers={late} fatal_kw={fatal} nul_lines={nul} receipt_bytes={len(rec)} receipt_lines={len(rec.splitlines())}')
PY
else
    echo "get_atl_log_rc=$rc_get (log unavailable)"
fi
if [[ -s "$w/events" ]]; then
    rc_chk=0
    env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 -IB atl/api-impl/patches/atl-dismiss-dedup-20270102/check.py "$w/events" || rc_chk=$?
    echo "check_rc=$rc_chk"
else
    echo 'check_rc=no_events'
fi
"$c" ssh "test \"\$(head -1 /proc/sys/kernel/random/boot_id)\" = $boot && test ! -L $d && test \"\$(stat -c %u:%d:%i $d)\" = '0:$inode' && rm -r -- $d && test ! -e $d && test ! -L $d"
echo 'same boot + root owner + dev:ino + non-link; removal rc=0 path=absent'
device/scripts/fixture-screen-teardown.sh --out "$w" --mode na --reason 'private headless Weston only; physical Off/4 read separately'
readback >"$w/end"
cmp "$w/pre" "$w/end"
echo 'restore=3 snapshots byte-identical (pre/post/end) same boot/UTS/slot/root/stock/screen/processes'
echo restored > "$w/restored"
echo 'window_rc=0'
