# `uefi-flashed-trial.sh` LUN/写前预检实机复核（2027-01-03）

> 窗口：持有 `dev-lease run uefi:lun-preflight-verify -s y700 --mode read`，设备在 Linux（`root@192.168.7.1`，active=`_b`）。只读预检；**未进 fastboot、未写分区、未切槽、未重启**，完成后租约已释放；收尾 `device-ctl who` 仍在线 Linux、active `_b`。

## 1. 本轮补丁

| 项 | 内容 |
|---|---|
| `--preflight-only` | `uefi/mu-silicium/scripts/uefi-flashed-trial.sh` 新增：只跑 `[pre]` Linux 侧 `check-label` + `blockdev` 尺寸预检，通过即停（落 `VERDICT=PREFLIGHT_OK`、rc=0），**停在 `a_slot_prep`/trial gate/进 fastboot/写盘之前**；`--dry-run` 打印 `preflight_only=1` |
| 实机抓到的缺陷 | 首跑实机三件全部 `PART_LUN_MISMATCH`：`partlun.py check-label $PART --dev ...` 与 argparse 的 `--label` 口径不符（argparse rc=2，不是 LUN 不符）。已修 `device/scripts/partlun.py` 支持文档口径位置标签（保留 `--label`），脚本改用显式 `check-label --label $PART --dev ...`；自检补 CLI 契约（主机上位置/显式标签都应 rc=4 而非 argparse rc=2） |
| 离线自检 | `uefi/grub-esp/scripts/selftest-uefi-scripts.sh` **87 PASS / 0 FAIL**（新增 preflight-only 成功路径、`PART_LUN_MISMATCH`、`PART_TOO_SMALL`、失败路径零 fastboot、顺序断言）；`partlun.py --selftest` PASS |

## 2. 实机读数（只读）

| 分区 | `readlink -f` | sysfs LUN | 尺寸 B | `check-label --label <part> --dev <dev>` | verdict |
|---|---|---|---|---|---|
| `recovery_b` | `/dev/sde57` | `0:0:0:4` → LUN4 | 104857600 | `lun=4 且 /dev/sde57 一致（ok）` rc=0 | `VERDICT=PREFLIGHT_OK ... psz=104857600 imgsz=2500` |
| `boot_b` | `/dev/sde45` | `0:0:0:4` → LUN4 | 100663296 | `lun=4 且 /dev/sde45 一致（ok）` rc=0 | `VERDICT=PREFLIGHT_OK ... psz=100663296 imgsz=2500` |
| `misc --slot b` | `/dev/sda7` | `0:0:0:0` → LUN0 | 1048576 | `lun=0 且 /dev/sda7 一致（ok）` rc=0 | `VERDICT=PREFLIGHT_OK ... psz=1048576 imgsz=2500` |
| `dtbo_a`（直接只读核对） | `/dev/sde16` | `0:0:0:4` → LUN4 | 33554432 | `lun=4 且 /dev/sde16 一致（ok）` rc=0 | —（未清 dtbo_a） |

- 设备内核 `7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb`（新 UFS sysfs 布局 `host0/target0:0:0/0:0:0:<lun>/block/...`，`partlun.lun_from_sysfs()` 两个位置都能解析）。
- 反例（真实 sysfs）：`check-label --label boot_b --dev /dev/sda7`（misc 节点）⇒ `boot_b 属于 LUN4，但 /dev/sda7 是 LUN0`，rc=4。
- 主机侧 `--dry-run`：`boot_b`/`recovery_b` → `LUN4`，`misc --slot b` → `LUN0`，`no_such_part --slot b` ⇒ **rc=2**（设备访问前拒绝）。
- ssh 不可达失败路径：`TAB=selftest@127.0.0.1` + fastboot 桩 ⇒ **rc=6**、`VERDICT=NO_LINUX_PREFLIGHT`、桩日志零 fastboot 调用。

## 3. 边界 / 未做

- 本轮**没有真实 flash / set_active / reboot**，也没有触发 `a_slot_prep` 的 `dtbo_a` 清零写路径（该路径仍需显式 `--yes-wipe-dtbo-a`、备份+读回窗口）；`dtbo_a` LUN 闸本体已用真实 `check-label`（rc=0）+ 离线 stub 覆盖，写路径待后续显式窗口。
- `--preflight-only` 与真跑预检都要求设备已在 Linux 且 ssh 可达；fastboot 态会按设计返回 rc=6 拒绝盲刷。

## 4. 证据

`uefi/reports/artifacts/uefi-flashed-trial-lun-preflight-device-20270103/`：
- `results.txt`、`preflight-{recovery_b,boot_b,misc}.out`、各 `preflight-*/lun-gate.txt` + `verdict.txt`
- `sysfs-readback.txt`、`dry-run-examples.txt`、`unreachable.txt`（`unreachable-out/verdict.txt`）
- `selftest.txt`（87/0）、`partlun-selftest.txt`、`run-device-preflight.sh`（窗口内只读脚本）
