# libssc D（同步等待忙等）：跨线程/嵌套/上下文占用边界与原生回归测试备料（2027-01-02）

**结论：在当前 main `cbc7175`（宿主机 GIO 2.88.0）上，单行补丁 `may_block=TRUE` 在五种等待场景中均保持原语义且不忙等：正常延迟定时器、另一线程完成 GTask、立即就绪、外层主循环内的嵌套等待、默认主上下文被另一线程占用 150 ms。** 另外备好并验证了原生主机回归测试补丁（容器内 GLib 2.90.3）：补丁臂 4/4 PASS，基线臂在第一个断言处失败。本轮仍只做主机离线验证，未接触真机、未联网、未发信、未改署名；D 备稿仍待本人改写、门禁与二次确认。

## 1. 边界探针（宿主机，GIO 2.88.0）

- 复跑入口：[run-boundary.sh](../scripts/libssc-sync-wait-boundary-20270102/run-boundary.sh)（sha256 `a51bcbfa…cb24`）与 [probe.c](../scripts/libssc-sync-wait-boundary-20270102/probe.c)（sha256 `73bbc32d…da938`）；只从本地 clone 的 `cbc7175` 抽出 `src/libssc-common{.c,-private.h}`，A=原版 `FALSE`，B=仅 [0003 补丁](../../kernel/sensors/patches/libssc-20261221/0003-common-block-in-main-context-while-waiting.patch)（sha256 `00655cbc…42828c`）。
- 探针透传 `GPollFunc` 并计数 `timeout=0` 轮询；`thread_cpu_us` 为等待线程 `CLOCK_THREAD_CPUTIME_ID`；所有场景等待都按真实 libssc 同步辅助函数执行，无设备/QRTR/mock 服务参与。
- 原始输出：[run1.out](artifacts/libssc-sync-wait-boundary-20270102/run1.out)。

| 场景 | arm | wall_us | 等待线程 CPU (µs) | GLib poll / timeout=0 | 语义断言 |
|---|---|---:|---:|---|---|
| `delayed`：默认上下文 250 ms 定时器完成 | A | 250,041 | 194,687 | 398,710 / 398,710 | `reply=ok` |
| | B | 250,288 | 37 | 1 / 0 | `reply=ok` |
| `thread`：工作线程 250 ms 后 `g_task_return_boolean` | A | 251,244 | 231,308 | 554,862 / 554,862 | `reply=ok` |
| | B | 251,355 | 46 | 1 / 0 | `reply=ok` |
| `early`：`g_idle_add` 已完成 | A | 14 | 15 | 1 / 1 | `reply=ok` |
| | B | 15 | 16 | 1 / 1 | `reply=ok` |
| `nested`：外层 GMainLoop 回调内等待，同时 50 ms 外源应触发 | A | 250,020 | 152,514 | 303,094 / 303,094 | `reply=ok nested_event=yes` |
| | B | 250,326 | 71 | 2 / 0 | `reply=ok nested_event=yes` |
| `occupied`：另一线程持有默认主上下文 150 ms，250 ms 定时器完成 | A | 250,033 | 224,392 | 175,749 / 175,749 | `reply=ok` |
| | B | 251,094 | 62 | 2 / 0 | `reply=ok` |

说明：

- CPU 数值受宿主机调度影响（同轮 A 在 150–250 ms 间波动），但 A/B 的轮询次数与数量级差异稳定：A 每次等待产生数十万次 `timeout=0` 轮询，B 为 0–1 次。
- `thread` 证明跨线程完成会唤醒阻塞式迭代；`nested` 证明等待期间同一主上下文的其它源仍会被派发（50 ms 标记在 150 ms/250 ms 完成前触发），并且不吞掉外层循环事件；`occupied` 显示 GLib 的阻塞式 `g_main_context_iteration(TRUE)` 会在上下文被其它线程占用时等待上下文可用（期间不轮询），释放后继续等到 250 ms 定时器，而非空转。
- `early` 两臂相同，说明补丁不改变已就绪任务的快路径。

## 2. 原生回归测试补丁备料

- 备料补丁：[tests-common-wait.patch](../patches/libssc-sync-wait-20270102/tests-common-wait.patch)（sha256 `28382be2…f992c8643`，基于 `cbc7175`，`git apply --check --whitespace=error` 通过）。新增 `tests/common-wait.c`（GTest，四个用例：延迟完成、跨线程完成、立即完成、嵌套主循环）并在 `tests/meson.build` 注册独立的 no-service 可执行文件：直接编译 `src/libssc-common.c`（该符号未从 `libssc.so` 导出），可执行文件名带 `no-service` 以让上游 mock `exe_wrapper` 不启动 SSC server；不依赖 QRTR/设备。
- 验证（podman 离线容器 `localhost/iio-review-nryjrks1:forky`，glib/gio 2.90.3、qmi-glib 1.38.0，`--network=none`，`meson setup -Dwerror=true` + `ninja` 两臂均成功）：
  - B（`cbc7175` + 测试补丁 + 0003 补丁）：4/4 `ok`，rc=0；
  - A（`cbc7175` + 测试补丁）：`/libssc/common-wait/delayed-completion` 失败，`zero_timeout_polls <= 5` 实得 501,437，SIGABRT rc=134。
  - 原始输出：[run.out](artifacts/libssc-sync-wait-test-20270102/run.out)、[sha256.txt](artifacts/libssc-sync-wait-test-20270102/sha256.txt)。
- 容器内没有 `AF_QIPCRTR`，上游默认 `mocking` 测试 setup 的 `ssc-server` 包装器会先把测试标成 SKIP(77)，故本轮直接运行编译出的测试可执行文件取证；在具备 QRTR 的 CI 上 `meson test` 会正常执行该 no-service 用例。`meson test` 的容器内 SKIP 不作通过证据。

## 3. 边界更新与仍未验证

- D 备稿原先列的“跨线程完成、默认主上下文被其它线程占用、嵌套主循环”已补齐主机侧验证；宿主机实测 GLib 2.88.0，原生测试在容器 GLib 2.90.3 上通过。
- 仍未验证/不变：更低 GLib 版本行为、固件永不回仍无限等待（不增加超时是刻意保持的语义）、设备端整包数字不能归因单行、不形成功耗结论、proximity 返回样本未证实；真机/设备部署未动。
- 该补丁仍只是本地备料：是否随 issue 之后提交 PR、是否采用该测试与文件命名，由维护者与本人决定；仍未署名、未走 `upstream-gate` 门禁与用户二次确认。
