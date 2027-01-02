#!/usr/bin/env bash
# selftest-uefi-scripts.sh — 2026-12-27 过期 UEFI 脚本现盘适配的离线自检
#   · 不 ssh、不 scp、不 qdl、不写任何设备/分区（只用 mktemp 临时目录）
#   · 校验：默认 ESP 指向 vendor_boot_b/LUN4；拒绝 /dev/sda18/pstoreblk/eldenesp；
#           --dry-run 不触设备；GRUB cfg 用 LABEL=linux；dtbo_a 写门需 --yes-wipe-dtbo-a
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
S=$ROOT/uefi/grub-esp/scripts
P=$ROOT/uefi/slot-gpt-bcb/scripts
TMP=$(mktemp -d /tmp/uefi-script-selftest.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
pass=0 fail=0
ok()   { echo "PASS  $*"; pass=$((pass+1)); }
bad()  { echo "FAIL  $*"; fail=$((fail+1)); }
check_rc() { # desc want_rc actual_rc
	if [ "$3" = "$2" ]; then ok "$1（rc=$3）"; else bad "$1（want rc=$2 got rc=$3）"; fi
}
check_has() { # desc needle file
	if grep -qF -- "$2" "$3"; then ok "$1"; else bad "$1（缺 $2）"; cat "$3" >&2; fi
}
check_no() { # desc needle file
	if grep -qF -- "$2" "$3"; then bad "$1（不应出现 $2）"; grep -nF -- "$2" "$3" >&2; else ok "$1"; fi
}

# 假 EFI / loader
printf 'MZfake-efi-%s\n' "$$" > "$TMP/fake.efi"

# ---------- 1. esp-install-grub.sh ----------
out=$("$S/esp-install-grub.sh" --dry-run --efi "$TMP/fake.efi" 2>&1); rc=$?
check_rc "esp-install-grub dry-run 默认参数" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out1"
check_has "esp-install-grub 默认 ESP=vendor_boot_b" "/dev/disk/by-partlabel/vendor_boot_b" "$TMP/out1"
check_has "esp-install-grub dry-run 标记" "dry-run" "$TMP/out1"

out=$("$S/esp-install-grub.sh" --dry-run --efi "$TMP/fake.efi" --esp-part /dev/sda18 2>&1); rc=$?
check_rc "esp-install-grub 拒绝 /dev/sda18" 2 "$rc"
printf '%s\n' "$out" > "$TMP/out2"
check_has "拒绝原因含 pstore" "pstoreblk" "$TMP/out2"

out=$("$S/esp-install-grub.sh" --dry-run --efi "$TMP/fake.efi" --esp-part /dev/disk/by-partlabel/pstoreblk 2>&1); rc=$?
check_rc "esp-install-grub 拒绝 by-partlabel/pstoreblk" 2 "$rc"

# dry-run 不应误触发 scp/ssh（把 PATH 里的 ssh/scp 换成会写标记的桩）
mkdir -p "$TMP/bin"
for t in ssh scp; do
	printf '#!/bin/sh\necho "%s CALLED" >> "$STUB_LOG"; exit 99\n' "$t" > "$TMP/bin/$t"
	chmod +x "$TMP/bin/$t"
done
STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$S/esp-install-grub.sh" --dry-run --efi "$TMP/fake.efi" >/dev/null 2>&1
if [ -s "$TMP/stub.log" ]; then bad "esp-install-grub dry-run 调用了 ssh/scp"; cat "$TMP/stub.log" >&2; else ok "esp-install-grub dry-run 未调用 ssh/scp"; fi

# ---------- 2. esp-put-loader.sh ----------
out=$("$S/esp-put-loader.sh" --loader "$TMP/fake.efi" --dry-run 2>&1); rc=$?
check_rc "esp-put-loader dry-run 默认参数" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out3"
check_has "esp-put-loader 默认 ESP_PART=vendor_boot_b" "/dev/disk/by-partlabel/vendor_boot_b" "$TMP/out3"
check_has "esp-put-loader dry-run 标记" "dry-run" "$TMP/out3"

ESP_PART=/dev/sda18 "$S/esp-put-loader.sh" --loader "$TMP/fake.efi" --dry-run >/dev/null 2>&1; rc=$?
check_rc "esp-put-loader 拒绝 /dev/sda18" 1 "$rc"
ESP_PART=/dev/disk/by-partlabel/pstoreblk "$S/esp-put-loader.sh" --loader "$TMP/fake.efi" --dry-run >/dev/null 2>&1; rc=$?
check_rc "esp-put-loader 拒绝 pstoreblk" 1 "$rc"
rm -f "$TMP/stub.log"
STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$S/esp-put-loader.sh" --loader "$TMP/fake.efi" --dry-run >/dev/null 2>&1
if [ -s "$TMP/stub.log" ]; then bad "esp-put-loader dry-run 调用了 ssh/scp"; cat "$TMP/stub.log" >&2; else ok "esp-put-loader dry-run 未调用 ssh/scp"; fi

# ---------- 3. esp-apply.sh ----------
# 合成 24576 B 主 GPT（含 4K 扇区 LUN4 vendor_boot_b 分区）
mkdir -p "$TMP/espdir/EFI/BOOT" "$TMP/espdir/EFI/elden" "$TMP/espdir/boot" "$TMP/gptdir"
printf 'efi\n' > "$TMP/espdir/EFI/BOOT/BOOTAA64.EFI"
printf 'loader\n' > "$TMP/espdir/EFI/elden/Loader.efi"
printf 'boot\n' > "$TMP/espdir/boot/boot.img"
printf 'set timeout=8\n' > "$TMP/espdir/menu.cfg"
python3 - "$TMP/gptdir/gpt4-primary.bin" <<'PY'
import struct, sys
buf = bytearray(24576)
h = bytearray(92)
h[0:8] = b'EFI PART'
struct.pack_into('<II', h, 80, 4, 128)  # nent=4, esize=128
buf[4096:4096+92] = h
e = bytearray(128)
e[0:16] = b'\x11'*16
struct.pack_into('<QQ', e, 32, 1000, 1000+24575)
name = 'vendor_boot_b'.encode('utf-16-le')
e[56:56+len(name)] = name
buf[8192:8192+128] = e
open(sys.argv[1], 'wb').write(buf)
PY
out=$("$S/esp-apply.sh" --esp-dir "$TMP/espdir" --gpt "$TMP/gptdir" 2>&1); rc=$?
check_rc "esp-apply dry-run（默认 LUN4+part）" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out4"
check_has "esp-apply 计划 LUN4 分区 vendor_boot_b" "LUN4 分区 vendor_boot_b" "$TMP/out4"
check_has "esp-apply dry-run 未写盘" "dry-run" "$TMP/out4"

out=$("$S/esp-apply.sh" --esp-dir "$TMP/espdir" --gpt "$TMP/gptdir" --part eldenesp 2>&1); rc=$?
check_rc "esp-apply 拒绝 --part eldenesp" 2 "$rc"
out=$("$S/esp-apply.sh" --esp-dir "$TMP/espdir" --gpt "$TMP/gptdir" --part pstoreblk 2>&1); rc=$?
check_rc "esp-apply 拒绝 --part pstoreblk" 2 "$rc"

# ---------- 4. grub-bootfiles.sh（合成 boot.img，离线解包） ----------
python3 - "$TMP/boot.img" <<'PY'
import gzip, struct, sys
ps = 4096
k = gzip.compress(b'MZ' + b'\0'*256, mtime=0)
r = b'initrd-dummy' * 8
dtb = b'dtb-dummy' * 8
hdr = bytearray(ps)
hdr[0:8] = b'ANDROID!'
struct.pack_into('<I', hdr, 8, len(k))
struct.pack_into('<I', hdr, 16, len(r))
struct.pack_into('<I', hdr, 36, ps)
struct.pack_into('<I', hdr, 40, 2)
hdr[64:64+512] = b'console=ttyGS0,115200 root=/dev/ram0'.ljust(512, b'\0')
struct.pack_into('<I', hdr, 1648, len(dtb))
def pad(n): return ((n + ps - 1)//ps)*ps
out = bytes(hdr) + k.ljust(pad(len(k)), b'\0') + r.ljust(pad(len(r)), b'\0') + dtb
open(sys.argv[1], 'wb').write(out)
PY
"$S/grub-bootfiles.sh" --boot-img "$TMP/boot.img" --out "$TMP/bfout" >/dev/null 2>&1; rc=$?
check_rc "grub-bootfiles 离线解包+生成 grub.cfg" 0 "$rc"
check_has "grub-bootfiles search LABEL=linux" "search --no-floppy --label --set=root linux" "$TMP/bfout/grub.cfg"
check_has "grub-bootfiles root=LABEL=linux" "root=LABEL=linux" "$TMP/bfout/grub.cfg"
check_no "grub-bootfiles 无 linux17 label" "linux17" "$TMP/bfout/grub.cfg"

# ---------- 5. grub-arm64-standalone.sh ----------
# 5a 静态：嵌入 cfg 与 need 串
check_has "standalone 嵌入 search LABEL=linux" "search --no-floppy --label --set=root linux" "$S/grub-arm64-standalone.sh"
check_no "standalone 无 label linux17" "--label --set=root linux17" "$S/grub-arm64-standalone.sh"
check_has "standalone 自校验 need 串用完整 search linux" "b'search --no-floppy --label --set=root linux'" "$S/grub-arm64-standalone.sh"
# 5b 实际打包（若本机缓存齐全；用临时 WORK 避免覆盖共享产物）
CACHE=$ROOT/kernel/cache/build/grub-arm64
if command -v grub-mkstandalone >/dev/null 2>&1 && [ -d "$CACHE/usr/lib/grub/arm64-efi" ]; then
	mkdir -p "$TMP/gwork/usr/lib/grub" "$TMP/gwork/usr/share/grub"
	cp -a "$CACHE/usr/lib/grub/arm64-efi" "$TMP/gwork/usr/lib/grub/"
	[ -f "$CACHE/usr/share/grub/unicode.pf2" ] && cp "$CACHE/usr/share/grub/unicode.pf2" "$TMP/gwork/usr/share/grub/"
	WORK="$TMP/gwork" "$S/grub-arm64-standalone.sh" >/dev/null 2>&1; rc=$?
	check_rc "standalone 实际打包+自校验（临时 WORK）" 0 "$rc"
else
	echo "SKIP  standalone 实际打包（缺 grub-mkstandalone 或本地 deb 缓存）"
fi

# ---------- 6. uefi-grubcfg-arming.sh（静态 cfg 模板） ----------
check_has "arming search LABEL=linux" "search --no-floppy --label --set=root linux" "$S/uefi-grubcfg-arming.sh"
check_has "arming root=LABEL=linux" "root=LABEL=linux" "$S/uefi-grubcfg-arming.sh"
check_has "arming elden_root=LABEL=linux" "elden_root=LABEL=linux" "$S/uefi-grubcfg-arming.sh"
check_no "arming 无 LABEL=linux17" "LABEL=linux17" "$S/uefi-grubcfg-arming.sh"
check_no "arming 无 label linux17" "--label --set=root linux17" "$S/uefi-grubcfg-arming.sh"

# ---------- 7. uefi-a-slot-prepare.sh 写门 ----------
out=$("$P/uefi-a-slot-prepare.sh" 2>&1); rc=$?
check_rc "a-slot-prepare 无 --yes-wipe-dtbo-a 拒绝" 2 "$rc"
printf '%s\n' "$out" > "$TMP/out7"
check_has "a-slot-prepare 拒绝提示含 --yes-wipe-dtbo-a" "--yes-wipe-dtbo-a" "$TMP/out7"
out=$("$P/uefi-a-slot-prepare.sh" --yes-wipe-dtbo-a 2>&1); rc=$?
check_rc "a-slot-prepare 缺 SER 拒绝（不触设备）" 2 "$rc"
printf '%s\n' "$out" > "$TMP/out8"
check_has "a-slot-prepare 提示显式 SER" "SER=" "$TMP/out8"


# ---------- 8. uefi-flashed-trial.sh 目标槽解析 / dtbo_a 写门 / dry-run（零设备） ----------
TRIAL=$ROOT/uefi/mu-silicium/scripts/uefi-flashed-trial.sh
printf 'fake-image\n' > "$TMP/trial.img"
for t in ssh fastboot; do
	printf '#!/bin/sh\necho "%s CALLED" >> "$STUB_LOG"; exit 99\n' "$t" > "$TMP/bin/$t"
	chmod +x "$TMP/bin/$t"
done
rm -f "$TMP/stub.log"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-a" 2>&1); rc=$?
check_rc "flashed-trial dry-run boot_a（推断 slot=a）" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out8a"
check_has "flashed-trial dry-run 报 slot=a" "part=boot_a slot=a" "$TMP/out8a"
check_has "flashed-trial dry-run set_active a" "set_active a" "$TMP/out8a"
check_has "flashed-trial dry-run a_slot_prep=check-only" "a_slot_prep=check-only" "$TMP/out8a"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --part recovery_b --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-b" 2>&1); rc=$?
check_rc "flashed-trial dry-run recovery_b（推断 slot=b）" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out8b"
check_has "flashed-trial dry-run recovery_b slot=b" "part=recovery_b slot=b" "$TMP/out8b"
check_has "flashed-trial dry-run set_active b" "set_active b" "$TMP/out8b"
check_has "flashed-trial dry-run 不跑 a_slot_prep" "a_slot_prep=not-needed" "$TMP/out8b"
check_no "flashed-trial dry-run 不打 set_active a" "set_active a" "$TMP/out8b"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --part boot_a --yes-wipe-dtbo-a --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-c" 2>&1); rc=$?
check_rc "flashed-trial dry-run --yes-wipe-dtbo-a" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out8c"
check_has "flashed-trial dry-run 报 a_slot_prep=enabled" "a_slot_prep=enabled" "$TMP/out8c"
check_has "flashed-trial dry-run boot_a lun_gate=LUN4" "lun_gate=partlun:boot_a->LUN4" "$TMP/out8a"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --part recovery_b --slot a --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-d" 2>&1); rc=$?
check_rc "flashed-trial 拒绝 slot/part 矛盾（rc=2，设备前）" 2 "$rc"
printf '%s\n' "$out" > "$TMP/out8d"
check_has "flashed-trial 矛盾拒绝原因" "与 --slot a 不符" "$TMP/out8d"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --part misc --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-e" 2>&1); rc=$?
check_rc "flashed-trial 拒绝无后缀分区未给 --slot（rc=2）" 2 "$rc"
printf '%s\n' "$out" > "$TMP/out8e"
check_has "flashed-trial 无槽拒绝原因" "需显式 --slot a|b" "$TMP/out8e"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --part misc --slot b --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-f" 2>&1); rc=$?
check_rc "flashed-trial 无后缀分区显式 --slot b 允许" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out8f"
check_has "flashed-trial --slot b 计划 set_active b" "set_active b" "$TMP/out8f"
check_has "flashed-trial dry-run recovery_b lun_gate=LUN4" "lun_gate=partlun:recovery_b->LUN4" "$TMP/out8b"
check_has "flashed-trial dry-run misc lun_gate=LUN0" "lun_gate=partlun:misc->LUN0" "$TMP/out8f"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --part no_such_part --slot b --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-g" 2>&1); rc=$?
check_rc "flashed-trial 拒绝未知分区（partlun rc=3 ⇒ rc=2，设备前）" 2 "$rc"
printf '%s\n' "$out" > "$TMP/out8g"
check_has "flashed-trial 未知分区拒绝原因含 partlun 静态表" "partlun 静态表" "$TMP/out8g"
if [ -s "$TMP/stub.log" ]; then bad "flashed-trial dry-run/拒绝门调用了 ssh/fastboot"; cat "$TMP/stub.log" >&2; else ok "flashed-trial dry-run/拒绝门零 ssh/fastboot 调用"; fi
# 9. 真跑预检失败路径（桩 ssh 不可达 ⇒ 在任何写盘/进 fastboot 前就停）
rm -f "$TMP/stub.log"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" TAB=selftest@127.0.0.1 DEVICE_LOCK=$TMP/preflight.lock \
	DEVICE_QUARANTINE_DIR=$TMP/q ODIRECT_SHA_ALLOW_BUFFERED=1 \
	"$TRIAL" --part recovery_b --slot b --image "$TMP/trial.img" --label preflightfail --outdir "$TMP/preflight-out" 2>&1); rc=$?
check_rc "flashed-trial 预检 ssh 不可达 ⇒ rc=6（拒绝盲刷）" 6 "$rc"
check_has "flashed-trial 预检失败落 NO_LINUX_PREFLIGHT" "VERDICT=NO_LINUX_PREFLIGHT" "$TMP/preflight-out/verdict.txt"
if grep -qE "fastboot CALLED.*(flash|set_active|reboot)" "$TMP/stub.log" 2>/dev/null; then
	bad "flashed-trial 预检失败仍调用了写盘/切槽 fastboot"; cat "$TMP/stub.log" >&2
else
	ok "flashed-trial 预检失败零 fastboot 写盘/切槽调用"
fi
if [ -e "$TMP/no-art-a" ] || [ -e "$TMP/no-art-b" ] || [ -e "$TMP/no-art-c" ] || [ -e "$TMP/no-art-d" ] || [ -e "$TMP/no-art-e" ] || [ -e "$TMP/no-art-f" ] || [ -e "$TMP/no-art-g" ]; then
	bad "flashed-trial dry-run/拒绝门创建了产物目录"
else
	ok "flashed-trial dry-run/拒绝门未创建产物目录"
fi
# 静态断言：不再写死 set_active a / mark-successful a / slot-unbootable:a
check_no "flashed-trial 无写死 set_active a 调用" "fbx set_active a" "$TRIAL"
check_no "flashed-trial 无写死 mark-successful a 调用" "mark-successful a'" "$TRIAL"
check_no "flashed-trial 无写死 slot-unbootable:a 读回" "slot-unbootable:a" "$TRIAL"
# LUN 归属闸（PITFALLS #686）接入与顺序：Linux 预检 < 进 fastboot < 刷写
check_has "flashed-trial 含设备侧 partlun check-label 调用" 'python3 /tmp/partlun.py check-label --label $PART --dev $PART_DEV' "$TRIAL"
check_has "flashed-trial 含 dtbo_a LUN 闸" 'check-label --label dtbo_a --dev $dtbo_dev' "$TRIAL"
check_has "flashed-trial 有 PART_LUN_MISMATCH verdict" "VERDICT=PART_LUN_MISMATCH" "$TRIAL"
check_has "flashed-trial 有 NO_LINUX_PREFLIGHT verdict" "VERDICT=NO_LINUX_PREFLIGHT" "$TRIAL"
line_pre=$(grep -n '== \[pre\] Linux 预检' "$TRIAL" | head -1 | cut -d: -f1)
line_trialgate=$(grep -n 'trial.sh" gate' "$TRIAL" | head -1 | cut -d: -f1)
line_reboot=$(grep -n 'Linux → fastboot' "$TRIAL" | head -1 | cut -d: -f1)
line_flash=$(grep -n 'fbx flash "\$PART"' "$TRIAL" | head -1 | cut -d: -f1)
if [ -n "$line_pre" ] && [ -n "$line_trialgate" ] && [ -n "$line_reboot" ] && [ -n "$line_flash" ] && [ "$line_pre" -lt "$line_trialgate" ] && [ "$line_trialgate" -lt "$line_reboot" ] && [ "$line_reboot" -lt "$line_flash" ]; then
	ok "flashed-trial 预检(Linux) 在 trial gate / 进 fastboot / 刷写之前（行 $line_pre<$line_trialgate<$line_reboot<$line_flash）"
else
	bad "flashed-trial 预检顺序异常（pre=$line_pre gate=$line_trialgate reboot=$line_reboot flash=$line_flash）"
fi
# --preflight-only：只读预检通过即停（不进 fastboot/不写盘/不切槽）
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin:$PATH" "$TRIAL" --dry-run --preflight-only --part recovery_b --slot b --image "$TMP/trial.img" --label selftest --outdir "$TMP/no-art-pf" 2>&1); rc=$?
check_rc "flashed-trial dry-run --preflight-only" 0 "$rc"
printf '%s\n' "$out" > "$TMP/out8pf"
check_has "flashed-trial dry-run 报 preflight_only=1" "preflight_only=1" "$TMP/out8pf"
check_no "flashed-trial dry-run preflight-only 不列 flash 计划" "flash recovery_b" "$TMP/out8pf"
mkdir -p "$TMP/bin-ok"
cat > "$TMP/bin-ok/ssh" <<'SSHEOF'
#!/bin/sh
for a in "$@"; do cmd="$a"; done
printf 'ssh %s\n' "$cmd" >> "$STUB_LOG"
case "$cmd" in
	*"test -f /tmp/partlun.py"*) exit 0;;
	*"readlink -f /dev/disk/by-partlabel/"*) echo /dev/sde; exit 0;;
	*"check-label"*) echo "recovery_b lun=4 且 /dev/sde 一致（ok）"; exit 0;;
	*"blockdev --getsize64"*) echo 100000000; exit 0;;
