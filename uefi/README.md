# uefi/ —— UEFI 固件与引导链（Mu/Silicium、ABL 槽/GPT/BCB、ESP/GRUB、双系统菜单）

> **主题边界**：本目录归**固件与引导链**，不是 Linux 内核线。主体是 Project Mu / Mu-Silicium（SM8750 自制 UEFI 固件）
> 的 EDK2/DXE 补丁与配方、UEFI payload 构建、ABL 槽位/GPT/BCB、ESP→GRUB 交棒与双系统菜单。
> 与 Linux 内核对界的只有 EFI-stub 交棒、DTB/dtbo overlay、cmdline 三处；内核侧改动仍在 `kernel/`。
> 2026-12-26 由 `kernel/uefi/` 升为顶层主题目录（同步 `patches/uefi/` → `mu-silicium/patches/`；2026-12-26 再按小节收拢 `mu-silicium/` `grub-esp/` `slot-gpt-bcb/`）。

## 进度与下一步

**2027-01-03 · 引导链（LUN 预检实机复核）。** [`uefi-flashed-trial.sh`](mu-silicium/scripts/uefi-flashed-trial.sh) 新增 `--preflight-only`（只读跑 Linux 侧 LUN+尺寸预检，通过即停，不进 fastboot/不写盘）；持 `device:y700` 只读窗口实测 `recovery_b`/`boot_b` → `/dev/sde{57,45}` LUN4、`misc` → `/dev/sda7` LUN0 均 `VERDICT=PREFLIGHT_OK`，`dtbo_a` 只读 check-label rc=0，未知分区 rc=2、ssh 不可达 rc=6 `NO_LINUX_PREFLIGHT` 且零 fastboot；实机首跑抓到并修复 `partlun.py check-label` 位置标签/`--label` 口径不符的假 `PART_LUN_MISMATCH`。离线自检 **87/0**（见[实机复核报告](reports/uefi-flashed-trial-lun-preflight-device-20270103.md)）。

**2027-01-03 · 引导链（LUN 预检）。** [`uefi-flashed-trial.sh`](mu-silicium/scripts/uefi-flashed-trial.sh) 接入 `partlun.py` LUN 归属闸：主机侧静态表先拒未知/歧义分区，真跑在**进 fastboot 前**（设备 Linux 侧）做 `check-label` + `blockdev` 分区尺寸预检，`dtbo_a` 清零前另加 LUN 门；同时修正旧版把 `blockdev` 放在 fastboot 态 ssh 必超时的顺序 bug（新增 `NO_LINUX_PREFLIGHT`/`PART_LUN_MISMATCH` 拒绝）。[离线自检](grub-esp/scripts/selftest-uefi-scripts.sh) 70/70（见[LUN 预检报告](reports/uefi-flashed-trial-lun-preflight-20270103.md)）。

**2027-01-03 · 引导链。** [`uefi-flashed-trial.sh`](mu-silicium/scripts/uefi-flashed-trial.sh) 现盘硬化：目标槽 `--slot a|b`（缺省由 `--part` 后缀推断，矛盾/无槽先拒绝）、`set_active`/`mark-successful`/getvar 读回不再写死 a、`dtbo_a` 清零需显式 `--yes-wipe-dtbo-a`、新增零设备 `--dry-run`；[离线自检](grub-esp/scripts/selftest-uefi-scripts.sh) 57/57（见[硬化报告](reports/uefi-flashed-trial-hardening-20270103.md)）。

**2027-01-02 · 引导链。** [补丁台账](versions/patches-uefi-status.tsv)本地补登 7 个目录，覆盖 119/119；[全链烟测](../device/scripts/qemu-full-chain-smoke.sh)缺镜像时提示显式指定，不再依赖旧 vk188；改动后复验默认全链 4/4、菜单 QMP Q-1..Q-6 全绿（L2 主机轨，见[家务报告](reports/uefi-housekeeping-20270102.md)）。

- **菜单**：[GRUB 夹具](reports/uefi-grub-menu-fixture-20261231.md)已有 QEMU 正反对照。下一步用真实按键和屏幕核选项、超时与实际去向；缺实物夹具。`recovery_b` 和 BCB 持久部署另需确认、备份、回滚和读回。
- **保留区**：[p71 实机已复现 initrd 覆盖 ramoops](reports/pstore-mu-uefi-initrd-overlap-repro-20261231.md)，不能代签菜单或内核修订。[Mu 问题草稿](drafts/pstore-mu-uefi-initrd-overlap-20261231/ISSUE-DRAFT.md)已补 2027-01-02 查重/通道/频率证据与预检（FAIL=0 WARN=5，receipt 4h 有效期内）；仍未外发，待用户核对并按发送时点重跑门禁。

## 目录索引

| 路径 | 内容 | 核对入口 |
|---|---|---|
| `reports/` | 现行报告（含 2026-12-25 双系统可行性调研）+ `artifacts/`、`trials/` 证据 | `reports/uefi-dual-boot-survey-20261225.md` |
| [旧轮取回](../device/reports/rotation-decision-20270102.md) | 旧世代实验与读数 | 按提交查，不沿用旧版本结论 |
| `mu-silicium/patches/` | Mu UEFI 补丁栈与各代配方 | [世代与组合](mu-silicium/patches/README.md) |
| `mu-silicium/scripts/` | Mu UEFI 构建/repack/logfs 解码/黑匣子/探针脚本（`probes/blackbox/`） | 各脚本头注 |
| `grub-esp/` | ESP 写入、GRUB 造件/嵌入菜单/字体/grubenv 脚本与 `patches/uefi-initrd-probe-20261115/` | 各脚本头注 / 补丁 README |
| `slot-gpt-bcb/scripts/` | a 槽 `dtbo` 清零/槽与 BCB 前置脚本（`uefi-a-slot-prepare.sh`） | 脚本头注 |
| `scripts` 证据与产物 | 脚本 `ROOT` 均按仓库根 `../../..` 解析 | — |
| `pitfalls/sessions/` | UEFI 线踩坑原文（含 76/191/939/304 等；`device/pitfalls/` 索引可查） | `device/scripts/pitfall query <kw>` |
| `reference/upstream-mu-silicium/` | Mu-Silicium 上游快照与 UFSDxe 补丁参考（只留小件，218 MB 仓外按需取） | `reference/upstream-mu-silicium/README.md` |

