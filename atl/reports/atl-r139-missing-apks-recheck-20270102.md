# ATL r139 两枚缺失 APK 复取补跑：strict 12/16 证实（2027-01-02）

> 任务来源：[r139 收尾报告](atl-r139-close-20261228.md) §4 未证实①「两枚 APK 不可取回 ⇒ strict 12/16 未证实」。
> 纪律：**host-only**（GUI 只走 vscreen headless profile `lob-remake`）；零设备动作；零上游外发（未 push / 未建改 MR / 未评论 / 未发邮件 / 未改系统路径）。经本机既有 HTTP 代理只读下载两枚公开 release APK 到 `atl/external/apks/`（gitignore）；未改历史报告原始读数与 r139 `matrix.tsv`（仅在 r139 报告补后续指针）。

## 0. 结论（先说数字）

| 项 | 读数 | 证据 |
|---|---|---|
| 两枚 APK 复取 | **2/2**（`spic-v1.4.0.apk` 11,219,447 B；`Moonlight.V+.12.14.18.apk` 28,785,351 B），minSdk/targetSdk 与 r139 表一致（26/33、22/35） | [apk-provenance.txt](artifacts/atl-r139-missing-apks-recheck-20270102/apk-provenance.txt) |
| r139 guarded 常驻链重建 | **144/144** ninja 步 + 6 补丁幂等打上；`--gate` **PASS** `rows=27 required=18 missing_required=0`；`classes.dex` sha256 `11a74200…` 与 r139 报告所记 **逐字相同** | [prefix-rebuild.txt](artifacts/atl-r139-missing-apks-recheck-20270102/prefix-rebuild.txt) |
| `spic-v1.4.0` 补跑 | **`5-window / ran_ok`**，`window_hit=1`，`atl_rc=124`，`service=0 lifecycle=3 signal=0`，**strict=1**；与 r138 预期一致（ge14 分支） | [verdict-spic.txt](artifacts/atl-r139-missing-apks-recheck-20270102/verdict-spic.txt) |
| `Moonlight.V+.12.14.18` 补跑 | **`5-window / ran_ok`**，`window_hit=1`，`atl_rc=134`，`service=6 lifecycle=3 signal=1`，**strict=0**（`signal=1` 为既有 arm64-only `libmoonlight-core.so` 缺失；GLES1 HACK 行未计 gl）；与 r138 同 | [verdict-moonlight.txt](artifacts/atl-r139-missing-apks-recheck-20270102/verdict-moonlight.txt) |
| 16 枚语料总计（r139 14 实测 + 本窗 2 补跑） | **strict `ran_ok` = 12/16**（证实，不再是推算/未证实）；`attribution=ran_ok` = **13/16**（另含 `signal=1` 的 Moonlight）；非 `ran_ok` 3 枚仍为 `sample_unity_app`（vulkan）+ `oculus_vr_gl2*`（native_symbol，无真 OpenXR runtime） | [matrix-two-rows.tsv](artifacts/atl-r139-missing-apks-recheck-20270102/matrix-two-rows.tsv)；r139 §3 的 14 行保持不变 |
| 残留 / 清场 | `android-translation-layer` 进程 **0**；`vscreen lob-remake` 临时起后已停；本窗自产的 1.4G 构建/前缀目录已清理，仅留小件证据与 APK 工作副本 | 本报告 §5 |

与前值对账：r139 报告（14/16 实测，strict 11/14）预测「补齐两枚且不回归则 strict 12/16」；本窗补齐后实测 **spic 1 + Moonlight 0**，总 strict = 11 + 1 = **12/16**，与预测一致。`attribution=ran_ok` 总数为 12 + Moonlight = **13/16**（r139 文字只称「11/14」，本窗一并给出完整 16 枚口径）。r138 基线 strict 11/16 经 r139 guarded 修好 multitouch +1、补齐 spic（保持 strict 1）而 Moonlight 仍 strict 0 ⇒ 12/16。

## 1. 两枚 APK 复取（公开 release，只读下载）

网络路径恢复（经既有代理 `127.0.0.1:7890` 可通 GitHub 页面/资产重定向；API 匿名额度已满，未用 API）：

| APK | 来源 URL | 字节 / sha256 | aapt2 badging |
|---|---|---|---|
| `spic-v1.4.0.apk` | `https://github.com/herzhenr/spic-android/releases/download/v1.4.0/spic-v1.4.0.apk` | 11,219,447 B / `a9b0036ed4b78b486fcd957fc7038d441cd6e896961ffb6b1bccfd7f03b3e471` | `com.henrikherzig.playintegritychecker` v1.4.0，minSdk 26 / targetSdk 33 |
| `Moonlight.V+.12.14.18.apk` | `https://github.com/qiin2333/moonlight-vplus/releases/download/v12.14.18/Moonlight.V%2B.12.14.18.apk` | 28,785,351 B / `7535f4377ec475e6689af5c359064949938cb15fa190ad0714c88ec71c48ecf8` | `com.limelight.qiin` v12.14.18，minSdk 22 / targetSdk 35 |