esac
exit 0
SSHEOF
printf '#!/bin/sh\necho "fastboot CALLED $*" >> "$STUB_LOG"; exit 99\n' > "$TMP/bin-ok/fastboot"
chmod +x "$TMP/bin-ok/ssh" "$TMP/bin-ok/fastboot"
rm -f "$TMP/stub.log"
out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin-ok:$PATH" TAB=selftest@127.0.0.1 DEVICE_LOCK=$TMP/preflight-ok.lock \
	DEVICE_QUARANTINE_DIR=$TMP/q ODIRECT_SHA_ALLOW_BUFFERED=1 \
	"$TRIAL" --preflight-only --part recovery_b --slot b --image "$TMP/trial.img" --label preflightsok --outdir "$TMP/preflight-ok" 2>&1); rc=$?
check_rc "flashed-trial --preflight-only 预检通过 rc=0" 0 "$rc"
check_has "flashed-trial --preflight-only 落 PREFLIGHT_OK" "VERDICT=PREFLIGHT_OK" "$TMP/preflight-ok/verdict.txt"
check_has "flashed-trial --preflight-only 落 lun-gate.txt" "lun=4" "$TMP/preflight-ok/lun-gate.txt"
if grep -q "fastboot CALLED" "$TMP/stub.log" 2>/dev/null; then
	bad "flashed-trial --preflight-only 调用了 fastboot"; cat "$TMP/stub.log" >&2
