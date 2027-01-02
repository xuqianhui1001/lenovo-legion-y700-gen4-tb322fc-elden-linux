# 设备级故障隔离记录与入口拒绝（2027-01-02）

**宿主离线实现与回归；未上机、未接触真机、未修改 `dev-lease`；生产首窗 `t-20270102-818f60` 仍为 0/1。** 这次补的是[生产首窗阻塞](who-linux-only-real-20270102.md#仍阻塞生产首窗-t-20270102-818f60-01)第 2 项的设备侧一半：故障后隔离记录跨进程、重启保留，并在仓库设备入口拒绝继续访问（含不经过 `dev-lease` 的直接取锁入口）。不替代板侧原子领取、续持冻结、同包 J1–4 QEMU 和独立恢复路径。

## 口径与实现

- **记录路径**：按 `TAB`（缺省顺序 `TAB` → `TABLET` → `root@192.168.7.1`）转义，口径与设备锁文件 key 一致：`$HOME/.local/state/elden-device-quarantine/<key>.quarantine`；可用 `XDG_STATE_HOME` 或 `DEVICE_QUARANTINE_DIR` 覆盖。落在用户状态目录而非 `/tmp`，跨进程保留，重启后仍在。
- **只判存在，fail closed**：记录为空、损坏、无权限、符号链接都按已隔离处理，不解析正文。删除 `/tmp` 锁、PID 退出、超时或锁后来可取都不会清除。
- **创建/解除**：[device-quarantine.sh](../scripts/device-quarantine.sh) 的 `set --reason TEXT` 用 `umask 077`、临时文件加硬链接原子创建，已存在则拒绝覆盖；`clear --reason TEXT` 才解除。两者追加 `events.log`（UTC 时间、动作、目标、uid、原因）。`status` 只输出固定首行 `quarantine=set|none` 和记录字段/路径。
- **入口拒绝**：
  - [lib-device-lock.sh](../scripts/lib-device-lock.sh) 的 `device_lock_acquire` 在 `DEVICE_LOCK_HELD=1` 快路径**之前**检查隔离，因此套在 `dev-lease` 外层传入的已持锁环境也不能绕过；所有调用 `device_lock_acquire` 的仓内入口（`device-lock.sh`、`device-ctl` 需要取锁的子命令、`fb-boot`/`flash-b`/`slot-switch`/`mod-loop` 等）都会拒绝。
  - [device-lock.sh](../scripts/device-lock.sh) `--status` 在隔离时首行打印 `QUARANTINED (<path>)`，仍可看锁状态。
  - [device-ctl](../scripts/device-ctl) 普通 `who` 与 `who --linux-only` 在触碰设备前返回固定 `who=quarantine`（rc=1）；`who --linux-only` 的 `target-error`/`lock-error` 仍先判。补丁 [0002-device-ctl-quarantine-guard.patch](../patches/who-linux-only/0002-device-ctl-quarantine-guard.patch) 叠在已落地的 0001 上。

## 离线实测

所有回归从仓根以干净环境运行，隔离目录/锁/客户端桩都在私有临时目录；未在真实 `$HOME` 留下隔离记录。新增 [test-device-quarantine.py](../scripts/test-device-quarantine.py) 覆盖：`status/set/clear` 与原子不覆盖、`events.log`、跨进程与换锁文件后保留、`DEVICE_LOCK_HELD=1` 嵌套绕过被拒、`device-lock.sh` 正反例、普通 `who` 与限定 `who --linux-only` 零客户端调用、按目标隔离（另一 TAB 不被挡）、符号链接/损坏记录 fail closed、默认 XDG/HOME 路径与 reason 注入校验。

| 回归 | 模式 | 结果 | 关键读数 |
|---|---|---|---|
| [test-device-quarantine.py](../scripts/test-device-quarantine.py) | `-IBS` / `-OIBS` | 各 **5/5** | 无真实客户端调用；退出码/固定输出逐项断言 |
| [test-who-linux-only.py](../scripts/test-who-linux-only.py) | `-IBS` / `-OIBS` | 各通过（14 + 20 例） | 新增 2 例隔离：限定 `who` 与普通 `who` 均 `who=quarantine`、零客户端调用；`0001`+`0002` 反向到精确 base、前向回精确当前件；`adb=0 fastboot=0` |
| [test-who-supervisor.py](../scripts/test-who-supervisor.py) | `-IBS` / `-OIBS` | 各 **3/3** | 正常/外超时/TERM 首码 0/124/143，本机清理 0，原双锁先忙后同时独占 2/2 |
| [test-hw-scheduler.py](../scripts/test-hw-scheduler.py) | `-IBS` / `-OIBS` | 各 **46/46** | 未改调度器逻辑，回归无漂移 |
| [test-hw-queue.py](../scripts/test-hw-queue.py) | `-IBS` / `-OIBS` | 各 **4/4** | 同上 |
| [fixture-run.sh](../scripts/fixture-run.sh) `--selftest` | 宿主 | **32/32** | 含入口持锁与嵌套继承 |
| `device-ctl selftest` | 宿主 | **102/102** | 未改既有子命令语义 |

当前件摘要：`device-ctl` `d98ac1e9491dbc224c9974ff3130f209f312e07866aa5ae6eebe97c609c7bde4`、`lib-device-lock.sh` `c28745d23aeac706f3ace82c61b976a353987ce033781884c0e554311913b962`、`device-lock.sh` `4854e9aac95ad5fdc91091ce106e4ba6a652ef51686ca5cc13d22405a2c8c502`、`device-quarantine.sh` `26bf8d2a06247aa370f2e4de3823d4c6d13508fbbbdca908d7940ee24304572f`、补丁 0002 `553a04786625854443b66051d7698c56a7575cb68137e0be79fd1f4820a8efbb`。测试本轮为适配两个补丁与新增隔离例更新了 `test-who-linux-only.py`、`test-who-supervisor.py` 的摘要/补丁序列，未降低既有断言。

## 未证与仍阻塞

1. **`dev-lease` 自身不读该记录**：`dev-lease run` 仍会先取得自己的租约与桥锁，再由被包裹的仓内命令在启动/取锁时拒绝；`dev-lease` 直接包 `adb`/`fastboot` 时不会查这个文件。跨项目冻结需要 host-budget/dev-lease 侧接入，本次未改外部项目。
2. **仅宿主离线**：没有真机或本机重启实测；`who=quarantine` 的零客户端调用是在桩环境验证。没有验证隔离期间真机仍可被忽略锁的裸 `adb`/`fastboot` 访问（原有协作模型边界）。
3. 生产首窗仍缺：板侧原子独占领取、租约续持与到期冻结、故障后跨入口隔离的真机实测、同包 J1–4 QEMU 及独立恢复路径；有序收验触发器与停用流程也未上线。未接真机首窗，`t-20270102-818f60` 保持 **0/1**。

## 复跑

```sh
cd /home/xuqianhui/y700-elden
for m in -IBS -OIBS; do
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-device-quarantine.py
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-who-linux-only.py </dev/null
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-hw-scheduler.py
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-hw-queue.py
done
for m in -IBS -OIBS; do
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-who-supervisor.py </dev/null
done
env -i PATH=/usr/bin:/bin LC_ALL=C device/scripts/fixture-run.sh --selftest
env -i PATH=/usr/bin:/bin LC_ALL=C device/scripts/device-ctl selftest
```

隔离演练只许用临时目录，例如 `DEVICE_QUARANTINE_DIR=$(mktemp -d) device/scripts/device-quarantine.sh set --reason drill`；解除必须显式 `clear --reason ...`，不要用删除临时目录代替实机隔离解除。
