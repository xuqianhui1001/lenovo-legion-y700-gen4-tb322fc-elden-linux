# 传感器用户态三份未投备稿离线体检（2027-01-02）

> 同日晚实时复核（main `cbc7175`、查重快照、C 扩到七文件、D 当前 main 复跑）见 [libssc-followup-refresh-20270102.md](libssc-followup-refresh-20270102.md)；本审计的 `8a8be30` 快照与 C 六文件说明为当时历史。

**结论：三份备稿均未达到“本人审阅后可直接投递”状态；无阻断性证据损坏。** 其中 libssc 重复 close（C）最接近可投，需更新当前 main 基线与查重快照；libssc 同步等待忙等（D）补丁与主机单变量证据可复现，但无 D 专项去重证据且需改用当前基线与重写候选提交说明；iio 驱动重入尚属“未查重”的设计问询稿，且内部口径与回归报告不一致，应先补查重和口径统一。

本审计仅做 Linux 宿主离线验证：未接触真机，未运行任何联网/外发命令，未执行 `git add/commit/push/checkout/reset/stash`，未改 `upstream/versions/upstream-watch.tsv` 或白名单外文件。上游合入/在途状态取自仓内已有本地快照（Codeberg 回读 2026-12-29/30、GitLab 快照 2026-12-30 与 2027-01-02），**未在本轮联网复核实时状态**。

## 1. 三份备稿总览

| 备稿 | 补丁与证据链 | 与已合入/在途项的边界 | 当前是否满足本人审阅后投递 | 主要待补项 | 建议顺序 |
|---|---|---|---|---|---|
| iio 驱动重入（[草稿](../drafts/iio-442-followup-20261229/issue-reentrancy-new-issue.md)、[补丁](../patches/iio-442-reentrancy-20261229/0001-drivers-defer-reentrant-set-polling.patch)、[报告](iio-442-reentrancy-20261229.md)） | 补丁只改 `src/drivers.h`（+33/−0），对 3.9、本地 HEAD、已知 master `6715cb6c` 均干净应用；本轮重跑主机回归 10/10 PASS，阴性对照 2/2 按预期失败；报告与设备读回链接均在 | 与 !421（`src/iio-sensor-proxy.c` + `tests/integration-test.py`）、!424（仅 `tests/ssc-test.py`）无文件/代码重叠；机理独立（!421 排空滞留 Claim，本项串行化 `driver_set_polling()`） | **否**（设计问询备稿，尚未上游查重；内部说明与报告口径冲突） | 做 GitLab 全历史/分支去重；决定 issue 还是 MR；统一“根因是否已确认/coredump 是否分析”的表述；明确主机回归基于“3.9+本地下游 5 栈+#442”而非上游 master | 3（独立项目，可并行准备，投递仍需单独门禁） |
| libssc 重复 close 清 `report_id`（[草稿](../drafts/libssc-followup-plan-20261229/issue-duplicate-close.md)、[补丁](../patches/libssc-close-retry-20261228/clear-report-id.patch)、[报告](libssc-close-retry-device-20261229.md)） | 补丁 6 文件 +12/−18，`git apply --check` 对 `3b90734` 与最新已知 main `8a8be30` 均通过；本轮重跑 `verify-reclose.py` rc=0，72/72 原始日志与 `cycles.tsv` 完全一致（540 对 Control 全 0，含 192 次 disable） | #143（`3b90734`）、#144（`8a8be30`）已合入；61d3f467..8a8be30 未改六个子类文件；#144 在 `libssc-client.c` 只增加 disable 响应错误，不清 `report_id`、不修重复 close；不叠同一 PR，也不回投 #143/#144 | **否，补项后最接近可投**（基线文案与去重快照停在旧 main/合入前） | 文案基线从 `61d3f467` 更新到当前 main（`8a8be30`），并在当前 main 重做编译/实跑；刷新去重快照（旧快照 12-29 07:55 UTC 早于 #144 11:55 UTC 合入），复核命中 issue #120；本人改写、亲测与署名 | 1（先独立 issue 确认幂等/重试语义） |
| libssc 同步等待忙等（[草稿](../drafts/libssc-followup-plan-20261229/issue-sync-wait-busy-spin.md)、[候选补丁](../../kernel/sensors/patches/libssc-20261221/0003-common-block-in-main-context-while-waiting.patch)、[主机报告](libssc-sync-wait-single-variable-20261228.md)、[整包对照](libssc2-ppoll-ab-20261228.md)） | 候选补丁 +5/−1，对 `8a8be30` 干净应用；`ssc_common_wait_sync_context()` 与 20 个调用点（含声明/定义 22 处匹配）在最新 main 未变；本轮重跑 ABBA 4/4 `reply=ok`，A 线程 CPU 249,972/249,967 µs、B 16/18 µs，GLib poll 834,763/844,599 → 1 | 61d3f467..8a8be30 未改 `src/libssc-common.c`；与 #143/#144 无代码重叠；#130/#133 仅关联，不等同；不混入 proximity 无样本结论，不作功耗结论 | **否**（基线文案过时、D 无去重证据、无原生回归测试） | 更新当前 main 基线并重跑；补 D 专项全历史去重；补原生回归测试与跨线程/嵌套主循环边界说明；若走 PR，重写候选补丁里沿用旧生产事件的 commit message | 2（先独立 issue；是否直接一行 PR 由维护者定） |

