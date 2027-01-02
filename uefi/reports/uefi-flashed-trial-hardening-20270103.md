# `uefi-flashed-trial.sh` 现盘槽位/DTBO 写门硬化（2027-01-03）

> 范围：纯主机侧脚本修改 + 离线自检，**零设备操作**（未 ssh/fastboot/写分区/切槽/重启）。
> 依据：`uefi/reports/uefi-logfs-selfblind-fix-20261226.md` §7 列出的 5 处过期写死；沿用 2026-12-27 旧脚本适配的 dry-run + 守卫口径。

## 1. 改动（`uefi/mu-silicium/scripts/uefi-flashed-trial.sh`）

| 项 | 旧行为 | 新行为 |
|---|---|---|
| 目标槽 | `set_active a` / `mark-successful a` / `getvar …:a` 全部写死 `a` | 新增 `--slot a\|b`；缺省从 `--part` 的 `_a`/`_b` 后缀推断；`--slot` 与 `--part` 后缀矛盾、或 `--part` 无后缀且未给 `--slot` ⇒ **任何设备访问/加锁前 rc=2 拒绝** |
| `set_active` / 读回 | 写死 a 槽，读 `slot-*/a` | 用解析出的 `$SLOT`；读回 `current-slot`、`slot-successful:$SLOT`、`slot-unbootable:$SLOT`、`slot-retry-count:$SLOT`；UNBOOTABLE 判定按目标槽，verdict `ASLOT_UNBOOTABLE`/`BSLOT_UNBOOTABLE` |
| `trial gate` | `--slot "${PART#boot_}"`（`recovery_b` 会变 `recovery_b`） | `--slot "$SLOT"` |
| `dtbo_a` 前置 | 凡 `*_a` 自动调 `uefi-a-slot-prepare.sh`（写门 2026-12-27 后已拒绝，但报错不明确） | 仅 `*_a` 触发；非 READY 时默认 **拒绝写盘**，需显式 `--yes-wipe-dtbo-a`（透传并保留备份+写 0+读回）或 `--skip-a-slot-prep`；`*_b`/`recovery_b` 不触发 |
| 前置只读快照 | 只采 boot/vbmeta 四个分区 | 追加 `recovery_b`、`vendor_boot_b` sha |
| 落地槽读数 | 变量 `SLOT=...cmdline...`，与目标槽无关 | 改名 `LANDED_SLOT`，`timing.txt` 另记 `target_part/target_slot` |
| 回滚提示 | 只认 `boot_a`/`vbmeta_a` 且引用已不在盘的 `device/backup/boot_a-pre-uefi-20261108.img` | 按 `$PART` 生成（boot_a/b、vbmeta_a/b、recovery_b、vendor_boot_b、任意），`boot_a` 不再硬编码不存在的备份件 |
| 预演 | 无 | 新增 `--dry-run`：参数/槽解析 + 计划打印，rc=0；不取锁、不建产物目录、不算 O_DIRECT sha、零 ssh/fastboot/device-ctl |

## 2. 离线自检（新跑）

- `uefi/grub-esp/scripts/selftest-uefi-scripts.sh`：**57 PASS / 0 FAIL**（原 35 项 + 新增 22 项；日志 `artifacts/uefi-flashed-trial-hardening-20270103/selftest.txt`）。
- 新增覆盖：`boot_a` 推断 slot=a；`recovery_b`/`boot_b` 推断 slot=b 且计划 `set_active b`、无 `set_active a`、不跑 a_slot_prep；`--yes-wipe-dtbo-a` 计划提示；slot/part 矛盾 rc=2；无后缀分区未给 `--slot` rc=2、显式 `--slot b` rc=0；ssh/fastboot 桩零调用；dry-run/拒绝门不创建产物目录；静态断言无写死 `fbx set_active a`/`mark-successful a`/`slot-unbootable:a`。
- 干跑样例见 `artifacts/uefi-flashed-trial-hardening-20270103/dry-run-examples.txt`。

## 3. 边界 / 未做

- 未上机、未运行任何真跑路径（未触 `device_lock_acquire`、`trial.sh`、ssh/fastboot、BCB、分区或槽）。
- 真跑时的 `set_active b`/`mark-successful b` 读回与 `dc` 侧行为仅在下一发真机窗口按实际输出验证；本轮不构成真机验收。
- `uefi-flashed-trial.sh` 仍按 `by-partlabel` 写盘（PITFALLS #318 已登记的既有状态，未在本单改动 LUN 校验）。
  > **2027-01-03 后续**：已接入 `partlun.py` LUN 归属闸与 Linux 侧写前预检，见 [LUN 预检报告](uefi-flashed-trial-lun-preflight-20270103.md)。
