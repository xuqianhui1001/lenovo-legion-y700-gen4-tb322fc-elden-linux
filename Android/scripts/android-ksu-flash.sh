#!/usr/bin/env bash
# android-ksu-flash.sh — 刷/回退「KernelSU(LKM) init_boot + 自洽 vbmeta_a」（TB322FC / elden / 259）
#
# 默认 = **dry-run**：只打印每条命令 + 写前/写后的核对命令，不动设备。加 --apply 才真执行。
#
#   只动两个分区：`vbmeta_a`、`init_boot_a`（命令行里带 `_a`，**结构上不可能碰到 b 槽**）
#   绝不触碰：abl / boot / recovery / dtbo / vbmeta_system / super / GPT
#
# 用法：
#   Android/scripts/android-ksu-flash.sh --verify           # 只做本地件离线硬门校验（不访问设备）
#   Android/scripts/android-ksu-flash.sh                     # dry-run，看会做什么
#   Android/scripts/android-ksu-flash.sh --apply             # 真刷（需设备在 fastboot、current-slot=a）
#   Android/scripts/android-ksu-flash.sh --revert            # 回退到 259 原厂 init_boot+vbmeta（Flags=0，verity 开）
#   Android/scripts/android-ksu-flash.sh --revert-preksu     # 回退到 D1 pre-KSU 基线（自签 Flags=1，419e01ac…）
#   Android/scripts/android-ksu-flash.sh --backup-only       # 只做 EDL 只读备份（写前必做）
#
# 默认目标件来自现存备份：KSU 对在 device/backup/HA2EXB0E-16+512/aslot-clean-20261226/，
# 原厂回退对在 device/backup/official-rom-15.10.259/。KSU_PKG=<旧构建包> 仍可用（沿用旧文件名）；
# SRC_VBMETA/SRC_INIT_BOOT 可显式覆盖单个目标件。所有模式都会先过存在/尺寸/SHA256/AVB footer/Flags 硬门。
#
# 判据（写完怎么算成功，见报告 §6）：刷完按模式核对 `ro.boot.veritymode` 且 KernelSU Manager 显示「工作中」。
set -u

REPO=$(cd "$(dirname "$0")/../.." && pwd)
ASLOT_CLEAN=${ASLOT_CLEAN:-$REPO/device/backup/HA2EXB0E-16+512/aslot-clean-20261226}
ROM259=${ROM259:-$REPO/device/backup/official-rom-15.10.259}
PKG=${KSU_PKG:-$ASLOT_CLEAN}
QDL=${QDL:-$HOME/edl/qdl/build/qdl}
LOADER=${LOADER:-$ROM259/xbl_s_devprg_ns.melf}
SERIAL=${SERIAL:-}
APPLY=0
VERIFY_ONLY=0
MODE=flash

# GPT 里的固定地址（来源 device/backup/official-rom-15.10.259/rawprogram4.xml，4096B 扇区）
LBA_VBMETA_A=4/137946+16        # 65536 B
LBA_INIT_BOOT_A=4/205962+2048   # 8388608 B

for arg in "$@"; do
  case "$arg" in
    --apply) APPLY=1 ;;
    --dry-run) APPLY=0 ;;
    --verify) VERIFY_ONLY=1 ;;
    --revert) MODE=revert ;;
    --revert-preksu) MODE=revert-preksu ;;
    --backup-only) MODE=backup ;;
    -h|--help) sed -n '2,25p' "$0"; exit 0 ;;
    *) echo "unknown arg: $arg" >&2; exit 2 ;;
  esac
done
if [ "$VERIFY_ONLY" = 1 ] && [ "$APPLY" = 1 ]; then
  echo "--verify 与 --apply 不能同时使用" >&2
  exit 2
fi
[ "$VERIFY_ONLY" = 1 ] && APPLY=0

