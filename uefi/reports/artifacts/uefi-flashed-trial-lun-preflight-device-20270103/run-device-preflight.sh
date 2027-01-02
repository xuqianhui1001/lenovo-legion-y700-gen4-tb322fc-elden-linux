#!/bin/bash
# 只读实机复核：uefi-flashed-trial.sh --preflight-only（Linux 侧 LUN 闸 + 块尺寸预检，不进 fastboot/不写盘）
set -u
ROOT=$(cd "$(dirname "$0")/../../../.." && pwd)
A="$ROOT/uefi/reports/artifacts/uefi-flashed-trial-lun-preflight-device-20270103"
TRIAL="$ROOT/uefi/mu-silicium/scripts/uefi-flashed-trial.sh"
IMG="$A/probe.img"
SSHQ="-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
ssh $SSHQ root@192.168.7.1 'rm -f /tmp/partlun.py' >/dev/null 2>&1 || true
rm -f "$A/results.txt"
run_pf() {
	local part=$1 outdir="$A/preflight-$1" rc
	rm -rf "$outdir"
	"$TRIAL" --preflight-only --part "$part" --slot b --image "$IMG" --label "verify-$part" --outdir "$outdir" >"$A/preflight-$part.out" 2>&1
	rc=$?
	echo "$part preflight-only rc=$rc verdict=$(cat "$outdir/verdict.txt" 2>/dev/null)" >> "$A/results.txt"
}
run_pf recovery_b
run_pf boot_b
run_pf misc
ssh $SSHQ root@192.168.7.1 'bash -s' >"$A/sysfs-readback.txt" 2>&1 <<'EOS'
echo "uname=$(uname -r) host=$(hostname) date=$(date -Is)"
for p in recovery_b boot_b misc dtbo_a; do
  d=$(readlink -f /dev/disk/by-partlabel/$p)
  sz=$(blockdev --getsize64 "$d" 2>&1)
  sys=$(readlink -f /sys/class/block/$(basename "$d") 2>&1)
  echo "$p -> $d size=$sz sysfs=$sys"
done
for p in recovery_b boot_b misc dtbo_a; do
  d=$(readlink -f /dev/disk/by-partlabel/$p)
  python3 /tmp/partlun.py check-label --label "$p" --dev "$d" 2>&1
  echo "check-label $p rc=$?"
done
echo "-- 反例：用 boot_b 标签核对 misc 节点（应 rc=4 拒绝）"
python3 /tmp/partlun.py check-label --label boot_b --dev "$(readlink -f /dev/disk/by-partlabel/misc)" 2>&1
echo "mismatch rc=$?"
EOS
cat "$A/results.txt"
