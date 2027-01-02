# 上游 8 项 retired 下游材料退役审定（只出方案，不删文件）2027-01-02

> 边界：只读离线审计；**未删除任何补丁/草稿/报告，未改 `upstream/versions/upstream-watch.tsv`，未联网、未发信、未碰设备**。

## 1. 基线命令与读数

```sh
python3 upstream/scripts/upstream-watch.py --validate
# VALIDATE OK rows=50 manifest=upstream/versions/upstream-watch.tsv   (rc=0)

python3 upstream/scripts/upstream-retire-check.py --check
# retirable: phosh-immersive-bars-966 :: state=retired
# retirable: mesa-a830-chipid :: state=retired
# retirable: mesa-turnip-lazy-memory-report :: state=retired
# retirable: kernel-aw88461-v3 :: state=retired
# retirable: droidloom-issue130 :: state=retired
# retirable: sensors-iio-ci-ssc-server-422 :: state=retired
# retirable: sensors-libssc-disable-144 :: state=retired
# retirable: sensors-libssc-message130-141 :: state=retired
# registered=209 unregistered=0 retirable=8   (rc=0)
```

## 2. 扫描口径与分母

- 命令：`git grep -n -F -e <token> -- . ':(exclude)archive/**'`，对每个 retired 行的 `id` 与 `local_artifacts` 每个路径分别扫描（`local_artifacts` 按 `;`/`,` 拆分）。
- 排除：`archive/` 与 `.git/`（含嵌套 `*/archive/*`）；未纳入 `.gitignore` 的 `device/out` 构建缓存。
- 外部引用统计另排除：`upstream/versions/upstream-watch.tsv` 自身行、`upstream/versions/upstream-patch-baseline.tsv` 旧存量路径行、以及 `local_artifacts` 目录内部文件之间的互引。
- 口径限制：只覆盖被 git 跟踪的仓内文件；未核在线 forge 状态（沿用 watch 表 2026-12-29/2027-01-02 备注与既有审计快照）；引用数含报告正文中的 `id` 提及，不等于运行依赖。

| ID | 状态 / retire_when | local_artifacts 条目 | 外部引用摘要（排除 watch / baseline / 自目录） |
|---|---|---|---:|
| `phosh-immersive-bars-966` | retired / — | 1 目录（7 文件，46 KB） | id 被 2 份报告提及；路径仅 baseline 5 行 |
| `mesa-a830-chipid` | retired / mesa>=26.3 | 1 目录（2 文件，13 KB） | id 被 4 份报告提及；路径被 device 侧 2 份 INDEX/README 引用 |
| `mesa-turnip-lazy-memory-report` | retired / mesa>=26.3 | 1 目录（2 文件，1.8 KB） | id 被 4 份报告提及；路径被 device 侧 mesa INDEX 引用 2 处 |
| `kernel-aw88461-v3` | retired / — | 2 目录（28 + 11 文件，111 KB） | 路径被 send-approvals/send-gate/send-preflight 等 20+ 历史回执/报告引用（v3 9 文件、delta 15 文件） |
| `droidloom-issue130` | retired / — | 1 目录（1 文件，3.6 KB） | id 被 6 份报告提及；路径被 1 份 followup 报告引用、README 索引 1 处 |
| `sensors-iio-ci-ssc-server-422` | retired / !423 合入、!422 已关闭 | 7 条目：2 目录 + 2 报告 + 1 目录 + 2 文件 | 0 个脚本引用；报告相对链接 + outbound JSON 3 份引用 `reply-422.md` |
| `sensors-libssc-disable-144` | retired / #144 合入 | 7 条目：4 文件 + 3 补丁目录 | **2 个构建脚本**引用 `libssc-disable-response-20261228`；sha256/verification 文本锁 `disable-main` 两补丁哈希；审计报告 1 处引用 |
| `sensors-libssc-message130-141` | retired / — | 2 目录（20 + 9 文件，213 KB） | followup-plan 明确"本地历史备稿……不删"；repo-slim 重复清单引用 `latest.json`；多份报告/回执引用路径 |

## 3. 逐项审定与可执行清理方案

### 3.1 `phosh-immersive-bars-966` —— ✅ 可安全归档移除

- 判定：issue #966 已于上游收口（`guidog` 落点应用层 `set_fullscreen`，见 watch 备注）；本地目录是 comment 预检/回执与 README，**无脚本、无运行依赖**；外部只有历史报告按 id 提及。
- 方案（后续单执行）：`git mv phosh/shell/drafts/phosh-immersive-intent-20261222 archive/...`（或按项目归档策略移出）；保留历史报告与 watch 行状态说明即可，删除后 `retire-check` 的 `registered` 相应下降而 `unregistered` 仍为 0。
- 注意：`upstream-patch-baseline.tsv` 留有 5 条旧存量路径（baseline 是旧存量只减不增表）；移除文件后不会触发未登记红，无需为删除回写 baseline。

### 3.2 `mesa-a830-chipid` —— ⏸ 因 trixie-backports / 发行版落地暂留

