#!/usr/bin/env bash
# check-droid-juicer-46-isolated.sh — droid-juicer 0.4.3 + lenovo,elden.toml 的免 root 隔离实跑门
#
# 跑什么：用当前树里的 configs/lenovo,elden.toml，在 bwrap 隔离根里跑 droid-juicer 0.4.3，
# 逐项核 20 件固件、2 个 folders 的落点/层级/字节数/sha，以及 status.json。
#
# 隔离边界：bwrap --ro-bind / / 只读看宿主，/tmp、/usr/share、/var/lib、/dev、/etc、/opt、
# /var/tmp 全部换成临时目录；mount/umount2 由 LD_PRELOAD 桩直接返回 0（不建 dm、不写盘、
# 不碰真实 /dev）。所以本门只证明配置语义/路径/复制结果，**不证明**真实 super 动态分区映射
# 或内核驱动取件；后两项仍需有包/上机窗口。
#
# 依赖输入（本地、只读）：
#   DROID_JUICER_BIN   droid-juicer 0.4.3 可执行文件（必需）
#   DROID_JUICER_SRC   （可选）0.4.3 源码树；给了且未编出 target/release/droid-juicer 时用
#                      cargo build --release --offline 编（需源码树已有 .cargo 镜像配置/依赖缓存）
#   SENSOR_SRC         传感器 config + sns_reg.conf 源；缺省取 device/out/denial-rootfs/
#                      stage-merged/usr/share/qcom/sm8750/LENOVO/TB322FC/sensors
#   PERSIST_IMG        persist 备份镜像（debugfs 只读 rdump 出 registry）
#   KEEP=1             保留临时隔离根（默认退出即删）
#
# 用法：
#   DROID_JUICER_BIN=/tmp/dj46-fork/target/release/droid-juicer \
#     distro/scripts/check-droid-juicer-46-isolated.sh
#
# 退出码：0 = 全 PASS；1 = 有 FAIL；2 = 缺输入/工具。
set -euo pipefail

HERE=$(cd "$(dirname "$0")/.." && pwd)
REPO=$(cd "$HERE/.." && pwd)
CONFIG=$REPO/distro/mobian/droid-juicer-elden-20261203/lenovo,elden.toml
SENSOR_SRC=${SENSOR_SRC:-$REPO/device/out/denial-rootfs/stage-merged/usr/share/qcom/sm8750/LENOVO/TB322FC/sensors}
PERSIST_IMG=${PERSIST_IMG:-$REPO/device/backup/HA2EXB0E-16+512/unique/part-persist.bin}
KEEP=${KEEP:-0}

die() { echo "ERROR: $*" >&2; exit 2; }
for t in bwrap gcc debugfs sha256sum python3; do
	command -v "$t" >/dev/null 2>&1 || die "缺工具：$t"
done
[ -f "$CONFIG" ] || die "缺配置：$CONFIG"
[ -d "$SENSOR_SRC" ] || die "缺 SENSOR_SRC：$SENSOR_SRC（见脚本头）"
[ -f "$PERSIST_IMG" ] || die "缺 PERSIST_IMG：$PERSIST_IMG"

if [ -z "${DROID_JUICER_BIN:-}" ] && [ -n "${DROID_JUICER_SRC:-}" ]; then
	if [ ! -x "$DROID_JUICER_SRC/target/release/droid-juicer" ]; then
		(cd "$DROID_JUICER_SRC" && cargo build --release --offline) || die "cargo build 失败"
	fi
	DROID_JUICER_BIN=$DROID_JUICER_SRC/target/release/droid-juicer
fi
[ -n "${DROID_JUICER_BIN:-}" ] && [ -x "$DROID_JUICER_BIN" ] || die "缺 DROID_JUICER_BIN（droid-juicer 0.4.3 可执行文件）"

ISO=$(mktemp -d "${TMPDIR:-/var/tmp}/dj46-iso.XXXXXX")
cleanup() { [ "$KEEP" = 1 ] || rm -rf -- "$ISO"; }
trap cleanup EXIT INT TERM

echo "== droid-juicer !46 隔离实跑 =="
echo "config : $CONFIG"
echo "binary : $DROID_JUICER_BIN"
echo "sensor : $SENSOR_SRC"
echo "persist: $PERSIST_IMG"
echo "iso    : $ISO"

mkdir -p "$ISO"/{etc/droid-juicer,usrshare/droid-juicer/configs,usrshare/qcom,varlib/droid-juicer,devfake/mapper,devfake/disk/by-partlabel,tmp,opt/bin,opt/djroot,vartmp/out}
cp "$CONFIG" "$ISO/usrshare/droid-juicer/configs/lenovo,elden.toml"
cp /etc/ld.so.cache "$ISO/etc/ld.so.cache"
cat > "$ISO/etc/droid-juicer/config.toml" <<'EOF'
[general]
extract_path = "/var/tmp/out"
EOF
cat > "$ISO/opt/bin/systemctl" <<'EOF'
#!/bin/sh
echo "fake-systemctl $*" >> /var/tmp/systemctl-called.log
exit 0
EOF
chmod 755 "$ISO/opt/bin/systemctl"

