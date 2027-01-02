# `who --linux-only` 真机只读组件验证（2027-01-02）

**范围：只验证已落地的限定首读组件在真机上经 `dev-lease` 独占与仓内桥锁可读同机 Linux `_b`，以及持锁期间的入口互斥；不是生产首窗。** 未启用[调度器](hw-scheduler-decision-20270102.md)后端，未领取或修改任务板卡，未执行写入、引导、切槽、输入或安装；生产首窗卡 `t-20270102-818f60` 仍为 **0/1**。落地与离线回归见[落地记录](who-linux-only-landing-20270102.md)。

## 输入与判据

[摘要清单](artifacts/who-linux-only-real-20270102/inputs.sha256)与工作树一致：`device-ctl` `aa7479e9`、`lib-device-lock.sh` `cb5f4315`、`lib-ssh.sh` `98fdf5f7`、补丁 `3f005c4c`。设备现态为 TB322FC/elden，经 USB-NCM 目标 `root@192.168.7.1`；全程只读一条远端命令 `uname -s && uname -r && hostname && qbootctl -a`。

## 实测

| 项 | 命令/条件 | 结果 | 证据 |
|---|---|---|---|
| 真机限定首读 | `TAB=root@192.168.7.1 dev-lease run device:who-linux-only-real-20270102 -s y700 --mode exclusive -- device/scripts/device-ctl who --linux-only` | `who=linux_b`，rc=0；dev-lease 日志 `HA2EXB0E -> … (exclusive)`，结束后 `dev-lease: 无占用`、桥锁空 | [positive.txt](artifacts/who-linux-only-real-20270102/positive.txt) |
| 限定首读护栏 | 清掉 `DEVICE_LOCK_HELD/DEVICE_LOCK`、漏传 `TAB`、改目标为 `root@192.0.2.7` | 分别固定输出 `who=lock-error` / `who=target-error` / `who=lock-error`，均 rc=1；在进入 SSH 前返回 | 本报告 |
| 持锁期间入口互斥 | 另起 `dev-lease run … --mode exclusive -- sleep 5`，在租约已发布后查其他入口 | `dev-lease status --json` 显示 `HA2EXB0E held exclusive (run)`；桥锁 `flock -n` 失败；`device-lock.sh --status` 报 `BUSY`；竞争 `dev-lease run other:probe … -- true` rc=3；清环境 `who --linux-only` 报 `who=lock-error` rc=1；holder rc=0 后租约与桥锁均归零 | [cross-entry.txt](artifacts/who-linux-only-real-20270102/cross-entry.txt) |

`device-lock.sh --status` 的 `holder ...` 文本是锁文件里旧的写入记录，不代表当前持有者；本次判据是 `BUSY` 行与桥锁试锁失败。该互斥验证只覆盖正常持窗时的跨入口可见性，不等于故障后全局隔离。

## 偏差与未证

- **严格主机核验的反例未做成。** 尝试把子进程 `HOME` 指向空目录以触发未知主机拒绝，但 OpenSSH 按 passwd 主目录解析 `known_hosts`，不用 `HOME`；该次仍返回 `who=linux_b` rc=0。留作额外一次真实正例，[原样留证](artifacts/who-linux-only-real-20270102/home-env-observation.txt)，不计作反例，不重试。真实正例能说明 `-F none -o StrictHostKeyChecking=yes` 下现有 `known_hosts` 匹配；拒绝路径仍只由离线参数断言覆盖。
- 真实的超时/中断退场仍为[宿主 bwrap 三夹具 3/3](who-linux-only-landing-20270102.md)与[监督者回归](../scripts/test-who-supervisor.py)；本次没有在真机注错、截断或重复取数。本次真机只读共两次成功查询（正例与上述 `HOME` 偏差各一次），租约互斥探测的 holder 不访问设备。

## 仍阻塞生产首窗（`t-20270102-818f60` 0/1）

1. **板侧原子独占领取与续持冻结**：任务板尚无“按审批版本只认一次”的条件领取接口；`promote` 与 `claim` 分事务，TTL/heartbeat 到期冻结未接执行器。
2. **故障后全局隔离**：正常持窗互斥已验证，但隔离记录跨进程/重启生效并挡住本执行器以外的入口（含非 `dev-lease` 入口）尚未实现与实测。
3. **同包 J1–4 QEMU 及独立恢复路径**：尚无对应生产只读配方的同包 QEMU 原件与恢复证据。
4. 有序收验触发器、积压告警与停用流程未上线；调度器仍只支持 `--sim-dir` 模拟，不能接真机。

## 复跑

```sh
cd /home/xuqianhui/y700-elden
TAB=root@192.168.7.1 dev-lease run device:who-linux-only-real-20270102 -s y700 --mode exclusive -- \
  device/scripts/device-ctl who --linux-only
env -u DEVICE_LOCK_HELD -u DEVICE_LOCK TAB=root@192.168.7.1 \
  device/scripts/device-ctl who --linux-only   # 期望 who=lock-error，rc=1
```

真实调用只在独占租约窗口内持有桥锁，结束后立即释放；未改为普通 `who` 或 adb/fastboot 回退。