## 2. 逐项核查

### 2.1 iio-sensor-proxy 驱动重入

- **材料与格式**：英文问询稿在[草稿](../drafts/iio-442-followup-20261229/issue-reentrancy-new-issue.md)，候选补丁为 [0001-drivers-defer-reentrant-set-polling.patch](../patches/iio-442-reentrancy-20261229/0001-drivers-defer-reentrant-set-polling.patch)（sha256 `9e1322b7…bce14e7`，1 文件 +33/−0，仅 `src/drivers.h`）。它是裸 unified diff（无 `diff --git`/commit 说明），与仓内 #442 补丁同风格；`patch -p1` 与 `git apply --check` 在 3.9 与已知 master `6715cb6c` 的 `src/drivers.h` 上均 rc=0。
- **逻辑与实测**：`driver_set_polling()` 在驱动调用栈未返回时只记录最新 `polling_pending_state` 并立即返回，最外层返回后仅在最新状态不同于已应用状态时补调一次，合并中间状态。本轮用 `SRC_TREE=/tmp/iio-fdo ART_DIR=…/device/out/sensors-audit-20270102/reentrancy-artifacts` 重跑 [run-regression.sh](../patches/iio-442-reentrancy-20261229/run-regression.sh)：baseline/patched 各 5 场景全 PASS（10/10），两条阴性对照均按预期失败（2/2），`summary.txt` 记为 `REENTRANCY REGRESSION RESULT=PASS`，见[本轮日志](../../device/out/sensors-audit-20270102/reentrancy-regression.out)。历史报告的 3 次 30/30 与 #442 48/48 **未在本轮逐次重跑**。
- **证据链**：草稿的 4 个相对链接均存在；[最终设备读回](artifacts/iio-442-reentrancy-20261229/device/final-readback.txt)显示 `3.9-6elden`、`MainPID=23754`、`NRestarts=0`、coredump 4 枚未增；报告 §3.5/§4 也明确“6elden 含 #442 改动及驱动防护，不能单独归因防护”。设备/上机部分本轮未触碰、未复核。
- **查重与重叠**：等第 1 节。草稿明写“未查重、未开单”；本地没有该驱动的专项去重快照（现有 iio 去重词表针对 #442/!415/SSC skip，不含 reentrant/`set_polling`/`drivers.h`）。与 !421（[文件清单](artifacts/iio-421-integration-20261230/outbound/files.txt)仅 `tests/integration-test.py`，实现提交只改 `src/iio-sensor-proxy.c`）、!424（[文件清单](artifacts/iio-ssc-skip-mr-20261230/files-changed.txt)仅 `tests/ssc-test.py`）均无重叠；与 !415 启动竞态也无重叠。
- **需补项**：
  1. 发前对 GitLab 全历史 issue/MR/branch 搜索 `reentrant`、`set_polling`、`driver`、`nested main loop`、`drivers.h` 等，并记录 attach-decision；不能沿用其他 iio 备稿的 12-30 快照。
  2. 草稿内部评审写“未验证不含 #442 的组合…未分析 core。不声称 libssc 根因已确认或消除”，但[报告](iio-442-reentrancy-20261229.md)首段已写“根因已定位到 libssc … UAF”（依据真机栈与反汇编，设备 coredump 未拉取）；本人定稿前需统一口径，否则审阅者会看到互相矛盾的风险声明。
  3. 报告公开范围引用 `iio-442-20261229.md §9.5` 合理（该节要求不把同 tick 多对 pipeline 作为上游验证/触发步骤）；保持公开正文不附触发序列。
  4. 主机回归基座是“3.9 + 本地下游 5 栈 + #442”，不是上游 master；若将来作为 MR 而非设计问询，还需在最新 master 上补上游原生测试与提交说明，且补丁文件本身不含测试。