FB="fastboot"
[ -n "$SERIAL" ] && FB="fastboot -s $SERIAL"
say() { printf '\n\033[1m%s\033[0m\n' "$*"; }
# sha_direct <文件>：**O_DIRECT 直读**算 sha256（绕过页缓存），工具回退 buffered 时 shell 侧
# 兜底并打 WARN。为什么必须 O_DIRECT（2026-11-20 实测）：页缓存被污染时 buffered 连读多次
# 「稳定但错」（v1 件 637a9965… vs 真值 e3d0d26f…），旧「双 sha256 硬门」抓不到。
# 工具：device/scripts/odirect-sha.py（--tsv 第 3 列 = sha）；取证：device/archive/20261219-reports-old/odirect-sha-gate-20261120.md。
ODIRECT_SHA=${ODIRECT_SHA:-$(cd "$(dirname "$0")/../.." && pwd)/device/scripts/odirect-sha.py}
sha_direct() {
	local f=$1 out v
	[ -n "$f" ] && [ -e "$f" ] || { printf '%s\n' ""; return 0; }
	out=$(timeout -k 10 1800 python3 "$ODIRECT_SHA" --tsv "$f" 2>&1)
	v=$(printf '%s\n' "$out" | awk -F'\t' 'NR==1{print $3}')
	if [ -z "$v" ] || [ "${#v}" != 64 ]; then
		v=$(sha256sum "$f" | cut -d' ' -f1)
		echo "WARN sha_direct: $f 未走 O_DIRECT（$out），退回 buffered（结果可能被页缓存污染）" >&2
	fi
	printf '%s\n' "$v"
}


# 各模式的「目标件」：默认 = 现存备份里的自洽件；KSU_PKG 指定时沿用旧构建包布局。
DEF_VBMETA=""; DEF_INIT_BOOT=""; DEF_VBMETA_SHA=""; DEF_INIT_BOOT_SHA=""
EXPECT_VBMETA_SIZE=65536
EXPECT_INIT_BOOT_SIZE=8388608
EXPECT_VBMETA_FLAGS=""
if [ -n "${KSU_PKG:-}" ]; then
  case "$MODE" in
    flash)
      DEF_VBMETA=$KSU_PKG/vbmeta_a_root.img
      DEF_INIT_BOOT=$KSU_PKG/init_boot_ksu.img
      DESC="刷 KSU 件：$DEF_VBMETA + $DEF_INIT_BOOT（Flags=1）" ;;
    revert)
      DEF_VBMETA=$KSU_PKG/revert/vbmeta_a_259stock.img
      DEF_INIT_BOOT=$KSU_PKG/revert/init_boot_a_259stock.img
      DESC="回退 259 原厂件：vbmeta_a(Flags=0) + init_boot_a" ;;
    revert-preksu)
      DEF_VBMETA=$KSU_PKG/revert/vbmeta_a_flags1_selfsigned_20261118.img
      DEF_INIT_BOOT=$KSU_PKG/revert/init_boot_a_259stock.img
      DESC="回退到 D1 pre-KSU 基线：vbmeta_a 自签 Flags=1 + 原厂 init_boot_a" ;;
    backup) DESC="只做 EDL 只读备份" ;;
  esac
else
  case "$MODE" in
    flash)
      DEF_VBMETA=$ASLOT_CLEAN/vbmeta_a.ksu-5d93ba43.img
      DEF_INIT_BOOT=$ASLOT_CLEAN/init_boot_a.ksu-e30ce75d.img
      DEF_VBMETA_SHA=5d93ba43b0e9b96876ebd1e26e6bb1830d240049ca077a7fceab8f25a20aa7bd
      DEF_INIT_BOOT_SHA=e30ce75d380f6b273f6730b127c148edc50438d91144819174113268d118c88b
      DESC="刷 KSU 件：vbmeta_a.ksu-5d93ba43.img(Flags=1) + init_boot_a.ksu-e30ce75d.img" ;;
    revert)
      DEF_VBMETA=$ROM259/vbmeta.img
      DEF_INIT_BOOT=$ROM259/init_boot.img
      DEF_VBMETA_SHA=55929c1580d437ad9d5f43e897c37f0d6aa1f1469ffb8ede5928f4b43387f387
      DEF_INIT_BOOT_SHA=e8206b81d5523d52c96f8f2eb11dfade3e80edcc4b76b796a7f74d6f45c25033
      DESC="回退 259 原厂件：vbmeta.img(Flags=0) + init_boot.img" ;;
    revert-preksu)
      DEF_VBMETA=$ASLOT_CLEAN/target_vbmeta_a_flags1_19ac.img
      DEF_INIT_BOOT=$ASLOT_CLEAN/target_init_boot_a_259stock.img
      DEF_VBMETA_SHA=419e01ac8af7345e69a0f7f43d0e08a71079e912c9add92a5748cf1876716f31
      DEF_INIT_BOOT_SHA=e8206b81d5523d52c96f8f2eb11dfade3e80edcc4b76b796a7f74d6f45c25033
      DESC="回退到 D1 pre-KSU 基线：target_vbmeta_a_flags1_19ac.img(Flags=1) + target_init_boot_a_259stock.img" ;;
    backup) DESC="只做 EDL 只读备份" ;;
  esac
