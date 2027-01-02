# `device-ctl who --linux-only` 落地与离线回归（2027-01-02）

任务 `t-20270102-392678` attempt 1（worker `a1-ba843d489b68d6acf7af338d`）。仅宿主离线/bwrap 验证，未接触真机、未运行真实 `adb`/`fastboot`/`qdl`/设备 SSH，未修改 [read-mail-outlook.sh](../scripts/read-mail-outlook.sh)、上游目录或其他既有未提交改动；未执行 `git add/commit/push/checkout/reset/stash`。历史报告 [hw-scheduler-decision-20270102.md](hw-scheduler-decision-20270102.md) 未改。

## 审阅结论与落盘决定

[补丁](../patches/who-linux-only/0001-device-ctl-who-linux-only.patch)（SHA-256 `3f005c4c2b1a7c108c0a80d22f31401b7bdcaff2363b3de4699e18e487b8b19b`）满足落地条件，**已合入** [device-ctl](../scripts/device-ctl)：

- **普通 `who` 兼容**：解析和分支未改普通 `who` 输出与调用序列；补丁前后在线/离线两例的普通 `who` 输出、`adb`/`fastboot`/`ssh` 调用序列逐项一致（套件内 `legacy unchanged=2`）。`--linux-only` 出现在旧入口时仍按旧口径枚举（测试先在精确还原的 base 副本核对 `online adb=1; offline fastboot=2 adb=1`），不会把参数误当普通枚举或自检。
- **`--linux-only` 严格只读帧**：只接显式 `TAB=root@<IPv4 四段十进制>` 目标，漏传 `TAB`、从 `TABLET`/默认补齐、非法目标均返回固定 `who=target-error`；要求外层 `DEVICE_LOCK_HELD=1`、`DEVICE_LOCK` 存在且 fd 9 与之为同一文件，否则固定 `who=lock-error`；单次只读命令为 `uname -s && uname -r && hostname && qbootctl -a`，经 `timeout -k 5 8` 与只读整帧正则校验（`Linux\n<UTS>\nelden\nActive slot: _b\n`），退出 255 即使帧合法也只报 `who=ssh-error`；超时报 `who=timeout`，帧/身份错误报 `who=identity-error`。
- **无自由文本泄露**：成功与所有失败分支只输出固定 `who=<状态>`；`who --linux-only` 的用法错误只输出 `who=usage`（rc=2），不输出远端 stderr、主机名文本或帮助正文。测试逐例断言 stdout 精确匹配、stderr 为空。

落地前后 [device-ctl](../scripts/device-ctl) 摘要：`f7a434f52f681a3a0e832b6607eaab6040adddad95e8e3e7a966ec229ddf1598` → `aa7479e9573b5bfdc0ed3370f500366f4a47eadc8e2b3bcd9e2278aa9c34d051`，`patch --batch --fuzz=0 -p1 -N` 干净应用且 `bash -n` 通过；落地前 `git apply --check` 通过。

## 离线自测适配（仅两处测试脚本）

为让套件同时支持「落地前工作树 = base」和「落地后工作树 = applied」，仅更新授权路径内的两个测试脚本；补丁原件、库文件、业务脚本其他部分均未改。未降低断言强度：

- [test-who-linux-only.py](../scripts/test-who-linux-only.py)：guest 接受 `device-ctl` 为 base 或 applied 摘要；若工作树已是 applied，先在私有副本中 `-R` 精确还原到 base 核对旧行为与旧参数枚举，再 `-N` 精确前向还原为 applied 后跑全部限定模式断言。普通 `who` 前后对照、32 个检查例、`bash -n`、反向清洁性均保留。
- [test-who-supervisor.py](../scripts/test-who-supervisor.py)：host/guest 允许 `device-ctl` 为 base 或 applied 摘要；base 时在隔离区应用补丁，applied 时直接核摘要与 `bash -n`；其余隔离、三夹具、双锁与进程收割断言不变。

## 验收结果（实测）

所有回归均从仓根以干净环境运行：`env -i PATH=/usr/bin:/bin LC_ALL=C python3 <mode> device/scripts/<test>.py`。日志在 [evidence artifacts](artifacts/who-landing-20270102/)（原始运行目录 `device/out/who-landing-20270102/` 不入库）。

