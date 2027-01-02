# 三封内核原线程回信 · 2027-01-01 UTC

> 归并说明（2027-01-03）：本文是 `mail/replies-20270101` 隔离树的投前与回填记录，已随 7 个提交并入主干保留作历史证据；生产投递与当前结论以[主仓回信决定](mail-reply-gate-decision-20270101.md)和[实发账](../versions/send-log.tsv)为准。

**3/3 封均已投递，列表原文回读 12/12。主仓代发 2 封，本人另投 1 封，不重发。** 以[主仓核账](https://github.com/xuqianhui1001/lenovo-legion-y700-gen4-tb322fc-elden-linux/blob/64c484ab2852b6713766e4f8713e45161b171906/kernel/upstream/reports/mail-reply-gate-decision-20270101.md#实际投递)和[生产实发账](https://github.com/xuqianhui1001/lenovo-legion-y700-gen4-tb322fc-elden-linux/blob/64c484ab2852b6713766e4f8713e45161b171906/kernel/upstream/versions/send-log.tsv#L105-L107)为准，隔离树的账不是生产账。

- 09:35:20 UTC [pstore v2](https://lore.kernel.org/linux-fsdevel/179879612053.2089272.13075932643942864559@mail.ustc.edu.cn/)、09:35:21 [USB v19](https://lore.kernel.org/linux-usb/179879612125.2089501.12681367444182852555@mail.ustc.edu.cn/) 分别在我方原 cover 下请求暂缓合入。两封沿用原展示指纹，经主仓严格回执、登记、排期和预演后各投一次。已核 Sent Items、lore 全线程和 Patchwork 评论。
- 10:11:11 UTC（Date）本人[回复 AW99706 v2 3/6](https://lore.kernel.org/dri-devel/20270101101134.2728054-1-xiaqinghuan@mail.ustc.edu.cn/)。Sent Items、5/5 份列表原文与[本人投递稿](../../mainline-next/display-input/drafts/reply-aw99706-v2-id-20270101/reply.txt)一致，原线程 24 → 25。[归档核对](https://github.com/xuqianhui1001/lenovo-legion-y700-gen4-tb322fc-elden-linux/blob/64c484ab2852b6713766e4f8713e45161b171906/kernel/mainline-next/display-input/drafts/reply-aw99706-v2-id-20270101/SENT.md)：两个 Patchwork 项目收录同一 MID，主仓只补一条 manual-reply。07:58 的指纹仅对应原展示版，未挪作新稿批准。

## 10:04 UTC · AW99706 仅交本人

[3/6 原信](https://lore.kernel.org/all/20261205005118.884885-4-lukapanio@gmail.com/)调整 HWEN 与读 ID 的先后及失败清理。回复先说明旧驱动也会把读失败当作未知 ID，不把它归咎于作者。再借移动检查和新增清理出口的机会询问能否单独处理负返回值。无补丁、无评审背书；主机测试不等同真机问题。按[本人报送规则](https://github.com/torvalds/linux/blob/8e6c3adc3a617e5bc13163945af4cbece30ee0f3/Documentation/process/coding-assistants.rst#L75)只交材料，不申请代理投递。

- 10:01 UTC 全线程 24 个 MID 无新增，Patchwork 15067642 为 new、该件评论 0；dri-devel 和 linux-fbdev 按芯片名查 12-01 起未见后继。三箱和当日 Sent Items 无同题件，投递三账无此件。复取原 diff 后[四版主机桩](../../mainline-next/display-input/reports/aw99706-probe-decision-20261231.md) 24/24：v2 注入 -EIO 和读到 0x00 时同为 -ENODEV。
- 主仓核验：To 1、Cc 17 与原收件集合相同，5 个列表检查通过，频率最高 2/3；草稿及两道风格检查通过。严格回执 19 PASS，唯一拒绝 U15（`reporter-only`），未进代发队列。仅预演本人邮件客户端，18 个信封地址、主题、父 MID 和 References 相符。10:04 时仅有预演，预演 MID 不是发件 MID。
- 本版整信 SHA-256 `c80ea310d6efe2098cdf39a8674a09682cdd5b5b3028bf6f32fc487ae1ebd36e`，[配置](../../mainline-next/display-input/drafts/reply-aw99706-v2-id-20270101/SEND.conf)未变。投后按真实 MID 核账，见页首。

## 07:58 UTC 原确认

仅限下表三封原线程回信，不重投系列、不回机器人。2027-01-01 07:58 UTC 收到本人确认后，复算了本地提交 `81500ffa8f` 中三份 reply.txt 与 SEND.conf 的[内容指纹](artifacts/replies-20270101/checks.json)，与展示给用户的版本一致。

| 当前草稿（原展示版见本地提交 81500ffa8f） | 原线程 / Patchwork | To + Cc | 核实的依据 |
|---|---|---:|---|
| [pstore/ram v2](../../reliability-next/pstore/drafts/reply-pstore-v2-hold-20270101/reply.txt) | [cover](https://lore.kernel.org/all/20261230010704.522760-1-xiaqinghuan@mail.ustc.edu.cn/) · [2/2](https://patchwork.kernel.org/project/linux-fsdevel/patch/20261230010704.522760-3-xiaqinghuan@mail.ustc.edu.cn/) | 3 + 6 | [arm64 QEMU](artifacts/replies-20270101/arm64-qemu.txt) 第 11、13、42、113 行：2 MiB 区起点 0x4ff00000，initrd 从中点开始，整区预留失败。未声称 v2 实测已写坏 RAM。 |
| [USB HS mux v19](../../dwc3/usb/drafts/reply-dwc3-v19-hold-20270101/reply.txt) | [cover](https://lore.kernel.org/all/20261229032908.1239380-1-xiaqinghuan@mail.ustc.edu.cn/) · [3/3](https://patchwork.kernel.org/project/linux-usb/patch/20261229032908.1239380-4-xiaqinghuan@mail.ustc.edu.cn/) | 1 + 10 | [v19 第 3 枚](../../dwc3/usb/drafts/dwc3-v19-20261229/v19-0003-usb-roles-add-USB-High-Speed-connector-multiplex.patch#L195) 新文件第 126 行先切线，140 行才判断是否通知；[H2](../../usb/reports/dwc3-v19-sashiko-20261229.md#L15) 不推定旧会话已经结束。 |
| [AW99706 v2](../../mainline-next/display-input/drafts/reply-aw99706-v2-id-20270101/reply.txt) | [Luka 3/6](https://lore.kernel.org/all/20261205005118.884885-4-lukapanio@gmail.com/) · [3/6](https://patchwork.kernel.org/project/dri-devel/patch/20261205005118.884885-4-lukapanio@gmail.com/) | 1 + 17 | [主机桩](../../mainline-next/display-input/scripts/aw99706-probe.c#L92)及[24 项对照](../../mainline-next/display-input/reports/aw99706-probe-decision-20261231.md#L27)：读出 0 和读失败 -EIO 均返回 -ENODEV；沿用 err_power_off。不是实机故障报告。 |

## 查重和收件面

07:39–07:49 UTC：IMAP 三箱只读检索，另核 Sent Items 近 4 天 16 封。lore 以各 MID 的 t.mbox.gz 读全线程，按 Message-ID 去重后 5 / 7 / 24 封，均无我方同题回复。前两串除投稿外只有 Sashiko；AW99706 3/6 的机器人意见是 HWEN 脉冲，6/6 是启动延时等，不是保留负 errno。

查重范围：kernel-mail 的 issue 讨论对应上述原线程，MR 对应 Patchwork 补丁；按项目检索标题，state=all（不筛状态）、不限时间，不是对全网源码的排他性声明。三组同义词及命中数：

- linux-fsdevel 201：`pstore/ram: skip zones`、`zones overlapping the initrd`、`initrd_phys_range` → 1/1/1，系列 1256577，15134795 new。
- linux-usb 363：`USB High Speed connector multiplexer`、`USB HS connector mux`、`sharing one HS data bus` → 2/2/6，含旧版；系列 1255815，15132012 new。
- dri-devel 21：`aw99706: Enable the chip`、`aw99706: preserve`、`aw99706: propagate` → 1/0/0，系列 1235897，15067642 new。

前两封按原 To/Cc，第三封把原 Cc 的作者移到 To，原 To 移入 Cc。收件集合与原信逐一相等。linux-fbdev 在 [vger 列表](https://subspace.kernel.org/vger.kernel.org.html#linux-fbdev) 无 [s/m 限制](https://subspace.kernel.org/vger.kernel.org.html#flags)，且内核 8e6c3adc3a61 的 get_maintainer.pl 对 aw99706.c 输出 open list:FRAMEBUFFER LAYER。[列表表项](../versions/mail-subscriptions.tsv#L24)记 not-needed，不当作本人订阅证明或归档命中；未另发订阅信。

[最近投递](artifacts/replies-20270101/flood.json)按[实发账](../versions/send-log.tsv)折算系列和回复，历史合入按[两次可核实的维护者接收](../../../upstream/versions/upstream-watch.tsv)取下界。按草稿顺序在内存中累加，LKML 当日 0 → 1 → 2 → 3，无第四封余量；这不是生产记账。

## 首轮投前核验（实发前）

三封各自通过 [mail-draft-check](../scripts/mail-draft-check.py)、[msg-style-check --reply](../scripts/msg-style-check.py)、[mail-style-audit --thread](../scripts/mail-style-audit.py)、[列表检查](../scripts/mail-sub-check.py)、[频率检查](../scripts/send/rate.py)和发送器离线预演。原信引文、Subject、In-Reply-To、References 和 To/Cc 逐封比对；发送器解析 9 / 11 / 18，黑名单命中 0。未运行排期发送器，未登录 SMTP。

[统一检查](../cpg/cpg/upstream_gate.py#L807)于 07:49:37 UTC 对三封各得 **18 PASS / 1 FAIL / 1 WARN / 0 SKIP**。[检查摘要](artifacts/replies-20270101/checks.json)只作本次取证，不作放行回执。首轮整信输入 U21 将 In-Reply-To 的日期误识为裸 SHA；按[回信正文先例](../../aw88461/audio/drafts/aw88461-v3-20261221/logs/reply-krzk-20261222.body.txt)，正文从首个空行后逐字节提取，完整信头另由邮件解析器核对。补充可核实的地址、行号、ID 值及工具披露后，U8、U9、U21 通过。

- U10：07:49 的旧实现对所有 kernel-mail 类型要求 Signed-off-by，包含纯答复。这是本仓检查条件，不代表 LKML 要求普通回信签署 DCO。[内核规则](https://github.com/torvalds/linux/blob/8e6c3adc3a617e5bc13163945af4cbece30ee0f3/Documentation/process/coding-assistants.rst#L34)禁止助手添加签署，旧信签署不可挪用。
- U15：07:49 检查时未提供人工核对人。随后本人在看到三个完整草稿链接后明确表示可以投递，也表达了授权以本人身份签署的意愿，并要求转达给下一位 Agent。此事实不等于已添加 DCO、已逐行审阅或已写入[审批台账](../versions/send-approvals.tsv)。未代签、未改稿、未[排期](../versions/send-schedule.tsv)。

## 08:55 UTC 整信复查

主仓 [1a3f05ca01 的门禁决定](https://github.com/xuqianhui1001/lenovo-legion-y700-gen4-tb322fc-elden-linux/blob/1a3f05ca01/kernel/upstream/reports/mail-reply-gate-decision-20270101.md)区分了讨论与补丁。逐件比较展示版提交和当前文件，三份 reply.txt、三份 SEND.conf 逐字节相同。按[原确认与整信复验记录](artifacts/replies-20270101/review-20270101.json)绑定整信、配置、原信和同版确认来源。三组收件集合与原信相同，订阅检查 3/3、4/4、5/5，通过草稿和两道风格检查，回复频率只做内存模拟。

08:07 旧整信各 17 PASS、2 WARN、2 FAIL；08:55 新整信各 19 PASS、1 WARN、0 FAIL、0 SKIP。U10 无需 DCO，U21 不再误判 MID；仅 U15 无人工核对记录，严格模式 rc=1。上述 JSON 是复验摘要，不能用作批准或投递回执。原同意不要求再次表态，未把其写成人工核对、签署或生产批准。三账无本批、无排期、未发信，没有可核的发件 MID。

投前须重新核对收件、线程进展、Sent Items、时窗及三账，不能把 07:39–07:49 的网络取证当最新状态。用主仓工具和生产账，不从这棵隔离树执行投递。

## 09:18 UTC 同版确认一次

[主仓 215caf04dd](https://github.com/xuqianhui1001/lenovo-legion-y700-gen4-tb322fc-elden-linux/blob/215caf04ddf4bb25a23e25a57f7492e1d912dad8/kernel/upstream/reports/mail-reply-gate-decision-20270101.md#普通回信一次确认)取代 08:55 的独立审阅人要求。三封原展示指纹和本人投递同意仍有效；普通讨论无须重复表态或另填审阅人。由备稿方按任务来源分流，补最新机检并按原展示指纹和同意来源登记；不把同意写成人工逐字审阅或签署。

三份整信、配置与原信摘要均匹配。分别作两种离线分支对照：普通讨论各 20 PASS，临时确认单逐行含整信，临时账仅 pending；须本人报送各被 U15 拒绝。未对具体信件作生产放行，未改三账或排期。不能仅凭 Re: 标题判普通讨论，尤其对新发现应先核来源；不以助手外发代替[内核 AI 发现报送流程](https://github.com/torvalds/linux/blob/8e6c3adc3a617e5bc13163945af4cbece30ee0f3/Documentation/process/coding-assistants.rst#L75)。
