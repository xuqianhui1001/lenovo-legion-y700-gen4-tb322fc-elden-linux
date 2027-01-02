# 时间自愈：认证门户与完全离线真机冷启验收（2027-01-03）

在[离线回放](time-baseline-offline-20270103.md)基础上首次上机部署 2027-01-02/03 的 `time-sync.sh` 修复，并完成两种此前缺失的真实冷启场景：**认证门户（HTTP 302 + UDP/123 丢包）**与**完全离线（WiFi 关闭）**。`elden-time-baseline.sh` 两场景均同秒让位，`time-sync.sh` 不再改错时间也不进入 failed。**新发现一个不在校时链路上的阻塞：完全离线冷启时 `net-up.service` 耗时 2 min 22 s，把 multi-user/graphical 拖到 2 min 24 s**（见 §3）。

## 1. 部署与清理

| 件 | 设备路径 | 部署后 sha256 / 大小 | 说明 |
|---|---|---|---|
| `time-sync.sh` | `/usr/local/sbin/time-sync.sh` | `28d5bc6a…aae7a3e` / 5134 B | 与仓内真源及发行镜像一致（旧设备 `ce2aa16a…`） |
| `elden-time-baseline.sh` | `/usr/local/sbin/elden-time-baseline.sh` | `9b914f6a…efa9b08` / 9408 B | 与仓内真源一致（旧设备 `91f80596…`） |
| `elden-time-baseline.service` | `/usr/lib/systemd/system/elden-time-baseline.service` | `6dee7385…40d4ef9` | 设备已与仓内一致，未改；`Type=simple`、`RuntimeMaxSec=300` |

- 部署用 `device-ctl put`（sha256 两侧对齐），`sh -n` 两脚本通过，`systemctl daemon-reload` 后 `systemctl --failed` = 0。
- 测试夹具只临时存在：`hostnet-tb-fixture.service`（`Before=time-sync.service`，起一个 127.0.0.1:80 返回 302 的 Python HTTP server，`/etc/hosts` 把 `mirrors.ustc.edu.cn` 指到本地，iptables/ip6tables `OUTPUT udp/123 DROP`）。测后已 `disable --now`、删 unit/脚本、删 `/etc/hosts` 行、删两条 DROP 规则并 `daemon-reload`；最终态 `systemctl is-enabled hostnet-tb-fixture.service` = `not-found`，iptables/ip6tables OUTPUT 仅 `-P OUTPUT ACCEPT`，`/etc/hosts` 无夹具行。
- 采集过程：首轮 `run-ondevice-tests.sh` 已完成 captive 冷启（boot `1e04ce91…`）并在退出时 trap 清了夹具，但采集函数的 `local label="$1" out="$HERE/$label.txt"` 在 `set -u` 下报未绑定变量，未落完整 boot 证据。随后用 `run-phase2-offline.sh` 在同一 boot（`1e04ce91…`，日志未被下轮冷启覆盖）补采完整 journal/unit/log，并继续做离线冷启；两脚本与 `run.log`/`run-phase2.log` 均留档，非重放拼数。

## 2. 认证门户冷启（boot `1e04ce91-ef5b-4298-8193-d1935db4860e`）

夹具在 00:32:34 CST 起服务并装 302/UDP123-DROP；`time-sync.service` 00:32:35 Started → 00:34:57 Deactivated（约 142 s）。

| 判据 | 实测 |
|---|---|
| 路由 | `/run/time-sync.log`：`default route after ~20s` |
| NTP 重试 | 5 轮 × (`chronyd -q` 20 s + sleep 5 s) = 120 s 预算用尽；`after step … (tries=5 ntp_ok=1)`（5 次 `chronyd` 均 20 s 退出，符合硬上限） |
| HTTP 兜底 | 夹具返回 `HTTP/1.0 302 Found`；脚本记 `http-date rejected: status=302`，**无 `http-date step`**，未调 `date -s` |
| `elden-time-baseline.service` | `Type=simple`；Started 与 Deactivated 同为 00:32:35，日志 `time-sync.sh 正持锁 → 立即让位 exit 0`，`Result=success` |
| boot 关键路径 | `multi-user.target`/`graphical.target` 均 00:33:05 达成；`Startup finished in 8.815s (kernel) + 33.459s (userspace) = 42.275s`；blame 前四 `lxc.service 30.067s`、`net-selfheal.service 20.162s`、`net-up.service 20.104s`、`ath12k-retry.service 17.583s`，无 time-baseline/time-sync |
| 失败单元 | `systemctl --failed`：0 loaded units |
| 清理后恢复 | 夹具清理后 chrony 自动同步：`NTPSynchronized=yes`，`chronyc tracking` 以 `netfee.ustc.edu.cn` 为参考、Stratum 3、System time 0.00016 s slow；与宿主 epoch 差 **0 s** |