else
	ok "flashed-trial --preflight-only 零 fastboot 调用"
fi
if [ -e "$TMP/no-art-pf" ]; then bad "flashed-trial dry-run --preflight-only 建了产物目录"; else ok "flashed-trial dry-run --preflight-only 未建产物目录"; fi
# 预检失败分支：PART_LUN_MISMATCH（设备侧 check-label rc=4）/ PART_TOO_SMALL（镜像大于分区）
for mode in mismatch toosmall; do
	mkdir -p "$TMP/bin-$mode"
	if [ "$mode" = mismatch ]; then chk_rc=4; chk_out="recovery_b\t拒绝：属于 LUN4 但节点不是"; sz=100000000; else chk_rc=0; chk_out="recovery_b\tlun=4 一致（ok）"; sz=5; fi
	cat > "$TMP/bin-$mode/ssh" <<SSHEOF
#!/bin/sh
for a in "\$@"; do cmd="\$a"; done
printf 'ssh %s\\n' "\$cmd" >> "\$STUB_LOG"
case "\$cmd" in
	*"test -f /tmp/partlun.py"*) exit 0;;
	*"readlink -f /dev/disk/by-partlabel/"*) echo /dev/sde; exit 0;;
	*"check-label"*) printf '%s\\n' "$chk_out"; exit $chk_rc;;
	*"blockdev --getsize64"*) echo $sz; exit 0;;