# 假 /dev 节点：droid-juicer 只 stat/路径拼接；mount 由 LD_PRELOAD 桩接管。
# /dev/null 必须是可 open 的普通文件（Rust Command::output 用 O_RDONLY 打开它）。
for p in control vendor_a modem_a bluetooth_a persist; do : > "$ISO/devfake/mapper/$p"; done
: > "$ISO/devfake/disk/by-partlabel/super"
: > "$ISO/devfake/null"; chmod 666 "$ISO/devfake/null"

# 源分区树（隔离 /tmp/<partition>）：全部从本地只读证据搭建。
mkdir -p "$ISO/tmp/vendor" "$ISO/tmp/modem" "$ISO/tmp/bluetooth" "$ISO/tmp/persist/sensors/registry"
cp -a "$REPO/device/backup/fw/vendor/." "$ISO/tmp/vendor/"
mkdir -p "$ISO/tmp/vendor/etc/sensors"
cp -a "$SENSOR_SRC/config" "$ISO/tmp/vendor/etc/sensors/config"
cp "$SENSOR_SRC/sns_reg.conf" "$ISO/tmp/vendor/etc/sensors/sns_reg_config"
cp -a "$REPO/device/backup/fw/modem/." "$ISO/tmp/modem/"
cp -a "$REPO/device/backup/fw/bluetooth/." "$ISO/tmp/bluetooth/"
debugfs -R "rdump /sensors/registry/registry $ISO/tmp/persist/sensors/registry" "$PERSIST_IMG" >/dev/null 2>&1 || true
[ -d "$ISO/tmp/persist/sensors/registry/registry" ] || die "debugfs 未能导出 persist registry"

# mount/umount2 桩：记录调用并返回成功，不执行真实挂载。
cat > "$ISO/shim.c" <<'EOF'
#define _GNU_SOURCE
#include <stdio.h>
int mount(const char *source, const char *target, const char *filesystemtype,
          unsigned long mountflags, const void *data) {
    dprintf(2, "[shim] mount(%s -> %s, fstype=%s, flags=0x%lx) -> 0\n",
            source ? source : "(null)", target ? target : "(null)",
            filesystemtype ? filesystemtype : "(auto)", mountflags);
    return 0;
}
int umount2(const char *target, int flags) {
    dprintf(2, "[shim] umount2(%s, %d) -> 0\n", target ? target : "(null)", flags);
    return 0;
}
int umount(const char *target) {
    dprintf(2, "[shim] umount(%s) -> 0\n", target ? target : "(null)");
    return 0;
}
EOF
gcc -shared -fPIC -O2 -o "$ISO/opt/dj-mount-shim.so" "$ISO/shim.c"
cp "$DROID_JUICER_BIN" "$ISO/opt/droid-juicer"
chmod 755 "$ISO/opt/droid-juicer"

set +e
bwrap --ro-bind / / \
	--bind "$ISO/etc" /etc \
	--bind "$ISO/usrshare" /usr/share \
	--bind "$ISO/varlib" /var/lib \
	--bind "$ISO/devfake" /dev \
	--bind "$ISO/tmp" /tmp \
	--bind "$ISO/opt" /opt \
	--bind "$ISO/vartmp" /var/tmp \
	--proc /proc \
	--unshare-all --die-with-parent \
	--setenv RUST_LOG debug \
	--setenv LD_PRELOAD /opt/dj-mount-shim.so \
	--setenv PATH /opt/bin:/usr/bin:/bin \
	--chdir /opt \
	/opt/droid-juicer -d lenovo,elden > "$ISO/run.log" 2>&1
rc=$?
set -e
if [ "$rc" != 0 ]; then
	echo "FAIL: droid-juicer rc=$rc" >&2
	sed -n '1,120p' "$ISO/run.log" >&2
	exit 1
fi

python3 - "$ISO" <<'PY'
import hashlib, json, os, sys
iso = sys.argv[1]
extract = os.path.join(iso, "vartmp/out")
qcom_sens = os.path.join(iso, "usrshare/qcom/sm8750/LENOVO/TB322FC/sensors")
fails = []
oks = []

def ok(m): oks.append(m)
def fail(m): fails.append(m)
def sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()

