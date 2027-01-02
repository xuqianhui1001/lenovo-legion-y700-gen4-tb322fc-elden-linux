# phoc 覆盖件补丁路径对齐（2027-01-03）

> 承接 2026-12-25/26 的 `phosh` 主题拆分：`distro/packaging/elden-userland` 的 phoc 覆盖件登记与配方仍指拆分前的 `phosh/patches/phoc-*`，导致 `verify.sh --rebuildable` H3 报 3 条 FAIL。本轮只改仓库/主机侧：**未编译 phoc、未写设备、未外发**。

## 发现

- `overrides.tsv` 的 `/usr/bin/phoc` 行 `patch_dirs` 仍写 `../phosh/patches/phoc-syncobj-20261111/,../phosh/patches/phoc-osk-versiongate-20261111/`；实际现址为：
  - syncobj：`phosh/phoc/patches/phoc-syncobj-20261111/0001-desktop-advertise-linux-drm-syncobj-v1.patch`
  - versiongate：`ime/phoc-ime/patches/phoc-osk-versiongate-20261111/0001-input-method-relay-activate-osk-on-enable.patch`
  - 旧 `phosh/phoc/osk/patches/phoc-osk-versiongate-20261111/` 只剩 `PREFLIGHT-r65.md`，没有 `*.patch`。
- `build/phoc.sh` 同样引用旧两路径（`need_file` 直接失败），且没有显式传 `EXTRA_DIR` 给 `phosh/scripts/build-phoc-arm64.sh`；该脚本的 `EXTRA_DIR` 默认值也仍指旧目录，单独构建会把额外补丁数算成 0，静默漏掉 versiongate 补丁（`EXTRA_N=0` ⇒ 产物标签退化为 `syncobj`）。

## 改动

| 文件 | 改动 |
|---|---|
| `packaging/elden-userland/overrides.tsv` | `/usr/bin/phoc` 的 `patch_dirs` 改为 `../phosh/phoc/patches/phoc-syncobj-20261111/,../ime/phoc-ime/patches/phoc-osk-versiongate-20261111/` |
| `packaging/elden-userland/build/phoc.sh` | `SOURCES` 改现址；dry-run 前校验 `EXTRA_DIR` 下至少有 1 个 `*.patch`；真跑时显式 `EXTRA_DIR=...` 传给 `build-phoc-arm64.sh` |
| `packaging/elden-userland/build/README.md` | 覆盖件补丁源路径同步为现址并注明显式 `EXTRA_DIR` |

跨主题遗留：`phosh/scripts/build-phoc-arm64.sh` 自身的 `EXTRA_DIR` 默认值仍是旧路径（本轮由 distro 配方显式传参兜底，不改 phosh 文件），已登记任务板 `t-20270102-64af51`。

## 验证（主机侧）

- `bash distro/packaging/elden-userland/build/phoc.sh --dry-run`：rc=0，打印 `EXTRA_DIR=/home/xuqianhui/y700-elden/ime/phoc-ime/patches/phoc-osk-versiongate-20261111`。
- `bash distro/packaging/elden-userland/tools/verify.sh --rebuildable`：**FAIL=0 WARN=0**（ELF 8/8、配方 8 个 dry-run ok、覆盖件 1/1，原 H3 三条 FAIL 全消）。
- 回归：`verify.sh --offline` FAIL=0 WARN=0；`render.py --check` 28 服务/25 启用；`check-init.sh` 全绿；`check-coupling.sh` FAIL=0。
- 未做：不重编 phoc（覆盖件二进制未变，仅修复路径门禁）；上机与 !46 相关待办仍见 [传感器链路打包报告](sensor-chain-packaging-20270103.md#5-收敛-stage-门禁既有两项-fail2027-01-03) 与主题 README「下一步」。
