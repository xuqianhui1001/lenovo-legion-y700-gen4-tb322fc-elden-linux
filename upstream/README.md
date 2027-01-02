# 上游跟踪

[跟踪清单](versions/upstream-watch.tsv) · [历史补丁基线](versions/upstream-patch-baseline.tsv) · [上游反馈](etiquette/SKILL.md) · [内核投稿](../kernel/upstream/README.md)

## 进度与下一步

**2027-01-03 · 补登 libssc D 当前-main 测试补丁。** `sensors-userspace/patches/libssc-sync-wait-20270102/tests-common-wait.patch`（sha256 `28382be2b98a80a0e865a47667caf38d0ca72d6c3296dc249e44594f992c8643`）与[边界/原生回归报告](../sensors-userspace/reports/libssc-sync-wait-boundary-20270102.md)登记进清单 `sensors-libssc-sync-wait` 行；`--validate` rows=50 OK，退役检查 `registered=202 unregistered=0 retirable=8`（rc=0），自检 10/10。备稿仍未署名/未投递/未上机。

**2027-01-03 · 归并 1/1 回信隔离树证据。** 核完 `mail/replies-20270101` 相对主线的 7 个提交并合入：保留三封定稿（pstore v2 / DWC3 v19 暂缓合入、AW99706 v2 评审）与 `SEND.conf`、预检/复核快照及[隔离树决定记录](../kernel/upstream/reports/replies-decision-20270101.md)，主线既有 README 结构与重复的 linux-fbdev 订阅行不回流；定稿与实发副本 sha256 一致（AW99706 亦与公开稿一致）。生产实发账与三封不重发结论不变，批准台账所引展示版 `81500ffa8f`/记录 `5bce6ac18c` 保持可达；隔离 worktree 与分支已删。[kernel/upstream 进度](../kernel/upstream/README.md)已更新，layout 回归 9/9 OK。

**2027-01-03 · 只读邮件线程回查。** `mailctl` 近 7 天查 Krzysztof 回信，确认 MDSS v9 1/3 于 2027-01-02T08:51:32Z 收到 `Reviewed-by`（仅 1/3，同 MID 两副本）；同日 DWC3 v19 回信已另入账。本轮无新需回帖或重发项，已登记到 [m8-mdss v9 报告](../kernel/display/reports/m8-mdss-v9-krzk-reviewed-by-20270102.md) 与系列 SENT/README。查信可用 `python3 kernel/upstream/scripts/mailctl.py query --from krzk@kernel.org --days 7 --json`；非零退出不判无信。

**2027-01-03 · 补登当前-main libssc close-retry 补丁。** `sensors-userspace/patches/libssc-close-retry-20270102/`（七文件含 pressure，sha256 `785a153e4e0f857e3995a5af1aa5fea8d47fe6ff1c126aed4eb44aff1763dfa3`）与[刷新复核报告](../sensors-userspace/reports/libssc-followup-refresh-20270102.md)登记进清单 `sensors-libssc-close-retry` 行；`--validate` rows=50 OK，退役检查 `registered=201 unregistered=0 retirable=8`（rc=0），恢复未登记 0。

**2027-01-03 · 只读现查（31 checked / 6 actionable / 0 error / 19 skipped）。** 5 项与 12-27 已处理结论一致（phosh-app-grid ×2、gmobile !131、gtk-gtk4-shell API、phosh !2005，证据指纹未变，任务已 done），本轮无新动作。唯一新事件是 Droidloom [#206](../droidloom/camera/drafts/droidloom-74-optional-rate-20261228/SENT.md)：上游已于 2027-01-01 关闭并由 `0.1.0-76` 自写实现修复（未采用我方补丁），清单行 `droidloom-webcam-libcamera` 由 `upstream-pending` 改 `temporary`；在役 74 仍用本地 0001/0002，升 76 与 76 原生相机上机待裁（[跟读](../droidloom/reports/droidloom-upstream-follow-20270102.md)、[现查记录](reports/upstream-watch-20270103.md)）。

**2027-01-02 · [清单](versions/upstream-watch.tsv) 50 行。** 25 项等上游、7 项观察、6 项设备专用、4 项临时、8 项标记退役。按最近回执读；例如 Phoc !838 已有[更新的正式 MR 回读](../phosh/phoc/phoc-838/reports/issue438-reply-and-mr838-ready-20270102.md)，后续同步清单时不要再按 Draft 处置。

**8 项退役审定后已归档 3 项（2027-01-03）。** Phosh 沉浸栏 #966、Droidloom 音频 #130、iio !422 的投递件移入各自 `archive/` 并附 `MANIFEST.tsv` 哈希；清单 `local_artifacts`/证据指针、Droidloom 与 sensors-userspace 索引及报告链接已同步，!422 的历史回执 JSON `draft` 字段按原样保留并在[归档说明](../sensors-userspace/archive/2027-01-03-iio-422/README.md)记录映射；另补登 device 隔离守卫补丁 `device/patches/who-linux-only/0002-device-ctl-quarantine-guard.patch`。`--validate` 与[退役检查](reports/retire-8-audit-20270102.md)口径保持未登记 0。其余 5 项暂留：libssc #144 先解开打包脚本和校验表依赖；Mesa 两件等目标发行包，AW88461 v3 和 libssc #141 保留历史证据。每批核对未登记数为 0、链接与历史摘要仍可复查。

## 离线检查

在仓根检查清单及 Git 已跟踪的下游补丁：

```sh
python3 upstream/scripts/upstream-watch.py --validate
python3 upstream/scripts/upstream-retire-check.py --check
```

[扫描器](scripts/upstream-watch.py)的 `--check` 会联网，退出 10 表示有上游变动，6 表示无有效样本。加 `--emit-tasks` 会建卡，`--dry-run` 只预览。无图形会话时 keyring 可能阻塞。

[周扫](scripts/upstream-watch-run.sh)还会做[退役检查](scripts/upstream-retire-check.py)并发送通知；`--dry-run` 不建卡、不发通知，结果在 `device/out/upstream-watch/`。退役检查退出 10 表示新增未登记件，`retirable` 只是提示。