esac
exit 0
SSHEOF
	printf '#!/bin/sh\necho "fastboot CALLED $*" >> "$STUB_LOG"; exit 99\n' > "$TMP/bin-$mode/fastboot"
	chmod +x "$TMP/bin-$mode/ssh" "$TMP/bin-$mode/fastboot"
	rm -f "$TMP/stub.log"
	out=$(STUB_LOG=$TMP/stub.log PATH="$TMP/bin-$mode:$PATH" TAB=selftest@127.0.0.1 DEVICE_LOCK=$TMP/preflight-$mode.lock \
		DEVICE_QUARANTINE_DIR=$TMP/q ODIRECT_SHA_ALLOW_BUFFERED=1 \
		"$TRIAL" --preflight-only --part recovery_b --slot b --image "$TMP/trial.img" --label "pf-$mode" --outdir "$TMP/preflight-$mode" 2>&1); rc=$?
	check_rc "flashed-trial --preflight-only $mode ⇒ rc=6" 6 "$rc"
	if [ "$mode" = mismatch ]; then want_v="VERDICT=PART_LUN_MISMATCH"; else want_v="VERDICT=PART_TOO_SMALL"; fi
	check_has "flashed-trial --preflight-only $mode 落 $want_v" "$want_v" "$TMP/preflight-$mode/verdict.txt"
	if grep -q "fastboot CALLED" "$TMP/stub.log" 2>/dev/null; then
		bad "flashed-trial --preflight-only $mode 调用了 fastboot"; cat "$TMP/stub.log" >&2
	else
		ok "flashed-trial --preflight-only $mode 零 fastboot 调用"
	fi
