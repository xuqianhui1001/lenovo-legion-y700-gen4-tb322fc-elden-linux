# Android/ — 原生 Android（ZUXOS / 设备 A/B 槽 / 双系统）主题

> **范围**：设备上的**原生** Android（原厂 ZUXOS、a/b 槽、ABL/GPT、super 动态分区、vbmeta/AVB/KSU、
> recovery、debug adb、EDL/fastboot 写盘）。**不含** Android 容器（`droidloom/`、`waydroid/`）
> 与 ATL（`atl/`）；UEFI 引导归顶层 `uefi/`（本目录只做 Android 侧摘要指针）。
> 主线是 Linux。保留双系统切换与系统初始化故障诊断。

[双系统重部署实测](android-aslot-redeploy-20261225.md) · [布局摘要](docs/README.md) · [工具](scripts/README.md) · [报告](reports/README.md) · [故障记录](pitfalls/README.md) · [引导链](../uefi/README.md)

## 进度与下一步

**2027-01-02 · 原生系统。** [12 月 25 日重部署](android-aslot-redeploy-20261225.md)时，按实际 LP 分段修正写入后 a 槽进桌面，开发者选项恢复；当时仍保留 `vendor_a` 三个调试块。该次成功不说明今天的槽位或分区表。

**待确认**：先核[同一设备的布局](docs/android-device-layout.md)与两份 GPT 表，再决定 LUN0 以 18 项双系统布局还是 16 项 Denial 布局为准，同步核验脚本。恢复原厂三块前先确认替代 adb 维护通道与回滚条件；a 槽 KSU 旧计划前提已变，另行评估，不作为恢复步骤。

## 先看这几条（违反即事故）

1. **设备现态判据 = `device/scripts/device-ctl who`**（Linux 侧只看 `ssh 192.168.7.1`）；`adb` 非空 ≠ 本机在 Android。
2. **写 super 内任意块前必须按 LP extents 算真实物理 LBA**（`android-lpdump.py` 同格式解析 geom/metadata）；写后用真实 extents 挂载验证，不能用连续 dm-linear 自证。
3. **能用 fastboot 完成的不进 EDL**；写分区/GPT/槽前先 dump 双表与被覆盖分区并记回滚路径，写后读回；`fastboot --set-active` 单发 + 读回 `current-slot`。
4. **归档 `.img` 禁跑 `fsck.f2fs -l` 等原地改写工具**；pending 镜像只读（先复制副本或 `debugfs -R`/`ro` 挂载）。
5. **debug adb 不要改 `ro.debuggable=1`**（会触发 Settings `logpersist` 控制器在 Enforcing 下崩开发人员选项）；只保留 vendor init 强制 adb 即可。
6. 18 项 GPT 是当时的样本，不能据此推断清除分区的影响范围。核对[设备与槽位](../device/docs/DEVICE/README.md)并先读回本机双表。
