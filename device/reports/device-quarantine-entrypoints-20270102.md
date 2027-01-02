# 设备隔离门补齐其余宿主入口（2027-01-02）

**宿主离线回归；未上机、未改 `dev-lease`、未创建真实隔离记录；生产首窗 `t-20270102-818f60` 仍为 0/1。** 前一轮[隔离记录与入口拒绝](device-quarantine-20270102.md)覆盖了调用 `device_lock_acquire` 的入口，但审计发现仍有直接 `ssh`/`adb`/`fastboot`/`scp` 或直接 `flock` 的宿主入口绕过隔离门；本轮逐项补上，使故障后隔离在仓内设备入口上 fail closed。

## 补齐的入口

| 入口 | 原绕过点 | 现行为 |
|---|---|---|
| [fixture-run.sh](../scripts/fixture-run.sh) | 直接 `flock` 取锁，不查隔离；`DEVICE_LOCK_HELD=1` 也直接跳过 | 取锁前先 `device_quarantine_check`；隔离时交 runner 写 `status=BLOCKED` / `stop_reason=BLOCKED:device_quarantined`，rc=4，零适配器调用；`--dry-run` 仍可离线路演 |
| [fb-boot.sh](../scripts/fb-boot.sh) | 只走 `lib-fastboot`，无隔离门 | 参数/`SER` 校验后、任何 fastboot 调用前拒绝（rc=1） |
| [firmware-audit.sh](../scripts/firmware-audit.sh) | `do_check` 直接 `ssh` | 进设备检查前拒绝；`--selftest` 不受影响 |
| [firmware-swap-a-class.sh](../scripts/firmware-swap-a-class.sh) | `dev_sh`/`dev_push` 直接 `ssh`/`scp`，可写设备 | 主流程在 `--selftest` 之后、任何设备访问前拒绝；`FW_DEV_STUB` 自检仍可离线跑 |
| [devlogs.sh](../scripts/devlogs.sh) | `pull`/`pstore`/`tail`/`watch` 直接 `ssh` | 这些子命令先拒绝；`serial` 只读本机串口不在此门内；顺带把误建的根目录 `logs` 改为已有的 `device/logs` |
| [gui-freeze-watch.sh](../scripts/gui-freeze-watch.sh) | 直接 `ssh` 且先开串口读进程 | 在任何串口/SSH 动作或证据目录创建前拒绝 |
| [linux-state-audit.sh](../scripts/linux-state-audit.sh) | 顶层无条件 `fastboot devices` 自动选 SN，`--device` 直接 `adb`/`fastboot` | 把 SN 探测移到参数解析后并只在 `--device/--edl` 做；设备模式先过隔离门。`--host` 不再触发 fastboot 枚举 |
| [preinstall-soname-check.sh](../scripts/preinstall-soname-check.sh) | `device-ctl ssh` 失败（含锁忙/隔离）后回退裸 `ssh`，绕过锁与隔离 | 设备命令先查隔离；仅当 `device-ctl` 不存在时才用裸 ssh 兜底，不再因 `device-ctl` 任何失败回退 |
| [zero-to-desktop-check.sh](../scripts/zero-to-desktop-check.sh) | 先走 `device-ctl wait-ssh`，但随后直接 `ssh`；隔离时误报“设备不可达” | 真跑模式在可达性检查前拒绝（rc=1）；`--list`/`--dry-run` 仍可离线用 |
| [device-regression.sh](../scripts/device-regression.sh) | 只经 `device-ctl` 间接受限；隔离时各项可能逐条失败 | 真跑模式开始前拒绝（rc=1）；`--selftest`/`--dry-run` 仍可用 |
| [bl-preunlock-evidence.sh](../scripts/bl-preunlock-evidence.sh) / [bl-unlock.sh](../scripts/bl-unlock.sh) | 直接 `adb` / `fastboot` 手工入口 | 取数/解锁前拒绝（rc=1）；保留离线用法/文件存在性检查在前 |
| [arm-console-run.sh](../scripts/arm-console-run.sh) | 直接 `fastboot devices`/`boot` | 参数与环境检查后、任何 fastboot 或串口动作前拒绝（rc=1） |
| [fixture-screen-teardown.sh](../scripts/fixture-screen-teardown.sh)（既有） | 走 `device_lock_acquire` | 本轮纳入回归：隔离时拒绝且零客户端调用 |

已由 `lib-device-lock.sh` 覆盖的 `device-lock.sh`、`device-job.sh`、`flash-b.sh`、`flash-recovery.sh`、`slot-switch.sh`、`mod-loop.sh`、`linux-gpt-apply.sh`、`to-fastboot.sh`、`to-bootloader.sh`、`trial.sh`、`as-client-deploy.sh`、`autotest-cycle.sh` 未改。`device-ctl`、`lib-device-lock.sh`、两补丁摘要与上一轮一致，未改。

