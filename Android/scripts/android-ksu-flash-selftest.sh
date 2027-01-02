#!/usr/bin/env bash
# android-ksu-flash-selftest.sh — 离线自检 android-ksu-flash.sh 的本地件硬门（不访问任何设备）
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
SUT=$HERE/android-ksu-flash.sh
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# 任何对 fastboot/adb 的调用都会被记录并判失败。
mkdir -p "$TMP/bin"
for b in fastboot adb; do
  printf '#!/bin/sh\necho "%s $*" >>"%s/device-calls.log"\nexit 99\n' "$b" "$TMP" > "$TMP/bin/$b"
  chmod +x "$TMP/bin/$b"
done
export PATH="$TMP/bin:$PATH"

pass=0; fail=0
expect_rc() {
  local desc=$1 want=$2 got
  shift 2
  "$@" >"$TMP/out" 2>&1
  got=$?
  if [ "$got" = "$want" ]; then
    echo "PASS  $desc (rc=$got)"
    pass=$((pass + 1))
  else
    echo "FAIL  $desc: 期望 rc=$want 实得 rc=$got"
    sed 's/^/      /' "$TMP/out"
    fail=$((fail + 1))
  fi
}
expect_out() {
  local desc=$1 pat=$2
  if grep -qE "$pat" "$TMP/out"; then
    echo "PASS  $desc"
    pass=$((pass + 1))
  else
    echo "FAIL  $desc: 输出未匹配 /$pat/"
    sed 's/^/      /' "$TMP/out"
    fail=$((fail + 1))
  fi
}

expect_rc "verify flash 默认现存 KSU 对" 0 bash "$SUT" --verify
expect_out "flash 报告 flag/verify" 'VERIFY_OK|VERIFY-ONLY'
expect_out "flash 命中 SHA-OK 两件" 'SHA-OK VBMETA'
expect_rc "verify --revert 原厂 259" 0 bash "$SUT" --verify --revert
grep -q '^   VERIFY_OK' "$TMP/out" && { echo "PASS  revert VERIFY_OK"; pass=$((pass + 1)); } || { echo "FAIL  revert VERIFY_OK"; fail=$((fail + 1)); }
expect_rc "verify --revert-preksu D1 基线" 0 bash "$SUT" --verify --revert-preksu
grep -q '^   VERIFY_OK' "$TMP/out" && { echo "PASS  preksu VERIFY_OK"; pass=$((pass + 1)); } || { echo "FAIL  preksu VERIFY_OK"; fail=$((fail + 1)); }

expect_rc "缺件硬门拒绝（SRC_VBMETA 覆盖）" 5 env SRC_VBMETA="$TMP/nope.img" bash "$SUT" --verify
expect_out "缺件错误信息" 'MISSING VBMETA'
expect_rc "旧 KSU_PKG 空目录拒绝" 5 env KSU_PKG="$TMP/empty-pkg" bash "$SUT" --verify

mkdir -p "$TMP/fake-aslot"
dd if=/dev/zero of="$TMP/fake-aslot/vbmeta_a.ksu-5d93ba43.img" bs=65536 count=1 status=none
ln -s "$REPO/device/backup/HA2EXB0E-16+512/aslot-clean-20261226/init_boot_a.ksu-e30ce75d.img" \
      "$TMP/fake-aslot/init_boot_a.ksu-e30ce75d.img"
expect_rc "默认件 SHA 不符拒绝" 5 env ASLOT_CLEAN="$TMP/fake-aslot" bash "$SUT" --verify
expect_out "SHA 不符信息" 'SHA-MISMATCH VBMETA'

expect_rc "--verify 与 --apply 互斥" 2 bash "$SUT" --verify --apply
expect_rc "未知参数 rc=2" 2 bash "$SUT" --bogus
expect_rc "--help rc=0" 0 bash "$SUT" --help

if [ -e "$TMP/device-calls.log" ]; then
  echo "FAIL  离线自检期间发生了设备调用："
  sed 's/^/      /' "$TMP/device-calls.log"
  fail=$((fail + 1))
else
  echo "PASS  全程零 fastboot/adb 调用"
  pass=$((pass + 1))
fi

echo "== android-ksu-flash-selftest: pass=$pass fail=$fail"
[ "$fail" = 0 ]
