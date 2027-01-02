# 传感器链路打包/根对齐（2027-01-03）

> 承接 [droid-juicer !46 隔离核对 §2](droid-juicer-46-isolated-check-20270102.md#2-传感器实际服务根发现一处打包面不一致本轮未改系统配置)：
> 把 `hexagonrpcd-patched` 纳入可重建源/打包面，并让 Debian 重建根的 served-root 与 droid-juicer 落点一致。
> 本轮只改仓库/主机侧：**未写设备、未外发、未改内核/分区**。

## 1. 改动

| 面 | 改动 |
|---|---|
| 可重建源 | 新增 `packaging/elden-userland/build/hexagonrpcd-patched.sh` + 交叉文件 `hexagonrpcd-patched.aarch64.ini`：上游 `linux-msm/hexagonrpc@3702396` + `kernel/hexagonrpc/sensors/drafts/hexagonrpc-pr31-rework-20261226/patch/0001..0005`（等价 head `0caaeaa` / tree `a5d10ac`），仅在构建副本里 `shared_library→library` 静态链入 |
| 重建台账 | `sources.tsv`、`build/artifacts.tsv` 增 `/usr/local/bin/hexagonrpcd-patched`；`MANIFEST.tsv` 增设备现役旧静态件行（`55ac86a0…`，68704 B）；`tools/sync-from-device.sh` 的 `ELF_PATHS` 增该路径 |
| 产物 | 实编得 `device/out/hexagonrpcd-patched/hexagonrpcd-patched.static`：151144 B，sha256 `4bc00e33c03e67e3996eb55968dacd96fceff5e13b3b02536e8906a58d40a22b`（与 2026-12-26 上机验证件逐字节一致；NEEDED 仅 libc/ld） |
| 根对齐 | `rootfs/debian/stage.sh`：建 `/var/lib/hrpcd-root -> /usr/share/qcom/sm8750/LENOVO/TB322FC`，使 `elden-sensorspd-start` 的 `-R /var/lib/hrpcd-root/` 与 firmware/droid-juicer 的 `$QCOM_ROOT/sensors/{sns_reg.conf,config,registry}` 同树 |
| 打包闭环 | `stage.sh` 增装 `extra/`（此前完全未铺，导致 sensor drop-in/helper/tmpfiles 与 crash-rotate/abl-dump 等新件在重建根缺失）与 `build/artifacts.tsv` 已构建 ELF；显式 enable `elden-sensorspd.service`（`multi-user.target`），`hexagonrpcd*` 保持 masked |
| 门禁 | `stage.sh` A/G 段新增：兼容链接指向 `$QCOM_ROOT`、`-R` 与链接一致、`hexagonrpcd-patched` 可执行位/体量、`hexagonrpc.conf` tmpfiles、`elden-sensorspd-ready`、`elden-sensorspd` 启用链接 |

## 2. 验证（主机侧）

- 配方 `--dry-run` 通过；带本地上游源实编 sha256 逐字节命中 `4bc00e33…`（151144 B）。
- `bash distro/packaging/elden-userland/tools/verify.sh --offline`：**FAIL=0 WARN=0**（B 段 8/8 可重建）。
- `bash distro/packaging/elden-userland/tools/verify.sh --rebuildable`：新 ELF `ok=8 missing=0`、配方 8 个 dry-run ok、产物 1 identical / 1 diff（本行 MANIFEST 记设备旧件、重建件为已上机 rework）；H3 的 phoc overrides 仍为既有 FAIL=3（与本改动无关）。
- `python3 distro/packaging/elden-userland/tools/render.py --check` 通过（29 服务 / 26 启用）。
- `bash distro/scripts/check-init.sh`：全绿（initramfs 不引用传感器链路，无需改 init）。
- `stage.sh` 合成演练（假 firmware deb + `/tmp/modstage-lts74`，`STAGE=/tmp/stage-test`）：新增 3b/3c/4d/A/G 项全 ok（`hexagonrpcd-patched 151144 B`、`/var/lib/hrpcd-root -> $QCOM_ROOT`、`elden-sensorspd` 已 enable、tmpfiles/helper/drop-in 均在位）；剩余 2 条 FAIL 为既有环境/打包欠账（`elden-time-baseline.sh` 未入包、qbootctl 包 unit 不在 stage overlay），与本改动无关；两项已于 §5 收敛。

## 3. 未做/待上机

1. 当前设备仍跑 12-18 旧静态件 `55ac86a0…`；本轮未替换设备二进制，也未做重建根真机首启（需目标根/上机窗口）。
2. 新根首启仍需核：`/var/lib/hrpcd-root` 兼容链接下 `elden-sensorspd` 一次 attach、overlay 落盘、三属性 true，以及真实 super→`/dev/mapper/vendor_a` 映射与 droid-juicer 取件。
3. ~~`services.tsv:47`（`hexagonrpcd-adsp-sensorspd` package）与 Debian 侧 `hexagonrpcd*` alias/mask 语义待清理~~ → 已在 §4 清理（主机侧）。

## 4. 后续清理：`hexagonrpcd*` 服务语义（2027-01-03）

- `services.tsv` 删掉过时的 `hexagonrpcd-adsp-sensorspd`（package）行，并在表头注明传感器唯一入口是 MANIFEST 手写 unit `/etc/systemd/system/elden-sensorspd.service`（`User=fastrpc` / `RestartPreventExitStatus=4` 等字段 render 模板表达不了，故不渲染；由 `stage.sh` §5 enable、G 段门禁）。`render.py` 重生成后为 28 服务 / 25 启用，`out/units/{enable,packages}.tsv` 不再列该幽灵包。
- `deps.tsv` 的 `sensors-dsp` systemd 列由 `hexagonrpcd-adsp-sensorspd.service` 改 `elden-sensorspd.service`（OpenRC 侧保留遗留名供旧 initd），并同步 `render.py` 的 `UNIT_MAP` 缓存；`iio-sensor-proxy after sensors-dsp` 现解析到真实入口。
- `stage.sh` §5：删掉 `hexagonrpcd-adsp-sensorspd.service -> /usr/lib/systemd/system/hexagonrpcd.service` 别名和 `hexagonrpcd.service.d/elden.conf` dead drop-in，改为对 `hexagonrpcd.service` 与 `hexagonrpcd-adsp-sensorspd.service` 两个名字都直接 `-> /dev/null` mask；D2/G 门禁改为核「手写入口 unit 在位 + 无残留 drop-in + 两个 mask 都在 + elden-sensorspd 已 enable」；`build-rootfs.sh` 两个档的 mask 门禁同步加 `hexagonrpcd-adsp-sensorspd`。
- 验证：`render.py --check` 通过；`verify.sh --offline` **FAIL=0 WARN=0**；`check-init.sh` 全绿；`check-pkgmap.sh --list` rc=0；`stage.sh` 合成演练（假 firmware deb + 假 modules/depmod，`STAGE=/tmp/stage-fake/stage`）确认两个 `hexagonrpcd*.service` 均 `-> /dev/null`、无 `hexagonrpcd.service.d`、`elden-sensorspd.service` 在位且挂 `multi-user.target.wants`；仅剩既有 2 FAIL（`elden-time-baseline.sh` 未入包、qbootctl 包 unit 不在 overlay），与本清理无关；两项已于 §5 收敛。
- 仍未做：未改设备上现有 `hexagonrpcd-adsp-sensorspd.service` 旧别名链接，未做重建根真机首启（与 §3 同一上机窗口）。

## 5. 收敛 stage 门禁既有两项 FAIL（2027-01-03）

- **`elden-time-baseline.sh` 入包**：`units-extra/elden-time-baseline.service` 的 `ExecStart=/usr/local/sbin/elden-time-baseline.sh` 此前在 overlay 与 PKGROOT 都找不到（D2 幽灵路径）。补设备镜像 `files/usr/local/sbin/elden-time-baseline.sh`（与 `hostnet/scripts/elden-time-baseline.sh`、设备现役件逐字节一致，sha `9b914f6a…`，9408 B，755）+ `MANIFEST.tsv` 行；`tools/sync-from-device.sh` 的 `TEXT_PATHS` 增该路径，后续采集不再漏。
- **`qbootctl.service` E 段回落**：qbootctl 在 `services.tsv` 已是 `init=package`，unit 由 Debian 包提供，overlay-only stage 不铺包内 unit ⇒ E 段只看 `$STAGE` 会误报「缺 WantedBy」。改为先查 `$STAGE`，缺则回落 `$PKGROOT`（与 D2 同口径）；负测 `PKGROOT` 也没有该 unit 时仍 FAIL（判据不空转）。H 段已知 Debian 单元补 `qbootctl.service` / `chrony.service` / `network-online.target`，消掉 `ab-mark-successful` 与 `elden-time-baseline` 的假 WARN。
- **验证**：同一合成夹具（假 firmware deb + `/tmp/modstage-lts74`，`STAGE=/tmp/stage-after2`）从 `FAIL=2 WARN=4` 变为 **`FAIL=0 WARN=1`**（唯一 WARN = 该合成 modstage 未含 ath12k/snd-q6apm/novatek 抽样 `.ko`，与仓库无关）；`stage.sh --check` 同读数。`verify.sh --offline` FAIL=0 WARN=0、`render.py --check` 28 服务/25 启用、`check-init.sh` 全绿、`check-coupling.sh` FAIL=0、`sync-from-device.sh --selftest` 8/8、hostnet 离线回放 PASS 15（脚本未改）。本轮仍未写设备、未外发。