| 回归 | 模式 | 结果 | 关键实测 |
|---|---|---|---|
| [test-who-linux-only.py](../scripts/test-who-linux-only.py) | `-IBS` | rc=0，**32/32** | 14 例仅 1 次 SSH 桩调用 + 18 例无客户端调用；`adb=0 fastboot=0`、`scp=0`、零残留进程、原桥锁可重取、未建日志、`reverse=exact worktree=applied`；超时 8.020s |
| 同上 | `-OIBS` | rc=0，**32/32** | 同上；`worktree=applied`；超时 8.022s |
| [test-who-supervisor.py](../scripts/test-who-supervisor.py) | `-IBS` | rc=0，**3/3 夹具** | 正常/外超时/TERM：首码 0/124/143，本机清理 0/0/0，耗时 45.0/2269.6/303.1 ms；每次仅 1 次 SSH、`other=0`、`extra=0`、原双锁先忙后同时独占 **2/2**、`echild=1`、`continued=0` |
| [test-hw-scheduler.py](../scripts/test-hw-scheduler.py) | `-IBS` | rc=0，**46/46** | 17.625s，全部 `ok` |
| 同上 | `-OIBS` | rc=0，**46/46** | 16.865s，全部 `ok` |
| [test-hw-queue.py](../scripts/test-hw-queue.py) | `-IBS` | rc=0，**4/4** | 全部 `ok` |
| 同上 | `-OIBS` | rc=0，**4/4** | 全部 `ok` |

落地前基线同样全部通过并留日志：`who-linux-only` 两模式 32/32（[pre-IBS](artifacts/who-landing-20270102/who-linux-only-pre-IBS.txt)、[pre-OIBS](artifacts/who-landing-20270102/who-linux-only-pre-OIBS.txt)），`who-supervisor` 3/3（[pre](artifacts/who-landing-20270102/who-supervisor-pre.txt)），`hw-scheduler` 两模式 46/46（[pre-IBS](artifacts/who-landing-20270102/hw-scheduler-pre-IBS.txt)、[pre-OIBS](artifacts/who-landing-20270102/hw-scheduler-pre-OIBS.txt)），`hw-queue` 两模式 4/4（[pre-IBS](artifacts/who-landing-20270102/hw-queue-pre-IBS.txt)、[pre-OIBS](artifacts/who-landing-20270102/hw-queue-pre-OIBS.txt)）。落地后日志：[who-linux-only -IBS](artifacts/who-landing-20270102/who-linux-only--IBS.txt)、[-OIBS](artifacts/who-landing-20270102/who-linux-only--OIBS.txt)、[supervisor](artifacts/who-landing-20270102/who-supervisor.txt)、[hw-scheduler -IBS](artifacts/who-landing-20270102/hw-scheduler--IBS.txt)、[-OIBS](artifacts/who-landing-20270102/hw-scheduler--OIBS.txt)、[hw-queue -IBS](artifacts/who-landing-20270102/hw-queue--IBS.txt)、[-OIBS](artifacts/who-landing-20270102/hw-queue--OIBS.txt)。改前/改后摘要分别见 [pre-edit-sha256.txt](artifacts/who-landing-20270102/pre-edit-sha256.txt) 与 [post-edit-sha256.txt](artifacts/who-landing-20270102/post-edit-sha256.txt)。

## 首错、偏差与未证事项

- **首错**：规定的落地前后回归套件均首跑 rc=0，无首错。仅有一条非判据辅助命令误把 `bash -n` 用于 Python 测试文件并报语法错误，未作为验证依据；随后以实际运行验证，且清理了 `py_compile` 在 `device/scripts/__pycache__/` 新生成的两个 `.pyc`（未动既有缓存）。
- **分母偏差**：任务 brief 写 `test-hw-scheduler.py` 45/45，实测两模式均为 **46/46**（unittest 输出 `Ran 46 tests ... OK`），报告按实测分母记录，未改测试。
- **限制**：本结果只证明非特权 bwrap 私有命名空间里的桩环境与离散对象/锁检查。未验证真实设备目标映射、租约、真实 SSH 主机核验、真实 `qbootctl -a` 帧、同机同 boot、远端残留、真实板锁或跨入口冻结；生产首窗仍为 **0/1**。后续真机只读组件核对见[真机组件验证](who-linux-only-real-20270102.md)。原先 [hw-scheduler-decision-20270102.md](hw-scheduler-decision-20270102.md) 记录的 Markdown 链接检查首错属于历史留证，本次未重跑也未追溯修改。

## 复跑命令

```sh
cd /home/xuqianhui/y700-elden
for m in -IBS -OIBS; do
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-who-linux-only.py </dev/null
done
env -i PATH=/usr/bin:/bin LC_ALL=C python3 -IBS device/scripts/test-who-supervisor.py </dev/null
for m in -IBS -OIBS; do
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-hw-scheduler.py -v
  env -i PATH=/usr/bin:/bin LC_ALL=C python3 "$m" device/scripts/test-hw-queue.py -v
done
```
