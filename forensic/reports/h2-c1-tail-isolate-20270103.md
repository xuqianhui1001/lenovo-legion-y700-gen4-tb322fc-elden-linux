# H2-C1 K4：把晚期观察器的共享状态限制在 PID 1（2027-01-03）

**K2（0003）在非 PID 1 的 `kmsg_dump` / `kernel_restart` 路径上仍会写共享诊断状态；补丁 0004 已把这些写入全部限制到 PID 1。** 宿主测试显示旧版可被非 PID 1 回调把 reason 9 改成 1、取消普通重启的 LINE、让非 PID 1 的 commit 落一帧；新版普通 PID 1 路径逐字节不变，并拒收上述三种干扰。两轮独立 QEMU UFS2 实验各 **9/9** 通过（模块 `7b1794363742…`）。**仍为离线与 QEMU，未上机、未入上机包**；`t-20270102-5e941e` 的现场准入不变。

## 审查范围与结论

本项对应 K3 报告[“未上机、未部署”](h2-c1-tail-qemu-20270101.md)与条件项 `t-20270102-5e941e` 要求的“先审观察器并发及扰动”离线预审。只读源码、宿主夹具和 QEMU；没有取设备租约、没有设备命令、没有写生产、没有部署。分析基于 UFS2 镜像构建树 `device/out/h2-ufs-late-v2-k/`（Image `0d62a2a8…`）的 `kernel/printk/printk.c`、`kernel/reboot.c`，以及模块源 `kernel/general/drafts/h2-ufs-late/h2_blk_late.c`（`85e58e31…`，未改）和补丁 0003（`d90107a1…`）。

### 并发路径

1. `kmsg_dump_desc()` 只持 `rcu_read_lock()` 同步遍历 dumper，**没有跨回调串行锁**；`dump_list_lock` 只保护注册/注销（`kernel/printk/printk.c:4805,4893-4917`）。reason 枚举顺序为 UNDEF < PANIC < OOPS < EMERG < SHUTDOWN（`include/linux/kmsg_dump.h:23-30`），而本观察器 `max_reason = KMSG_DUMP_SHUTDOWN`，所以 panic/oops/emergency restart 的回调也会进入 `capture()`。
2. 普通重启在 `kernel/reboot.c:118-124,292-321` 依次执行重启通知、设 `SYSTEM_RESTART`、关设备、prepare 通知取 floor、迁移重启任务、`syscore_shutdown`、`pr_emerg`、`kmsg_dump(KMSG_DUMP_SHUTDOWN)`、`h2_late_commit()`、`machine_restart()`。`system_transition_mutex` 只串行 `reboot(2)` 系统调用（`kernel/reboot.c:741,787`）；树内还有直接调用 `kernel_restart()` 的非 PID 1 路径（如 `drivers/md/dm-verity-target.c:241,616`）以及在中断上下文调 `emergency_restart()` 的 `kmsg_dump(KMSG_DUMP_EMERG)`（`kernel/reboot.c:104`）。
3. 旧版 `request()` 对任何任务都写 `ordinary`；`capture()` 在 reason/状态/PID/`prepared` 任一不符时都写 `diag_reason = 1`；`commit()` 没有 PID 1 门。于是非 PID 1 的 `kmsg_dump` 可在命中帧写成后、commit 前把 reason 9 覆写成 1；非 PID 1 的 `kernel_restart` 可把 PID 1 的 `ordinary` 清掉而丢失 LINE，或直接 shell 一次 commit 写出不属于它的帧。PID 1 是单任务，`record`/`line`/`diag_*` 正文不会被另一个任务的 `capture()` 改写；问题集中在上述无门共享写。
4. **0004 改动**（[补丁](../../kernel/usb/patches/h2-ufs-late/0004-h2-tail-pid1-isolation.patch)，在 0003 之后应用）：
   - `request()` 只在 `current->pid == 1` 时更新 `ordinary`；`prepare()` 先核 PID 1 再读 `ordinary`；
   - `capture()` 先核 reason 与 PID 1，不符立刻返回（不读 `prepared`、不写 `diag_reason`）；只有 PID 1 的 `SHUTDOWN + SYSTEM_RESTART` 才继续检查一次性 `prepared`；
   - `commit()` 对非 PID 1 直接返回，不再写扇区。
   这样所有可写静态状态只由 PID 1 路径写入；非 PID 1/其他 reason 回调不读不写共享诊断状态。没有加锁、没有改线格式、没有改普通 PID 1 的扫描或写次数。前提是 Linux 任务不会同时在两处执行；未声称覆盖同一任务的并发注入或中断上下文伪造 `SHUTDOWN` 路径。

### 扰动与写次数