## 离线回归

所有客户端都被私有临时目录里的 `ssh`/`scp`/`adb`/`fastboot` 桩替换，记录任何调用即失败；隔离目录、锁与证据目录都在临时目录。新增 [test-device-quarantine.py](../scripts/test-device-quarantine.py) 两组用例：

- `test_remaining_device_entrypoints_refuse_under_quarantine`：15 个调用场景（含 `fixture-run.sh` 在 `DEVICE_LOCK_HELD=1` 下）逐项断言非零退出、stderr 含 `device quarantined`、零客户端调用；`fixture-run` 的 summary 为 `status=BLOCKED` / `stop_reason=BLOCKED:device_quarantined`。
- `test_offline_modes_still_run_under_quarantine`：隔离下 `fixture-run --dry-run`、`fb-boot --help`、`firmware-audit --selftest`、`firmware-swap --selftest`、`zero-to-desktop --list/--dry-run`、`device-regression --dry-run` 均 rc=0 且零客户端调用。

| 回归 | 模式 | 结果 |
|---|---|---|
| [test-device-quarantine.py](../scripts/test-device-quarantine.py) | `-IBS` / `-OIBS` | 各 **7/7**（原 5 项 + 新 2 项） |
| [fixture-run.sh](../scripts/fixture-run.sh) `--selftest` | 宿主 | **32/32** |
| [device-regression.sh](../scripts/device-regression.sh) `--selftest` | 宿主 | **49/49** |
| [fb-boot-selftest.sh](../scripts/fb-boot-selftest.sh) | 宿主 | **4/4** |
| [firmware-audit.sh](../scripts/firmware-audit.sh) `--selftest` | 宿主 | 正例 + 3 阴性全过 |
| [firmware-swap-a-class.sh](../scripts/firmware-swap-a-class.sh) `--selftest` | 宿主 | 全过 |
| [test-who-linux-only.py](../scripts/test-who-linux-only.py) | `-IBS` / `-OIBS` | 各 14+20 例，`adb=0 fastboot=0`，两份摘要与工作树一致 |
| [test-who-supervisor.py](../scripts/test-who-supervisor.py) | `-IBS` / `-OIBS` | 各 3/3 |
| [test-hw-scheduler.py](../scripts/test-hw-scheduler.py) / [test-hw-queue.py](../scripts/test-hw-queue.py) | `-IBS` / `-OIBS` | 各 46/46、4/4（未改调度器，无漂移） |

复跑（仓根，干净环境）：

```sh
for m in -IBS -OIBS; do
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-device-quarantine.py
done
env -i PATH=/usr/bin:/bin LC_ALL=C device/scripts/fixture-run.sh --selftest
env -i PATH=/usr/bin:/bin LC_ALL=C device/scripts/device-regression.sh --selftest
env -i PATH=/usr/bin:/bin LC_ALL=C bash device/scripts/fb-boot-selftest.sh
env -i PATH=/usr/bin:/bin LC_ALL=C sh device/scripts/firmware-audit.sh --selftest
env -i PATH=/usr/bin:/bin LC_ALL=C sh device/scripts/firmware-swap-a-class.sh --selftest
```

## 未证与仍阻塞

1. **`dev-lease` 自身仍不读隔离记录**：本轮未改外部 host-budget 项目；`dev-lease run` 直接包 `adb`/`fastboot` 仍可在取得租约/桥锁后访问，需要 host-budget 侧接入（仓外范围）。
2. **只覆盖宿主 `device/scripts` 入口**：`driver-snapshot.sh` 与 `elden-to-bootloader.sh` 是在设备上运行的脚本，无法检查宿主隔离记录；经 `device-lock.sh` 的入口（如 `atspi-probe.sh`）会拒绝，但其 `lock_rc` 退出码表示未在本轮单独代理测试；`iterate.sh` 的设备动作委托给已加固的下游入口。
3. **仍未真机实测**：没有在真实 `$HOME` 设置隔离记录、没有重启验证、没有对真机注错或核对隔离期间所有裸客户端调用。测试只证明仓内上述入口在隔离记录存在时零客户端调用并拒绝。
4. 生产首窗仍缺：板侧原子独占领取、租约续持与到期冻结、故障后跨入口隔离的真机实测（含 host-budget 接入）、同包 J1–4 QEMU 与独立恢复路径、有序收验触发器与停用流程；`t-20270102-818f60` 保持 **0/1**。