### 2.2 libssc 重复 close 清 `report_id`（C）

- **材料与格式**：[草稿](../drafts/libssc-followup-plan-20261229/issue-duplicate-close.md) + [clear-report-id.patch](../patches/libssc-close-retry-20261228/clear-report-id.patch)（sha256 `78b43c0f…16332`，与[报告](libssc-close-retry-device-20261229.md)一致）。补丁为规范 `diff --git` 格式，改六个子类 `report_id` 为 `gulong` 并用 `g_clear_signal_handler()`，共 6 文件 +12/−18；`mock-first-refusal.patch` 仅测试用，未混入。`git apply --check` 对 `3b90734` 与最新已知 main `8a8be30` 均 rc=0。
- **证据链与分母**：本轮重跑 [verify-reclose.py](../scripts/libssc-close-retry/verify-reclose.py) 覆盖[设备归档](artifacts/libssc-close-retry-20261229/device/)的 72 份原始日志（`traces.sha256` 72 行），输出 73 行（表头+72 例）与归档 `cycles.tsv` `cmp` rc=0；脚本核对 72 例 CASE、540 对 Control（消息号分布 512×144、1×72、513×90、514×42、disable 10×192）全 0，严格模式 rc=134 与报告一致。草稿/QEMU 边界见[设备报告 §2](libssc-close-retry-device-20261229.md)与[disable 设备报告](libssc-disable-device-20261228.md)。本轮未上机重测在役库。
- **与 #143/#144 边界**：本地 [Codeberg 回读](artifacts/iio-415-20261230/codeberg.txt)确认 #143 于 2026-12-28T15:55:38+01:00 合入 `3b90734`、#144 于 2026-12-29T12:55:08+01:00 合入 `8a8be30`。`61d3f467..8a8be30` 共改 13 文件（`libssc-client.c`、`libssc-sensor.c`、proto/mock/tests 等），**未改六个子类文件，也未改 `libssc-common.c`**；#144 只在 `request_ready()` 检查 disable 应答非零并返回错误，不触碰子类 `report_id` 断开逻辑。因此 C 与已合入两项无代码依赖/冲突，但仍应遵守规划：不叠同一 PR、不往 #143/#144 追加。
- **过时引用与去重**：草稿 §1/§4 和英文正文仍以 `61d3f467` 为“主线/main”基线（英文说“observed … with 61d3f467 and a downstream 0.4.4 build”）；最新 main 已是 `8a8be30`，发前应更新为当前 main 并补一次当前树的构建/探针实跑（补丁虽可应用，但设备矩阵测的是 12-29 的 `61d3f467` 与在役 Path B）。现有 [dedup-b-c.json](artifacts/libssc-disable-pr-main-20261229/dedup-b-c.json) 生成于 2026-12-29T07:55Z（早于 #144 合入），覆盖 116 issue/57 PR/2 分支，C 结论 `new:`，唯一命中是 open issue #120（匹配 `has no handler with id`）；需按[规划](../drafts/libssc-followup-plan-20261229/dedup-and-gate-plan.md)刷新并写清 #120 排除理由。`status-20261229.md` 只记 C 在 `3b90734` 上 `git apply --check` 通过，未声称当前 main 重测完成。
- **需补项**：当前 main 基线更新与实测；刷新去重/频率/通道证据；本人改写、亲测、署名与门禁（规划 §4 已列）；先独立 issue 问语义，是否 PR 待维护者定；不并入 disable 0x11 主题。

