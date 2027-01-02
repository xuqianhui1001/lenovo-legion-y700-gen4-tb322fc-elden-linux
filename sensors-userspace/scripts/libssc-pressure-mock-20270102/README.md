# libssc pressure 子类重复 close mock 复现（2027-01-02）

离线 QEMU 隔离 QRTR 单测夹具：在当前上游 main `cbc7175` 上给未覆盖的 `pressure`
子类补 mock 数据/生成分支，用同一探针跑 `base`（原版）与 `clear`（七文件
`clear-report-id.patch`）的默认/严格模式 A/B。配置数字见
[report](../../reports/libssc-pressure-mock-20270102.md)。

- `mock-pressure.patch`：只改 `mocking/ssc_server/`（新增 pressure JSON、protoc
  python 目标、`ssc.py` 的 `PRESSURE` 数据类型与测量生成），不改 `src/` 或上游
  `tests/`。
- `probe.c`：公共 API 独立客户端，同一对象 `open → close → close → open → close`，
  分别统计 SSC 报文（SUID 目标 1025）与 public `measurement` 信号。
- `job.sh`：QEMU guest 内 3 轮 × {pressure, accelerometer} × {base, clear} 默认
  12 例 + 3 轮 × pressure × {base, clear} 严格 6 例，共 18 例断言。

## 复跑入口

宿主准备（本地上游 clone、宿主开发包 prefix、QEMU 内核/initramfs）沿用
`scripts/libssc-close-retry/prepare.sh` 与 `/tmp/libssc-close-main.UcsnOE1X` 的
隔离 QEMU 做法，关键环境变量：

- `LIBSSC_SRC`：含 `cbc7175` 的 libssc clone
- `PKG_CONFIG_PATH` / `PATH`：宿主 glib/qmi-glib/libprotobuf-c 开发包（含 `protoc-c`）
- `KERNEL`、`GUEST_ROOT`：隔离 QRTR 内核与最小 rootfs（含 python3/gi/libqrtr）

本轮实际执行的环境路径记录在 `artifacts/libssc-pressure-mock-20270102/build-info.txt`。
`prepare.sh` 只做宿主构建（base/clear 两臂、probe、pressure mock 树），不碰真机；
`replay.sh` 打包 rootfs 并启动无网 QEMU，断言 `JOB_RC=0` 与 `PRESSURE_MOCK_CASES_PASS=18`。