# 有效配置的逐项期望：20 件固件（19 件落 extract_path + 1 件落绝对传感器目录），2 个 folders。
# 源路径相对隔离 /tmp/<partition>/。
firmware = [
    ("vendor",    "firmware/gen80000_zap.mbn",                 extract + "/qcom/sm8750/gen80000_zap.mbn"),
    ("vendor",    "firmware/gen80000_gmu.bin",                 extract + "/qcom/gen80000_gmu.bin"),
    ("vendor",    "firmware/gen80000_sqe.fw",                  extract + "/qcom/gen80000_sqe.fw"),
    ("vendor",    "firmware/gen80000_aqe.fw",                  extract + "/qcom/gen80000_aqe.fw"),
    ("vendor",    "firmware/novatek_ts_csot_3k_fw.bin",        extract + "/novatek_ts_csot_3k_fw.bin"),
    ("vendor",    "firmware/aw882xx_acf.bin",                  extract + "/awinic/y700-gen4-speakers.bin"),
    ("vendor",    "firmware/vpu35_4v.mbn",                     extract + "/qcom/vpu/vpu35_p4.mbn"),
    ("modem",     "image/peach/amss20.bin",                    extract + "/ath12k/PEACH/hw2.0/amss.bin"),
    ("modem",     "image/peach/aux_ucode20.elf",               extract + "/ath12k/PEACH/hw2.0/aux_ucode.bin"),
    ("modem",     "image/peach/phy_ucode20.elf",               extract + "/ath12k/PEACH/hw2.0/m3.bin"),
    ("modem",     "image/peach/bdwlan.elf",                    extract + "/ath12k/PEACH/hw2.0/board.bin"),
    ("modem",     "image/peach/qdss_trace_config_v2.cfg",      extract + "/ath12k/PEACH/hw2.0/qdss_trace_config.bin"),
    ("modem",     "image/peach/regdb.bin",                     extract + "/ath12k/PEACH/hw2.0/regdb.bin"),
    ("modem",     "image/tmel_peach_20.elf",                   extract + "/ath12k/PEACH/hw2.0/tmel.bin"),
    ("bluetooth", "image/brhbtfw20.tlv",                       extract + "/qca/brhbtfw20.tlv"),
    ("bluetooth", "image/brhbtnv20.bin",                       extract + "/qca/brhbtnv20.bin"),
    ("bluetooth", "image/brhperifw20.tlv",                     extract + "/qca/brhperifw20.tlv"),
    ("bluetooth", "image/brhperinv20.bin",                     extract + "/qca/brhperinv20.bin"),
    ("modem",     "image/tmel_peach_20.elf",                   extract + "/qca/tmel_peach_20.elf"),
    ("vendor",    "etc/sensors/sns_reg_config",                qcom_sens + "/sns_reg.conf"),
]
for part, src_rel, dst in firmware:
    src = os.path.join(iso, "tmp", part, src_rel)
    if not os.path.isfile(src):
        fail("源缺失 %s/%s" % (part, src_rel)); continue
    if not os.path.isfile(dst):
        fail("目标缺失 %s" % dst); continue
    if os.path.getsize(src) != os.path.getsize(dst) or sha(src) != sha(dst):
        fail("字节/sha 不符 %s <- %s/%s" % (dst, part, src_rel)); continue
ok("20 件 firmware 逐项存在且字节/sha 与源一致")

# 落点全集恰好 20 个（extract_path 下 19 件 + qcom 绝对目标 1 件）
out_files = []
for root, dirs, files in os.walk(extract):
    for f in files:
        out_files.append(os.path.normpath(os.path.join(root, f)))
if len(out_files) != 19 or sorted(out_files) != sorted(os.path.normpath(d) for _, _, d in firmware[:19]):
    fail("extract_path 下文件集不是期望 19 件：%d 个，差异=%s" % (len(out_files),
         sorted(set(out_files) ^ {os.path.normpath(d) for _, _, d in firmware[:19]})))
else:
    ok("extract_path 下恰好 19 件，无额外文件")

# folders：两份目录按 basename 落盘（非整段相对路径），且内容逐文件一致。
# 1) vendor etc/sensors/config -> sensors/config（139 json）
# 2) persist sensors/registry/registry -> sensors/registry（扁平，无 registry/registry）
def compare_tree(src, dst, expect_dirs=True):
    if not os.path.isdir(src):
        fail("源目录缺失 %s" % src); return None
    if not os.path.isdir(dst):
        fail("目录缺失 %s" % dst); return None
    src_files = {}
    src_dirs = set()
    for r, ds, fs in os.walk(src):
        for d in ds:
            src_dirs.add(os.path.relpath(os.path.join(r, d), src))
        for f in fs:
            p = os.path.join(r, f)
            src_files[os.path.relpath(p, src)] = (os.path.getsize(p), sha(p))
    dst_files = {}
    dst_dirs = set()
    for r, ds, fs in os.walk(dst):
        for d in ds:
            dst_dirs.add(os.path.relpath(os.path.join(r, d), dst))
        for f in fs:
            p = os.path.join(r, f)
            dst_files[os.path.relpath(p, dst)] = (os.path.getsize(p), sha(p))
    if expect_dirs and src_dirs != dst_dirs:
        fail("子目录集合不符 %s: %s" % (dst, sorted(dst_dirs ^ src_dirs)))
    if src_files != dst_files:
        miss = sorted(set(src_files) - set(dst_files))[:3]
        extra = sorted(set(dst_files) - set(src_files))[:3]
        diff = sorted(k for k in set(src_files) & set(dst_files) if src_files[k] != dst_files[k])[:3]
        fail("目录内容不逐字节一致 %s: 缺%s 多%s 异%s" % (dst, miss, extra, diff))
        return None
    return len(src_files)

