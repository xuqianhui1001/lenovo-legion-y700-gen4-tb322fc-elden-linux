#!/usr/bin/env bash
# device-x86-probe.sh — 把 glibc aarch64 rootfs 部署到真机并在 chroot 内验证 box64 跑 x86_64 探针
#
# 前置：宿主已跑过 gaming/steam-x86/scripts/host-x86-prefix-rebuild.sh
#      （$X86_OUT_DIR/glibc-rootfs 已含 box64 与 /root/probe-x86_64、/root/probe-dyn-x86_64、
#        /usr/lib/x86_probe/libx86probe.so）。
# 边界：设备侧 CLI 探针（不启 GUI、不改屏态 → screen_teardown=N/A）；需设备独占租约：
#      dev-lease run gaming:<task> -s y700 -- bash gaming/steam-x86/scripts/device-x86-probe.sh
# 用法：
#   EVIDENCE_DIR=gaming/steam-x86/reports/artifacts/<dir> \
#     bash gaming/steam-x86/scripts/device-x86-probe.sh
# 环境变量：
#   DEVICE_SSH       默认 root@192.168.7.1
#   ROOTFS           默认 <repo>/out/glibc-rootfs
#   DEVICE_ROOTFS    默认 /root/glibc-rootfs
#   PROBE_TIMEOUT    默认 60（秒）
#   SKIP_DEPLOY      设 1 跳过传输（复用设备上已有 rootfs）
set -euo pipefail
HERE="$(cd "$(dirname "$0")/../../.." && pwd)"
ROOTFS="${ROOTFS:-$HERE/out/glibc-rootfs}"
DEVICE_SSH="${DEVICE_SSH:-root@192.168.7.1}"
DR="${DEVICE_ROOTFS:-/root/glibc-rootfs}"
EVIDENCE_DIR="${EVIDENCE_DIR:-}"
TIMEOUT_SECS="${PROBE_TIMEOUT:-60}"
SSH=(ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=no "$DEVICE_SSH")

for f in "$ROOTFS/usr/local/bin/box64" "$ROOTFS/root/probe-x86_64" "$ROOTFS/root/probe-dyn-x86_64" "$ROOTFS/usr/lib/x86_probe/libx86probe.so"; do
  [ -e "$f" ] || { echo "missing $f (run host-x86-prefix-rebuild.sh first)" >&2; exit 2; }
done
[ -z "$EVIDENCE_DIR" ] || mkdir -p "$EVIDENCE_DIR"

if [ "${SKIP_DEPLOY:-0}" != 1 ]; then
  echo "== deploy rootfs -> $DEVICE_SSH:$DR"
  PARENT="$(dirname "$ROOTFS")"; BASE="$(basename "$ROOTFS")"
  tar -C "$PARENT" -czf - "$BASE" | "${SSH[@]}" "set -e; mkdir -p '$(dirname "$DR")'; rm -rf '${DR}.tmp'; mkdir -p '${DR}.tmp'; tar -C '${DR}.tmp' --strip-components=1 -xzf -; rm -rf '$DR'; mv '${DR}.tmp' '$DR'; echo deployed"
fi

# 设备侧执行器：ssh 传脚本到设备，脚本内 bind-mount 后 chroot 执行命令
remote_exec() {  # remote_exec <timeout> <cmd...>
  local t="$1"; shift
  "${SSH[@]}" "R='$DR' T='$t' bash -s -- $(printf '%q ' "$@")" <<'EOS'
: "${R:?}" "${T:?}"
for m in /dev /proc /sys /dev/shm /dev/pts /run; do
  [ -d "$R$m" ] || mkdir -p "$R$m"
  mountpoint -q "$R$m" 2>/dev/null || mount --bind "$m" "$R$m" 2>/dev/null || true
done
timeout -k 5 "$T" chroot "$R" /bin/bash -lc 'export HOME=/root BOX64_NOBANNER=1; exec "$@"' _ "$@"
EOS
}

run_remote() {  # run_remote <tag> <cmd...>
  local tag="$1"; shift
  local out err rc
  out="$(mktemp)"; err="$(mktemp)"
  set +e
  remote_exec "$TIMEOUT_SECS" "$@" >"$out" 2>"$err"
  rc=$?
  set -e
  echo "$tag rc=$rc"
  cat "$out"
  if [ -s "$err" ]; then echo "-- stderr ($tag) --" >&2; cat "$err" >&2; fi
  if [ -n "$EVIDENCE_DIR" ]; then
    cp "$out" "$EVIDENCE_DIR/${tag}.stdout.txt"
    cp "$err" "$EVIDENCE_DIR/${tag}.stderr.txt"
    printf '%s\n' "$rc" > "$EVIDENCE_DIR/${tag}.rc.txt"
  fi
  rm -f "$out" "$err"
  LAST_RC=$rc
}