### 2.3 libssc 同步等待忙等（D）

- **材料与格式**：[草稿](../drafts/libssc-followup-plan-20261229/issue-sync-wait-busy-spin.md) + [候选补丁](../../kernel/sensors/patches/libssc-20261221/0003-common-block-in-main-context-while-waiting.patch)（sha256 `00655cbc…34a828c`，与 [source-checks.txt](artifacts/libssc-sync-wait-single-variable-20261228/source-checks.txt) 一致）。补丁为规范 `git format-patch`（+5/−1，核心为 `FALSE`→`TRUE` 加注释）；对 `8a8be30` `git apply --check` rc=0。最新 main 的 `ssc_common_wait_sync_context()` 仍在 `libssc-common.c:52`，`61d3f467..8a8be30` 未改该文件；`ssc_common_wait_sync_context` 匹配 22 处 = 20 个调用点 + 1 声明 + 1 定义，与[调用点清单](artifacts/libssc-sync-wait-single-variable-20261228/call-sites.txt)一致。
- **证据链与分母**：本轮重跑 [sync-wait-ab.sh](../scripts/libssc2-deb-20261228/sync-wait-ab.sh)（`/tmp/libssc-fork` + 解包开发头）rc=0：ABBA 4/4 `reply=ok`、墙钟约 250 ms；A 线程 CPU 249,972/249,967 µs、GLib poll 834,763/844,599（全部 `timeout=0`）；B 线程 CPU 16/18 µs、poll 1/1（`timeout=0` 为 0），与[报告](libssc-sync-wait-single-variable-20261228.md)一致，见[本轮日志](../../device/out/sensors-audit-20270102/sync-wait-ab.out)。草稿 11 个相对链接均存在；整包设备 ppoll 数据在[报告](libssc2-ppoll-ab-20261228.md)中明确只属三补丁整包（93,526→156 次/3 s），草稿未归因单行、未写功耗结论，口径正确。
- **重叠边界**：#143/#144 均未改 `libssc-common.c`；#130 是 message 130 处理（#143 已修），#133 是服务发现超时 PR，均未改共用等待函数。D 与 C 互不依赖/不引用为同一修复，不混入 #143 或 proximity #98。
- **过时引用与去重**：草稿多处写“上游 main `61d3f467`”（如 §1、英文正文 `On 61d3f467…`、§4“可独立基于 main 61d3f467”），应更新到最新 main `8a8be30`，并说明 61d3f467 是原实验基线、当前 main 仍复现/重跑；[status-20261229.md](../drafts/libssc-followup-plan-20261229/status-20261229.md) 明写“D（busy-spin）：按任务跳过”，仓内没有 D 的专项 dedup 文件（12-24 的 `dedup.json` 仅覆盖 #141，已过期），必须补全历史 issue/PR/branch 搜索（`busy`、`busy-spin`、`busy loop`、`g_main_context_iteration`、`sync wait`、`ppoll`、`spin` 等）与 attach-decision。
- **需补项**：
  1. 当前 main 更新与重跑；D 专项去重；本人亲测/改写/署名。
  2. 草稿自认“当前报告无原生回归测试，需本人补”；跨线程完成、默认 `GMainContext` 被他人占用/并发、嵌套主循环、更低 GLib 版本均未验证，不增加超时/固件永不回仍可无限等。
  3. 候选补丁 submit message 仍描述旧生产事件（SM8750P、proximity enable 无应答、186,605 ppoll、3h24m CPU），若后续从 issue 转为 PR，必须改写为本次单变量主机结果的范围，避免被读成旧 #130/#98 复发、proximity 修复或功耗结论；issue 稿本身保持现在的边界表述。