结论文本：`02-captive-boot.txt`、`03-captive-recover.txt`、`02-captive-fixture-check.txt`（夹具 active、两个 DROP 规则、hosts 行、curl 302）。

## 3. 完全离线冷启（boot `fe7dc6b4-49e7-4d21-b5ee-d2cededa46f0`）

`nmcli radio wifi off` 后冷启，v4/v6 均无默认路由，`wlan0:wifi:unavailable`。

| 判据 | 实测 |
|---|---|
| 路由等待 | `default route after ~90s`（16:51:27Z 日志） |
| NTP/离线短路 | 1 轮 `chronyd -q` 20 s 超时（16:51:27→16:51:47Z），随后 `no DNS for ntp.aliyun.com (offline) — stop retrying at try=1`；`after step … (tries=1 ntp_ok=1)` |
| HTTP 兜底 | `http-date rejected: status=none`，**无 `http-date step`** |
| `time-sync.service` | Started 00:49:56 CST → Deactivated 00:52:02 CST（约 126 s）；`Result=success`，`ExecMainStatus=0` |
| `elden-time-baseline.service` | 00:49:56 同秒让位（`time-sync.sh 正持锁`），`Result=success`；未进 failed |
| 失败单元 | `systemctl --failed`：0 loaded units |
| 时钟 | 冷启后未校时，设备比宿主慢 **62 s**（fake-hwclock 兜底值）；`NTPSynchronized=no`，RTC 仍 1970-01-04 |
| **boot 关键路径** | `multi-user.target`/`graphical.target` 均 **00:52:18**；`Startup finished in 8.757s (kernel) + 2min 25.052s (userspace) = 2min 33.810s`；critical-chain：`graphical.target @2min24.051s → multi-user.target @2min24.010s → chrony.service @2min7.396s +53ms → basic.target`；blame 头名 **`net-up.service 2min 22.220s`**，其后 `lxc.service 30.069s`、`net-selfheal.service 20.105s`、`ath12k-retry.service 17.558s`。time-baseline/time-sync **不在** critical-chain / 前四 blame 中 |
| 联网恢复 | `nmcli radio wifi on` 后 9 s 出默认路由，随后 `NTPSynchronized=yes`（chrony 自动同步，无需手工 restart）；`chronyc tracking` System time 0.00073 s fast；与宿主 epoch 差 **0 s** |

结论文本：`04-offline-boot.txt`、`04-offline-boot-extra.txt`（含完整 target/chain/blame）、`05-offline-recover.txt`、`06-final-state.txt`、`07-netup-offline-log.txt`。

**新发现（下一步，hostnet 范围内）**：完全离线时 `net-up.service`（`Type=oneshot`，`/usr/local/sbin/net-up.sh`）仍在等 IPv4（`net-up.sh` 的 100×2 s 轮询），实测占 2 min 22 s，并把 `chrony.service` 与 multi-user/graphical 一并拖到 2 min 24 s。本轮的校时脚本修复已把 time-baseline/time-sync 从关键链移除，但离线开机体验仍被 net-up 阻塞；需单独立项（如无线 radio 关闭/无 DHCP 时快速让位、或改非阻塞启动并保住网络就绪语义，同步 `files/` 副本与 `MANIFEST.tsv`）。`/run/net-up.log` 本次也只记录到开机无线探测与之后联网成功行，未见快速失败分支。

## 4. 最终设备态

- 脚本/单元 sha 与部署表一致；`time-sync.service`、`elden-time-baseline.service` 均 enabled。
- `systemctl --failed` = 0；夹具 unit/脚本/规则/hosts 行全部清除；`wlan0` connected `ustcnet`，默认路由在，`NTPSynchronized=yes`，设备与宿主 epoch 差 0 s。
- 未改仓内脚本；本轮仅新增本报告与 `reports/artifacts/time-baseline-ondevice-20270103/` 证据（含夹具与驱动脚本）。

## 5. 残余

- 离线开机 `net-up.service` 2 min 22 s 阻塞（见 §3），留待下轮修。
- `time-sync.sh` 的 90 s 路由等待与 15 s HTTP 兜底仍在 120 s 重试预算之外，锁持有上限约 225 s（`time-sync.service` 为 `Type=simple`，不阻塞 boot；`elden-time-baseline` 拿不到锁立即让位）。
- `phosh/scripts/deploy-desktop-shell.sh` 仍不部署 `elden-time-baseline.sh`/service（本轮沿用 `device-ctl put` 手工落位）。
