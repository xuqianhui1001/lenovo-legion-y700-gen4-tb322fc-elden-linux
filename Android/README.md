# Android/ — 原生 Android（ZUXOS / 设备 A/B 槽 / 双系统）主题

> **范围**：设备上的**原生** Android（原厂 ZUXOS、a/b 槽、ABL/GPT、super 动态分区、vbmeta/AVB/KSU、
> recovery、debug adb、EDL/fastboot 写盘）。**不含** Android 容器（`droidloom/`、`waydroid/`）
> 与 ATL（`atl/`）；UEFI 引导归顶层 `uefi/`（本目录只做 Android 侧摘要指针）。
> 主线是 Linux。保留双系统切换与系统初始化故障诊断。

[双系统重部署实测](android-aslot-redeploy-20261225.md) · [布局摘要](docs/README.md) · [工具](scripts/README.md) · [报告](reports/README.md) · [故障记录](pitfalls/README.md) · [引导链](../uefi/README.md)

## 进度与下一步

**2027-01-02 · 原生系统。** [12 月 25 日重部署](android-aslot-redeploy-20261225.md)时，按实际 LP 分段修正写入后 a 槽进桌面，开发者选项恢复；当时仍保留 `vendor_a` 三个调试块。该次成功不说明今天的槽位或分区表。

**2027-01-03 · LUN0 canonical 已定盘。** 现场只读读回主/备表（`d903f4bb…` / `bd68a833…`）确认为 **18 项双系统布局**：`super` 22 GiB、`userdata` `5972392..73277434`、`linux17` `73277435..123871226`、`pstoreblk` `5970344..5972391`；无 `denial`/`eldenesp`。Denial 16 项只留历史，canonical 改为 `device/assets/gpt-dual18/`，护栏/线刷 XML 护栏/共存契约脚本已同步（槽后缀分区 byte6 随切槽变化，仅提示不判漂移）。详见[核对报告](reports/android-lun0-canonical-18-20270103.md)。

**下一步**：
- 恢复 `vendor_a` 3 个 debug 块前，先确认替代 adb 维护通道与回滚条件（Linux b 侧 + 屏幕操作），未确认前不写。
- a 槽 KSU 旧计划前提已变（重部署后状态），另行评估，不作为恢复步骤。
- 本次未写设备；LUN0 写表仍属无人值守跳过项。

## 先看这几条（违反即事故）

1. **设备现态判据 = `device/scripts/device-ctl who`**（Linux 侧只看 `ssh 192.168.7.1`）；`adb` 非空 ≠ 本机在 Android。
2. **写 super 内任意块前必须按 LP extents 算真实物理 LBA**（`android-lpdump.py` 同格式解析 geom/metadata）；写后用真实 extents 挂载验证，不能用连续 dm-linear 自证。
3. **能用 fastboot 完成的不进 EDL**；写分区/GPT/槽前先 dump 双表与被覆盖分区并记回滚路径，写后读回；`fastboot --set-active` 单发 + 读回 `current-slot`。
4. **归档 `.img` 禁跑 `fsck.f2fs -l` 等原地改写工具**；pending 镜像只读（先复制副本或 `debugfs -R`/`ro` 挂载）。
5. **debug adb 不要改 `ro.debuggable=1`**（会触发 Settings `logpersist` 控制器在 Enforcing 下崩开发人员选项）；只保留 vendor init 强制 adb 即可。
6. 当前 canonical = [18 项双系统表](docs/android-device-layout.md)（`device/assets/gpt-dual18/`），但每轮写盘前仍须现 dump 本机双表；不能据旧样本推断清除分区的影响范围。