## 3. 本轮离线自检与可复跑命令

均在仓根 `/home/xuqianhui/y700-elden` 执行；产物在 `device/out/sensors-audit-20270102/`，未传 `--device`/`--check`。

| 检查 | 命令 | rc | 本轮实测分母/结果 | 日志 |
|---|---|---:|---|---|
| PR #143 归档检查（默认） | `python3 sensors-userspace/scripts/libssc-pr143-close/check-report.py` | 0 | Device archive 12 closes / 21 disables SUCCESS/0 / 3 s samples 75÷75÷75 vs 0÷0÷0；Mock 6 cases × 3 一致 | [check-report.out](../../device/out/sensors-audit-20270102/check-report.out) |
| PR #143 原始日志 | `python3 sensors-userspace/scripts/libssc-pr143-close/check-report.py --raw` | 0 | 12 hashes verified；`wire.tsv` 从原始日志重现 | 同上 |
| 重复 close 证据复核 | `python3 sensors-userspace/scripts/libssc-close-retry/verify-reclose.py sensors-userspace/reports/artifacts/libssc-close-retry-20261229/device > /tmp/cycles.tsv && cmp /tmp/cycles.tsv …/device/cycles.tsv` | 0 | 72/72 例、540 Control 对、192 disable；73 行输出与归档一致 | [cycles.reproduced.tsv](../../device/out/sensors-audit-20270102/cycles.reproduced.tsv) |
| 驱动重入主机回归 | `SRC_TREE=/tmp/iio-fdo ART_DIR=$PWD/device/out/sensors-audit-20270102/reentrancy-artifacts sh sensors-userspace/patches/iio-442-reentrancy-20261229/run-regression.sh` | 0 | baseline/patched 各 5 场景 =10/10 PASS；阴性对照 2/2 预期失败 | [reentrancy-regression.out](../../device/out/sensors-audit-20270102/reentrancy-regression.out) |
| 同步等待 ABBA | `bash sensors-userspace/scripts/libssc2-deb-20261228/sync-wait-ab.sh /tmp/libssc-fork /tmp/libssc-pathb-20261228/work/debs-x/usr/include` | 0 | 4/4 返回成功；A CPU 249,972/249,967 µs vs B 16/18 µs；poll 834,763/844,599 vs 1 | [sync-wait-ab.out](../../device/out/sensors-audit-20270102/sync-wait-ab.out) |
| SensorProxy mock 自测 | `sh sensors-userspace/scripts/sensorproxy-mock.sh selftest` | 0 | 14 项 PASS（含“残留目录⇒down=FAIL”阴性断言的预期 PASS） | [sensorproxy-mock-selftest.out](../../device/out/sensors-audit-20270102/sensorproxy-mock-selftest.out) |
| 跟进清单 schema 校验 | `python3 upstream/scripts/upstream-watch.py --validate` | 0 | `VALIDATE OK rows=50`（51 行含表头） | [upstream-watch-validate.out](../../device/out/sensors-audit-20270102/upstream-watch-validate.out) |
| upstream-watch 纯离线自测 | `python3 upstream/scripts/upstream-watch.py --selftest` | 0 | `SELFTEST pass=13 fail=0` | [upstream-watch-selftest.out](../../device/out/sensors-audit-20270102/upstream-watch-selftest.out) |
| 补丁应用检查 | C 对 `3b90734`/`8a8be30`；D 对 `8a8be30`；重入对 3.9/`6715cb6c` | 0 | 全部 `git apply --check`/`patch --dry-run` 通过 | 本轮命令记录，无单独日志 |

