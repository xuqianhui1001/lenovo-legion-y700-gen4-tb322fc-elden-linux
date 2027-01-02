# D. 同步等待忙等（ppoll）— 独立 issue 草案

**状态：本地草案，未开 issue、未推送、未部署。** 独立于 #143 / message 130，也独立于 B、C；不得把设备三补丁整包的 ppoll 数字声称为单行改动归因，**不写任何功耗/电量结论**（证据只是等待期间的调用/线程 CPU 计数与工具计数）。

## 1. 为什么独立、是否值得

- 原实验基线 `61d3f467` 的 `ssc_common_wait_sync_context()`（`src/libssc-common.c:52`）用 `g_main_context_iteration(default, FALSE)` 轮询等待；正常延迟 250 ms 的异步完成也会持续忙等。当时主线共 **20 个调用点**（client 与各 sensor 包装，含声明/定义 22 处匹配），属共用机制问题。2027-01-02 当前 main `cbc7175` 未改该函数，新增 pressure 子类后为 **23 个调用点 / 25 处匹配**（client 2 + 7 个子类各 3 + 声明 + 定义）。
- 单变量主机 ABBA 已隔离：只把 `FALSE` 改 `TRUE`，等待仍约 250 ms 且 4/4 返回成功；原基线线程 CPU 均值 **249,993.5 µs → 43 µs**、GLib poll 调用均值 **836,549 → 1**；2027-01-02 在 `cbc7175` 复跑 4/4 `reply=ok`，A 线程 CPU 249,998/250,001 µs、GLib poll 824,481/829,938（全 timeout=0），B 线程 CPU 31/77 µs、poll 1/1。
- 设备侧临时客户端 `strace -f -c -e trace=ppoll`：在役发行版两次 94,028 / 93,024，路径 B 两次 157 / 155，**均值 93,526 → 156 次 / 3 s**；但路径 B 是三补丁整包，只说明整包现象，不能把 99.833% 当作单行补丁贡献；4 次都由进程外 3 s 上限结束（rc=124、输出 0 行），**proximity 能否返回样本仍未证实**，也不是在役服务 CPU 利用率数据。
- 建议形态：**独立 issue**（标题见下），关联 [#130](https://codeberg.org/DylanVanAssche/libssc/issues/130) / [#133](https://codeberg.org/DylanVanAssche/libssc/pulls/133)；是否直接提一行补丁 PR 由维护者定。不声称 #130 复发；#133 只给服务发现加超时，未改共用等待函数；不把此改动当作 proximity 无应答修复。

## 2. 草案正文（英文，供本人改写）

**Title:** `Synchronous APIs busy-spin while waiting for asynchronous completion`

```markdown
`ssc_common_wait_sync_context()` loops on `g_main_context_iteration(g_main_context_default(), FALSE)`, so a normal delayed completion busy-polls for the whole wait. There are 23 call sites in the client and sensor wrappers on current main (cbc7175).

On 61d3f467 (and again on current main cbc7175), schedule a GTask to complete after 250 ms on the default context and wait for it using this helper. The call returns successfully, but the waiting thread uses about 250 ms of CPU time. It should sleep while there is no work to dispatch.

Unlike a missing reply, this happens even when the operation completes normally. Related to #130 and #133, but separate from the firmware error handling in #143.

Assisted-by: pi coding agent (LLM)
```

## 3. 证据指针与命令

- 边界探针与原生回归测试备料：[libssc-sync-wait-boundary-20270102.md](../../reports/libssc-sync-wait-boundary-20270102.md)。当前 main `cbc7175` 主机（GLib 2.88.0）五种等待场景下 B 均低 CPU/无零超时轮询，A 每次等待数十万次零超时轮询：延迟完成、另一线程完成、立即就绪、嵌套主循环（期间 50 ms 外源仍触发）、默认主上下文被另一线程占用 150 ms（GLib 先等上下文可用再阻塞轮询）。原生回归测试补丁 [tests-common-wait.patch](../../patches/libssc-sync-wait-20270102/tests-common-wait.patch)（容器 GLib 2.90.3）：B 4/4 PASS，A 首断言失败（501,437 次零超时 poll，rc=134）；仍为本地备料，未附到远端 MR。
- 单变量主机实验：[libssc-sync-wait-single-variable-20261228.md](../../reports/libssc-sync-wait-single-variable-20261228.md)。原始上游 `61d3f4676e2bc88f2b1465bba8c411abd96d6764`；2027-01-02 在当前 main `cbc717593c6f7b8c3c1c8cf7530803e750ed3e65` 复跑（[refresh 报告](../../reports/libssc-followup-refresh-20270102.md)、[日志](../../reports/artifacts/libssc-followup-refresh-20270102/sync-wait-ab-cbc7175.out)），脚本支持 `LIBSSC_PIN` 覆盖基线。A=原版 `FALSE`，B=仅 [0003-common-block-in-main-context-while-waiting.patch](../../../kernel/sensors/patches/libssc-20261221/0003-common-block-in-main-context-while-waiting.patch)（`TRUE`），x86_64、GIO 2.88.0、ABBA、250 ms 定时器完成 GTask；探针包装默认 `GPollFunc` 透传计数（不是 strace）。
- 设备整包对照：[libssc2-ppoll-ab-20261228.md](../../reports/libssc2-ppoll-ab-20261228.md)。在役 `0.4.4-2.1+0001-0003b`（sha `2a010d56…`）vs 备份库 `libssc.so.2.orig`（sha `c45bc140…`）；仅临时客户端树，未改已安装库、未向 `iio-sensor-proxy` 发 ClaimProximity；服务 PID/重启数不变、5 个常驻 ssccli 不变、临时件清除。
- 调用点清单：[call-sites.txt](../../reports/artifacts/libssc-sync-wait-single-variable-20261228/call-sites.txt)；补丁与探针哈希：[source-checks.txt](../../reports/artifacts/libssc-sync-wait-single-variable-20261228/source-checks.txt)；原始输出：[sync-wait-main-original.txt](../../reports/artifacts/libssc-sync-wait-single-variable-20261228/sync-wait-main-original.txt)、[sync-wait-ab-rerun.txt](../../reports/artifacts/libssc-sync-wait-single-variable-20261228/sync-wait-ab-rerun.txt)、[ppoll.txt](../../reports/artifacts/libssc2-ppoll-ab-20261228/ppoll.txt)。

复跑（仓根执行；第二参数需含 libqmi-glib/libqrtr-glib/libmbim-glib 头文件，宿主需 gio-2.0 开发包）：

```bash
bash sensors-userspace/scripts/libssc2-deb-20261228/sync-wait-ab.sh \
  /path/to/libssc-checkout \
  /path/to/unpacked-dev-headers/usr/include
```

设备 ppoll 对照需另行授权、独占设备窗口，脚本为 `sensors-userspace/scripts/libssc2-deb-20261228/ppoll-ab.sh`（在 `/tmp/ssc-ppoll.*` 下、先校验备份库与在役库 sha），不建议直接重跑；静态核对可读 `reports/artifacts/libssc2-ppoll-ab-20261228/ppoll.txt` 与 `run1/window.log`。

## 4. 依赖、未验证与边界

- 依赖：无（原基线 `61d3f467`；2027-01-02 在当前 main `cbc7175` 上补丁应用检查与 ABBA 复跑通过）；候选补丁在仓内 [0003](../../../kernel/sensors/patches/libssc-20261221/0003-common-block-in-main-context-while-waiting.patch)，属本地备料；是否提 PR 前需按本人环境重测。
- 已验证（主机）：当前 main `cbc7175` 上延迟完成、跨线程完成、立即就绪、嵌套主循环（外源在等待期间仍被派发）、默认 `GMainContext` 被另一线程占用 150 ms 后释放，B 均保持原语义且无忙等（GLib 2.88.0 边界探针；GLib 2.90.3 容器原生测试 4/4，见边界报告）；未上真机。
- 未验证：更低 GLib 版本行为；没有增加超时，固件请求永不完成时仍可能无限等待；设备 93,526→156/3s 来自三补丁整包，不能归因单行；proximity 返回样本未证实；**不形成任何功耗结论**，也不声称在役服务 CPU 占用改善。
- 维护者确认边界（本人核对后再发）：
  1. 共用等待函数在默认主上下文阻塞式迭代是否可接受，是否担心嵌套/跨线程调用者；
  2. 先 issue 还是直接一行 PR + 测试（本地已备原生回归测试补丁 `tests-common-wait.patch`，是否随 PR 附带由本人/维护者定）；
  3. 关联 #130/#133 的措辞是否合适，是否不提 #133 关联；
  4. 设备整包数字是否保留在 issue（避免被读成单补丁效果/功耗结论），或只留主机单变量实验；
  5. 保留 AI 披露；署名与本人重测声明由本人决定，不代签。
