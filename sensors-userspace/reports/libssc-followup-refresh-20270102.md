# libssc C/D 备稿当前 main 复核与实时查重（2027-01-02）

**结论：当前上游 main 已前进到 `cbc7175`（比 12-29 快照的 `8a8be30` 多 3 个提交，新增 pressure 传感器）。**
C（重复 close 清 `report_id`）补丁已补上新增的 pressure 子类（6 → 7 文件），在当前 main 干净应用、base/clear 两臂主机编译通过；D（同步等待忙等）在当前 main 复跑 ABBA 4/4 仍为 A 约 250 ms CPU / ~82 万次 poll、B 31/77 µs / 1 次 poll。
实时全历史查重（59 issue + 58 PR + 220 评论 + 2 分支）未见新的重复项：C 仍只命中 open issue #120（同一 GLib 诊断，但场景是 ADSP 崩溃恢复），D 仍只命中既有 #130/#133/#125/#59。**三份备稿仍未投递、未改署名；外发仍需本人改写、门禁与二次确认。**

## 1. 上游当前状态（实时只读）

- 仓库 `DylanVanAssche/libssc`，快照时间 `2027-01-02T15:56:47Z`，main = `cbc717593c6f7b8c3c1c8cf7530803e750ed3e65`。
- `8a8be30` 之后新增：`afee226 libssc-cli: list gyroscope in the --sensor help`、`fd600f3 sensor: add pressure sensor`、`cbc7175 libssc-cli: add pressure sensor`。
- 分支仍为 `main`、`pages`；`61d3f467..main` 未改 `src/libssc-common.c`，六个既有 sensor 子类文件也未改；新增 `src/libssc-sensor-pressure.c` 与 proto/tests。
- 读快照时本机 7890 代理对 codeberg/gitlab 返回连接重置；改用直连（脚本显式禁用代理，仅只读 GET）成功。

## 2. 实时查重（C/D 专项）

产物：[dedup.json](artifacts/libssc-dedup-20270102/dedup.json)（sha256 `461df1e8…d142`）、[raw.json](artifacts/libssc-dedup-20270102/raw.json)、[run.out](artifacts/libssc-dedup-20270102/run.out)，复跑脚本 [refresh.py](../scripts/libssc-followup-dedup/refresh.py)（sha256 `8bfd17c5…5809`）。

- 范围：state=all 全量分页 limit=50；`issues_raw=117`（其中 issue-only **59**，PR **58**）；**220 条** issue/PR 评论；2 分支。标题+正文全量扫描，评论正文单独扫描，分支名扫描（大小写不敏感子串）。
- **C**：标题/正文命中 1 条 = issue **#120**（open，`ADSP crash with EX:kernel:0x1:SNS_SEE_I_0:0x10000025`，命中 `has no handler with id`）；评论 0；分支 0。查看 #120 全文与 7 条评论：它是 moto dubai 上 ADSP fatal error 后 iio-sensor-proxy 连续记录两次 `has no handler with id` 并 SEGV，维护者讨论的是取 debug backtrace，未提出重复 close 语义或清理 handler ID。attach 决策：C 仍为 **`new:`**，正文必须提及 #120 并说明区别（#120 是 DSP 崩溃恢复现场；C 是不依赖崩溃的 `open→close→close` 确定性复现，且明确只清 ID、不改报文/不重试）。
- **D**：标题/正文命中 4 条 = PR **#133**（closed，`100% cpu`，服务发现超时）、issue **#130**（closed，`Spins iio-sensor-proxy at 100%`，命中 `busy/g_main_context_iteration/ppoll/spin`）、issue **#125**（open，`Crashes iio-sensor-proxy on config update`，栈里出现 `g_main_context_iteration`/`ssc_common_wait_sync_context` 符号名）、PR **#59**（closed，线程运行标志原子化，命中 `spin`）；评论 1 条 = #117 下的 “give PR #119 a spin”，噪音；分支 0。attach 决策：D 仍为 **`new:`**，关联 #130/#133，#125 是崩溃不是忙等，#59 是线程启动竞态，均不等同。
- 既有边界不变：C 不并入 #120/#129/#33，D 不并入 #130/#133/#59，也不并入 #143/#144。

## 3. C 补丁更新与验证

