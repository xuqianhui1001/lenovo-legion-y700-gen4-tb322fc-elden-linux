# distro/ — 发行版用户态（装进设备的 Linux 发行版面）

> 2026-12-25 从 `device/` 拆出：`device/` 只放「怎么和设备打交道」（控制/取证/写读/刷写），
> 本目录放「设备上装什么」。两者边界以 `AGENTS.md` 仓库布局为准。

## 进度与下一步

**2027-01-02 · Mobian / droid-juicer !46 隔离实跑。** [隔离核对报告](reports/droid-juicer-46-isolated-check-20270102.md) 用源编 0.4.3 + `03966c9` 配置在 bwrap 临时根实跑：20 件 firmware 与源逐字节一致（19 件 `extract_path` + sensor 绝对目标）、`status.json` 20 files / 2 folders、无 WARN；folders 落点确认为 `sensors/config/`（139）与扁平 `sensors/registry/`（343），源码审计 F4 关闭。新增可复跑门 [scripts/check-droid-juicer-46-isolated.sh](scripts/check-droid-juicer-46-isolated.sh)（`PASS=9 FAIL=0`）。当时设备没有可运行的 droid-juicer，CI 不等于固件提取成功。

**2027-01-03 · 传感器链路打包/根对齐（主机侧）。** 把 `hexagonrpcd-patched` 纳入可重建源/打包面：新增 `packaging/elden-userland/build/hexagonrpcd-patched.sh`（上游 `3702396` + 5 枚 rework 补丁，实编 sha256 `4bc00e33…`/151144 B，与 2026-12-26 上机件逐字节一致）并登记 MANIFEST/sources/artifacts/sync；`rootfs/debian/stage.sh` 补 `/var/lib/hrpcd-root -> $QCOM_ROOT` 兼容链接、铺 `extra/` 与自编 ELF、显式 enable `elden-sensorspd`（`hexagonrpcd*` 保持 masked），A/G 段加对应门禁。`verify --offline` FAIL=0、`check-init` 全绿；详见[报告](reports/sensor-chain-packaging-20270103.md)。

**2027-01-03 · `hexagonrpcd*` 服务语义清理（主机侧）。** 删掉 `services.tsv` 过时的 `hexagonrpcd-adsp-sensorspd` package 行（传感器入口注明为 MANIFEST 手写 `elden-sensorspd.service`），`deps.tsv`/`render.py` 把 `sensors-dsp` 的 systemd 侧改指向 `elden-sensorspd.service`；`stage.sh` 删旧包别名与 dead drop-in，改为 `hexagonrpcd.service` 与 `hexagonrpcd-adsp-sensorspd.service` 都直接 mask 到 `/dev/null`，并补 D2 门禁与 `build-rootfs.sh` 双档 mask 检查。`verify --offline` FAIL=0、`render --check` 28 服务/25 启用、stage 合成演练新增门禁全 ok；详见[报告](reports/sensor-chain-packaging-20270103.md#4-后续清理hexagonrpcd-服务语义2027-01-03)。

**2027-01-03 · stage 门禁两项既有 FAIL 收敛（主机侧）。** 补 `elden-time-baseline.sh` 的 MANIFEST/files 镜像与 `sync-from-device.sh` 采集路径（消 D2 幽灵路径）；`stage.sh` E 段的 qbootctl 检查对 `init=package` 回落 `$PKGROOT`（与 D2 同口径，PKGROOT 缺件仍 FAIL），H 段补 `qbootctl.service`/`chrony.service`/`network-online.target` 消假 WARN。合成演练从 `FAIL=2 WARN=4` 到 **`FAIL=0 WARN=1`**（唯一 WARN 为合成 modstage 缺抽样 `.ko`），`verify --offline`/`render --check`/`check-init`/`check-coupling` 全绿；详见[报告](reports/sensor-chain-packaging-20270103.md)。

**2027-01-03 · phoc 覆盖件补丁路径对齐（主机侧）。** 主题拆分后 `overrides.tsv` 与 `build/phoc.sh` 仍指旧 `phosh/patches/phoc-*`，`verify --rebuildable` H3 因此 FAIL=3；改指现址（`phosh/phoc/patches/phoc-syncobj-20261111`、`ime/phoc-ime/patches/phoc-osk-versiongate-20261111`），`build/phoc.sh` 显式向 `build-phoc-arm64.sh` 传 `EXTRA_DIR` 并校验 `*.patch` 在位（否则会静默漏打 versiongate）。`verify --rebuildable` **FAIL=0**（ELF 8/8、覆盖件 1/1），`verify --offline`/`render --check`/`check-init`/`check-coupling` 全绿；phosh 写死旧默认路径已登记 `t-20270102-64af51`，详见[报告](reports/phoc-override-paths-20270103.md)。

**下一步**：在重建根/上机窗口核 `/var/lib/hrpcd-root` 链接下的冷启首 attach、overlay 落盘与三属性，以及真实 super→`/dev/mapper/vendor_a` 映射与 droid-juicer 取件，推进 !46 合入。

## 目录

- `rootfs/`：现役 Debian/Mobian 根构建面 —— `debian/`（`build-rootfs.sh`、`stage.sh`、
  `units-extra/`、`udev/`、`ime/`、`audio-share/`、`elden-firmware/` 等）、交叉编译 `.ini`、
  `sysroot-trixie.{pkgs,lock}`、`persistent-overlay/`、`tools/`。
- `initramfs/`：设备 `/init` 唯一真源 `init`、`busybox`、`busybox-applets.txt`、`usb-gadget`、
  `probe-device.sh`。
- `packaging/elden-userland/`：发行版无关用户态固化包 —— `MANIFEST.tsv` / `files/` / `extra/` /
  `services.tsv` / `out/units/`；`files/` 为装机快照，主题目录脚本为权威改动源。
- `scripts/`：发行版构建/校验脚本（设备控制/刷写脚本仍在 `device/scripts/`）。
- `mobian/`：Mobian 下游打包与上游协作备料 —— `mobian-sm8750-7.3-20261210/`（7.3 内核 debian
  脚手架 + 11 枚 quilt）、`mobian-sm8750-7.2-retired-20261212/`（7.2 退役快照）、
  `mobian-20261121/` `mobian-20261123/` `mobian-20261124/`（droid-juicer / mobian-recipes 备料）、
  `mobian-20261129-lts/`、`mobian-ci-20261203/`（salsa fork CI/打包面小修与 issue 草稿）、
  `droid-juicer-elden-20261203/`（`!46` 合流定稿）。
- 历史文档/归档里出现旧路径 `device/rootfs/` `device/initramfs/` `device/packaging/` 均为 2026-12-25
  前写法，等价于本目录下同名路径；`kernel/build/patches/distro/mobian-*`、
  `kernel/*/patches/(distro|local)/mobian-*`、`device/patches/droid-juicer-elden-20261203/` 旧路径
  等价于 `distro/mobian/` 下同名目录。