另核对：上述 3 项直接相关的 7 份草稿（iio followup 3 份、libssc followup 4 份）共 58 个相对链接全部可解析，无缺链。

## 4. 首错、负结果与限制

- **首错**：本轮无脚本非零退出，未遇到阻断性首错。唯一需说明的输出是 `verify-reclose.py` 把 `# total_control_pairs=540 …` 统计写到 stderr，属汇总信息，rc=0 且 `cmp` 通过。
- **预期负结果**：SensorProxy 自测的“残留目录 ⇒ down=FAIL”、重入回归两条“基线冒充候选/候选冒充基线”均按预期失败并通过判据；`check-report.py --raw` 若哈希或日志缺失会失败，本轮全部通过。
- **证据边界（不夸大）**：
  - 重复 close：真实固件非零 disable 拒绝未制造（设备 192/192 disable 应答全 0）；失败后订阅是否恢复只有 QEMU mock；gyro 仅编译、proximity 未上机；在役 Path B 与设备态为 2026-12-29 快照，本轮未触碰真机复核。
  - 同步等待：未验证跨线程完成、默认 `GMainContext` 被其他线程占用/并发、嵌套主循环、更低 GLib；不增加超时；设备 93,526→156/3 s 属三补丁整包，不能归因单行，也不是在役服务 CPU 利用率或功耗结论，proximity 返回样本未证实。
  - 驱动重入：主机回归基于“3.9+本地下游 5 栈+#442”，未验证“5 栈无 #442”、其他驱动的中间态需求、libssc 0004b；设备 6elden 同时含 #442，不能单独归因驱动防护；设备 coredump 未拉取分析。
  - 去重/上游状态：全部取自本地快照，未联网；三份备稿的实际发前门禁、实时查重、频率/通道检查、收件人/回读均需另行执行。

## 5. 建议投递顺序与发前门槛

1. **先 C（libssc 重复 close）**：证据最完整（真机 72/72 + 原始日志可复核 + QEMU 语义边界），补丁对最新 main 无冲突；先发独立 issue 问重复 close 语义与是否接受六子类 `g_clear_signal_handler`，确认后再 PR。发前仅需把基线文案/实测更新到当前 main，并刷新去重与频率/通道证据。
2. **再 D（libssc 同步等待忙等）**：主机单变量 ABBA 证据强、补丁一行且对最新 main 干净应用；但缺原生回归测试和 D 专项去重，且跨线程/嵌套边界未验证；先独立 issue 问共用等待函数是否可阻塞式迭代以及是否接受一行补丁，若转 PR 再补测试并重写候选提交说明。C/D 互不合并、不共评论、不引用为同一修复。
3. **iio 驱动重入作为独立项目另行准备**：先完成 GitLab 全历史查重与措辞/口径统一，再作为独立设计问询 issue 提交；当前不要挂到 !421/!424 线程，也不要把下游 3.9+5 栈补丁直接当上游 MR。若两项目并行，libssc 与 iio 各自独立门禁；同一项目一次只发一项，避免连续刷屏。

共同发前门槛（均未在本轮执行）：本人逐字改写/复核、本人环境重测，保留 AI 辅助披露但不代签 `Signed-off-by`/`Tested-by`；更新 Codeberg/GitLab 全历史 issue/PR/branch 去重与频率/通道证据；按仓规生成当前有效 gate receipt（若门禁不支持对应平台则停，不用其他平台回执替代）；用户二次核对后才外发；外发后回读记录 URL、时间与草稿 sha256。不修改 `upstream/versions/upstream-watch.tsv`。