- 判定：上游 `2061a5ee` 已在 26.3、Debian sid `26.3.3-1` 已含；但 watch 备注与 2026-12-23 跟进均写 `trixie-backports 待看 / 本地件暂留`，设备在目标套件落地前仍需本地补丁件。无脚本引用；外部为 device 侧 `device/drafts/freedesktop-upstream-20261221/{README.md,mesa/INDEX.md}` 的说明/backport 指针。
- 方案：**暂留** `kernel/display/drafts/mesa-turnip-830-44050001-20261208/`。等设备 `mesa-libgallium` 版本 ≥26.3（或 trixie-backports 吸收）后：先将上述 device 两处指针改指归档/历史说明，再整目录归档移除；移除后复跑 `upstream-retire-check.py --check` 应保持 `unregistered=0`。

### 3.3 `mesa-turnip-lazy-memory-report` —— ⏸ 因 trixie-backports 暂留

- 判定：上游 `!42828`/`78f9b71d` 在 26.3；但 `device/reports/upstream-followup-20261223.md` 明确 "trixie-backports 仍 26.1.6，升级前保留本机 26.1.6 backport"；补丁是 26.1.6 回移且被 `device/drafts/freedesktop-upstream-20261221/mesa/INDEX.md` 引用。无脚本依赖。
- 方案：**暂留** `kernel/general/patches/mesa-turnip-lazy-memory-report-20261218/`，直到 trixie-backports ≥26.3 或设备不再吃 26.1.6；之后把 `mesa/INDEX.md` 指针改为归档记录，再整目录归档；保留 `SENT.md` 作为投递历史。

### 3.4 `kernel-aw88461-v3` —— ⏸ 因历史证据锁哈希须暂留（兼历史回执路径引用）

- 判定：v3 11/11 + v4 增量 1/1 已全部合入上游（retired 理由成立），但两个本地草稿目录是发送链的原始证据：
  - `aw88461-v3-20261221/` 含 `SHA256SUMS`、`SHA256SUMS.series`、`SENT.md`、series 11 枚；
  - `aw88461-v4-delta-20261224/` 含 1 枚增量与本地门日志；
  - `kernel/upstream/versions/send-approvals.tsv` 的 approved 行逐文件列出两目录下 13 个补丁路径并锁批准指纹；
  - `device/reports/artifacts/send-gate/`、`send-preflight/` 多份历史回执引用这些绝对/相对路径与哈希；
  - `kernel/mainline-next/audio/reports/aw88461-v2-sashiko-triage-20261221.md`、`kernel/audio/reports/experiments-review-20261224.md`、`kernel/audio/reports/mute-ctrl-ok-rootcause-20261226.md` 等引用补丁路径/行号。
- 方案：**暂留**两目录（不要单独删 series/SHA256SUMS）。若将来必须回收体积，先冻结历史回执引用策略（保留 `send-approvals.tsv` 与 send-gate 证据不动），把整个目录连 `SHA256SUMS` 迁入归档并记录归档路径/哈希，再更新活跃报告指针；在未确认历史证据可改路径前不删。

### 3.5 `droidloom-issue130` —— ✅ 可安全归档移除（同步 1 处 README 索引）

- 判定：issue #130 已 upstream closed（bot 确认音频链路 OK，静音源于 Android 灭屏静音），收口归档；目录仅 `SENT.md`（3.6 KB），无脚本/运行依赖。外部：`droidloom/README.md` 目录索引列 `drafts/droidloom-func-20261215/`；`droidloom/audio/reports/droidloom-issue130-followup-20261221.md` 链接 SENT.md；若干报告按 id 提及。
- 方案：先改 `droidloom/README.md` 索引（指向归档或删除该条目），归档 `droidloom/audio/drafts/droidloom-func-20261215/`，其余历史报告中的 id 提及可保留；完成后 `retire-check` 仍绿。

### 3.6 `sensors-iio-ci-ssc-server-422` —— ⛔ 有外部引用，需先解耦

- 判定：!422 已被 !423 取代并关闭；但 7 个 local_artifacts 与报告/回执相互引用：
  - `sensors-userspace/reports/iio-442-ci-421-20261229.md` 相对链接 `../patches/iio-ci-ssc-server-20261229/0001-ci-run-installed-ssc-server.patch` 与 `../drafts/iio-ci-ssc-server-20261229/README.md`；
  - `sensors-userspace/reports/iio-rebase-421-422-20261229.md` 链接 `../patches/iio-rebase-421-422-20261229/negative-keep-422-wrapper.patch` 及 `artifacts/iio-rebase-421-422-20261229/...`；
  - `sensors-userspace/reports/artifacts/iio-rebase-421-422-20261229/outbound/422/{preflight,postflight,latest}.json` 把 `drafts/iio-rebase-421-422-20261229/reply-422.md` 记为 draft 路径（历史回执字段）。
- 方案（先解耦后归档）：① 保留 `reports/` 与 `artifacts/` 历史证据；② 对 `reply-422.md` 这类被回执 JSON 锁路径的文件，要么原位保留，要么整体归档并在解耦清单中记录回执不可变；③ 对 `drafts/iio-ci-ssc-server-20261229/`、`patches/iio-ci-ssc-server-20261229/` 及 `negative-keep-422-wrapper.patch`，先把两份报告的相对链接改到归档位置/加归档说明，再归档移动；④ 最后从 watch 行清理 local_artifacts。验收：`git grep` 无断链、无脚本引用，`retire-check` `unregistered=0`。

