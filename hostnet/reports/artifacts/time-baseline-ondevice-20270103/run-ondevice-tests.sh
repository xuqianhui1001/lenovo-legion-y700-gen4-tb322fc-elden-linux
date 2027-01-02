#!/bin/bash
# 2027-01-03 hostnet time-baseline on-device cold-boot verification.
# Run under dev-lease (exclusive) so the device is not shared while rebooting.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../../.." && pwd)
DC="$ROOT/device/scripts/device-ctl"
LOG="$HERE/run.log"
: > "$LOG"
export S_TIMEOUT=30
say() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" | tee -a "$LOG"; }
dev() { "$DC" ssh "$@" 2>/dev/null | tr -d '\r'; }
dev_all() { "$DC" ssh "$@" 2>&1 | tr -d '\r'; }

get_boot_id() {
	dev 'cat /proc/sys/kernel/random/boot_id' | grep -oE '[0-9a-f]{8}-[0-9a-f-]{27}' | tail -1
}

reboot_and_wait() {
	local old="$1" label="$2" t=0 out
	say "[$label] reboot old_boot=$old"
	dev 'sync; systemctl reboot --no-block' >/dev/null 2>&1 || true
	sleep 8
	while [ "$t" -lt 180 ]; do
		out=$(get_boot_id)
		if [ -n "$out" ] && [ "$out" != "$old" ]; then
			say "[$label] new boot_id=$out after ~$((t + 8))s"
			return 0
		fi
		sleep 3; t=$((t + 3))
	done
	say "[$label] ERROR reboot/boot_id timeout"
	return 1
}

wait_time_sync() {
	local label="$1" t=0 st
	while [ "$t" -lt 240 ]; do
		st=$(dev 'printf "%s " "$(systemctl is-active time-sync.service 2>/dev/null)"; systemctl is-active elden-time-baseline.service 2>/dev/null' | tail -1)
		case "$st" in
			inactive*inactive*|failed*inactive*|inactive*failed*|failed*failed*)
				say "[$label] units settled at +${t}s: $st"; return 0 ;;
		esac
		sleep 3; t=$((t + 3))
	done
	say "[$label] WARN units not settled after 240s: $st"
	return 1
}

clock_delta() {
	local h d
	h=$(date +%s)
	d=$(dev 'date +%s' | grep -E '^[0-9]{10,}$' | tail -1)
	if [ -n "$d" ]; then say "clock: host_epoch=$h device_epoch=$d delta_s=$((d - h))"; else say "clock: device epoch unavailable"; fi
}

wait_route() {
	local label="$1" t=0 r
	while [ "$t" -lt 90 ]; do
		r=$(dev 'ip route show default; ip -6 route show default' | head -2)
		if [ -n "$r" ]; then say "[$label] default route up at +${t}s: $r"; return 0; fi
		sleep 3; t=$((t + 3))
	done
	say "[$label] WARN no default route after 90s"
	return 1
}

wait_ntp_sync() {
	local label="$1" t=0 s
	while [ "$t" -lt 120 ]; do
		s=$(dev 'timedatectl show -p NTPSynchronized --value' | tail -1)
		if [ "$s" = yes ]; then say "[$label] NTPSynchronized=yes at +${t}s"; return 0; fi
		sleep 5; t=$((t + 5))
	done
	say "[$label] WARN NTPSynchronized=$s after 120s"
	return 1
}

collect_boot() {
	local label="$1"
	local out="$HERE/$label.txt"
	: > "$out"
	{
		echo "=== collect $label at $(date -u +%FT%TZ)"
		echo "=== identity/time/uptime"
		dev_all 'date -u; date +%s; cat /proc/sys/kernel/random/boot_id; uptime'
		echo "=== failed units"
		dev_all 'systemctl --failed --no-pager'
		echo "=== unit state"
		dev_all 'systemctl show -p Id -p Type -p ActiveState -p SubState -p Result -p ExecMainStatus -p ActiveEnterTimestamp -p InactiveEnterTimestamp time-sync.service elden-time-baseline.service chrony.service'
		echo "=== timedate"
		dev_all 'timedatectl show'
		echo "=== net"
		dev_all 'ip route; ip -6 route; nmcli -t device status'
		echo "=== /run/time-sync.log"
		dev_all 'cat /run/time-sync.log'
		echo "=== /run/elden-time-baseline.log"
		dev_all 'cat /run/elden-time-baseline.log'
		echo "=== journal boot markers"
		dev_all "journalctl -b -o short-iso --no-pager | grep -E 'Reached target (multi-user|graphical)\\.target|Startup finished|time-sync\\.service|elden-time-baseline\\.service|hostnet-tb-fixture' | tail -60"
		echo "=== analyze blame"
		dev_all 'systemd-analyze blame | head -15'
		echo "=== analyze critical-chain"
		dev_all 'systemd-analyze critical-chain graphical.target 2>/dev/null | head -30'
	} >>"$out" 2>&1
	clock_delta | tee -a "$out"
}