- spic 的 11,219,447 B 与 [r139 收尾报告](atl-r139-close-20261228.md) §0 记录的资产大小一致；两件的 minSdk/targetSdk 与 [r139 apk-sdk-table.tsv](artifacts/atl-sdk-guard-r139-20261228/apk-sdk-table.tsv) 对应行逐项一致，版本号与 release tag 一致。
- 工作副本存 `atl/external/apks/`（gitignore，39 MB；`chmod 444`），报告/证据保留 URL + sha256 以便随时重取；未替换任何历史输入或同族异版本件。

## 2. r139 guarded 前缀重建（原件被外部清理后的恢复）

`device/out/` 在本窗开始前已做磁盘清理：r139 的 `device/out/atl-coverage-r139-20261228/`、nits 基线 `device/out/atl-webview-dialogs-nits-20261222/` 与 `device/out/atl-20261204/` 均已不在盘。按仓库内补丁/清单重建：

- 基线树：复制本地 `/tmp/atlwork/tree`（r127 基线 `c7038a13` + dialogs 0001 的 6 文件工作树改动）后套 `atl/webview/patches/atl-webview-dialogs-20261221/0002-webview-async-jsdialog.patch`；清单其余 required 项（r110/r116/r121/r127/input/queueinput/openxr 等）齐备，仅缺 r138/r139 的 6 枚 apply=yes 补丁。
- 基线前缀：复制本地 `/tmp/atlwork/prefix-fixed`（784 MB；其 jar 为 dialogs 构建 `61101fde…`，nits 原前缀不在盘）；与基线 diff 仅 3 个产物不同（jar / native so / 可执行件），其余依赖、`framework-res.apk`、r86 cfg、art 库齐备。私有 art shim 把 `bin/{dalvikvm,dex2oat,dx}`、`framework/dx.jar` 与 `lib`/`lib64` 指回重建前缀。
- 命令：`ATL_ART_OUT=<shim> bash atl/api-impl/scripts/atl-local-gap-audit.sh --build-prefix --base-tree <base> --base-prefix /tmp/atlwork/prefix-fixed --out device/out/atl-coverage-r139-recheck/out`。
- 结果：6 枚补丁（alertdialog/r69/r71/r74-0001/r74-0002 guarded/clipboard）打上；`meson/ninja` 144/144 EXIT=0；自动 `--gate` **PASS `rows=27 required=18 missing_required=0`**（事后复跑 `--gate` 复核同结果）。
- 产物摘要：`api-impl.jar` `7403033d7c99d3454a7f827bf3521ddf2eaa21123771bed2080d892e3b0a0e7f`，`natives/libtranslation_layer_main.so` `8d624728c371e76aa9e6017db6bd5abf99177b7518d4522249c3870953914c3c`，`bin/android-translation-layer` `281c0f368f2a83ee135e0479312f4a659e1f5b28ed227f4f5c9679b4df167da7`。
- **同版边界**：重建 jar 的 `classes.dex` sha256 = `11a74200945206e45f7ba06535e4902e06763e061ff69f77dd6a81cbf9854fff`，与 r139 报告所记 r139 前缀 `classes.dex` sha `11a74200…` **逐字相同**（jar 外层 sha 差异来自打包时间戳）；因此 Java 侧（含 guarded 0002 / r69 / r71 / clipboard）与 r139 同版。**native `.so` 与可执行件为同源重编**（构建路径/时间不同 ⇒ sha 不同）；r139 原前缀目录已被外部清理，无法对 native/exe 做逐字节对照。行为补跑依赖 gate PASS + 类 dex 同摘要 + 两枚实测，不声称 native 字节同版。

## 3. 两枚补跑读数（宿主 x86_64 + vscreen headless）

命令（每枚独立 120 s 窗口，同 profile `lob-remake`、同前缀、OpenSLES off、bwrap 只读前缀+ART）：

```sh
cd "$REPO"  # 仓库根
R=$PWD/device/out/atl-coverage-r139-recheck
env -i PATH="$HOME/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
  HOME="$HOME" USER="$USER" LANG=C.UTF-8 \
  ATL_PREFIX="$R/out/prefix-cumulative" ATL_ART_OUT="$R/art" \
  ATL_TEST_APKS="$PWD/atl/external/apks" ATL_P2_OUT="$R/runs" \
  bash atl/runtime/scripts/atl-sandbox.sh --run \
    "$PWD/atl/external/apks/<APK>" -t 120
```

