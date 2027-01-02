# iio 驱动重入备稿：GitLab 全历史查重与口径统一（2027-01-02）

**结论：iio 驱动轮询重入（`src/drivers.h` `driver_set_polling()` 串行化）在 GitLab 全历史无同题 issue/MR/分支，拟 `attach:new` 独立开单。** 本轮补齐审计要求的 GitLab 实时查重，并统一草稿/报告对 libssc 根因与 coredump 的表述。仍未外发、未开单、未改署名；公开正文与真机/主机证据不变。

## 1. 快照与范围

- 仓库 `hadess/iio-sensor-proxy`（GitLab project `5287`），实时只读 API v4，快照时间 `2027-01-02T16:28:34Z`。
- 覆盖 state=all 全量分页：**380 issue + 188 MR + 3726 条评论 + 8 分支**；185/188 MR 取到 changed files（3 个历史空 diff：!32、!286、!404）。
- 关键词（标题、正文、MR head 分支与全部评论，大小写不敏感子串）：`reentrant`、`re-entrant`、`reentrancy`、`recursive`、`recursion`、`set_polling`、`driver_set_polling`、`drivers.h`、`nested main loop`、`nested main context`、`g_main_context_iteration`、`polling state`。
- 产物：[dedup.json](artifacts/iio-reentrancy-dedup-20270102/dedup.json)（sha256 `a409d5f3…28f7`）、[raw.json](artifacts/iio-reentrancy-dedup-20270102/raw.json)（全量 issue/MR/分支记录）、[run.out](artifacts/iio-reentrancy-dedup-20270102/run.out)、[sha256.txt](artifacts/iio-reentrancy-dedup-20270102/sha256.txt)；复跑脚本 [refresh.py](../scripts/iio-followup-dedup/refresh.py)（只读 GET，token 取自 `~/.config/pi-auto/tokens.env` 的 `GITLAB_TOKEN_FREEDESKTOP`，不落日志）。
- 说明：`upstream-gate dedup` 的 gitlab 后端固定调用 `glab`，本机 `glab` 默认 host 为 gitlab.gnome.org 返回 HTTP 406；改用直连 GitLab API v4 的完整分页扫描，结构沿用 `upstream-gate/dedup/1`，字段含 `issues_scanned/pulls_scanned/notes_scanned/branches_scanned/pulls[].files`。

## 2. 命中与 attach 决策

标题/正文/评论/分支共命中 17 条记录（15 个 iid；issue 与 MR 各自编号，362 同时出现在两类），逐项核对正文与评论后均**不构成同题**，决策全部 `new:`（不贴现有线、不并入 !421/!424）：