cleanup_fixture() {
	say "cleanup fixture unit/rules/hosts"
	dev_all 'systemctl disable hostnet-tb-fixture.service 2>/dev/null || true; systemctl stop --no-block hostnet-tb-fixture.service 2>/dev/null || true; sleep 1; pkill -f /usr/local/sbin/hostnet-tb-fixture-server.py 2>/dev/null || true; systemctl kill -s KILL hostnet-tb-fixture.service 2>/dev/null || true' >>"$LOG"
	dev_all '/usr/local/sbin/hostnet-tb-fixture-rules.sh down 2>/dev/null || true; iptables -D OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true; ip6tables -D OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true; sed -i "/# hostnet-tb-fixture$/d" /etc/hosts; rm -f /etc/systemd/system/hostnet-tb-fixture.service /usr/local/sbin/hostnet-tb-fixture-rules.sh /usr/local/sbin/hostnet-tb-fixture-server.py; systemctl daemon-reload; systemctl reset-failed hostnet-tb-fixture.service 2>/dev/null || true' >>"$LOG"
}

CLEANUP_NEEDED=0
WIFI_OFF_NEEDED=0
trap 'if [ "$CLEANUP_NEEDED" = 1 ]; then cleanup_fixture; fi; if [ "$WIFI_OFF_NEEDED" = 1 ]; then say "trap restore wifi"; dev_all "nmcli radio wifi on" >>"$LOG"; fi' EXIT

say "=== step 1: deploy scripts ==="
dev_all 'sha256sum /usr/local/sbin/time-sync.sh /usr/local/sbin/elden-time-baseline.sh /usr/lib/systemd/system/elden-time-baseline.service' >>"$HERE/00-pre-deploy-sha.txt"
"$DC" put "$ROOT/hostnet/scripts/time-sync.sh" /usr/local/sbin/time-sync.sh --mode 755 --owner root:root >>"$LOG" 2>&1 || say "ERROR put time-sync"
"$DC" put "$ROOT/hostnet/scripts/elden-time-baseline.sh" /usr/local/sbin/elden-time-baseline.sh --mode 755 --owner root:root >>"$LOG" 2>&1 || say "ERROR put baseline"
# unit should already match repo; push only if differs
RUNIT="$ROOT/distro/rootfs/debian/units-extra/elden-time-baseline.service"
lsha=$(sha256sum "$RUNIT" | awk '{print $1}')
dsha=$(dev 'sha256sum /usr/lib/systemd/system/elden-time-baseline.service' | grep -oE '^[0-9a-f]{64}')
if [ "$lsha" != "$dsha" ]; then
	say "baseline unit device sha $dsha != repo $lsha; deploying"
	"$DC" put "$RUNIT" /usr/lib/systemd/system/elden-time-baseline.service --mode 644 --owner root:root >>"$LOG" 2>&1 || say "ERROR put unit"
else
	say "baseline unit already matches repo sha $lsha"
fi
dev_all 'sh -n /usr/local/sbin/time-sync.sh && sh -n /usr/local/sbin/elden-time-baseline.sh && systemctl daemon-reload && sha256sum /usr/local/sbin/time-sync.sh /usr/local/sbin/elden-time-baseline.sh /usr/lib/systemd/system/elden-time-baseline.service' >>"$HERE/00-post-deploy-sha.txt"

say "=== step 2: captive portal cold boot ==="
# ensure clean before arming fixture
dev_all 'systemctl stop hostnet-tb-fixture.service 2>/dev/null || true; iptables -D OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true; ip6tables -D OUTPUT -p udp --dport 123 -j DROP 2>/dev/null || true; sed -i "/# hostnet-tb-fixture$/d" /etc/hosts' >>"$LOG"
"$DC" put "$HERE/fixture-rules.sh" /usr/local/sbin/hostnet-tb-fixture-rules.sh --mode 755 --owner root:root >>"$LOG" 2>&1
"$DC" put "$HERE/fixture-server.py" /usr/local/sbin/hostnet-tb-fixture-server.py --mode 755 --owner root:root >>"$LOG" 2>&1
"$DC" put "$HERE/hostnet-tb-fixture.service" /etc/systemd/system/hostnet-tb-fixture.service --mode 644 --owner root:root >>"$LOG" 2>&1
dev_all 'systemctl daemon-reload && systemctl enable hostnet-tb-fixture.service && systemctl is-enabled hostnet-tb-fixture.service' >>"$LOG"
CLEANUP_NEEDED=1
dev_all 'echo "=== pre-captive"; ip route; iptables -S OUTPUT; cat /etc/hosts' >>"$HERE/01-pre-captive.txt"
old=$(get_boot_id)
reboot_and_wait "$old" captive || { say "captive reboot failed"; exit 1; }
wait_time_sync captive
sleep 2
dev_all 'echo "=== fixture active/rules/hosts"; systemctl is-active hostnet-tb-fixture.service; iptables -S OUTPUT; ip6tables -S OUTPUT; grep hostnet-tb-fixture /etc/hosts; timeout 5 curl -sSI http://mirrors.ustc.edu.cn/debian/ | head -6' >>"$HERE/02-captive-fixture-check.txt"
collect_boot 02-captive-boot

