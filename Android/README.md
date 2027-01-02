# Android/ — 原生 Android（ZUXOS / 设备 A/B 槽 / 双系统）主题

> **范围**：设备上的**原生** Android（原厂 ZUXOS、a/b 槽、ABL/GPT、super 动态分区、vbmeta/AVB/KSU、
> recovery、debug adb、EDL/fastboot 写盘）。**不含** Android 容器（`droidloom/`、`waydroid/`）
> 与 ATL（`atl/`）；UEFI 引导归顶层 `uefi/`（本目录只做 Android 侧摘要指针）。
> 主线是 Linux。保留双系统切换与系统初始化故障诊断。

[双系统重部署实测](android-aslot-redeploy-20261225.md) · [布局摘要](docs/README.md) · [工具](scripts/README.md) · [报告](reports/README.md) · [故障记录](pitfalls/README.md) · [引导链](../uefi/README.md)

## 进度与下一步

**2026-12-26 · a 槽纯净基线已落机（D1）。** [12 月 25 日重部署](android-aslot-redeploy-20261225.md)后，D1 批次按真实 LP extents 把 `vendor_a` 3 个 debug 块回写为原厂 pre（LBA `3351335/3351337/3422683`，读回 sha 与目标件一致），同时 `init_boot_a` 回 `259 stock`（`e8206b81…`）、`vbmeta_a` 保持自签 Flags1（`419e01ac…`）；a 槽进 ZUXOS 桌面，`ro.debuggable=0`、`ro.adb.secure=1` 且 adb 在线。备件/读回在 `device/backup/HA2EXB0E-16+512/aslot-clean-20261226/`，证据见 [D1 设备报告](../device/reports/device-d1-ondevice-20261226.md)。12-31 只读采样再次确认 a 槽桌面指纹与属性（`sys.boot_completed=1`、`_a`、debuggable 0/0、adb 在线）。

**2027-01-03 · LUN0 canonical 已定盘并对账。** 现场只读读回主/备表（`d903f4bb…` / `bd68a833…`）确认为 **18 项双系统布局**：`super` 22 GiB、`userdata` `5972392..73277434`、`linux17` `73277435..123871226`、`pstoreblk` `5970344..5972391`；无 `denial`/`eldenesp`。Denial 16 项只留历史，canonical 改为 `device/assets/gpt-dual18/`，护栏/线刷 XML 护栏/共存契约脚本已同步（槽后缀分区 byte6 随切槽变化，仅提示不判漂移）。详见[核对报告](reports/android-lun0-canonical-18-20270103.md)；a 槽纯净基线与 KSU 离线评估见[状态对账](reports/android-baseline-state-20270103.md)。

**2027-01-03 · KSU 刷写入口补齐离线硬门与现存件默认值（未上机）。** `android-ksu-flash.sh` 原先默认 `device/out/android-root-20261119` 已缺失，三个模式的目标文件名与现存备份不匹配，dry-run 也会在缺件时继续打印。现改为默认解析现存件（flash=`aslot-clean-20261226/` 的 `vbmeta_a.ksu-5d93ba43.img`+`init_boot_a.ksu-e30ce75d.img`；`--revert`=`official-rom-15.10.259/` 原厂对；`--revert-preksu`=D1 `target_vbmeta_a_flags1_19ac.img`+`target_init_boot_a_259stock.img`），并加 `--verify` 纯离线入口与统一硬门（存在/尺寸 65536+8388608/默认件 SHA256/footer/vbmeta Flags）。旧 `KSU_PKG=` 与 `SRC_*=` 覆盖保留。新增 `android-ksu-flash-selftest.sh` 16/16 PASS（假 PATH 断言零 fastboot/adb 调用）；未写设备。