- 发现：当前 main 新增的 `src/libssc-sensor-pressure.c` 使用同样的 `guint report_id` + `g_signal_handler_disconnect` 模式，旧六文件补丁遗漏它。
- 新增当前 main 版 [clear-report-id.patch](../patches/libssc-close-retry-20270102/clear-report-id.patch)（6 → **7 文件**，+14/−21，sha256 `785a153e4e0f857e3995a5af1aa5fea8d47fe6ff1c126aed4eb44aff1763dfa3`），pressure 子类同样改为 `gulong` + `g_clear_signal_handler(&priv->report_id, client)`。12-29 的六文件版 [20261228/clear-report-id.patch](../patches/libssc-close-retry-20261228/clear-report-id.patch)（sha256 `78b43c0f…16332`）保留不动，供旧设备证据/报告复现；新版当前基线为 `cbc7175`，不适用于之前没有 pressure 文件的树。
- 验证：在 `cbc7175` 树上 `git apply --check --whitespace=error` rc=0；宿主 base/clear 两臂 `meson setup -Dwerror=true` + `ninja` 均成功（[日志](artifacts/libssc-followup-refresh-20270102/clear-report-id-host-build.out)）。
- 设备证据仍是 12-29 的 `61d3f467`/Path B 72/72 归档；本轮重跑 `verify-reclose.py` 与归档 `cycles.tsv` `cmp` 通过（540 对 Control 全 0），但**未上机**，pressure 子类未在设备或 mock 上验证（只过编译）。

## 4. D 当前 main 复跑

- 把 [sync-wait-ab.sh](../scripts/libssc2-deb-20261228/sync-wait-ab.sh) 的 pin 改为可覆盖（`LIBSSC_PIN`，默认仍为历史 `61d3f467`），以 `cbc7175` 复跑（[日志](artifacts/libssc-followup-refresh-20270102/sync-wait-ab-cbc7175.out)）：
  - `A`（原版 FALSE）：wall 250,013/250,012 µs，thread CPU 249,998/250,001 µs，GLib poll 824,481/829,938（全 timeout=0），`reply=ok`。
  - `B`（0003 补丁 TRUE）：wall 250,282/250,332 µs，thread CPU 31/77 µs，GLib poll 1/1（timeout=0 为 0），`reply=ok`。
  - 4/4 返回成功，补丁对当前 main 仍干净应用。
- 调用点数变化：当前 main `ssc_common_wait_sync_context` 共 **25 处匹配** = **23 个调用点**（client 2 + 7 个子类各 3；新增 pressure 3 个）+ 1 声明 + 1 定义。原报告/备稿的“20 个调用点 / 22 处匹配”是 `61d3f467` 数字，已在下节文档更新。
- 边界不变：仍只验证单线程默认上下文 + 250 ms 正常延迟完成；跨线程/上下文被占用/嵌套主循环、更低 GLib、无超时、不构成功耗结论。

## 5. 文档与备稿更新

- [issue-duplicate-close.md](../drafts/libssc-followup-plan-20261229/issue-duplicate-close.md)：基线说明更新为原设备基线 `61d3f467`、当前 main `cbc7175`；补丁描述七文件含 pressure；补 pressure 未上机/未 mock 的边界与 #120 关联说明。
- [issue-sync-wait-busy-spin.md](../drafts/libssc-followup-plan-20261229/issue-sync-wait-busy-spin.md)：当前 main 与 23 调用点、本轮 ABBA 数字更新；保留原 `61d3f467` 原始证据口径。
- [dedup-and-gate-plan.md](../drafts/libssc-followup-plan-20261229/dedup-and-gate-plan.md) 与 [草案 README](../drafts/libssc-followup-plan-20261229/README.md)：指向本轮实时快照并更新 C/D 事实。
- 三份备稿仍是**本地草稿**，AI 辅助披露保留；本人逐字改写/亲测/署名、gate receipt、二次核对后才可外发，未修改 `upstream/versions/upstream-watch.tsv`。

## 6. 未完成与下一步

1. C：若要按当前 main 出最终备稿，需本人确认 pressure 子类纳入同一 issue/PR，并在设备或 mock 上补 pressure 复现（当前只有编译）；发前重跑 gate 与用户二次确认。
2. D：仍缺原生回归测试与临时分支去重快照（当前实时快照无新重复）；跨线程/嵌套边界按备稿列为未验证。
3. iio 驱动重入：本轮未触碰，仍缺 GitLab 全历史查重与草稿/报告“根因是否已确认”口径统一。
4. 本轮未联网写任何远端内容，未接触真机，未 commit。

后续（同日晚）：C 的 pressure 子类 mock 复现已补齐，见 [pressure QEMU mock 18/18](libssc-pressure-mock-20270102.md)；上机仍待另行授权。