fi
case "$MODE" in
  flash) EXPECT_VBMETA_FLAGS=1 ;;
  revert) EXPECT_VBMETA_FLAGS=0 ;;
  revert-preksu) EXPECT_VBMETA_FLAGS=1 ;;
esac
SRC_VBMETA=${SRC_VBMETA:-$DEF_VBMETA}
SRC_INIT_BOOT=${SRC_INIT_BOOT:-$DEF_INIT_BOOT}
EXPECT_VBMETA_SHA=""; [ "$SRC_VBMETA" = "$DEF_VBMETA" ] && EXPECT_VBMETA_SHA=$DEF_VBMETA_SHA
EXPECT_INIT_BOOT_SHA=""; [ "$SRC_INIT_BOOT" = "$DEF_INIT_BOOT" ] && EXPECT_INIT_BOOT_SHA=$DEF_INIT_BOOT_SHA

verify_sources() {
  local ok=1 label f want_size want_sha got_size got_sha
  for label in VBMETA INIT_BOOT; do
    if [ "$label" = VBMETA ]; then
      f=$SRC_VBMETA; want_size=$EXPECT_VBMETA_SIZE; want_sha=$EXPECT_VBMETA_SHA
    else
      f=$SRC_INIT_BOOT; want_size=$EXPECT_INIT_BOOT_SIZE; want_sha=$EXPECT_INIT_BOOT_SHA
    fi
    if [ ! -f "$f" ]; then
      echo "   MISSING $label: $f" >&2; ok=0; continue
    fi
    got_size=$(stat -c %s "$f")
    if [ "$got_size" != "$want_size" ]; then
      echo "   SIZE-MISMATCH $label: $f size=$got_size 期望 $want_size" >&2; ok=0
    else
      echo "   SIZE-OK $label: $got_size B"
    fi
    got_sha=$(sha_direct "$f")
    echo "   SHA256 $label: $got_sha  $f"
    if [ -n "$want_sha" ] && [ "$got_sha" != "$want_sha" ]; then
      echo "   SHA-MISMATCH $label: 期望 $want_sha" >&2; ok=0
    elif [ -z "$want_sha" ]; then
      echo "   SHA-INFO $label: 自定义件（无内置期望值，按 $PKG/SHA256SUMS 复核）"
    else
      echo "   SHA-OK $label"
    fi
  done
  [ "$ok" = 1 ] || return 1

  local avb=$REPO/device/scripts/tools/avbtool.py tmpd info got_flags
  tmpd=$(mktemp -d) || return 1
  ln -s "$(readlink -f "$SRC_INIT_BOOT")" "$tmpd/init_boot.img"
  if ! python3 "$avb" verify_image --image "$tmpd/init_boot.img" >"$tmpd/verify.log" 2>&1; then
    echo "   AVB-VERIFY FAIL init_boot:" >&2
    sed 's/^/      /' "$tmpd/verify.log" >&2
    rm -rf "$tmpd"; return 1
  fi
  echo "   AVB-VERIFY OK init_boot footer"
  if ! info=$(python3 "$avb" info_image --image "$SRC_VBMETA" 2>&1); then
    echo "   AVB-INFO FAIL vbmeta" >&2
    printf '%s\n' "$info" | sed 's/^/      /' >&2
    rm -rf "$tmpd"; return 1
  fi
  got_flags=$(printf '%s\n' "$info" | awk -F': *' '/^Flags:/{gsub(/[ \t\r]+$/, "", $2); print $2; exit}')
  if [ "$got_flags" != "$EXPECT_VBMETA_FLAGS" ]; then
    echo "   VBMETA-FLAGS FAIL: got '${got_flags:-<none>}' 期望 $EXPECT_VBMETA_FLAGS" >&2
    rm -rf "$tmpd"; return 1
  fi
  echo "   VBMETA-FLAGS OK: $got_flags"
  printf '%s\n' "$info" | sed -n '1,9p' | sed 's/^/      /'
  rm -rf "$tmpd"
  return 0
}