0004 只在非 PID 1 路径提前返回，普通 PID 1 路径指令/写次数不变；K2 原有的非末命中最多两次额外 `kmsg_dump_get_line`、复用 50 ms 扫描预算、回调内不打印/不分配/不睡眠/不写盘等性质不变。QEMU 两轮中 `off` 仍 0 次晚写，其余 8 例各 1 次提交并读回；全部 `guests.json` 仍由 `--replay` 核 ARM、扇区、外部 PL011 选段、SCSI 指令、复位和扇区外字节。这里仍是静态与模拟扰动边界，不是真机时延、块层持久性、MMIO 硬超时或独立复位可用性的证明。

## 离线验证

宿主夹具 [h2_ufs_tail_debug_host.c](../../kernel/usb/scripts/h2_ufs_tail_debug_host.c) 增加可选的 `H2_HOST_HOOK`（不设置时保持原流程），[新测试](../../kernel/usb/scripts/h2_ufs_tail_isolate_test.py) 对 0003 与 0003+0004 两个编译件做合成注入：

- 普通 PID 1 的 10 组输入（LINE、reason 6、reason 9、关 debug、错轮、读跳号/短读/超时）两版计数与 512 B 扇区逐字节相同；
- `other-dump`：旧版把有效 reason 9 改成 1 并使 `decode_tail` 拒收；新版保留 9，解码为 `offset=1, observed, match=True, length=52`；
- `other-restart`：旧版因非 PID 1 通知清掉 `ordinary`，退化成 kind 3、len 0、reason 1；新版仍产生 kind 2 LINE；
- `other-commit`：旧版由非 PID 1 写出 captured LINE（1 次写）；新版不写（0 次、扇区全零）。

测试结果（4/4 新测试 + 原有 10/10、7/7、8/8 全通过；`-B` 与 `-OB` 新测试均 4/4）见 [host-test.txt](artifacts/h2-c1-tail-isolate-20270103/host-test.txt)。在 `kernel/usb/` 复跑：

```sh
python3 -B scripts/h2_ufs_tail_isolate_test.py
python3 -B scripts/h2_ufs_tail_debug_test.py
python3 -B scripts/h2_ufs_diag_tail_test.py
python3 -B scripts/h2-ufs-late-verify-test.py
python3 -OB scripts/h2_ufs_tail_isolate_test.py
```

QEMU 部分在仓根用同一 K3 运行器加 `--isolate`（默认仍只应用 0003，旧 K3 归档可原样复跑），补丁后模块源摘要 `ed188e5e…`，模块 `7b1794363742…`；两轮各自 9 个用例全通过、18 个 boot/challenge 全部互异（跨两轮 36/36 互异）。Image `0d62a2a8761a…`、PCI 模块 `23a8d58c…`、对照见证 `fea26487…`、负控模块 `3a180fd3…`、写入者 `200c20de…` 与 K3 相同；`last`/`after` 的严格 LINE 扫描时间分别为 424416/296400 ns 与 282560/299744 ns（不是真机时间）。原始回读见 [guests-1.json](artifacts/h2-c1-tail-isolate-20270103/guests-1.json)、[guests-2.json](artifacts/h2-c1-tail-isolate-20270103/guests-2.json)；旧 [K3 归档](artifacts/h2-c1-tail-qemu-20270101/guests.json) 仍 `--replay` 通过。

```sh
export PATH="$HOME/agent-utility/local-scripts/host-budget:$PATH"
python3 -B forensic/scripts/h2-ufs-tail-qemu.py --isolate   # 两组，各 9/9
python3 -B forensic/scripts/h2-ufs-tail-qemu.py --replay \
  forensic/reports/artifacts/h2-c1-tail-isolate-20270103/guests-1.json
python3 -B forensic/scripts/h2-ufs-tail-qemu.py --replay \
  forensic/reports/artifacts/h2-c1-tail-isolate-20270103/guests-2.json
```

## 仍未完成 / 边界

- 0004 只是候选补丁，**没有进入任何真机包、清单或生产核**；K3 的“未上机、未部署”和 `t-20270102-5e941e` 的条件项原样保留。真机仍需独立审包、完整模块集与 QEMU 准入、观察器扰动/恢复读回、备份回滚、独立复位与逐轮批准，不在本轮放行。后续已另建仅本地的[离线候选包](h2-c1-tail-bundle-20270103.md)（全量 v2 模块 + 新 witness），不改变本条边界。
- 本轮没有验证真实 UFS/掉电持久性、DWC3/NCM、真实 systemd/Plymouth 环境及 `h2_tail_writer`/负控在设备上的影响；两个 QEMU 组只证明 PID 1 正常路径与三种非 PID 1 干扰的离线模型，不能替代真机轮次。
- [B17/B18/B19 早根路线](../../README.md)与 D23 状态不变；K3 历史报告 [h2-c1-tail-qemu-20270101.md](h2-c1-tail-qemu-20270101.md) 的 0003 原件与旧模块摘要不作改写，0004 结果由本报告独立记录。