| 命中 | 类型/状态 | 命中来源 | attach 决策与理由 |
|---|---|---|---|
| [#441](https://gitlab.freedesktop.org/hadess/iio-sensor-proxy/-/work_items/441) | issue / opened | 正文 `re-entrant`、`set_polling`、`driver_set_polling`、`g_main_context_iteration` | **new（关联）**：讲 startup discovery 中 `driver_open()` 同步泵主循环导致 `Claim()` 重入 `handle_generic_method_call()`，现场是 `delayed` 数组/`DEVICE_FOR_TYPE` 为 NULL；不涉及 `driver_set_polling()` 嵌套或串行化方案。 |
| [#442](https://gitlab.freedesktop.org/hadess/iio-sensor-proxy/-/work_items/442) | issue / opened | 正文 `set_polling`、`driver_set_polling` | **new（独立）**：只讲最后客户端释放后 pending Claim 永不应答；不涉及驱动调用重入/中间状态合并。 |
| [!421](https://gitlab.freedesktop.org/hadess/iio-sensor-proxy/-/merge_requests/421) | MR / opened | 正文 `set_polling`、`driver_set_polling` | **new（独立）**：只改 `src/iio-sensor-proxy.c` 排空 delayed Claim；不触及 `src/drivers.h`。 |
| [!415](https://gitlab.freedesktop.org/hadess/iio-sensor-proxy/-/merge_requests/415) | MR / opened | 评论 `set_polling`、`driver_set_polling` | **new**：启动期 Claim 竞态修复（`iio-sensor-proxy.c`），评论仅讨论既有 `driver_set_polling` 调用点；不涉及递归重入。 |
| [#385](https://gitlab.freedesktop.org/hadess/iio-sensor-proxy/-/work_items/385) | issue / opened | 正文 `set_polling` | **new（仅命名相关）**：请求重命名 `set_polling`（名称与 ON/OFF 语义不符），未提并发/嵌套/串行化。 |
| !381 | MR / merged | 评论 `set_polling` | 历史 libssc 接入；评论提到的二次 `set_polling(FALSE)` 是重复调用幂等/`measurement_id` 清理（与 libssc C 重复 close 相邻），不是驱动重入。 |
| #362 / !362 | issue closed / MR merged | 正文 `set_polling`、`driver_set_polling` | 热插拔 `DEVICE_FOR_TYPE` 断言，与重入无关。 |
| !382、!407、!15、#33、#276、#290、#310、!316、!400 | 历史 closed/merged/opened | 一般引用 `set_polling`/`drivers.h`，或 `recursive` 仅见 make/sysfs/目录文本 | 无驱动轮询状态串行化讨论。 |
| 分支 | 8 分支 | 0 命中 | `double-quit-mainloop`、`github/fork/*`、`master`、`wip/hadess/*` 均不涉及本议题。 |

**文件级撞车**：26 个 MR 曾改 `src/drivers.h`，其中仍 opened 的 6 个（!420 hinge、!416、!413 color-temperature、!378 multiple-devices、!363 buffer-proximity、!338 hinge）均未改 `driver_set_polling()` 重入逻辑，且与候选补丁无同题讨论；决策 `new:`，发前若这些线有新进展再复核。!421/!424 文件清单分别为 `src/iio-sensor-proxy.c` 与 `tests/ssc-test.py`，与候选 `src/drivers.h` 无文件重叠。

## 3. 口径统一（草稿/报告）

- 原草稿内部评审写“未分析 core。不声称 libssc 根因已确认或消除”，而[重入报告](iio-442-reentrancy-20261229.md) §1 已依据**真机 journal 栈帧 + 在机 0003b `.so` 反汇编 + 源码行号**把崩溃点定位到 `libssc-sensor.c:377` 的父类 `ReportReceivedContext` 悬挂回调 UAF；设备 coredump 未拉取分析（主机无 aarch64 gdb）。本轮在[草稿](../drafts/iio-442-followup-20261229/issue-reentrancy-new-issue.md)与[草案 README](../drafts/iio-442-followup-20261229/README.md)统一为：**防护只串行化驱动调用，不修复 libssc 内部缺陷；不声称已消除 libssc 内部问题；coredump 未拉取分析**。
- 报告 §4 第 5 条由“仅本地 drafts、未联网查重”更新为已完成本快照查重并链接本报告；草稿首行由“未查重、未开单”改为“已查重无同题、拟 `attach:new`、未开单”。
- 同步修正 libssc C 备稿 §4 残留的“六个子类”为“七个子类（含 pressure）”。

## 4. 边界与未完成

- 本轮只读查询 GitLab API；未发任何 issue/MR/评论，未推送、未改 `upstream/versions/upstream-watch.tsv`，未接触真机、未 commit。
- 该备稿仍是本地草案：仍需本人逐字改写/亲测/署名、`upstream-gate check` 门禁与用户二次核对后才可外发；投递来源归属（该用 issue 还是 MR）由维护者反馈决定，当前先独立设计问询 issue。
- 其他未完成项沿用[待办审计](sensors-pending-audit-20270102.md)与[刷新报告](libssc-followup-refresh-20270102.md)：libssc C 的 pressure 已补 QEMU mock 18/18（[报告](libssc-pressure-mock-20270102.md)），仍未上真机；D 已补主机边界探针与原生回归测试备料（[报告](libssc-sync-wait-boundary-20270102.md)），仍未署名与走发前门禁。
