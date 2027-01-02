# 时间自愈：单调时钟预算与清单漂移修复（2027-01-03，离线）

在[拒收/硬裁切离线回放](time-baseline-offline-20270102.md)基础上收口其列出的「真实非单调钟」缺口，并修复上一轮改 `time-sync.sh` 后漏更 `MANIFEST.tsv` 的离线门 FAIL。仍**未上机、未部署**。

## 改动与断言

- **单调预算**：`time-sync.sh` 重试段的 `now_s()` 读 `/proc/uptime` 整数秒（缺失才退回 `date +%s`），120 s 预算不再依赖可被校时/跳变回拨的挂钟。`hostnet/scripts/time-sync.sh` 与发行副本逐字节一致，`sha256 28d5bc6a1c27...`、5134 字节。
- **回放新增 `jumpback`**：DNS 通、每轮 `chronyd -q` 超时 20 s；`date +%s` 桩在 5 s 后回拨 60 s。断言重试段仍 `retry_end=120 s`、5 轮（4 次 `sleep 5`）、未调用 `date +%s`（`calls` 无 `epoch`，否则校验失败），随后 HTTP 200 兜底设时。旧实现会在回拨下把预算拉长到 12 轮（300 s）。
- **清单同步**：`distro/packaging/elden-userland/MANIFEST.tsv` 的 `/usr/local/sbin/time-sync.sh` 行更新为新 sha256/5134 字节（原行停留 2027-01-02 前的 `ce2aa16a`/4127，`verify.sh --offline` 判 FAIL）。

## 验证

```sh
python3 -I -B -S hostnet/scripts/test-time-baseline-offline.py
bash distro/packaging/elden-userland/tools/verify.sh --offline
```

`PASS 15 isolated replays`（14→15），两次并行复跑逐字一致，文本见[artifacts/time-baseline-offline-20270103/replay.txt](artifacts/time-baseline-offline-20270103/replay.txt)；`verify: FAIL=0 WARN=0`。仍为桩回放：不证明真实网络/锁/开机时序，未测跳转页正文、多段 200 头与 chronyd 进程收尾。

## 未完成（需上机）

同[上一轮](time-baseline-offline-20270102.md#未完成需上机)：部署两脚本并做认证门户（302）与完全离线两种真实冷启验收；另 `time-sync.sh` 90 s 路由等待与 15 s HTTP 兜底仍在重试预算之外，锁持有上限约 225 s（`elden-time-baseline` 已非阻塞让位，`time-sync` unit 为 `Type=simple`）。
