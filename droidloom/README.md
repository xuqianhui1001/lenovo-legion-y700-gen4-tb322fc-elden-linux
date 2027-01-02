# droidloom/ — droidloom 安卓容器（G2 主路线，主题内按功能面分节）

旧代升级脚本、单键和 vendor 探针见[轮换记录](../device/reports/rotation-decision-20270102.md)，不作为当前安装入口。

## 进度与下一步

**2027-01-03 · 76 宿主件离线备料完成。** [报告](reports/droidloom-76-hostbin-build-20270103.md)：0002/0003 原样重打 76 成功，宿主单测 143 passed，aarch64 三件落 `device/out/droidloom-76/runtime-bins/`（max GLIBC 2.39 ≤ 设备 2.41）；未上机、未下 base 75、未写升级脚本，升 76 仍待裁。

**2027-01-02 · [74 是主路线](reports/droidloom-74-upgrade-20261228.md)。** [双摄](reports/droidloom-74-camera-20261228.md)已做 Camera2 预览和 JPEG，上游 [#206](https://github.com/denialwm/droidloom/issues/206) 已在 76 用自有实现关闭；[音频 #130](audio/reports/droidloom-issue130-followup-20261221.md)已关闭，[投递台账已归档](archive/2027-01-02-droidloom-issue130/SENT.md)。

**下一步**：[传感器 -19](sensors/reports/hal-delta-20261229.md)升级前就存在，[01-02 只读基线](sensors/reports/ro-baseline-20270102.md)确认 74 vendor 镜像 sha `01091a0c…` 不含 r95 注入的 HAL/rc/VINTF/liblog（5 件仅 `libfmq.so` 在）、声明面 5 条未收窄，宿主桩脚本/unit/状态目录/socket 均不在而 `iio-sensor-proxy` active，`cell.json` 传感器投影仍为 0；恢复需本人在场的独立可回退窗口验枚举、连续采样与停桩回退（任务 `t-20261226-8bd3a3`）。[01-02 上游跟读](reports/droidloom-upstream-follow-20270102.md)：最新 76 修了 #206/#205/#218/#221/#460，0002/0003 对 76 干净且宿主单测 143 通过；但 76 强制换 Android 17 QPR2 base 0.1.0-75（~1 GB）且上游警告升级后不可回滚，**升 76 待裁**（需备份/本人在场窗口，不无人值守直换；76 宿主三件已离线备好，见上）。中文输入由 [IME](../ime/README.md#进度与下一步)在已核选中/当前绑定后另开交互窗验中文候选、上屏、退格和焦点切换。

## 目录（主题内小板块）

- `camera/`：**宿主相机转发（issue #119）**
  - 74：前后摄各 1 台，Camera2 预览及 JPEG 各 6 次。[上游 #206](https://github.com/denialwm/droidloom/issues/206)（76 已修）· [01-02 上游跟读](reports/droidloom-upstream-follow-20270102.md) · [投递回读](camera/drafts/droidloom-74-optional-rate-20261228/SENT.md) · [补丁评论](https://github.com/denialwm/droidloom/issues/206#issuecomment-8155106451) · [一次启用、状态与撤销](scripts/droidloom-camera.sh)（复用现有桌面授权）· [真机与构建](reports/droidloom-74-camera-20261228.md) · [门户对照](../phosh/reports/portal-camera-e2e-20261228.md) · [兼容补丁](camera/patches/droidloom-74-optional-rate-20261228/)
  - `patches/droidloom-camera-stub-20261212/`（`org.braun.Camera1` 枚举 stub + install/smoke/uninstall）、`drafts/droidloom-camera-stub-20261212/`（SENT/UPSTREAM-NOTE）
- `sensors/`：**传感器通道（issue #121 + sensors HAL 探针）**
  - `patches/droidloom-sensors-20261212/`（followup-121）、`patches/droidloom-sensors-hal-20261213/`（AIDL ISensors HAL + host-stub + 镜像注入/narrow 探针）、`drafts/droidloom-sensors-20261212/`
- `audio/`：**音频输出面（issue #130）**
  - `patches/droidloom-func-20261215/`（`check-audio-output.sh` 判据）、`reports/{droidloom-func-r106-20261215.md,droidloom-issue130-followup-20261221.md}`；投递台账 `archive/2027-01-02-droidloom-issue130/SENT.md`
- `local-patches/`：**历代上游 release 上的本地补丁重打（58/64/66/67/74 + 历史实验）**
  - `patches/droidloom-e1e2-20261228/`（74 E1/E2 单变量备料，未上机；报告 `integrity/reports/limbus-droidloom-e1-e2-host-prep-20261228.md`）、`patches/droidloom-local-{20261127,20261128,20261130}/`、`patches/droidloom-r1-mounts-20261130/`、`reports/droidloom-67-land-r128-20261217.md`
- `denial-line/`：**Denial Mobile 装 droidloom / 根构建 / 输入法加固 / SSC 传感器验收（denial 路线）**
  - `scripts/denial-{droidloom-install,droidloom-stage,ime-harden,ime-harden-device,rootfs-build,sensors-verify}.sh`、`reports/trials/*denial-step2*.json`
- 主题根（跨小节）：
  - `scripts/`：`droidloom-74-upgrade.sh`、`droidloom-e1e2-static-check.sh`、`droidloom-cell-{net,override}.sh`、`cell-egress-proxy.sh`、`build-droidloom-userland-crates.sh`、`sysroot-add-droidloom-deps.sh`、`droidloom-rotation-check.sh`、`t134-reset-repro.sh`、`droidloom-composer-diff/`、`fake-pkg-droidloom-58/`、`systemd/`
  - `patches/fragment-droidloom-nftables.config`（跨节内核配置片段）
  - `reports/`：`droidloom-upstream-follow-20261228.md`、`droidloom-74-upgrade-preflight-20261228.md`、`droidloom-74-upgrade-20261228.md`（74 在役：`release=74`）+ `artifacts/`；`packaging/debian/`；`pitfalls/sessions/`；`archive/`
- `external/`（本地不入库，已加 `.gitignore`）：原 `~/` 下散落的 droidloom 资产收束处
  - `dl-droidloom-51/` `dl-droidloom-52/` `dl-droidloom-67/` `dl58/`：历代发行包/解包
  - `downloads/droidloom-image-0.1.0-59-aarch64.pkg.tar.zst`：原 `~/下载/`
  - `src/droidloom/`：上游源码检出（原 `~/src/droidloom`，`DROIDLOOM_SOURCE` 默认值已同步）
  - `projects/armlinux-droidloom/`：`armlinux-droidloom` 独立仓本地检出（原 `~/projects/armlinux-droidloom`）

**2026-12-26 删除（重复/过时，不再搬运）**
- `droidloom/reports/MOVED-TO-armlinux-droidloom.md`：迁移期纯指针文档（迁移事实见 `git log` 与 `MIGRATED.md`）。

## 收尾屏态终态口径（2026-12-27 增补）

- 根因：2026-12-26 夜夹具收尾后 Linux 显示器留在亮屏过夜 ⇒ 掉电 boot-loop。
- 本主题里 **host-only 工具**（
  `scripts/droidloom-rotation-check.sh` 读数判定、`scripts/droidloom-composer-diff/run.sh` 静态反汇编 diff）
  不接触设备/无 Linux 面板 ⇒ 显式输出 `screen_teardown=N/A` + 原因。
- `scripts/t134-reset-repro.sh`（cell/touch/fstrim/idle 设备循环）在真实设备跑完（`report_one` 之后）调
  `device/scripts/fixture-screen-teardown.sh --out <outdir>` 熄屏并读回 `drm_dpms=Off`；
  自定义 `T134_SSH`（含 `--selftest` 桩）时记 `screen_teardown=N/A` + 原因；`report` 模式为 host-only N/A。
- 未在本次范围内：`droidloom-cell-override.sh` 等 **droidloom cell 内**
  升级/切换脚本（Android/容器面，无 Linux 面板）；若后续纳入统一收尾，需在 droidloom cell 内单独处理熄屏。
- 状态：host selftest 全绿（t134 自测、rotation-check 自测）；真机未上机。
