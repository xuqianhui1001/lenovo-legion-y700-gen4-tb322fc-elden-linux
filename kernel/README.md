# elden 内核

[构建](build/scripts/build-kernel.sh) · [日用验收](build/drafts/vk214-daily-acceptance.md) · [主线路线](upstream/reports/elden-kernel-roadmap-20261231.md) · [上游投递](upstream/README.md)

[env-build.sh](../device/scripts/env-build.sh) 从 [current-tree](general/patches/current-tree) 读取相对仓根的内核路径，`KDIR` 可覆盖。目录名里的 `-next` 不是 Linux 的 linux-next，也不决定编译哪棵树。

## 进度与下一步

**2027-01-02 · 日用先验恢复，再验功能。** vk218 [旧批 D01 三次起返](build/reports/artifacts/daily-elden-20261231T090126Z/D01/result.md)通过，但[日用仅签收 15/22](build/reports/daily-d02-window-20270101.md)。换执行器后另开 RUN，不续填旧表。

1. **离线准备。** D00 和 D02 的窗口与清单已分开，解决了[H09 输入冲突](build/reports/daily-h09-review-20270102.md)，两项前检各 1/1；槽位命令退出码检查和复制后的身份程序定位已补，hapticd 交叉构建与身份迁址已纳入[H09 审阅 v2](build/reports/daily-h09-review-v2-20270102.md)。还剩 D02 非桩探针与真实操作者绑定、失联后的[独立恢复实证](build/reports/daily-d00-window-20270102.md)；本机进程退场不证明对端已恢复。
2. **同一候选上机。** 重新固定 H09、镜像和整套模块，同包 QEMU 通过后按[验收表](build/drafts/vk214-daily-acceptance.md)走 D00 生产基线与恢复 **0/4** → D01 独立 RAM 起返 **0/3** → [D02](daily-next/display-input/README.md) 灭亮 **0/20**、渲染、亮度和实体触控。随后验 [D03 音频与双马达](daily-next/audio-haptics/README.md)、[D04 双无线](wifi-bt/reports/vk218-bt-peri-20261231.md)、D05 电源温控和双口 USB/DP、[D06 双摄与 Iris](daily-next/media/README.md)、[D07 传感器](daily-next/platform/README.md)与 Binder/存储、[D08 真挂起五轮](daily-next/suspend/README.md)，再做 R00 独立复核。D09 性能另计。

| 独立工作 | 已知结果与下一步 |
|---|---|
| USB 上游与恢复 | [DWC3 v20 WP3](usb/reports/dwc3-v20-hwtest-result-20270102.md) 两次真机合计 **13/13**；WP4 按[实测段](usb/reports/artifacts/dwc3-v20-hwtest-20270102/cover-letter-snippet.txt)核 cover、本人签署与定稿收件人，投递以[实发账](upstream/versions/send-log.tsv)为准。不能据此关闭 [H2 静默与 UFS 恢复](reliability-next/usb-recovery/README.md)，后者仍无合格健康对。 |
| 保护与恢复 | [pstore B2](reliability-next/pstore/README.md) 已有 QEMU 和本地边界模型，缺实机。分别验证[闪光灯重试后确实熄灭](reliability-next/flash/README.md)、[断服后是否重放旧限流](reliability-next/charge-limit/README.md)、[PMIH0108 两路供电](reliability-next/board-power/README.md)；保持日用阈值。 |
| 条件实验 | 分开做 [APSS reserved 与 disabled](reliability-next/watchdog/README.md)、[SCMI 两簇实频与带宽](reliability-next/cpu-opp/README.md)、[Iris 暖启](reliability-next/iris-shutdown/README.md)、[GPU 冷却绑定与跨 bin](reliability-next/gpu-thermal/README.md)。T124 GPU 挂起需另核 [Mesa 基线](daily-next/display-input/reports/gpu-old-account-audit-20261227.md)，以 Mesa 26.3.2 与 vk212 做压力复现并留内核日志。 |
| 主线对齐 | [换基审计](mainline-next/baseline/README.md)仍未放行试迁树。按[子系统对照](upstream/reports/elden-kernel-roadmap-20261231.md)单独拆 [WCN7861 供电、PCIe、Peach、蓝牙](mainline-next/wireless/README.md)与 [CAMSS 独立 PHY](mainline-next/media/README.md)，对照 GT9764 和 dw9768 镜头行为；分别验双无线冷启、GCC/CAMCC 时钟、[AW99706 首读](mainline-next/display-input/reports/aw99706-probe-decision-20261231.md)、触控和振动行为。 |
| 音频 | [AudioReach #99](audio/reports/audioreach-topology-99-device-20261226.md) 仅临时重载成功，下一步核 initramfs 冷启加载及恢复，不以 rootfs 覆盖代替。[耳机 HIL](audio/reports/audio-headset-fixture-20261231.md)缺电声环回、假麦和实体插拔。 |

## 构建踩坑

- 裸 `make` 会按宿主架构改写 `.config`。[配置片段](build/patches/)经 [apply-kernel-fragment.sh](build/scripts/apply-kernel-fragment.sh) 解析依赖；[模块化边界](MODULAR-BOUNDARY.md)由 [构建前检查](build/scripts/kbuild-sanity.sh) 校验。
- 引导分区上限 96 MiB。ABI 相关配置变化后，即使 UTS 同名也要重编并[部署整套模块](build/scripts/deploy-modules.sh)。
