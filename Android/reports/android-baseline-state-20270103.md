# a 槽纯净基线与 KSU 离线对账（2027-01-03）

## 结论

- 2026-12-26 D1 批次已把 `vendor_a` 3 个 debug 块回写原厂 pre，`init_boot_a` 回 259 stock，`vbmeta_a` 保持自签 Flags1；a 槽进 ZUXOS 桌面且 adb 在线。**Android README / 布局摘要 / canonical 报告里“vendor_a 仍留 debug、恢复前先确认 adb 通道”的待办是 12-25 旧口径，已按 D1 证据清掉。**
- a 槽 KSU root **仍未在 Android userspace 验证**；旧 r121（12-17）失败前提已被 12-25/12-26 推翻。现存 KSU 对离线校验自洽，但原 `device/out/android-root-20261119` 包目录已随轮换缺失；真刷 `vbmeta_a`/`init_boot_a` 属刷固件，按无人值守边界跳过，留待授权窗口。
- 本轮只做主机离线对账与文档/任务板同步，**未写设备、未动 GPT、未切槽**。设备 `HA2EXB0E` 本轮被其他任务独占排队，未再抢读；现态以 01-03 canonical 报告（Linux `_b` 在线）和既有 a 槽实测为准。

## 证据核对

### 1. D1 a 槽纯净基线（2026-12-26，既有实测）

来源：[D1 设备报告](../../device/reports/device-d1-ondevice-20261226.md) 与 `device/reports/artifacts/d1-ondevice-20261226/`。

| 项 | 读回值 | 判据 |
|---|---|---|
| `vendor_a` LBA 3351335 | `3ce08a06…a84ec` | = `target_vendor_a_15007.bin` |
| `vendor_a` LBA 3351337 | `0f70a86e…42a2a` | = `target_vendor_a_15009.bin` |
| `vendor_a` LBA 3422683 | `e86cc40f…e2e491` | = `target_vendor_a_86355.bin` |
| `init_boot_a` | `e8206b81…c25033` | 259 stock（非 KSU） |
| `vbmeta_a` | `419e01ac…716f31` | 自签 Flags1（pre-KSU） |
| a 槽启动 | `sys.boot_completed=1`、`_a`、`ro.debuggable=0`、`ro.force.debuggable=0`、`ro.adb.secure=1`、`veritymode=disabled`、adb `HA2EXB0E` 在线 | 与 12-25 桌面判据一致 |
| `boot_b` | `d7265948…e46b41` | 未动 |

本轮复核：`sha256sum -c device/reports/artifacts/d1-ondevice-20261226/SHA256SUMS.txt` 15/15 `OK`；12-31 两轮只读采样再确认 a 槽桌面指纹与属性（[首轮](../archive/reports/android-zuxos-firstboot-fixture-device-20261231-blocked.md)、[第二轮](../archive/reports/android-zuxos-firstboot-fixture-device-20261231-a2-blocked.md)）。

### 2. KSU 对离线校验

现存自洽件在 `device/backup/HA2EXB0E-16+512/aslot-clean-20261226/`：

| 文件 | sha256 | 校验 |
|---|---|---|
| `init_boot_a.ksu-e30ce75d.img` | `e30ce75d380f…8c88b` | `avbtool verify_image` 两行 Successfully verified；含 `Android KernelSU`/`kernelsu.ko`/`Hello, KernelSU` |
| `vbmeta_a.ksu-5d93ba43.img` | `5d93ba43b0e9…aa7bd` | Public key sha1 `2597c218…f011`，Flags=1，init_boot digest `ce2a4442…07726d` = `sha256(salt + init_boot.img[:2945024])` |

回退/基线件同目录：`target_init_boot_a_259stock.img`（`e8206b81…`）、`target_vbmeta_a_flags1_19ac.img`（`419e01ac…`）；`SHA256SUMS.txt` 全部可核。

### 3. 脚本与文档同步

- `Android/scripts/android-ksu-flash.sh` 默认 `KSU_PKG=device/out/android-root-20261119` 已不存在；脚本已改为默认解析现存备份（KSU 对在 `aslot-clean-20261226/`、原厂 `--revert` 在 `official-rom-15.10.259/`、`--revert-preksu` 用 D1 Flags1 备件），并加本地件硬门（存在/尺寸/SHA256/AVB footer/vbmeta Flags）与 `--verify` 纯离线入口；旧 `KSU_PKG=` 布局与 `SRC_VBMETA=`/`SRC_INIT_BOOT=` 单件覆盖仍兼容。
- 新增 `Android/scripts/android-ksu-flash-selftest.sh`（离线，假 PATH 断言零 fastboot/adb 调用）：三模式 `--verify` rc=0、缺件/旧空包/SHA 不符 rc=5、互斥与未知参数 rc=2，实测 16/16 PASS；见 `Android/README.md` 2027-01-03 条目。
- `Android/README.md`、`Android/docs/android-device-layout.md`、`Android/reports/android-lun0-canonical-18-20270103.md`、`Android/reports/android-native-consolidated-20261225.md` 已同步 D1 结果与过时待办。

## 未完成 / 后续

- **KSU 上机验证**：需要刷 `vbmeta_a.ksu-5d93ba43` + `init_boot_a.ksu-e30ce75d` 并在 a 槽桌面验 `su -c id` / KSU Manager；属刷固件，无人值守跳过，需授权窗口并以 D1 备件为回退。入口现可直接 `--verify` / `--backup-only` / `--apply`（默认即现存对），不再需要手工拼 `KSU_PKG`。
- **残留 linker/seapp 报错**：原厂件版本证据见 [宿主对照](android-residual-linker-seapp-hostcheck-20261227.md)；本轮已补全离线 APEX 展开（原厂 `system_a` 11 `.apex` + 23 `.capex` 解压后，qvirt 另 3 个 NEEDED 零命中；`liblogger` 在 `/system/lib64` sha 与报告一致），主机侧证据已闭环；仍需在 Android 只读窗口核设备 `/system/lib64/liblogger.dylib.so` sha 与 `/product` 依赖。
- **LUN0 写表**：仍属无人值守跳过项。