say "0) 目标：$DESC"
if [ "$VERIFY_ONLY" = 1 ]; then
  echo "   VERIFY-ONLY（只做本地件校验，不访问设备）"
elif [ "$APPLY" = 1 ]; then
  echo "   APPLY=1（真执行）"
else
  echo "   DRY-RUN（只打印；加 --apply 才动设备）"
fi

if [ "$MODE" != backup ]; then
  say "0b) 本地件硬门（存在/尺寸/SHA256/footer/vbmeta Flags；不访问设备）"
  if ! verify_sources; then
    echo "!! 本地件硬门失败，停止（未访问设备）" >&2
    exit 5
  fi
fi
if [ "$VERIFY_ONLY" = 1 ]; then
  echo "   VERIFY_OK（离线校验通过；未访问设备）"
  exit 0
fi

STAMP=$(date +%Y%m%d-%H%M%S)
PRE=$PKG/pre/$STAMP
echo "   写前备份目录：$PRE"

say "1) 写前备份（EDL 只读；单条 qdl 会话内多目标，避免第二发被 reset 打断）"
cat <<EOF
   # 进 EDL：fastboot 下 \`$FB oem edl\`（或 Android 下 \`adb -s "\$SERIAL" reboot edl\`；SERIAL 必填）
   mkdir -p $PRE
   $QDL -s ufs $LOADER \\
       read $LBA_VBMETA_A    $PRE/vbmeta_a.bin \\
       read $LBA_INIT_BOOT_A $PRE/init_boot_a.bin
   sha256sum $PRE/vbmeta_a.bin $PRE/init_boot_a.bin | tee $PRE/SHA256SUMS.txt
   # 期望尺寸：vbmeta_a=65536  init_boot_a=8388608
EOF

if [ "$MODE" = backup ]; then
  if [ "$APPLY" = 1 ]; then
    mkdir -p "$PRE"
    "$QDL" -s ufs "$LOADER" read "$LBA_VBMETA_A" "$PRE/vbmeta_a.bin" \
                                read "$LBA_INIT_BOOT_A" "$PRE/init_boot_a.bin"
    : > "$PRE/SHA256SUMS.txt"
    for _f in "$PRE"/vbmeta_a.bin "$PRE"/init_boot_a.bin; do
      printf '%s  %s\n' "$(sha_direct "$_f")" "$_f" | tee -a "$PRE/SHA256SUMS.txt"
    done
  fi
  exit 0
fi

say "2) 前置检查（任何一条不满足就停，不要硬刷）"
cat <<EOF
   $FB devices                          # 必须只列一台：<SN>  fastboot
   $FB getvar current-slot              # ★必须是 a。不是 a 就停：本包按 a 槽做，
                                        #   且【不要】用 --set-active 去切（PITFALLS #60/#114）
   $FB getvar unlocked                  # 期望 yes（若 no，说明 BL 被锁回去，自签件必被拒）
   $FB getvar product                   # 期望 TB322FC
   # 槽属性（防 UNBOOTABLE 白忙一场；#672 的坑）：
   python3 $REPO/device/scripts/slot-attr.py show | grep -E 'boot_a|boot_b'
   #   boot_a 的 byte6 若含 0x80（UNBOOTABLE），先清标志再刷，否则 ABL 直接拒绝尝试
EOF

