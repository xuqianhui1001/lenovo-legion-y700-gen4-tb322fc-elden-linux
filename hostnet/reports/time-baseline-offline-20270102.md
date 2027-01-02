# 时间自愈：拒收跳转/失败设时/硬裁切 120 s（2027-01-02）

在[前一轮离线回放](time-baseline-offline-20270101.md)基础上修改 `time-sync.sh` 及其发行镜像，补齐三类拒收断言；仍为离线桩回放，**未上机、未部署**。

## 改动与断言

- **跳转拒收**：HTTP 兜底改取首行状态码，仅 `200` 才看 `Date`；`timeout` 回放为 302 或空响应时记录 `http-date rejected: status=302|none`，不调用 `date -s`、不记 step。`portal`/`portal-empty` 断言无 `set` 调用且有拒收日志。
- **设时失败**：只有 `date -u -s` 返回 0 才记 `http-date step:`；`bad-date`（200 + `Date: invalid`，设时 rc=1）断言无 step 日志、有 `http-date set failed: hdr=invalid`。
- **总时限**：重试轮按 `120 - (now - ts_start)` 剩余预算裁切 `chronyd` timeout（≤20）、`getent` timeout（≤5）和 sleep（≤5），到点即出。`portal`/`dns-http`/`portal-empty`/`bad-date` 由 125 s 收到 120 s，`slow` 由 145 s 收到 120 s（末轮 `timeout 4 chronyd`）；`fast` 仍为 60 s，`offline` 130 s（含路由等待 90 s 与 HTTP 超时 15 s），`recover` 27 s。每例断言重试段 `retry_end <= 120`。
- 发行副本同步逐字节一致（`sha256 a80821181948...`），回放器先验散列更新为 `a808211819480927fbd647ac2231183eb170d48de09da9f3e71cc9eeef2301ee`；`elden-time-baseline.sh` 未改。

## 验证

```sh
python3 -I -B -S hostnet/scripts/test-time-baseline-offline.py
```

`PASS 14 isolated replays`，两次并行复跑逐字一致，文本见[artifacts/time-baseline-offline-20270102/replay.txt](artifacts/time-baseline-offline-20270102/replay.txt)。仍不证明真实网络/锁/开机时序；未测跳转页正文、多段 200 头、真实非单调钟与 chronyd 进程收尾。

## 未完成（需上机）

- 认证门户（302）与完全离线两种冷启现场验收，记录同一 boot 两服务与 target 单调时间线、争锁与重试日志、失败单元、同步状态及联网后相对可信时钟的误差。
- 真机部署上述脚本到 `/usr/local/sbin/time-sync.sh` 并核对与发行镜像一致。