done
# partlun.py CLI：位置标签（文档口径）与 --label 都能进到 sysfs 判定（主机上应 rc=4，不是 argparse rc=2）
python3 "$ROOT/device/scripts/partlun.py" check-label boot_b --dev /dev/null >/dev/null 2>&1; rc=$?
check_rc "partlun.py check-label <label> --dev 位置标签契约" 4 "$rc"
python3 "$ROOT/device/scripts/partlun.py" check-label --label boot_b --dev /dev/null >/dev/null 2>&1; rc=$?
check_rc "partlun.py check-label --label <label> --dev 显式标签契约" 4 "$rc"
line_pfexit=$(grep -n 'VERDICT=PREFLIGHT_OK' "$TRIAL" | head -1 | cut -d: -f1)
line_aslotcall=$(grep -n 'a_slot_prep ||' "$TRIAL" | head -1 | cut -d: -f1)
if [ -n "$line_pfexit" ] && [ -n "$line_aslotcall" ] && [ -n "$line_trialgate" ] && [ "$line_pfexit" -lt "$line_aslotcall" ] && [ "$line_pfexit" -lt "$line_trialgate" ]; then
	ok "flashed-trial preflight-only 停在 a_slot_prep/trial gate/进 fastboot 之前（行 $line_pfexit<$line_aslotcall,$line_trialgate）"
else
	bad "flashed-trial preflight-only 顺序异常（exit=$line_pfexit a_slot_call=$line_aslotcall trialgate=$line_trialgate）"
fi

echo "==== selftest: pass=$pass fail=$fail ===="
[ "$fail" -eq 0 ]
