# droid-juicer !46 隔离根实跑核对（2027-01-02）

> 对象：`distro/mobian/droid-juicer-elden-20261203/lenovo,elden.toml`（sha256 `65c7f758…67cf`）。
> 方式：**免 root、不写设备**。`bwrap` 临时根 + `LD_PRELOAD` 的 mount/umount2 桩，真实
> `droid-juicer` 0.4.3 可执行文件跑一遍；源数据全取自仓内/本地只读备份。
> 脚本：[`distro/scripts/check-droid-juicer-46-isolated.sh`](../scripts/check-droid-juicer-46-isolated.sh)。

## 0. 结论

1. **20 件 firmware 全部逐字节命中**：19 件落在 `extract_path` 下、1 件落在绝对传感器目录；大小/sha
   与各自源文件一致，输出集恰好 20 件、无额外文件。
2. **两处 folders 层级验证（源码审计 F4 关闭）**：`vendor:etc/sensors/config` → `sensors/config/`
   （139 个 json 逐字节一致）；`persist:sensors/registry/registry` → **扁平** `sensors/registry/`
   （343 文件逐字节一致，无 `registry/registry` 嵌套）。与 `src/firmware.rs:367` 调
   `fs_extra::dir::copy(&origin,&destpath)`（默认选项总是追加源 basename）一致。
3. **`status.json`**：`files` 20 条、`folders` 2 条，路径与实落点一一对应；日志无
   `WARN`/`Unable to find|copy`。
4. **代码路径**：分区解析依次命中 `/dev/mapper/{vendor_a,modem_a,bluetooth_a,persist}`；
   `dynpart="super"` 触发 `systemctl start make-dynpart-mappings@super.service`。
5. **仍未证明**：真实 dm/super 映射、驱动实际取件、有 `droid-juicer` 包的真机首启。本轮 mount
   是桩，isolated root 不经内核；不能把本报告等同于上机成功。

## 1. 隔离实跑细节

- 二进制：上游 `mobian1/droid-juicer` tag `0.4.3`（`a160267`，即 !46 的 base）源码现编
  `/tmp/dj46-fork/target/release/droid-juicer`，未改源码；配置取自本仓 `03966c9` 定稿。
- 隔离：`bwrap --ro-bind / /` + 临时 `/etc`、`/usr/share`、`/var/lib`、`/dev`、`/tmp`、`/opt`、
  `/var/tmp`；`mount/umount2` 桩打日志并返回 0，不建 dm、不写宿主真实目录。
- 源树：
  - `device/backup/fw/{vendor,modem,bluetooth}`（19 件 firmware 源）；
  - 传感器源：`device/out/denial-rootfs/stage-merged/usr/share/qcom/sm8750/LENOVO/TB322FC/sensors/`
    （139 json + `sns_reg.conf` 271 B sha `577bae86…f2ee`，原样回填为 `vendor:etc/sensors/sns_reg_config`）；
  - `persist`：`device/backup/HA2EXB0E-16+512/unique/part-persist.bin` 经 `debugfs rdump` 导出
    `/sensors/registry/registry`（本地备份 343 文件：含 `DIR` 3 B、`sensors_registry` 0 B；
    设备线报里的 345 是运行态还含 `sns_reg_version`/`parsed_file_list.csv`，本轮只核备份原件）。
- 实跑结果：`PASS=9 FAIL=0`（`DROID_JUICER_BIN=… distro/scripts/check-droid-juicer-46-isolated.sh`）。

## 2. 传感器实际服务根：发现一处打包面不一致（本轮未改系统配置）

| 侧 | 路径 | 证据 |
|---|---|---|
| droid-juicer !46 产物 | `/usr/share/qcom/sm8750/LENOVO/TB322FC/sensors/{sns_reg.conf,config/,registry/}` | 配置绝对 `destination`；本轮实跑落点 |
| 设备现役服务 | `hexagonrpcd-patched … -R /var/lib/hrpcd-root/ -O /var/lib/hexagonrpc` | `distro/packaging/elden-userland/files/usr/local/sbin/elden-sensorspd-start:17`；设备 12-19/12-26 线报 |
| Debian stage overlay | 只铺 `$QCOM_ROOT=/usr/share/qcom/sm8750/LENOVO/TB322FC`（`stage.sh:48,282-288`） | `grep -R hrpcd-root distro/rootfs distro/packaging distro/scripts` 仅命中 start 脚本；stage/build 均**未建** `/var/lib/hrpcd-root` |

⇒ 从当前仓重建的 Debian 根里，传感器树只在 `/usr/share/qcom/.../TB322FC/sensors`，而
`elden-sensorspd-start` 的 `-R /var/lib/hrpcd-root/` 会指向不存在的目录（现役机能用是因为
Denial 期曾手工部署 `/var/lib/hrpcd-root` 整树）。此外：
- `/usr/local/bin/hexagonrpcd-patched` 被 start 脚本引用，但 **不在** `MANIFEST.tsv` /
  `sources.tsv` / `stage.sh` 安装面（`git ls-files` 与 `grep MANIFEST/sources/stage` 均无）；
  新根既无该二进制，也无源码/构建规则。这是 Denial 期手工件的打包欠账，不是 droid-juicer 配置错。
- `distro/rootfs/debian/pkgmap.tsv:185` 仍 `drop` 掉发行版 `hexagonrpcd`，`stage.sh:312` mask
  `hexagonrpcd.service`；`services.tsv:47` 的 `hexagonrpcd-adsp-sensorspd` 在 Debian 侧别名到被 mask 的
  unit。这条链在 Debian 新根上当前并未真正闭环。

**建议下一步（不在本轮擅改）**：把 `hexagonrpcd-patched` 纳入可重建源/打包并明确启用态；同时在
`stage.sh` 补 `/var/lib/hrpcd-root -> $QCOM_ROOT` 兼容链接与门禁，使 droid-juicer/固件包产物与
`elden-sensorspd-start` 的 `-R` 根一致。改这些属发行版启动内容，需连同 `initramfs` 检查与
`packaging/elden-userland/MANIFEST.tsv` 一起复核并上机验证。

> **2027-01-03 后续**：上述打包/根对齐已在主机侧完成（`distro/reports/sensor-chain-packaging-20270103.md`）；
> `services.tsv:47` 的幽灵 package 行与 Debian 侧 `hexagonrpcd*` 别名语义也已改为「双名直接 mask + `elden-sensorspd` 入口」。

## 3. 下一步

1. 等 `!46` 合入/提供 `droid-juicer` 目标包后，拿真包/设备走 §2 的根对齐，再核 `super` →
   `/dev/mapper/vendor_a` 实际映射与驱动取件（本轮仅有源码路径与桩日志）。
2. 若不重推/合入前复跑本门：`DROID_JUICER_BIN=<0.4.3 二进制> distro/scripts/check-droid-juicer-46-isolated.sh`；
   缺 `SENSOR_SRC`/`PERSIST_IMG` 时用对应参数指向本地只读备份。
