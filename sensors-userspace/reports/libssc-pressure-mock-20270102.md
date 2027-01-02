# libssc pressure 子类重复 close mock 复现（2027-01-02）

**结论：当前 main `cbc7175` 新增的 pressure 子类在 QEMU 隔离 QRTR mock 上复现了与其余六个子类一致的重复 close 行为；七文件 `clear-report-id.patch` 在 pressure 上同样消除 GLib 诊断并跑完严格模式。** 这是主机 QEMU mock 证据，未上真机；压力传感器真实固件应答/采样仍未经设备验证。

## 1. 背景

[2027-01-02 实时复核与查重](libssc-followup-refresh-20270102.md) 把 C（重复 close 清 `report_id`）补丁从六文件扩到七文件，覆盖 `cbc7175` 新增的 `src/libssc-sensor-pressure.c`，但当时 pressure 子类只过了主机编译，未在设备或 mock 上运行。上游 `mocking/ssc_server/` 自身也尚未收录 pressure（无 JSON 配置/无 `sensor-pressure` protoc python 目标），所以先补齐本地测试夹具再跑 A/B。

## 2. 夹具、arms 与判据

- 上游基线：`cbc717593c6f7b8c3c1c8cf7530803e750ed3e65`（本地 clone）。
- 测试夹具 [mock-pressure.patch](../scripts/libssc-pressure-mock-20270102/mock-pressure.patch)（sha256 `f19ca1e3…b99`）：只改 `mocking/ssc_server/`，新增 `data/sensor-pressure.json`（data_type `pressure`，UID `0x9/0x9`，1025 报文三次非负 hPa 样本、accuracy=3），在 `ssc.py` 加 `DataType.PRESSURE` 与 `SscPressureResponse` 生成分支，在 `mocking/ssc_server/meson.build` 的 protoc python 列表与 `data/meson.build` 加 `sensor-pressure`。不改 `src/`、不改上游 `tests/`、不进入产物补丁。
- A/B arms（x86_64 host，`meson setup -Dwerror=true` 编译通过）：
  - `base`：`cbc7175` + 上述夹具，`libssc.so.2` sha256 `6dd2e13a…72e4`；
  - `clear`：同基线 + [七文件 clear-report-id.patch](../patches/libssc-close-retry-20270102/clear-report-id.patch)（sha `785a153e…dfa3`），`libssc.so.2` sha256 `de80b3cc…bafb`。
- 探针 [probe.c](../scripts/libssc-pressure-mock-20270102/probe.c)（sha256 `a3ebd998…2c7`）：与设备 `reclose.c` 相同序列，同一公共对象 `open → close → close → open → close`，两次 close 之间不重开/不泵主循环；同时统计目标 SUID 的 1025 报文与 public `measurement` 信号；包含 `pressure` 与 `accelerometer` 两个入口。
- 隔离环境：无网 QEMU（`qmi_utils_set_traces_enabled`，独立私有 QRTR 内核，`-nic none`），guest GLib **2.88.0**，`G_DEBUG=fatal-criticals` 严格模式为 SIGABRT（包装脚本退出码 250）。不接触宿主/平板 QRTR 总线，无设备锁、无真机操作、无外发。

## 3. 结果：18/18 通过

[guest job](../scripts/libssc-pressure-mock-20270102/job.sh) 按 3 轮 × {pressure, accelerometer} × {base, clear} 默认 12 例，加 3 轮 × pressure × {base, clear} 严格 6 例。完整串口归档 [serial.txt](artifacts/libssc-pressure-mock-20270102/serial.txt)（`JOB_RC=0`、`PRESSURE_MOCK_CASES_PASS=18`），构建清单 [build-info.txt](artifacts/libssc-pressure-mock-20270102/build-info.txt)。

| 组 | 例数 | base（原版） | clear（清 report_id） |
|---|---:|---|---|
| 默认 pressure | 3 | 每例恰 1 条 `GLib-GObject-CRITICAL … has no handler with id`；3 次 close 均 `ok=1`；两轮 `LIVE raw>0 public>0`；两轮 `END raw=0 public=0 events=0`；rc=0 | 0 CRITICAL/WARNING；3/3 close `ok=1`；两轮 `LIVE raw>0 public>0`；两轮 `END` 全 0；rc=0 |
| 默认 accelerometer 对照 | 3 | 与 pressure 相同（每例 1 条 stale handler CRITICAL） | 0 CRITICAL/WARNING，其余相同 |
| 严格 pressure | 3 | 每例 rc=250（SIGABRT），1 条 CRITICAL，**仅 1 次 RETURN**：在第二个 disable 发出前终止；无 DRAIN/第二 cycle | 每例 rc=0，3/3 close `ok=1`，无 CRITICAL，两轮采样与静默判据全过 |

典型严格 base 序列（来自 `serial.txt`）：
`CLOSE n=1 → RETURN ok=1 → CLOSE n=2 → GLib-GObject-CRITICAL … has no handler with id → 进程终止`，没有第二 `RETURN`。
典型默认 clear pressure 序列：两轮均有 `LIVE raw=5 public=6`（mock 10 Hz 的 600 ms 窗口），`END … raw=0 public=0 events=0`，3 次 close 全部 `ok=1 error=none`。

## 4. 边界与未验证

- 本轮只证明 pressure 子类在 mock 上具备同样的 `open→close→close` 诊断与清 ID 效果，**不证明**真实 pressure 固件拒答、真实传感器采样/精度或设备部署；真机 72 例证据仍是 12-29 的 `61d3f467`/Path B 归档（无 pressure 行）。
- mock 夹具只加 pressure 数据与生成，不新增/修改上游测试；上游 `mocking/` 仍未覆盖 pressure，若要向上游提议 pressure 测试需另行整理。
- 未联网、未发信、未部署、未 commit；`clear-report-id.patch` 仍缺本人改写/署名与发前门禁，先发独立 issue 询问重复 close 语义的规划不变。
- 复跑入口：[scripts/libssc-pressure-mock-20270102/](../scripts/libssc-pressure-mock-20270102/)（`prepare.sh` 宿主构建，`replay.sh` 无网 QEMU 打包运行，依赖环境变量写在 README）。