# assertions
if dev 'cat /run/time-sync.log' | grep -q 'http-date rejected: status=302'; then say "ASSERT captive: 302 rejected PASS"; else say "ASSERT captive: 302 rejected FAIL"; fi
if dev 'cat /run/time-sync.log' | grep -q 'http-date step'; then say "ASSERT captive: no date step FAIL"; else say "ASSERT captive: no date step PASS"; fi
if dev 'cat /run/elden-time-baseline.log' | grep -q '立即让位'; then say "ASSERT captive: baseline yielded PASS"; else say "ASSERT captive: baseline yielded check-log"; fi

say "=== step 3: cleanup fixture + recover network/NTP ==="
cleanup_fixture
CLEANUP_NEEDED=0
dev_all 'echo "=== post-fixture-clean"; systemctl is-enabled hostnet-tb-fixture.service 2>&1 || true; ls -l /etc/systemd/system/hostnet-tb-fixture.service /usr/local/sbin/hostnet-tb-fixture-* 2>&1 || true; iptables -S OUTPUT; ip6tables -S OUTPUT; cat /etc/hosts; ip route' >>"$HERE/03-captive-cleanup.txt"
wait_route "captive-recover" || true
wait_ntp_sync "captive-recover" || true
{
	echo "=== after captive cleanup, $(date -u +%FT%TZ)"
	dev_all 'date -u; date +%s; timedatectl show; chronyc tracking; chronyc sources | head -12; cat /run/time-sync.log'
} >>"$HERE/03-captive-recover.txt"
clock_delta | tee -a "$HERE/03-captive-recover.txt"

say "=== step 4: fully offline cold boot ==="
dev_all 'echo "=== pre-offline"; ip route; iptables -S OUTPUT; cat /etc/hosts' >>"$HERE/04-pre-offline.txt"
old=$(get_boot_id)
dev_all 'nmcli radio wifi off; sleep 3; ip route; ip -6 route; nmcli -t device status' >>"$HERE/04-pre-offline.txt"
WIFI_OFF_NEEDED=1
reboot_and_wait "$old" offline || { say "offline reboot failed"; exit 1; }
wait_time_sync offline
collect_boot 04-offline-boot
{
	echo "=== offline post-boot checks"
	dev_all 'ip route; ip -6 route; nmcli -t device status; cat /run/time-sync.log; cat /run/elden-time-baseline.log'
} >>"$HERE/04-offline-boot.txt"
if dev 'cat /run/time-sync.log' | grep -q 'offline'; then say "ASSERT offline: offline break logged PASS"; else say "ASSERT offline: offline break check-log"; fi
if dev 'cat /run/time-sync.log' | grep -q 'http-date step'; then say "ASSERT offline: no date step FAIL"; else say "ASSERT offline: no date step PASS"; fi

say "=== step 5: restore wifi + recover NTP ==="
dev_all 'nmcli radio wifi on' >>"$LOG"
WIFI_OFF_NEEDED=0
wait_route "offline-recover" || true
sleep 5
wait_ntp_sync "offline-recover" || true
{
	echo "=== after offline restore, $(date -u +%FT%TZ)"
	dev_all 'date -u; date +%s; timedatectl show; chronyc tracking; chronyc sources | head -12; ip route; cat /run/time-sync.log'
} >>"$HERE/05-offline-recover.txt"
clock_delta | tee -a "$HERE/05-offline-recover.txt"

say "=== step 6: final state ==="
{
	echo "=== final state $(date -u +%FT%TZ)"
	dev_all 'sha256sum /usr/local/sbin/time-sync.sh /usr/local/sbin/elden-time-baseline.sh /usr/lib/systemd/system/elden-time-baseline.service; echo ---; systemctl is-enabled time-sync.service elden-time-baseline.service hostnet-tb-fixture.service 2>&1; echo ---; systemctl --failed --no-pager; echo ---; ls -l /etc/systemd/system/hostnet-tb-fixture.service /usr/local/sbin/hostnet-tb-fixture-* 2>&1 || true; echo ---; iptables -S OUTPUT; ip6tables -S OUTPUT; grep hostnet-tb-fixture /etc/hosts || true; echo ---; ip route; nmcli -t device status; timedatectl show'
} >>"$HERE/06-final-state.txt"
say "=== DONE ==="