say "2b) GPT 护栏（18 项双轨布局：linux17 必须原地不动；表被换回原厂/Denial = 拒刷）"
# 2026-12-18 事故 = 原厂全量线刷换回 LUN0 GPT、吞并 Linux 根。2026-12-21 现盘 = 18 项双轨表
# （linux17 193 GiB 与 super/userdata 物理隔离）；fastboot 可零写直查分区大小，先当护栏/提醒。
# 期望值（当前 18 项布局）：linux17=0x3040000000；userdata=0x402fe53000；super=0x580000000；pstoreblk=0x800000
GPT_GUARD_OK=1
for _spec in "linux17:0x3040000000" "userdata:0x402fe53000" "super:0x580000000" "pstoreblk:0x800000"; do
  _p=${_spec%%:*}; _want=${_spec##*:}
  _got=$(timeout -k 3 8 $FB getvar partition-size:$_p 2>&1 | sed -n "s/^partition-size:$_p: *//p" | head -1 | tr -d '\r' | tr 'A-F' 'a-f')
  _want_l=$(printf '%s' "$_want" | tr 'A-F' 'a-f')
  if [ "$_got" = "$_want_l" ]; then
    echo "   GPT-GUARD PASS  partition-size:$_p = $_got"
  else
    GPT_GUARD_OK=0
    echo "   GPT-GUARD FAIL  partition-size:$_p 期望 $_want 实得 '${_got:-<none>}'"
  fi
done
if [ "$GPT_GUARD_OK" != 1 ]; then
  echo "   !! LUN0 GPT 不是 18 项双轨布局（linux17 几何被改或被换回原厂/Denial 表）：" >&2
  echo "      先只读对账 LUN0 GPT（Android/scripts/linux-gpt-dump.sh）并人工裁决；" >&2
  echo "      写回前不要刷任何分区，更不要 fastboot -w。" >&2
  [ "$APPLY" = 1 ] && { echo "!! APPLY=1 且 GPT 护栏失败 ⇒ 停" >&2; exit 3; }
fi
if [ "$MODE" != backup ] && [ "$APPLY" = 1 ] && [ "$GPT_GUARD_OK" = 1 ]; then
  echo "   GPT 护栏通过；继续刷 a 槽两件（不触碰 b 槽/GPT）"
fi

if [ "$MODE" != backup ] && [ "$APPLY" = 1 ]; then
  say "2c) fastboot 前置硬门（channel/slot/product 任一不符 = 停，不刷）"
  _fb_val() {
    timeout -k 3 8 $FB getvar "$1" 2>&1 | sed -n "s/^$1: *//p" | head -1 | tr -d '\r'
  }
  _slot=$(_fb_val current-slot); _unl=$(_fb_val unlocked); _prod=$(_fb_val product)
  echo "   current-slot=${_slot:-<none>} unlocked=${_unl:-<none>} product=${_prod:-<none>}"
  # product: ABL 返回型号代号 elden_prc_wifi（国行 TB322FC），两者都算本机平板
  case "$_prod" in TB322FC|elden_prc_wifi) _prod_ok=1 ;; *) _prod_ok=0 ;; esac
  if [ "$_slot" != a ] || [ "$_unl" != yes ] || [ "$_prod_ok" != 1 ]; then
    echo "   !! 前置门失败：要求 current-slot=a / unlocked=yes / product=TB322FC|elden_prc_wifi（实得 '${_prod:-<none>}'）" >&2
    echo "      不要用 fastboot --set-active 去改槽；先回 Linux 用 qbootctl 处理/对账。" >&2
    exit 4
  fi
fi

say "3) 本地件指纹（已在 0b 硬门自动校验，不再手抄）"
cat <<EOF
   目标件：$SRC_VBMETA
           $SRC_INIT_BOOT
   内置硬门：尺寸 65536/8388608、默认件 SHA256 固定、init_boot AVB footer 验证、vbmeta Flags=$EXPECT_VBMETA_FLAGS。
   自定义 KSU_PKG/SRC_* 时另按该包 SHA256SUMS 复核；写盘后仍须按 §5 读回核对。
EOF

say "4) 刷写命令（顺序：先 vbmeta、后 init_boot，中间不重启）"
CMDS=(
  "$FB flash vbmeta_a    $SRC_VBMETA"
  "$FB flash init_boot_a $SRC_INIT_BOOT"
  "$FB reboot"
)
for c in "${CMDS[@]}"; do echo "   $c"; done