**2027-01-03 · 残留 qvirt linker 报错主机侧补证（离线）。** 从原厂 259 包重提 `system_a`（12,273,176,576 B，ext4 干净），把 `/system/apex` 全部 34 件（11 `.apex` + 23 `.capex` 解压 `original_apex`）都展开检索：qvirt 的 3 个未见 NEEDED（`libserde_json` / `libvendor_qti_qvirtvendor_V1` / `libvendor_qti_qvirt_V2`）**零命中**，不是“藏在上游 APEX 未展开”；`liblogger.dylib.so` 在 `/system/lib64`（sha `1ce5d900…6034c8`）及其 4 个依赖在位，另在 `com.android.configinfrastructure.capex` `/lib64` 有同 sha 副本。结论：该服务是原厂用户 build 未完整打包的残留件。细节见[宿主对照](reports/android-residual-linker-seapp-hostcheck-20261227.md)；设备侧为何当时 not found 仍需 Android 只读窗口核 sha/路径（本轮未上机）。

**2027-01-03 · 去重旧 `Android/scripts/partlun.py` 并校正文档工具路径（离线）。** 12-25 整合留下的 `Android/scripts/partlun.py` 副本已落后于权威件 `device/scripts/partlun.py`（缺 `check-label <label>` 位置参数兼容与 dump 目录探测修正），且与 12-25 去重口径矛盾，予以删除；`Android/docs`、`pitfalls`、`scripts/README`、`reference` 中旧 `scripts/*.py|sh` 相对路径改为现树真实路径，已退役脚本注明「不在现树」。离线复验通过：`partlun.py --selftest` PASS、`elden-gpt-guard.py` 自测/ canonical 校验 PASS、`make-stock-guarded-xml.py --self-test` PASS、`android-linux-coexist-check.py` rc=0、`android-ksu-flash-selftest.sh` 16/16 PASS、`gpt-preflight.py --selftest` OK、`rawprogram-preflight.py --selftest` OK、全部 `Android/scripts/*.sh` `bash -n` 与 `*.py` 编译通过；未写设备。

**下一步**：
- a 槽 KSU 实测仍未做：旧 r121（12-17）失败前提已被 12-25/12-26 推翻；现存 KSU 对（`init_boot_a.ksu-e30ce75d.img` + `vbmeta_a.ksu-5d93ba43.img`）离线校验自洽、avbtool PASS，但位于 `aslot-clean-20261226/`，原 `device/out/android-root-20261119` 包目录已缺失。刷写脚本已改为默认指向现存对并内置离线硬门（`--verify` / selftest 16/16 PASS）；刷 `vbmeta_a/init_boot_a` 属刷固件，按[无人值守边界](../device/reports/unattended-device-decision-20261231.md)跳过，留待授权窗口直接走 `--verify` → `--backup-only` → `--apply`。
- LUN0 写表、未知引导链实验仍属无人值守跳过项；本轮未写设备。

## 先看这几条（违反即事故）

1. **设备现态判据 = `device/scripts/device-ctl who`**（Linux 侧只看 `ssh 192.168.7.1`）；`adb` 非空 ≠ 本机在 Android。
2. **写 super 内任意块前必须按 LP extents 算真实物理 LBA**（`android-lpdump.py` 同格式解析 geom/metadata）；写后用真实 extents 挂载验证，不能用连续 dm-linear 自证。
3. **能用 fastboot 完成的不进 EDL**；写分区/GPT/槽前先 dump 双表与被覆盖分区并记回滚路径，写后读回；`fastboot --set-active` 单发 + 读回 `current-slot`。
4. **归档 `.img` 禁跑 `fsck.f2fs -l` 等原地改写工具**；pending 镜像只读（先复制副本或 `debugfs -R`/`ro` 挂载）。
5. **debug adb 不要改 `ro.debuggable=1`**（会触发 Settings `logpersist` 控制器在 Enforcing 下崩开发人员选项）；只保留 vendor init 强制 adb 即可。
6. 当前 canonical = [18 项双系统表](docs/android-device-layout.md)（`device/assets/gpt-dual18/`），但每轮写盘前仍须现 dump 本机双表；不能据旧样本推断清除分区的影响范围。
