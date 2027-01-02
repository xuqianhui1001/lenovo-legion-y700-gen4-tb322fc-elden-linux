#!/usr/bin/env bash
# host-x86-prefix-rebuild.sh — 在 x86_64 宿主机上重建/验证 aarch64 x86 兼容层 prefix（r91 主线 box64）
#
# 边界：host-only（零设备动作、零外发）；下载件落 X86_ASSETS_DIR（默认 <repo>/pkgs-x86，.gitignore 排除），
#       prefix 落 X86_OUT_DIR/glibc-rootfs（默认 <repo>/out，.gitignore 排除）。
# 为什么经 qemu-aarch64：宿主是 x86_64，box64 产物是 aarch64；宿主用 qemu-aarch64 用户态
#   （QEMU_LD_PREFIX=<prefix>，走系统 binfmt_misc 或直接 qemu）执行 box64 及其 x86_64 探针。
#   这是宿主侧「box64 能跑 x86_64 APP」的验证，真机 aarch64 验证属另轮（未上机）。
#
# 用法：
#   bash gaming/steam-x86/scripts/host-x86-prefix-rebuild.sh
#   EVIDENCE_DIR=gaming/steam-x86/reports/artifacts/<dir> bash ...（额外落版本/sha256/输出/退出码）
#
# 环境变量：
#   X86_ASSETS_DIR  默认 <repo>/pkgs-x86
#   X86_OUT_DIR     默认 <repo>/out
#   ROOTFS          默认 $X86_OUT_DIR/glibc-rootfs
#   PROBE_OUT       默认 $X86_OUT_DIR/x86-probe-x86_64（静态）
#   DYNPROBE_OUT    默认 $X86_OUT_DIR/x86-probe-dyn-x86_64（动态 PIE）
#   QEMU_AARCH64    默认 qemu-aarch64
#   BOX64_DEB       默认取 $X86_ASSETS_DIR/box64-generic-arm_*.deb 中版本最高者
# 2027-01-02：补动态 ELF 基线（S3）：编 x86_64 共享库 libx86probe.so + 动态 PIE 探针，
#   装 prefix /usr/lib/x86_probe 后由 box64 加载（日志应为 "Using emulated libx86probe.so"），
#   退出码 0/7 透传、stderr 空；libc/ld-linux 走 box64 内置 wrapped 表，无需 x86_64 libc6 文件。
set -euo pipefail
HERE="$(cd "$(dirname "$0")/../../.." && pwd)"
SCRIPTS="$HERE/gaming/steam-x86/scripts"
export X86_ASSETS_DIR="${X86_ASSETS_DIR:-$HERE/pkgs-x86}"
export X86_OUT_DIR="${X86_OUT_DIR:-$HERE/out}"
PREFIX="${ROOTFS:-$X86_OUT_DIR/glibc-rootfs}"
PROBE_OUT="${PROBE_OUT:-$X86_OUT_DIR/x86-probe-x86_64}"
DYNPROBE_OUT="${DYNPROBE_OUT:-$X86_OUT_DIR/x86-probe-dyn-x86_64}"
PROBE_SRC="$SCRIPTS/x86-probe.c"
DYNPROBE_SRC="$SCRIPTS/x86-probe-dyn.c"
LIBPROBE_SRC="$SCRIPTS/x86-probe-lib.c"
LIBPROBE_OUT="$X86_OUT_DIR/libx86probe.so"
QEMU_BIN="${QEMU_AARCH64:-qemu-aarch64}"
EVIDENCE_DIR="${EVIDENCE_DIR:-}"
TIMEOUT_SECS="${PROBE_TIMEOUT:-60}"
BOX64_DEB="${BOX64_DEB:-}"

for c in "$QEMU_BIN" gcc sha256sum dpkg-deb curl tar; do
  command -v "$c" >/dev/null 2>&1 || { echo "missing required tool: $c" >&2; exit 2; }
done
for f in "$PROBE_SRC" "$DYNPROBE_SRC" "$LIBPROBE_SRC"; do
  [ -f "$f" ] || { echo "missing probe source: $f" >&2; exit 2; }
done
[ -z "$EVIDENCE_DIR" ] || mkdir -p "$EVIDENCE_DIR"

echo "== S1 rootfs (reuse win-x86-rootfs.sh build)"
ROOTFS="$PREFIX" bash "$SCRIPTS/win-x86-rootfs.sh" build ubuntu2404