| APK | stage | attribution | window_hit | atl_rc | counters | strict_ran_ok | 备注 |
|---|---|---|---:|---:|---|---:|---|
| `spic-v1.4.0.apk` | 5-window | ran_ok | 1 | 124 | `java=0 native=0 gl=0 vulkan=0 webview=0 service=0 lifecycle=3 signal=0` | **1** | 窗口 `Simple Play Integrity Checker` / `com.henrikherzig.playintegritychecker`；`I/Activity: - onResume - yay!`；无 `setTransitionGroup`/`NoSuchMethodError` 命中 |
| `Moonlight.V+.12.14.18.apk` | 5-window | ran_ok | 1 | 134 | `java=0 native=0 gl=0 vulkan=0 webview=0 service=6 lifecycle=3 signal=1` | **0** | 窗口 `Moonlight V+`；`HACK: eglCreateContext failed for GLES1…` 1 行被夹具剥除（gl=0）；终局 abort 为既有 `UnsatisfiedLinkError: … couldn't find "libmoonlight-core.so"`（arm64-only 库，r51/r138 同形） |

- 证据：[matrix-two-rows.tsv](artifacts/atl-r139-missing-apks-recheck-20270102/matrix-two-rows.tsv)（列与 r139 matrix 相同）、[verdict-spic.txt](artifacts/atl-r139-missing-apks-recheck-20270102/verdict-spic.txt)、[verdict-moonlight.txt](artifacts/atl-r139-missing-apks-recheck-20270102/verdict-moonlight.txt)、[runlog-spic.txt](artifacts/atl-r139-missing-apks-recheck-20270102/runlog-spic.txt)、[runlog-moonlight.txt](artifacts/atl-r139-missing-apks-recheck-20270102/runlog-moonlight.txt)、[raw-excerpts.txt](artifacts/atl-r139-missing-apks-recheck-20270102/raw-excerpts.txt)。证据内绝对仓库路径已脱敏为 `$REPO`。
- 两枚均 `strict = attribution=ran_ok 且 signal=0`；Moonlight 的 `signal=1` 与 r138 读数逐项相同，不是本窗新增回归；spic 不再走 r139 missing，验证了 minSdk 26 ≥ 14 走 ge14 分支保持 `ran_ok`。

## 4. 16 枚全语料口径（合并 r139 已有 14 行 + 本窗 2 行）

| 口径 | 读数（16 枚） | 构成 |
|---|---|---|
| strict `ran_ok` | **12 / 16**（75.0%） | 原 14 实测内 11 枚（含 guarded 修好的 multitouch、flower/demo/gd 等）+ 本窗 spic 1；Moonlight 0；unity/oculus×2 0 |
| `attribution=ran_ok` | **13 / 16** | 12 枚 strict + Moonlight（`ran_ok` 但 `signal=1`） |
| 非 `ran_ok` | 3 / 16 | `sample_unity_app`（`3-native/vulkan`，T105 决策③不修）+ `oculus_vr_gl2hittestOXR` / `oculus_vr_gl2tri3dOXR`（`3-native/native_symbol`，无真 OpenXR runtime） |

- 历史证据不改：r139 主报告的 16 行 matrix（含两行 `missing`）与 [matrix-full-16of16.tsv](artifacts/atl-sdk-guard-r139-20261228/matrix-full-16of16.tsv) 保留原样作当时快照；本报告 + [matrix-two-rows.tsv](artifacts/atl-r139-missing-apks-recheck-20270102/matrix-two-rows.tsv) 补齐两行，后续引用完整 16 枚时用本报告结论（strict 12/16）。
- 仍未解/未证实：`#131` 维护者方向（仍 opened/0 评论，未现查；本窗未做上游外发）；阈值 `minSdk>=14` 的长期正当性（沿用 triage 判定）；真机行为（本窗 host-only，未上机）。

## 5. 边界与清场

- 本窗只重建宿主前缀并跑两枚 APK；未改 `atl/api-impl/patches/`、清单、脚本与历史报告读数；未动设备、未改系统前缀、未安装。
- 收尾实测 `ps -eo comm | grep -cx android-translation-layer` = **0**；`vscreen lob-remake` 由本窗按需启动（pid 522922）后已 `vscreen stop` 并复核未起。
- 自产 `device/out/atl-coverage-r139-recheck/`（约 1.4G：复制前缀 784M + 重建树/构建 + 运行区）在提取小件证据后已删除；`atl/external/apks/` 保留两枚 APK 工作副本（gitignore，39M），可用 §1 的 URL/sha 复核或重取。
- 未外发上游：未 push、未改 MR、未评论、未发邮件；`#131` 状态保持等维护者。

## 6. 指针

- 证据目录：`atl/reports/artifacts/atl-r139-missing-apks-recheck-20270102/`（`apk-provenance.txt`、`matrix-two-rows.tsv`、`prefix-rebuild.txt`、`verdict-{spic,moonlight}.txt`、`runlog-{spic,moonlight}.txt`、`raw-excerpts.txt`）
- r139 主报告：`atl/reports/atl-sdk-guard-r139-20261228.md` §3；收尾报告：`atl/reports/atl-r139-close-20261228.md`（两枚不可取回为当时事实，本报告为后续）
- 上游化备料（仍未外发）：`atl/api-impl/drafts/atl-upstream-20261228-r139-sdk-guard/`（已同步 16/16 补跑口径）
