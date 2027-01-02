# waydroid/ — Waydroid 安卓容器（G2 冷备）

## 进度与下一步

**2027-01-03 · 冷备文档死链清理。** 仍不排期、不上机、不建树：修正 pitfalls #24/#29/#104、camera/haptics 补丁 README 与 buildtree INDEX 的失效指针（旧报告改指本地留档 `external/projects/armlinux-waydroid/reports/` 或 `git show 9e9bef562c^:<原路径>`，宿主桥/传感器脚本改指现主题路径，buildtree 补丁指向 1016 版），冷备评估报告补快照注；scripts `bash -n` 通过，触发条件不变。

**2027-01-03 · 冷备指针校对。** 仍不排期、不上机、不建树；TRAJECTORY 里失效路径改到现树/源仓实际位置（droidloom 接口报告指向 `archive/20261219-reports-old/`，c5-u7-sf 标源仓留档，`<migration-tag>` 换成源仓提交 `05b14525…`），`scripts/__pycache__` 已清；scripts 语法与 README 链接复查通过。

**2027-01-03 · 主机侧只读核对。** 冷备状态未变（不排期、不上机、不建树）：`scripts/` 全部 `bash -n` 通过，README 相对链接均可达；`net/` 已随 hostnet 拆分迁出，边界清单同步改到现树实际路径（`patches/waydroid-{sensord-udp,haptics-aidl,camera-64bit-*}`、`reports/` + `archive/20261219-reports-old/`，`rootfs/` 等留源仓），并清掉 `scripts/__pycache__`。触发条件仍见[冷备评估](reports/route-plan-20261220-waydroid-coldbackup.md) §3.2。

**2027-01-02 · 冷备，不排期。** [Droidloom 74](../droidloom/reports/droidloom-74-upgrade-20261228.md)是主路线。按[冷备评估](reports/route-plan-20261220-waydroid-coldbackup.md)保留镜像布局与兼容性对照，不重建 AOSP、不把旧 HAL 套到新容器。若主路线有确定阻断或明确需要 Waydroid 独有能力，再按需只读核实镜像可用性、Mesa 版本和外设互斥，决定是否重启单项验证。

## 目录

- `patches/`：Waydroid 补丁与相机/音频/输入相关备料。
- `scripts/`：Waydroid 部署/网络/代理脚本（含 `scripts/wd-audio-test/` 容器音频冒烟）。
- `ota/`：OTA 资源；`reference/`：参考件；`external/`：本地不入库资产。
- `pitfalls/sessions/`：踩坑；`reports/`：报告；`archive/`：归档。

---

## 边界 / 上游 / 溯源（吸收自 armlinux-waydroid，2026-12-22）

通用 ARM Linux 上游跟进仓（冷备）：**Waydroid / Android 容器（含容器相机、传感器、触觉、音频探针）**。
测试机可能是 Lenovo Y700（elden/TB322FC），但本仓补丁/脚本不带产品/机型特例；设备 vendor.img、OTA zip、真机镜像证据留 `xqh/y700-elden`。

## 边界
- `patches/waydroid-sensord-udp/`（sensors UDP）、`patches/waydroid-haptics-aidl/`（haptics AIDL）、`patches/waydroid-camera-64bit-20261018/`、`patches/waydroid-camera-64bit-20261019/`、`patches/waydroid-*.patch`
- `scripts/{waydroid*,wd-*,mesa-build.sh,mesa-deploy.sh,extract-mesa-libs.sh,gapps-mirror-setup.sh,wd-audio-test/*}`
- `reference/waydroid-buildtree/*`、`ota/`（元数据）、`pitfalls/sessions/`
- `reports/route-plan-20261220-waydroid-coldbackup.md`、`reports/artifacts/userland-drift-20261121/`；已轮换的旧报告在 `archive/20261219-reports-old/`
- 不含：`waydroid-ota/` 二进制 zip（留 y700/云盘）、`net/waydroid-proxy` 设备证据、`patches/libcamera-*`（归 `armlinux-hw-support`）、`rootfs/debian/import-waydroid.sh` 与宿主 hapticd 等源仓资产、设备 vendor 镜像

## 上游
Waydroid 上游 + AOSP `hardware/interfaces` / `device/*/waydroid*`（详见各补丁 README）。

## 迁移来源
迁移来源见 `git log -3 -- waydroid/MIGRATION.md`：来自 `xqh/y700-elden@05b145253f7a2d29ca3c67936ef5e9cd1417f770`，
**104 文件 / 56 commits**，`git filter-repo` 保留历史；源仓历史未改。远端：https://git.ustc.edu.cn/xqh/armlinux-waydroid（public，main 已首推）；发展轨迹概况用 `git log --oneline -- waydroid/TRAJECTORY.md` 复核。

## 红线
- 通用代码不写产品/机型特例（elden/TB322FC/Lenovo）。
- 当前 G2 主路线已切 droidloom，本仓为冷备跟进，不阻塞主线。

## 收尾屏态终态口径（2026-12-27 增补）

- 根因：2026-12-26 夜夹具收尾后 Linux 显示器留在亮屏过夜 ⇒ 掉电 boot-loop。
- 设备侧 `scripts/wd-ctl.sh`：容器启停/网络操作（start/stop/session/net/route/egress）结束后调
  `screen_teardown_device`（按 phoc 属主降权发 `org.gnome.ScreenSaver.SetActive(true)`）并读回
  `drm_dpms=Off`/`bl_power=4`；无 phoc 桌面会话（headless/Q28 坏发）与只读查询（state/log/elapsed）
  显式 `screen_teardown=N/A` + 原因。
- `scripts/waydroid-cam-restart.sh`（desktop 模式）收尾调 `device/scripts/fixture-screen-teardown.sh`；
  `MODE=headless` 与 `T` 非本机目标显式 N/A + 原因；`waydroid-headless-start.sh`（headless weston
  无物理面板）与 `wd.sh sync/raw` 同样 N/A。
- `scripts/wd-audio-test/build.sh` 为 host-only dex 构建（容器内 app_process 音频测试无前台 UI）→
  输出 `screen_teardown=N/A` + 原因，并在提示中给出 Linux 宿主侧收尾入口
  `device/scripts/fixture-screen-teardown.sh --out <DIR>`。
- 状态：syntax 校验绿；真机重跑**未上机**。