echo "== S2 box64 asset (reuse fetch-x86-assets.sh box64)"
bash "$SCRIPTS/fetch-x86-assets.sh" box64
if [ -z "$BOX64_DEB" ]; then
  BOX64_DEB="$(ls -1 "$X86_ASSETS_DIR"/box64-generic-arm_*.deb 2>/dev/null | sort -V | tail -1 || true)"
fi
[ -n "$BOX64_DEB" ] && [ -s "$BOX64_DEB" ] || { echo "no box64 deb in $X86_ASSETS_DIR" >&2; exit 3; }
echo "box64_deb=$BOX64_DEB"

echo "== install box64 into prefix (dpkg-deb -x, 无需 root)"
dpkg-deb -x "$BOX64_DEB" "$PREFIX"
BOX64_BIN="$PREFIX/usr/local/bin/box64"
[ -x "$BOX64_BIN" ] || { echo "box64 binary missing: $BOX64_BIN" >&2; exit 4; }

echo "== compile x86_64 probe (static ELF)"
gcc -O2 -static -s "$PROBE_SRC" -o "$PROBE_OUT"
sha256sum "$PROBE_OUT"
cp -f "$PROBE_OUT" "$PREFIX/root/probe-x86_64"

echo "== S3 dynamic ELF + x86_64 DSO probe"
gcc -O2 -s -fPIC -shared "$LIBPROBE_SRC" -o "$LIBPROBE_OUT"
gcc -O2 -s "$DYNPROBE_SRC" -L"$X86_OUT_DIR" -lx86probe -Wl,-rpath,/usr/lib/x86_probe -o "$DYNPROBE_OUT"
sha256sum "$LIBPROBE_OUT" "$DYNPROBE_OUT"
mkdir -p "$PREFIX/usr/lib/x86_probe"
cp -f "$LIBPROBE_OUT" "$PREFIX/usr/lib/x86_probe/libx86probe.so"
cp -f "$DYNPROBE_OUT" "$PREFIX/root/probe-dyn-x86_64"

# 证据文件统一用 .txt 后缀（仓根 .gitignore 对 reports/artifacts 只放行文本类）
run_probe_bin() {  # run_probe_bin <bin> <tag> [args...] -> 设置 LAST_RC
  local bin="$1" tag="$2"; shift 2
  local out err
  out="$(mktemp)"; err="$(mktemp)"
  QEMU_LD_PREFIX="$PREFIX" BOX64_NOBANNER=1 BOX64_LOG="${BOX64_LOG:-0}" \
    timeout -k 5 "$TIMEOUT_SECS" "$BOX64_BIN" "$bin" "$@" \
    >"$out" 2>"$err" && LAST_RC=0 || LAST_RC=$?
  cat "$out"
  echo "${tag}_rc=$LAST_RC"
  if [ -s "$err" ]; then echo "-- stderr ($tag) --" >&2; cat "$err" >&2; fi
  if [ -n "$EVIDENCE_DIR" ]; then
    cp "$out" "$EVIDENCE_DIR/${tag}.stdout.txt"
    cp "$err" "$EVIDENCE_DIR/${tag}.stderr.txt"
    printf '%s\n' "$LAST_RC" > "$EVIDENCE_DIR/${tag}.rc.txt"
  fi
  rm -f "$out" "$err"
}

run_dyn_probe() {
  local tag="$1"; shift
  local errf
  run_probe_bin "$PREFIX/root/probe-dyn-x86_64" "$tag" "$@"
  if [ -n "$EVIDENCE_DIR" ] && { [ "$LAST_RC" -eq 0 ] || [ "$LAST_RC" -eq 7 ]; }; then
    errf="$EVIDENCE_DIR/${tag}.stderr.txt"
    if [ -s "$errf" ]; then
      echo "dynamic probe stderr not empty ($tag)" >&2; exit 7
    fi
  fi
}

run_dyn_probe probe-dyn
DYN_RC="$LAST_RC"
run_dyn_probe probe-dyn-fail --fail
DYN_FAIL_RC="$LAST_RC"

# 动态 DSO 验收：BOX64_LOG=1 日志必须出现 emulated libx86probe.so（非 wrapped/非 fallback）
DYN_LOG="$(mktemp)"
QEMU_LD_PREFIX="$PREFIX" BOX64_NOBANNER=1 BOX64_LOG=1 \
  timeout -k 5 "$TIMEOUT_SECS" "$BOX64_BIN" "$PREFIX/root/probe-dyn-x86_64" \
  >/dev/null 2>"$DYN_LOG" || true
grep -q 'Using emulated .*libx86probe\.so' "$DYN_LOG" \
  || { echo "box64 log lacks emulated libx86probe.so" >&2; cat "$DYN_LOG" >&2; rm -f "$DYN_LOG"; exit 8; }