ncfg = compare_tree(os.path.join(iso, "tmp/vendor/etc/sensors/config"),
                    qcom_sens + "/config")
if ncfg is not None:
    ok("folders config 层级正确：sensors/config 下 %d 文件逐字节一致" % ncfg)

nreg = compare_tree(os.path.join(iso, "tmp/persist/sensors/registry/registry"),
                    qcom_sens + "/registry", expect_dirs=False)
if nreg is not None:
    if os.path.isdir(qcom_sens + "/registry/registry"):
        fail("folders registry 仍多套了一层 registry/registry")
    else:
        ok("folders registry 层级正确：sensors/registry 扁平 %d 文件逐字节一致" % nreg)

for no_layer in ("config/config", "sensors", "etc/sensors/config"):
    if os.path.exists(qcom_sens + "/" + no_layer):
        fail("folders 出现多余层级 %s" % no_layer)

# status.json：20 files + 2 folders，路径与期望一致
st_path = os.path.join(iso, "varlib/droid-juicer/status.json")
try:
    st = json.load(open(st_path))
except Exception as e:
    fail("status.json 读失败：%s" % e); st = {"files": [], "folders": []}

def sandbox_norm(p):
    p = os.path.normpath(p)
    if p.startswith("/var/tmp/out/"):
        return os.path.join(extract, p[len("/var/tmp/out/"):])
    if p.startswith("/usr/share/qcom/"):
        return os.path.join(iso, "usrshare", p[len("/usr/share/"):])
    return p

expected_status_files = {os.path.normpath(d) for _, _, d in firmware}
got_status_files = {sandbox_norm(p) for p in st.get("files", [])}
if len(st.get("files", [])) != 20 or got_status_files != expected_status_files:
    fail("status.files 不是期望 20 条：%d 条，差异=%s" % (len(st.get("files", [])),
         sorted(got_status_files ^ expected_status_files)))
else:
    ok("status.json files = 20 条且路径一一对应")

expected_folders = {
    os.path.normpath(qcom_sens + "/config"),
    os.path.normpath(qcom_sens + "/registry"),
}
got_folders = {sandbox_norm(p) for p in st.get("folders", [])}
if got_folders != expected_folders:
    fail("status.folders 不符：%s" % sorted(got_folders))
else:
    ok("status.json folders = 2 条（sensors/config、sensors/registry）")

# 日志：无 WARN/Unable；mount_part 走 /dev/mapper/<part>[_a]；systemctl dynpart 被调
log = open(os.path.join(iso, "run.log"), errors="replace").read()
bad_lines = [l for l in log.splitlines() if " Unable to " in l or " WARN " in l or l.startswith("WARN")]
if bad_lines:
    fail("运行日志有 WARN/Unable %d 条：%s" % (len(bad_lines), bad_lines[:3]))
else:
    ok("运行日志无 WARN/Unable to find/copy")

for dev in ("vendor_a", "modem_a", "bluetooth_a", "persist"):
    if ("/dev/mapper/" + dev + " -> /tmp/") not in log:
        fail("未见 mount_part 选中 /dev/mapper/%s" % dev)
if all(("/dev/mapper/" + d + " -> /tmp/") in log for d in ("vendor_a", "modem_a", "bluetooth_a", "persist")):
    ok("分区解析顺序命中：vendor_a / modem_a / bluetooth_a / persist")

sysctl_log = os.path.join(iso, "vartmp/systemctl-called.log")
if os.path.isfile(sysctl_log) and "start make-dynpart-mappings@super.service" in open(sysctl_log).read():
    ok("dynpart 代码路径触发：systemctl start make-dynpart-mappings@super.service")
else:
    fail("dynpart 未触发 systemctl start make-dynpart-mappings@super.service")

print("\n== 结果 ==")
for m in oks:
    print("  PASS  " + m)
for m in fails:
    print("  FAIL  " + m)
print("\nPASS=%d FAIL=%d" % (len(oks), len(fails)))
sys.exit(1 if fails else 0)
PY