# 设备身份
DEVINFO="$(mktemp)"
set +e
"${SSH[@]}" 'uname -a; echo -n "dt_model="; tr -d "\0" < /proc/device-tree/model 2>/dev/null; echo' >"$DEVINFO" 2>&1
set -e
if [ -n "$EVIDENCE_DIR" ]; then cp "$DEVINFO" "$EVIDENCE_DIR/device-uname.txt"; fi
echo "== device: $(head -1 "$DEVINFO")"; rm -f "$DEVINFO"

# box64 版本（写 stderr，合并捕获）
VER="$(mktemp)"
set +e
remote_exec "$TIMEOUT_SECS" /usr/local/bin/box64 --version >"$VER" 2>&1
set -e
BOX64_VERSION="$(head -1 "$VER")"
echo "box64_version=$BOX64_VERSION"
if [ -n "$EVIDENCE_DIR" ]; then cp "$VER" "$EVIDENCE_DIR/box64-version.txt"; fi
rm -f "$VER"

run_remote probe /usr/local/bin/box64 /root/probe-x86_64
PROBE_RC="$LAST_RC"
run_remote probe-fail /usr/local/bin/box64 /root/probe-x86_64 --fail
PROBE_FAIL_RC="$LAST_RC"
run_remote probe-dyn /usr/local/bin/box64 /root/probe-dyn-x86_64
DYN_RC="$LAST_RC"
run_remote probe-dyn-fail /usr/local/bin/box64 /root/probe-dyn-x86_64 --fail
DYN_FAIL_RC="$LAST_RC"

# 动态 DSO 加载日志（BOX64_LOG=1）：/bin/bash -lc 不覆盖 BOX64_LOG（仅设 HOME/BOX64_NOBANNER 默认值），
# 故通过 ssh 侧 env 传 BOX64_LOG=1 会丢失 → 直接跑 chroot env。
DYN_LOG="$(mktemp)"
set +e
"${SSH[@]}" "R='$DR'; for m in /dev /proc /sys /dev/shm /dev/pts /run; do [ -d \"\$R\$m\" ] || mkdir -p \"\$R\$m\"; mountpoint -q \"\$R\$m\" 2>/dev/null || mount --bind \"\$m\" \"\$R\$m\" 2>/dev/null || true; done; timeout -k 5 '$TIMEOUT_SECS' chroot \"\$R\" env HOME=/root BOX64_NOBANNER=1 BOX64_LOG=1 /usr/local/bin/box64 /root/probe-dyn-x86_64" >/dev/null 2>"$DYN_LOG"
set -e
grep -q 'Using emulated .*libx86probe\.so' "$DYN_LOG" || { echo "box64 log lacks emulated libx86probe.so" >&2; cat "$DYN_LOG" >&2; rm -f "$DYN_LOG"; exit 8; }
if [ -n "$EVIDENCE_DIR" ]; then cp "$DYN_LOG" "$EVIDENCE_DIR/box64-log-dyn-stderr.txt"; fi
rm -f "$DYN_LOG"

if [ -n "$EVIDENCE_DIR" ]; then
  {
    echo "device_ssh=$DEVICE_SSH"
    echo "device_rootfs=$DR"
    echo "box64_version=$BOX64_VERSION"
    echo "box64_sha256=$(sha256sum "$ROOTFS/usr/local/bin/box64" | awk '{print $1}')"
    echo "libprobe_sha256=$(sha256sum "$ROOTFS/usr/lib/x86_probe/libx86probe.so" | awk '{print $1}')"
    echo "dynprobe_sha256=$(sha256sum "$ROOTFS/root/probe-dyn-x86_64" | awk '{print $1}')"
    echo "probe_sha256=$(sha256sum "$ROOTFS/root/probe-x86_64" | awk '{print $1}')"
  } > "$EVIDENCE_DIR/versions.txt"
fi

[ "$PROBE_RC" -eq 0 ] || { echo "probe rc expected 0 got $PROBE_RC" >&2; exit 6; }
[ "$PROBE_FAIL_RC" -eq 7 ] || { echo "probe --fail rc expected 7 got $PROBE_FAIL_RC" >&2; exit 6; }
[ "$DYN_RC" -eq 0 ] || { echo "dyn probe rc expected 0 got $DYN_RC" >&2; exit 6; }
[ "$DYN_FAIL_RC" -eq 7 ] || { echo "dyn probe --fail rc expected 7 got $DYN_FAIL_RC" >&2; exit 6; }
echo "device_x86_probe=OK probe_rc=$PROBE_RC probe_fail_rc=$PROBE_FAIL_RC dyn_rc=$DYN_RC dyn_fail_rc=$DYN_FAIL_RC"
printf 'screen_teardown=N/A\nscreen_teardown_reason=设备侧 chroot CLI 探针（不启 GUI、不切屏，无屏态变更）\n'