if [ -n "$EVIDENCE_DIR" ]; then cp "$DYN_LOG" "$EVIDENCE_DIR/box64-log-dyn-stderr.txt"; fi
rm -f "$DYN_LOG"

echo "== box64 version"
# box64 --version 写到 stderr（2026-12-28 实测）→ 合并捕获
BOX64_VERSION="$(QEMU_LD_PREFIX="$PREFIX" BOX64_NOBANNER=1 "$BOX64_BIN" --version 2>&1 | head -1)"
echo "$BOX64_VERSION"
[[ "$BOX64_VERSION" == *"with Dynarec"* ]] || { echo "box64 version lacks Dynarec" >&2; exit 5; }

echo "== probe run (x86_64 -> box64 -> qemu-aarch64 on x86_64 host)"
run_probe() {
  run_probe_bin "$PREFIX/root/probe-x86_64" "$@"
}

run_probe probe
PROBE_RC="$LAST_RC"
run_probe probe-fail --fail
PROBE_FAIL_RC="$LAST_RC"

if [ -n "$EVIDENCE_DIR" ]; then
  {
    echo "host_uname=$(uname -srm)"
    echo "host_os=$(head -1 /etc/os-release)"
    echo "qemu=$("$QEMU_BIN" --version | head -1)"
    echo "box64_version=$BOX64_VERSION"
    echo "box64_deb=$BOX64_DEB"
    echo "prefix=$PREFIX"
    echo "probe_src_sha256=$(sha256sum "$PROBE_SRC" | awk '{print $1}')"
    if command -v file >/dev/null 2>&1; then
      echo "box64_file=$(file -b "$BOX64_BIN")"
      echo "probe_file=$(file -b "$PROBE_OUT")"
      echo "dynprobe_file=$(file -b "$DYNPROBE_OUT")"
      echo "dynprobe_interp=$(readelf -lW "$DYNPROBE_OUT" 2>/dev/null | sed -n 's/.*Requesting program interpreter: \(.*\)]/\1/p' || true)"
      echo "dynprobe_glibc_versions=$(objdump -T "$DYNPROBE_OUT" 2>/dev/null | grep -oE 'GLIBC_[0-9.]+' | sort -uV | tr '\n' ' ' || true)"
      echo "libprobe_file=$(file -b "$LIBPROBE_OUT")"
    fi
    echo "libprobe_sha256=$(sha256sum "$LIBPROBE_OUT" | awk '{print $1}')"
    echo "dynprobe_src_sha256=$(sha256sum "$DYNPROBE_SRC" | awk '{print $1}')"
    echo "dynprobe_interp_rpath=$(readelf -dW "$DYNPROBE_OUT" 2>/dev/null | sed -n 's/.*(R[UN]*PATH).*\[\(.*\)\]/\1/p' || true)"
  } > "$EVIDENCE_DIR/versions.txt"
  {
    sha256sum "$BOX64_DEB"
    sha256sum "$BOX64_BIN"
    sha256sum "$PROBE_OUT"
    sha256sum "$PREFIX/root/probe-x86_64"
    sha256sum "$LIBPROBE_OUT"
    sha256sum "$PREFIX/usr/lib/x86_probe/libx86probe.so"
    sha256sum "$DYNPROBE_OUT"
    sha256sum "$PREFIX/root/probe-dyn-x86_64"
  } > "$EVIDENCE_DIR/sha256.txt"
fi

[ "$PROBE_RC" -eq 0 ] || { echo "probe exit code expected 0, got $PROBE_RC" >&2; exit 6; }
[ "$PROBE_FAIL_RC" -eq 7 ] || { echo "probe --fail exit code expected 7, got $PROBE_FAIL_RC" >&2; exit 6; }
[ "$DYN_RC" -eq 0 ] || { echo "dynamic probe exit code expected 0, got $DYN_RC" >&2; exit 6; }
[ "$DYN_FAIL_RC" -eq 7 ] || { echo "dynamic probe --fail exit code expected 7, got $DYN_FAIL_RC" >&2; exit 6; }
echo "host_prefix=OK prefix=$PREFIX box64=$(echo "$BOX64_VERSION" | head -1) probe_rc=$PROBE_RC probe_fail_rc=$PROBE_FAIL_RC dyn_probe_rc=$DYN_RC dyn_probe_fail_rc=$DYN_FAIL_RC"
printf 'screen_teardown=N/A\nscreen_teardown_reason=host-only x86 prefix rebuild（不碰设备/无 Linux 面板）\n'