### 3.7 `sensors-libssc-disable-144` —— ⛔ 有外部脚本引用 + 哈希证据锁须暂留

- 判定：#144 已合入 `8a8be303`，但发行版吸收未证实；本地外部依赖明确：
  - **脚本引用**：`sensors-userspace/scripts/libssc2-deb-20261228/build-deb.sh:172` 与 `build-deb-pathb.sh:206` 直接 `cd "$repo/sensors-userspace/patches/libssc-disable-response-20261228"`（打包/复跑会因目录消失失败）；
  - **哈希锁定**：`sensors-userspace/reports/artifacts/libssc-disable-device-20261228/sha256.txt`、`reports/artifacts/libssc-disable-main-20261228/{sha256.txt,verification.txt}` 记录 `patches/libssc-disable-main-20261228/0001/0002.patch` 的 sha256 与校验结果；
  - **报告引用**：`upstream/reports/kernel-upstream-receipt-audit-20261229.md` 引用 `drafts/libssc-followup-plan-20261229/pr-disable-response-status.md`；多份打包报告引用 `libssc-disable-response-20261228` 路径。
- 方案：**暂留全部 3 个补丁目录**。清理前先解耦：① 若旧打包脚本仍需复跑，复制/冻结 `libssc-disable-response-20261228` 到稳定归档位置并改两脚本路径（或明确废止脚本并在 README 标停用）；② `libssc-disable-main-20261228` 连同两份 sha256/verification 证据整体保留或整包归档并保留哈希清单；③ 更新审计报告链接；④ 确认无脚本引用后再从 watch 行移除并归档；验收：`grep -rn 'libssc-disable-response-20261228' sensors-userspace/scripts` = 0（或指向新路径且脚本自检通过），`sha256sum -c` 历史清单仍可解释。

### 3.8 `sensors-libssc-message130-141` —— ⏸ 因历史证据/索引须暂留

- 判定：#143 已于 2026-12-28 合入、#141 closed；但：
  - `sensors-userspace/drafts/libssc-followup-plan-20261229/README.md` §1 明确列该目录历史备稿"**只作历史/证据索引，不删**"，且 C/D 后续议题与该目录内历史稿分开跟进；
  - `device/reports/artifacts/repo-slim-audit-20261230/candidates-duplicates.tsv` 把 `drafts/libssc-upstream-20261224/latest.json` 与回执列为重复候选（压缩前需保留可追溯哈希）；
  - `sensors-userspace/reports/libssc-message130-evidence-supplement-20261227.md`、`libssc-attr-rate-list-20261227.md` 引用 `patches/libssc-message130-20261227/` 与 artifacts；`upstream/reports/kernel-upstream-receipt-audit-20261229.md` 引用 `SENT.md`；`SENT.md`/receipt 记录投递正文哈希。
  - 无脚本运行依赖。
- 方案：**暂留** `sensors-userspace/drafts/libssc-upstream-20261224/` 与 `sensors-userspace/patches/libssc-message130-20261227/`。若后续清理：先把 followup-plan/审计报告中的"不删"约束撤销并把引用改到归档指针，整组（draft + patch + artifacts）一起归档，保留 `SENT.md`/receipt 哈希文件；不要在未解耦前单独删 patch 或 draft。

## 4. 汇总

| 分类 | 项 | 数量 |
|---|---|---:|
| 可安全归档移除（无脚本/哈希硬依赖） | `phosh-immersive-bars-966`、`droidloom-issue130`（后者先改 README 索引） | 2 |
| trixie-backports / 历史证据锁哈希须暂留 | `mesa-a830-chipid`、`mesa-turnip-lazy-memory-report`、`kernel-aw88461-v3`、`sensors-libssc-message130-141` | 4 |
| 有外部引用需先解耦（其中 disable-144 兼哈希锁定） | `sensors-iio-ci-ssc-server-422`、`sensors-libssc-disable-144` | 2 |

**执行顺序建议**：先做 2 项安全归档（改 1 处 README 指针）→ 解耦 422 报告链接/回执路径与 144 的 build-deb 脚本/哈希证据 → 暂留 4 项待 trixie-backports/索引/证据策略明确后再逐项复跑 `upstream-retire-check.py --check`。每步验收统一为 `registered` 减少、`unregistered=0`、脚本引用 grep 为空、历史报告链接不断。

## 5. 本单未做与限制

- 本单**未删任何文件、未改 `upstream-watch.tsv`/`upstream-patch-baseline.tsv`/报告/脚本**；只新增本审计报告与 UEFI 家务报告。
- 未在线核对 forge 当前状态、未读取任何凭据；归档目标目录/命名待执行单按仓内归档规范确定。
- `archive/` 目录按要求排除在扫描外；若归档单移动后需保持历史报告相对链接，执行时须同步检查链接。
