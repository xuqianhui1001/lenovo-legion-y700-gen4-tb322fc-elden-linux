# M8 mdss v9 —— 发送记录（2026-12-26T03:20:19Z UTC）

- 系列：`m8-mdss-v9-20261218`（4 枚 = cover + 1/3..3/3）
- 入口：`send-gate.sh request/approve/send --yes`
- 批准：`by=xuqianhui`，指纹 `5ffd406319de92b4b8a0e633c8b3a48bf9c308c5d6826591006ec77d164b8447`
- receipt：`device/reports/artifacts/send-gate/m8-mdss-v9-20261218-20261226T031921Z.txt`（PREFLIGHT_OK，10 键 clear）
- 发送日志：`device/reports/artifacts/send-gate/logs/m8-mdss-v9-20261218-sent-20261226T032022Z.txt`
- 结果：4/4 `Result: 250`（SMTP 实发），台账行 `2026-12-26T03:20:19Z m8-mdss-v9-20261218`
- Message-ID：
  - `<20261226032022.2058653-1-xiaqinghuan@mail.ustc.edu.cn>`（0/3 cover）
  - `<20261226032022.2058653-2-xiaqinghuan@mail.ustc.edu.cn>`（1/3）
  - `<20261226032022.2058653-3-xiaqinghuan@mail.ustc.edu.cn>`（2/3）
  - `<20261226032022.2058653-4-xiaqinghuan@mail.ustc.edu.cn>`（3/3）
- lore 回读：发送后即查 4/4 `t.mbox.gz` = 404（尚未归档入 lore，待复核查档；SMTP 已 250）
- 备注：主题分仓后 0001/0003 实体在 `kernel/m8-mdss/dts/drafts/m8-mdss-v9-20261218/`，本目录以相对软链接接入同一投递入口（内容 sha256 与原件一致）。

## 上游反馈（2027-01-02）

- 1/3（`In-Reply-To` 上述 1/3 MID）：Krzysztof Kozlowski 于 2027-01-02T08:51:32Z 回复 `Reviewed-by: Krzysztof Kozlowski <krzysztof.kozlowski@oss.qualcomm.com>`，MID `<20270102-fanatic-faithful-nuthatch-2f74b1@quoll>`；USTC 收件箱两封同 MID 副本（直接收件 + freedreno 列表）。仅 1/3，cover/2/3/3/3 未见新回信；无需回帖或重发，见[报告](../../../../display/reports/m8-mdss-v9-krzk-reviewed-by-20270102.md)。
