# C. 重复 close 清 report_id — 独立 issue 草案

**状态：本地草案，未开 issue、未推送、未部署。** 先以独立 issue 确认“重复关闭/失败后重试”的语义，再由维护者决定是否走 PR；不要在 #143 追加，也不要与 B（disable 0x11）合并。旧备忘 [libssc-close-retry-20261228.md](../libssc-close-retry-20261228.md) 保留为历史；若发布只用本文件的一份正文。

## 1. 为什么独立、是否值得

- 原设备基线 `61d3f467` 与在役 Path B（`0.4.4-2.1+0001-0003b`）都能复现：同一对象 `open → close → close`（中间不重开）时，传感器子类保留旧的 `report_id`，第二次 close 再次断开同一 handler，GLib 报 `has no handler with id`；`G_DEBUG=fatal-criticals` 下在第二个 disable 发出前终止。两次 disable 应答都成功时也能复现，**不是**应答检查引入，也**不是** 130 问题。
- 2027-01-02 实时核对当前 main `cbc7175`：`8a8be30` 之后新增的第七个 `pressure` 子类有同样模式，旧六文件补丁已扩展到七个文件并在当前 main 干净应用、主机编译通过；同日 [pressure QEMU mock 18/18](../../reports/libssc-pressure-mock-20270102.md) 复现 base 默认每例 1 条 stale CRITICAL、严格在第二个 disable 前终止（rc=250），clear 默认/严格 12 例全过（pressure 仍未上真机）。
- 已查上游实时全历史（2027-01-02 快照 59 issue + 58 PR + 220 评论）：未见专门处理重复 close；[#129](https://codeberg.org/DylanVanAssche/libssc/pulls/129) 是 GError 传播（已关）、[#33](https://codeberg.org/DylanVanAssche/libssc/pulls/33) 是早期测量线程竞态；唯一命中 [#120](https://codeberg.org/DylanVanAssche/libssc/issues/120) 有相同 GLib 诊断，但那是 ADSP fatal error 后的崩溃恢复现场，不等同于确定性重复 close，正文需说明区别。补丁思路（沿用父类 `g_clear_signal_handler`）只消除重复断开，不自动重试、不改报文、不把失败变成功、不恢复订阅。
- 建议形态：**独立 issue**（是否要幂等 close 是 API 语义问题），附复现与补丁方向询问；确认后再提 PR（当前 main 七文件补丁：[clear-report-id.patch](../../patches/libssc-close-retry-20270102/clear-report-id.patch)；12-29 原设备基线六文件版保留在 `patches/libssc-close-retry-20261228/clear-report-id.patch`；`mock-first-refusal.patch` 仅测试用，不作为上游实现补丁）。

## 2. 草案正文（英文，供本人改写）

**Title:** `sensor: a second close disconnects an already removed report handler`

```markdown
Calling `ssc_sensor_accelerometer_close_sync()` twice on the same object after one successful open logs a `GLib-GObject-CRITICAL` "has no handler with id". With `G_DEBUG=fatal-criticals`, the process stops before the second disable is sent. This was observed on a Lenovo Y700 with 61d3f467 and a downstream 0.4.4 build; current main (cbc7175) still has the same pattern in all seven sensor subclasses (including the newly added pressure subclass, not yet exercised on hardware).

The subclass disconnects its report handler before the disable reply, but leaves the ID set. A repeated close should not disconnect a stale handler. Should it be a no-op or should it send another disable request?

Related: #120 also shows "has no handler with id", but there the trigger was an ADSP crash; this case is a deterministic repeated close without a firmware crash.

Assisted-by: pi coding agent (LLM)
```

## 3. 证据指针与命令

- QEMU 与语义边界：[libssc-disable-device-20261228.md](../../reports/libssc-disable-device-20261228.md) §2。GLib 2.84.4 严格模式 SIGTRAP；清 ID 后 15/15（每配置）无告警并完成第二次关闭、重开再关闭；mock 首次拒绝后原始 report 仍可能送来但公开 measurement 为 0，说明清 ID 不恢复订阅。
- 真机 A/B：[libssc-close-retry-device-20261229.md](../../reports/libssc-close-retry-device-20261229.md)。原设备基线 `61d3f467` 72/72；基线默认 24/24 各 1 条 CRITICAL、严格 12/12 `rc=134`（GLib 2.90.2 SIGABRT）；清 ID 默认 24 + 严格 12 共 36/36 无告警；540 对 Control 全 0（含 192 次 disable）；在役库 sha `2a010d56…e8d0` 未变、服务 PID/NRestarts 不变、前后快照一致。2027-01-02 离线重跑 `verify-reclose.py` 与归档 `cycles.tsv` 一致；补丁扩到七文件后当前 main 主机编译通过，pressure QEMU mock 18/18（[报告](../../reports/libssc-pressure-mock-20270102.md)），但 `pressure` 未上真机。
- 证据校验（需本机 72 份原始日志）：

```bash
ev=sensors-userspace/reports/artifacts/libssc-close-retry-20261229
python3 sensors-userspace/scripts/libssc-close-retry/verify-reclose.py "$ev/device" > /tmp/cycles.tsv
cmp /tmp/cycles.tsv "$ev/device/cycles.tsv"
```

主机重建（只读上游 clone + Path B 工作树 + arm64 sysroot，不触碰设备）：

```bash
tmp=$(mktemp -d)
LIBSSC_SRC=/tmp/libssc-fork PATHB_WORK=/tmp/libssc-pathb-20261228/work \
  bash sensors-userspace/scripts/libssc-close-retry/prepare.sh "$tmp/ready"
```

上机需另行授权，走 `device-lock.sh` 一行，不覆盖旧证据目录（命令见报告 §5）。

## 4. 依赖、未验证与边界

- 依赖：可独立基于当前 main `cbc7175`（原设备基线 `61d3f467`）；与 #143、B 无代码依赖（都碰 close 路径，禁止叠在同一 PR）。`g_clear_signal_handler` 自 GLib 2.62 提供且父类已在用，但未验证项目标注的更低版本。
- 未验证：真实固件非零 disable 拒绝未制造（192 次 disable 全 0，无真实拒绝）；真实拒绝后固件是否停流、原订阅是否可用只有 QEMU mock；gyro 无 mock、仅编译，未上机；2027-01-02 新增的 pressure 子类已有 QEMU mock 18/18（base/clear 默认+严格），但未上真机；proximity 的 enable 自旋风险不在本轮设备矩阵；严格模式终止信号随 GLib 版本不同（2.84.4 SIGTRAP/133，2.90.2 SIGABRT/134）。
- 维护者确认边界（本人核对后再发）：
  1. 重复 close 是否应被允许/幂等，还是只清 ID 仍发第二次 disable；
  2. 是否接受七个子类（含 pressure）改用 `gulong` + `g_clear_signal_handler` 的实现方式；
  3. 回归测试放在现有 probe-sync 类测试还是新增（草案里的重复 close 是建议，未声称改跑过上游测试，实测用独立探针）；
  4. 是否要一并讨论失败后重试语义（若要，也不与 disable 0x11 应答检查合并）；
  5. 保留 AI 披露；提交署名由本人决定，未代签。