## 按问题找入口

- **GRUB 菜单夹具机检验收（2026-12-31，QEMU/QMP 阳性+阴性臂 PASS，真机 HIL 未执行）** → `reports/uefi-grub-menu-fixture-20261231.md`
- **Mu UEFI 把 initrd 分配进 DTB `ramoops` 保留区真机复现（2026-12-31，p71 + ESP/GRUB）** → `reports/pstore-mu-uefi-initrd-overlap-repro-20261231.md`
- **`uefi-flashed-trial.sh` LUN/写前预检实机复核（2027-01-03，只读窗口三件 PREFLIGHT_OK，自检 87/0）** → `reports/uefi-flashed-trial-lun-preflight-device-20270103.md`
- **`uefi-flashed-trial.sh` LUN 归属闸 + Linux 写前预检（2027-01-03，离线自检 70/0；实机复核见上）** → `reports/uefi-flashed-trial-lun-preflight-20270103.md`
- **`uefi-flashed-trial.sh` 槽位/DTBO 写门硬化（2027-01-03，离线自检 57/0，未上机）** → `reports/uefi-flashed-trial-hardening-20270103.md`
- **UEFI 双系统引导可行性与部署路线（最新）** → `reports/uefi-dual-boot-survey-20261225.md`（结论、当前盘面基线、分步 P0–P4、回滚与读回判据）
- **p69/pc1 定版件与补丁栈现状** → `mu-silicium/patches/README.md`（p69 = `38202e12…`，67 194 880 B；pc1 = `40d43397…`）
- **ESP/GRUB/双系统菜单 Android 侧摘要** → `Android/reference/uefi-bslot/README.md`（只留摘要指针，原件在本目录）
## 使用警告（过期/危险脚本，按前先读）

- `grub-esp/scripts/esp-install-grub.sh` / `esp-put-loader.sh` / `esp-apply.sh` 已于 **2026-12-27 适配现盘**：默认 ESP = `/dev/disk/by-partlabel/vendor_boot_b`（LUN4）、拒绝 `/dev/sda18`/`pstoreblk`/`--part eldenesp`、`esp-install-grub.sh`/`esp-put-loader.sh` 加 `--dry-run` 离线干跑；离线自检 `uefi/grub-esp/scripts/selftest-uefi-scripts.sh`。旧文档里仍写 `/dev/sda18`/`eldenesp` 的示例不可照抄。
- `grub-esp/scripts/grubfat-build-uefi-bootimg.sh` 产出 **Android boot header v3**，本机 ABL「接受但不跳」（PITFALLS #387/#497）；写 `recovery_b` 用 p69/pc2 的 67 MB **header v2 / base 0 / text_offset=0 / flags=0xa** 件。
- `slot-gpt-bcb/scripts/uefi-a-slot-prepare.sh` 会把 `dtbo_a` 写 32 MiB 全 0（有备份但不可逆于原生 Android a 槽启动）；2026-12-27 起无 `--yes-wipe-dtbo-a` 直接拒绝，对现盘先 `--check`。
- `mu-silicium/scripts/uefi-flashed-trial.sh` 已于 **2027-01-03 适配现盘并接入 LUN/写前预检**：`--slot a|b`/从 `--part` 推断、`--dry-run` 零设备预演、`--preflight-only` 只读预检通过即停、`set_active`/`mark-successful` 按目标槽、`dtbo_a` 清零需显式 `--yes-wipe-dtbo-a`、`partlun` 静态表拒绝未知/歧义分区、真跑要求设备在 Linux 先过 `check-label --label`+`blockdev` 尺寸预检（未过 `PART_LUN_MISMATCH`/`NO_LINUX_PREFLIGHT` 拒绝写盘）；现盘 b 槽试飞用 `--part recovery_b --slot b` 或 `--part boot_b`，真跑仍需现行设备窗口与写前备份。
- 写分区/GPT/槽/BCB 前先备份并读回；`fastboot --set-active` 单发 + 读回、禁连调/中断。

## 跨目录资产/证据指针

- 设备备份（不入库）：`device/backup/HA2EXB0E-16+512/redeploy-20261224/`（12-25 pre：`recovery_b`=TWRP、`vendor_boot_b`=空 ESP、`misc`、`dtbo_a` 等）
- 本地造件是否可用见[资源核对](../device/docs/RESOURCES/README.md)。
- Android 侧报告：`Android/android-aslot-redeploy-20261225.md`、`Android/docs/android-device-layout.md`
- 设备/槽位权威口径：`device/docs/DEVICE/README.md`；设备现态：`device/scripts/device-ctl who`
- QEMU 全链烟测（含 GRUB 造件调用）：`device/scripts/qemu-full-chain-smoke.sh`；试飞入口：`device/scripts/trial.sh`
