# droidloom 74 cell 传感器只读基线（2027-01-02）

**1 个生产只读窗：当前 74 镜像与宿主桩均无 r95 传感器注入件，cell.json 无投影。** 没有写镜像、改 cell.json、启停服务、取样本或重启。脱敏证据 [window.txt](../../reports/artifacts/cell-ro-window-20270102/window.txt)；探针脚本 [`cell-ro-probe.py`](../../scripts/cell-ro-probe.py)（`--selftest` 离线通过）。

## 窗与门禁

- `15:56:12–14 UTC`（+08 23:56）单窗 `dev-lease run elden:droidloom-ro -s y700 --mode exclusive --wait 60 --ttl 10m -- …`。租约前台持 `DEVICE_LOCK_HELD=1`，fd9 与仓库锁同文件；首步 `device-ctl who` 回 `TB322FC/elden`、`host=elden`、Linux `_b`。前后 DT `lenovo,elden+qcom,sm8750`、UTS `7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb`、root `/dev/sda17`、`Active slot: _b`、同一 boot `780817b5-d255-403c-b6c3-d72a522dd555`、`DSI-1 dpms=Off`、`bl_power=4`（1 个背光）。退出回读 `leased=0 free=1 leases=0 queue=0`。
- 只查既有 adb 服务：`adb` comm 1、IPv4 回环 5037 监听 1、监听归属 adb owner 1；`host:devices-l` 目标 `10.177.0.2:5555` 精确 1 行、`device`、transport ID 唯一；cell `sys.boot_completed=1`、Android release **17** / SDK **37**。未启动/重连 adb、未写设备文件。
- 首调因本地 remote-shell 单引号转义错 `rc=1`（只跑了 `who`，未执行探测），修正封装后一次完成；未重试门禁失败。

## 分层读数（对比 12-29 [审计](hal-delta-20261229.md) 的未证实项）

| 层 | 本次实测（release=74） | 判读 |
|---|---|---|
| L1 注册 | `service list` 中 `android.hardware.sensors.ISensors` **0**、`ISensorManager` **1**；cell dmesg：`servicemanager: Caller(pid=396,uid=1000,sid=u:r:droidloom_unconfined:s0) Could not find android.hardware.sensors.ISensors/default in the VINTF manifest` | 服务缺席；VINTF 声明也缺席，与 L2 镜像覆盖一致 |
| L2 镜像 | `/usr/lib/droidloom/images/images/vendor.raw.img` 76345344 B、sha256 `01091a0c25283e80f908803f2e76c9a7f702419a3ebb74faf1a779a32ed3808e`（补齐 12-28 缺的 sha）；cell `/vendor` 5 件仅 **1/5** 在：`libfmq.so` 在，HAL `android.hardware.sensors-service`、`droidloom-sensors.rc`、`droidloom-sensors.xml`、`liblog.so` **全部 absent**；`pm list features \| grep -c 'android.hardware.sensor\.'` = **5**（非 r95 收窄后的 3） | 现役 74 官包镜像不含 r95 注入的 HAL/rc/VINTF/liblog；声明面仍是 5 条原版（未收窄），与 74 官包覆盖 r95 fork 镜像一致 |
| L3 投影 | 宿主 `/etc/droidloom/cell.json`：`android_runtime_directories` 共 **3** 条；`/droidloom/ime` 目标 1、exact 1；`/droidloom/sensors` 目标 **0**、exact **0** | 投影缺失（与 12-28 一致） |
| L4 socket | `/var/lib/droidloom-sensors` 目录 **absent**、`sensors.sock` **absent** | 宿主桩状态目录/套接字不在 |
| L5 宿主桩 | `/usr/local/bin/droidloom-sensors-stub.py` **absent**；`/etc`、`/usr/lib` unit 与 `graphical.target.wants` 链接存在数 **0**；`systemctl is-enabled` = `not-found`、`is-active` = `inactive`；`iio-sensor-proxy` = **active** | r95 宿主桩（脚本+unit+StateDirectory）已不在；宿主数据源进程在跑但无桩转发 |
| L6 样本 | 未取样、未运行 cell 传感器工具；`devInitCheck` 本轮未读（服务缺席已由 L1 与 dmesg 直接证实） | 枚举/连续采样/停桩负例仍待启用窗 |

**结论**：12-29 审计里「注入 5 件是否被官包覆盖」「L4/L5 宿主桩真实状态」两项由本轮只读补齐——当前 74 vendor 镜像与宿主桩都不含 r95 传感器件（镜像 sha `01091a0c…` 不等于 r95 窄化身 `30e25dda…`），声明面条数 5 与投影 0 同向。`-19` 的结构性缺件与 12-28 一致，仍未恢复。

## 未完成与边界

- 未测 cell 内传感器枚举、连续采样、`devInitCheck` 读回和停桩回退；启用/写 vendor 镜像或 cell.json、装宿主桩均属高风险写入，按 [hal-delta-20261229.md](hal-delta-20261229.md) §3 回滚条件与任务 `t-20261226-8bd3a3` 口径，需**本人在场、独立可回退窗口**，本轮未做。
- 未读镜像内部文件（只用 cell 内 `/vendor` 存在性与 feat/服务读数作证）；`libfmq.so` 单独存在不能证明来自 r95 注入（官方镜像本身可能带）。
- 同窗顺带独立复现了 IME 选中/当前字段（`mSelectedImeId` / `mCurImeId` 均为 `com.android.droidloom.ime/.HostInputMethod`），已与同时完成的 [IME 选中核查](../../../ime/reports/droidloom74-ime-selected-20270102.md) 一致。
