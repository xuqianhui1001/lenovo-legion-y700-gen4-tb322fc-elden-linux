# `uefi-flashed-trial.sh` LUN 归属闸 + Linux 侧写前预检（2027-01-03）

> 范围：主机脚本修改 + 离线自检，**零设备操作**（未 ssh/fastboot/写分区/切槽/重启）。
> 起因：`device/pitfalls/sessions/318-分区名到LUN归属要查表加反查.md`（#686）登记的未做项，以及
> [前一轮硬化报告](uefi-flashed-trial-hardening-20270103.md) §3 的遗留「仍按 by-partlabel 未做 LUN 校验」。

## 1. 改动（`uefi/mu-silicium/scripts/uefi-flashed-trial.sh`）

| 项 | 旧行为 | 新行为 |
|---|---|---|
| 主机侧 LUN 门 | 无 | 在参数校验/任何设备访问/dry-run 之前调 `device/scripts/partlun.py resolve $PART`；未知（rc=3）或同名歧义（rc=2）⇒ `REFUSE` rc=2；解析结果 `PART_LUN` 写进计划日志 |
| 设备侧 LUN 门 | 无 | 真跑 `[pre]` 阶段把 `partlun.py` 推到设备 `/tmp`（与 `slot-attr.py` 同款），用 `readlink -f /dev/disk/by-partlabel/$PART` 得真实节点，再跑 `check-label $PART --dev $PART_DEV`（标签/LUN/sysfs 三者一致）；不符 ⇒ `VERDICT=PART_LUN_MISMATCH` rc=6，**不写盘** |
| 写前尺寸预检位置 | `PSZ=$(sshc "blockdev ...")` 放在 `reboot bootloader` 进 fastboot **之后** ⇒ fastboot 态 ssh 必超时，真跑恒 `PART_MISSING` | 移到 `[pre]` Linux 阶段：先 LUN 门，再对 `readlink` 出的 `$PART_DEV` 跑 `blockdev --getsize64`，与镜像大小比较；ssh 不可达 ⇒ `VERDICT=NO_LINUX_PREFLIGHT` rc=6（拒绝在 fastboot 盲刷） |
| 预检顺序 | 写前检查缺/晚 | `[pre]` 预检 → `a_slot_prep`（仅 `*_a`）→ `trial gate` → `snap pre` → 进 fastboot → flash（自检断言行号 302<339<346<383） |
| `dtbo_a` 写门 | `uefi-a-slot-prepare.sh --yes-wipe-dtbo-a` 之前无 LUN 门 | 真清 `dtbo_a` 之前另跑 `check-label dtbo_a --dev $dtbo_dev`（不符或读不到节点即拒绝清，`VERDICT=ASLOT_PREP_FAIL` rc=5） |
| `--dry-run` | 只打槽/dtbo 计划 | 追加 `lun_gate=partlun:<part>->LUN<N>` 与真跑顺序（含 Linux 预检） |

## 2. 离线验证（新跑）

- `uefi/grub-esp/scripts/selftest-uefi-scripts.sh`：**70 PASS / 0 FAIL**（原 57 + 新 13；日志 `artifacts/uefi-flashed-trial-lun-preflight-20270103/selftest.txt`）。
  - 新增覆盖：dry-run `boot_a->LUN4` / `recovery_b->LUN4` / `misc->LUN0`；未知分区 `--part no_such_part --slot b` ⇒ rc=2 + 拒绝原因含 partlun 静态表；零 ssh/fastboot、不建产物目录；静态断言含设备侧 `check-label $PART --dev $PART_DEV`、`check-label dtbo_a`、`PART_LUN_MISMATCH`/`NO_LINUX_PREFLIGHT` verdict 及预检先于 trial gate/进 fastboot/刷写的行序。
  - 新增真跑失败路径（PATH 全桩 ssh/fastboot、临时锁）：`--part recovery_b --slot b` ⇒ rc=6、`verdict.txt=VERDICT=NO_LINUX_PREFLIGHT`、桩日志零 `fastboot` 写盘/切槽调用。
- `python3 device/scripts/partlun.py --selftest`：**PASS (FAIL=0)**（`artifacts/uefi-flashed-trial-lun-preflight-20270103/partlun-selftest.txt`）。
- 干跑样例：`artifacts/uefi-flashed-trial-lun-preflight-20270103/dry-run-examples.txt`（含未知分区拒绝 rc=2）。

## 3. 边界 / 未做

- 未上机；设备侧 `readlink`/partlun `check-label`/`blockdev` 的真实读数与 `dtbo_a` LUN 门仅在下一发真机窗口按实际输出复核，本轮不构成真机验收。
- 设备侧闸依赖 `sshc` 可达（设备在 Linux）；已在脚本里明确拒绝 fastboot 态盲刷，若现场从 fastboot 起步需先回 Linux。
- `flash-b.sh` / `slotboot-run.sh` 的 `by-partlabel` 仍未接入 `partlun.py`（不在本单范围）；`uefi-a-slot-prepare.sh` 本身的 `dtbo_a` 读写仍未内建 LUN 门（由本脚本调用前加闸）。
- 后续实机复核卡：`t-20270102-85b048`（`[需后续上机]`，需 `device:y700` 窗口；仅只读/干跑预检，不自动写盘）。

## 4. 2027-01-03 实机复核更新

- 上机只读复核发现设备侧 `check-label $PART --dev ...` 与 `partlun.py` argparse 的实际口径不符（缺 `--label` 会以 rc=2 误判 `PART_LUN_MISMATCH`）⇒ 已修 `partlun.py` 兼容位置标签并让脚本改传显式 `--label`，离线自检增至 **87/0**；同时新增 `--preflight-only` 只读预检入口。
- 实机读数与修复详见[实机复核报告](uefi-flashed-trial-lun-preflight-device-20270103.md)。