if [ "$APPLY" = 1 ]; then
  say "== 真执行 =="
  for c in "${CMDS[@]}"; do
    echo "+ $c"
    $c || { echo "!! 失败：停在这里，设备仍在 fastboot，直接按 --revert 回来" >&2; exit 1; }
  done
fi

say "5) 写后核对（刷完必须做；两条路径，任一可判）"
cat <<EOF
   # A. 系统起来后看 AVB/root 状态（不动设备写操作）：
   adb -s "\$SERIAL" wait-for-device
   adb -s "\$SERIAL" shell 'getprop ro.boot.veritymode; getprop ro.boot.verifiedbootstate; getprop ro.boot.slot_suffix'
   #   期望：flash/revert-preksu = veritymode=disabled（Flags=1）、verifiedbootstate=orange、_a；
   #         revert = 原厂 Flags=0（verity 开，veritymode=enforcing）
   adb -s "\$SERIAL" shell 'ls -l /data/adb/ 2>/dev/null; getprop | grep -i kernelsu'    # KSU 首次启动后建 /data/adb/ksu
   #   最终判据 = 装 KernelSU-Next Manager APK 打开后显示「工作中 / Working」+ 能授权 root

   # B. 分区逐字节核对（EDL 只读；与刷写件 sha256 必须相等）：
   # 进 EDL：adb -s "\$SERIAL" reboot edl / fastboot oem edl
   mkdir -p $PKG/pre/$STAMP/post
   $QDL -s ufs $LOADER \\
       read $LBA_VBMETA_A    $PKG/pre/$STAMP/post/vbmeta_a.bin \\
       read $LBA_INIT_BOOT_A $PKG/pre/$STAMP/post/init_boot_a.bin
   sha256sum $PKG/pre/$STAMP/post/*.bin
   sha256sum $SRC_VBMETA $SRC_INIT_BOOT
EOF

say "6) 不可逆点 / 失败处置"
cat <<'EOF'
   不可逆点（本脚本全部避开，列出来是为了别手滑）：
   - `abl`（引导器，1 MiB，刷坏 = 只能 EDL 救）：本脚本不碰。
   - `super`（14.5 GiB 逻辑分区容器）：本脚本不碰；改它会推翻现有 AVB hashtree。
   - rollback index：本包 top-level rollback=0（与原厂 259 相同）⇒ 不推高 RPMB 计数，**可自由回退**。
     只有把 rollback 填成 > RPMB 存值 才会「一次性不可逆」——所以脚本没有这个开关。
   - `--set-active`：本脚本不调用。槽位切错会让 ABL 去 b 槽（另一套密钥链），表现为「卡 logo/回 fastboot」。

   失败表现与处置：
   1) 刷完不进系统、回 fastboot：不要连刷。先 `--revert`（原厂对）再判断。
   2) 卡开机动画 > 5 min：先 `fastboot getvar current-slot` 确认还是 a，再按 1) 回退。
      卡动画常见原因是「system/vbmeta_system 与当前 super 内容不搭」，与本 lane 两件无关。
   3) `fastboot flash` 报 `FAILED (remote: 'Flashing is not allowed for critical partitions')`
      ⇒ BL 被锁回去了（`getvar unlocked` = no），先解锁再谈刷写，不要改分区名绕过。
   4) init_boot 刷完但 KernelSU Manager 显示「未安装」：说明 ramdisk 没被内核采用
      （常见于 init_boot 刷到 b 槽 / 或 super 的 boot 走了别的 ramdisk），核对 `ro.boot.slot_suffix`。
   5) 设备彻底不进 fastboot/系统：`fastboot oem edl` 进不去就按电源 10 s 后重试；
      仍不行走 EDL 兜底（`device/backup/official-rom-15.10.259/xbl_s_devprg_ns.melf` + 同目录 rawprogram4.xml 重刷 a 槽）。
   6) b 槽保护：本脚本的每条 flash 都带 `_a` 后缀；**不要**把命令改成不带后缀的 `fastboot flash vbmeta`
      （那样会按当前槽写，可能写到 b 槽，而 b 槽是另一把密钥链）。
EOF

say "7) 收尾口径"
echo "   本 lane 的成功判据全部是「设备侧实测」，主机侧只能证明：avbtool 校验通过 + 描述符自洽 + sha256 固定。"
