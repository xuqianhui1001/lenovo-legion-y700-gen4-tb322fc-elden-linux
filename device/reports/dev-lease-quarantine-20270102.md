# dev-lease 接入设备隔离记录（2027-01-02）

**宿主离线回归；未上机、未在真实状态目录创建或清除隔离记录。** 上一轮[隔离门补齐](device-quarantine-entrypoints-20270102.md)后只剩外部 `dev-lease` 不读仓内隔离记录；本轮在 host-budget 侧补齐，使其在取租约、排队或碰桥锁前 fail closed。生产首窗 `t-20270102-818f60` 仍为 **0/1**。

## 改动

- host-budget 仓 `local-scripts/host-budget`：[`lib/dev_lease.py`](../../../agent-utility/local-scripts/host-budget/lib/dev_lease.py) 的 `devices()` 新增可选绝对路径字段 `quarantine`；[README](../../../agent-utility/local-scripts/host-budget/README.md#设备调度) 同步说明。
- 入口检查：`run`（含 `take` 与 `--mode recover`）在取板锁前和等待唤醒持板锁后各查一次，发布租约前再查一次；只按 `os.path.lexists` 判存在，损坏符号链接、目录或不可读父目录均按已隔离拒绝，退出 2，stderr 给出目标与记录路径。等待中的队列标记由原有 `finally` 清掉；不创建租约、不创建桥锁、不写队列，也不影响其他设备。
- 本机 `~/.config/host-budget/devices.json` 为 `HA2EXB0E`（y700/elden）加入 `quarantine: /home/xuqianhui/.local/state/elden-device-quarantine/root_192_168_7_1.quarantine`，与[隔离脚本](../scripts/device-quarantine.sh)的默认路径和 key 口径一致。
- `dev-lease` 不解析、不删除、不代签隔离记录；清除仍只走设备侧显式 `device-quarantine.sh clear --reason`。`device-quarantine.sh set` 不取调度板锁，因此两者之间有极短检查竞态；子命令若走仓内设备入口仍会在入口复查，任意裸命令不能保证此窗口。

## 离线验证

新增 [test_dev_lease.py](../../../agent-utility/local-scripts/host-budget/test/test_dev_lease.py) 两例：隔离时 `run`/`take`（含损坏符号链接、目录和 `recover`）均在取锁前拒绝且不留下状态、锁、租约或队列，其他设备不受影响，显式清除后恢复；等待桥锁期间写入隔离记录，释放桥锁后等待者以 2 退出且不执行命令。全部在私有临时目录和私有配置文件上运行。

| 回归 | 结果 |
|---|---|
| `python3 test/test_dev_lease.py -v` / `python3 -OO test/test_dev_lease.py` | 各 **19/19**（原 17 + 新 2） |
| `python3 test/test_android_confirm_install.py` | **12/12** |
| `bash test/smoke.sh` / `bash test/b2-regression.sh` | 均退出 0 |

复跑（host-budget 目录）：

```sh
python3 test/test_dev_lease.py -v
python3 -OO test/test_dev_lease.py
python3 test/test_android_confirm_install.py
bash test/smoke.sh
bash test/b2-regression.sh
```

## 未证与仍阻塞

1. 只在临时配置与临时状态目录验证；未在真实 `$HOME` 设置隔离记录、未做真机重启或跨入口（含直接 `adb`/`fastboot`）隔离实测。测试不能代替设备侧隔离演练。
2. `dev-lease` 的状态/清单查询仍可能把已隔离设备显示为 `free`，是否加载以 `run` 拒绝为准；本轮未改展示口径。
3. 生产首窗仍缺：板侧原子独占领取、租约续持与到期冻结，故障后全局隔离的真机跨入口实测，同包 J1–4 QEMU 与独立恢复路径，以及有序收验触发器和停用流程；`t-20270102-818f60` 保持 **0/1**。
