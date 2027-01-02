# 真机恢复 ARM64 Steam 树 + Proton-CachyOS 部署并复验登录界面 — 2027-01-02

> 类型：**设备上机工程执行**（主线性 Linux 槽 `_b`，桌面用户 `xuqianhui1001`，phoc 0.59.0/phosh 会话）
> 前置：[x86-device-probe-20270102.md](x86-device-probe-20270102.md)、[x86-dyn-elf-baseline-20270102.md](x86-dyn-elf-baseline-20270102.md)
> 设备：Y700（SM8750, `Lenovo Legion Y700 Gen4`）aarch64，`root@192.168.7.1`，内核 `7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb`
> 证据：`artifacts/steam-restore-20270102/`、`artifacts/steam-restore-proton-20270102/`、`artifacts/steam-xwayland-20270102/`、`artifacts/steam-xwayland-20270102-online-failed/`
> 全程整机独占租约 `dev-lease`（`gaming:*`），收尾屏态 `dpms=Off/bl_power=4`；未登录 Steam、未输入凭据。

---

## 0. 结论（数字先行）

| 项 | 结果 |
|---|---|
| ARM64 Steam 树（主线性 Linux 真机） | **已恢复** `~/.local/share/Steam`：bootstrap 654 MB → 本地 feed 更新后 **5.5 GB**；`steamrtarm64/steam` 10,124,968 B |
| Steam 客户端版本 | manifest `steamdeck_stable` linuxarm64 v`1792618285`；steamrt `3c.0.20261110.268876` |
| Steam 登录界面 | **PASS**：`SetLoginState: WaitingForCredentials - OK` ×1、`BrowserReady` ×2；`steam=1`、`steamwebhelper=8`、`Xwayland=1`；X 窗口 `"Sign in to Steam"` **700×440**（`xwininfo.txt`） |
| Proton 部署 | **已部署并注册**：`proton-cachyos-11.0-20261221-base-263-g9eafa992-arm64`（2.2 GB，ARM64，sha512 校验通过）；`compat_log.txt` 出现 `Registering tool … / Loaded manifest for tool …` |
| 截图 | `steam-shot.png` 52,538 B（grim 整帧，Standalone Xwayland 全屏于 wayland-0） |
| 崩溃判据 | `sigsegv|core dumped` 命中 0 |
| 屏态收尾 | `screen_teardown=PASS`（`dpms=Off`、`bl_power=4`） |
| 真登录/2FA/下载/Proton 实启游戏 | **未做（人工门）**；本轮仅到登录界面与工具注册 |
| 兼容层范围 | 仍只证 box64 静态/动态/DSO 基线（见 01-02 报告）；Proton 实际跑 Windows 游戏未验 |

---

## 1. 本轮解决的问题

1. **Steam 树和 Proton 缺失**：01-02 设备探针时 `/root` 与用户 home 下均无 Steam 树；本轮按设备侧 CDN 拉取 manifest/seed/runtime + 本地 feed 全量包恢复。
2. **Steam 自带 updater 直连 CDN 失败**：设备 `curl`（v4/v6）取 `client-update.steamstatic.com/steam_client_steamdeck_stable_linuxarm64` 均 200，但 Steam updater 自身报 `Download failed: http error 0`（见 `steam-xwayland-20270102-online-failed/`）。按既有已验证路径改走 **本地 feed HTTP + `-overridepackageurl http://127.0.0.1:8080`** 完成更新（63 包 / 1,613,507,078 B）。
3. **首次启动 rc=42 被 launcher 当退出**：更新完成后 updater 以 `rc=42` 请求重启，旧 `steam-xwayland-launch.sh` 随即退出并清掉 Xwayland，导致 UI 起不来。已在 launcher 中对 `rc=42` 最多重试 2 次并保持 Xwayland 存活；本轮第二次启动即到登录界面。
4. **Proton-CachyOS 旧资产已撤**：2026-12-17 期的 `cachyos-11.0-20261205-nightly/…-20261205-base-8-…` 下载 URL 现返回 404；改用当前 ARM64 nightly `cachyos-11.0-20261221-nightly/…-20261221-base-263-g9eafa992-arm64.tar.xz`（sha512 已校验）。
5. **系统依赖**：设备主线性 Linux 缺 `libgtk-x11-2.0.so.0`，按 2026-12-18 结论补装 Debian 包 `libgtk2.0-0t64`（2.24.33-10+b2；回退 `apt-get remove libgtk2.0-0t64 libgtk2.0-common`）。

---

## 2. 可复现命令

```sh
cd <repo>

# 1) 主机侧取 Proton-CachyOS arm64（aria2c 多连接 + sha512 校验；落 out/g3-steam-dl，忽略入库）
bash gaming/steam-x86/scripts/fetch-proton-arm64.sh

# 2) 设备侧恢复 Steam 树 + 拉全量本地 feed + 部署 Proton（整机独占租约）
dev-lease run gaming:steam-restore -s y700 -- \
  bash gaming/steam-x86/scripts/steam-arm64-restore.sh \
  --full-feed --evidence gaming/steam-x86/reports/artifacts/steam-restore-proton-20270102

# 3) 图形会话复验（standalone Xwayland + 本地 feed；不登录）
dev-lease run gaming:steam-xwayland-verify -s y700 -- \
  bash gaming/steam-x86/scripts/steam-xwayland-verify.sh --secs 240 \
  --evidence gaming/steam-x86/reports/artifacts/steam-xwayland-20270102
```

脚本行为要点：
- `steam-arm64-restore.sh`：设备侧（`xuqianhui1001`）从 Steam CDN 取 manifest + seed（110,383,070 B）+ steamrt3c 最新 public stable runtime；`--full-feed` 时用 `scripts/steam/fetch-feed.py` 拉全 63 个包到 `~/g3-steam/work/feed`；跑 `scripts/steam/bootstrap-user.sh` 建 `~/.local/share/Steam`；校验 Proton sha512 并解到 `compatibilitytools.d/`。重复执行幂等（seed/runtime 校验通过则用缓存）。
- `steam-xwayland-verify.sh`：点亮屏幕（`org.gnome.ScreenSaver.SetActive false`）→ 起本地 feed `127.0.0.1:8080` → 起 `steam-xwayland-launch.sh`（Xwayland `:1`，1904×3040，`-overridepackageurl`）→ 采样进程/登录日志/`xwininfo`/`grim` 截图 → 杀进程/关 feed/熄屏读回 `dpms=Off`。
- `steam-xwayland-launch.sh`：新增 `rc=42` 更新后自动重启重试（最多 2 次），`--selftest` 8 项通过。

---

## 3. 关键观测（artifacts 原样）

`steam-xwayland-20270102/run.log`（第二次启动）：

```
-- t=10 steam=1 webhelper=8 xwayland=1 waiting_login=1 browser_ready=2
screenshot=…/steam-shot.png bytes=52538
windows_named_steam=5
[2027-01-03 00:54:22] [ None ] SetLoginState: WaitingForCredentials - OK
[2027-01-03 00:54:19] Registering tool proton-cachyos-11.0-20261221-base-263-g9eafa992-arm64, AppID 0
[2027-01-03 00:54:19] Loaded manifest for tool proton-cachyos-11.0-20261221-base-263-g9eafa992-arm64.
screen_after dpms=Off bl_power=4
screen_teardown=PASS
```

`xwininfo.txt`：`0x1c00037 "Sign in to Steam": ("steamwebhelper" "steam") 700x440+602+1300`。

`steam-restore-proton-20270102/run.log`：`packages=63 bytes=1613494496`、`feed_bytes=1613507078`、`proton_vdf=…/compatibilitytool.vdf`、`restore_ok=1`。

设备侧保留物（可回退，不入库）：`~/g3-steam/`（feed 约 1.6 GB + proton tar 365 MB + runtime tar 52 MB）、`~/.local/share/Steam`（5.5 GB，含 proton 2.2 GB）、`~/.steam` 符号链接。

---

## 4. 脚本/文档改动

| 文件 | 改动 |
|---|---|
| `steam-x86/scripts/steam-arm64-restore.sh`（新） | 主机驱动：设备侧拉 Steam manifest/seed/runtime，可选 `--full-feed`，bootstrap 建树，部署并注册 Proton，落证据 |
| `steam-x86/scripts/steam/fetch-feed.py`（新） | 设备/主机可用 feed 拉取器（源自 `fetch.py`，GPL-2.0-or-later） |
| `steam-x86/scripts/steam-xwayland-verify.sh`（新） | 图形会话复验驱动：唤醒屏、本地 feed、standalone Xwayland、日志/窗口/截图采样、熄屏读回 |
| `steam-x86/scripts/steam/steam-xwayland-launch.sh` | `rc=42` 更新后重启重试（保持 Xwayland 存活） |
| `steam-x86/scripts/fetch-proton-arm64.sh`（新） | 主机侧取 Proton-CachyOS arm64（aria2c 多连接 + sha512 校验） |
| `steam-x86/docs/STEAM-PROTON.md`、`README.md`、`TRAJECTORY.md` | 更新当前 Proton 资产/恢复步骤/判词与下一步 |

---

## 5. 未证实 / 人工门 / 回退

1. **人工门**（任务板 `t-20261226-850072`）：Steam 账号登录、Steam Guard 2FA、库可见、授权游戏下载完成、**Proton 实际启动游戏出窗**与性能——均未做，需本人提供账号窗口与授权库；本轮未采集任何凭据/私密画面。
2. **Steam updater 直连 CDN 失败原因未定位**：仅证 curl 可达、Steam 自身报 http error 0；当前 `-overridepackageurl` 本地 feed 方案已闭环，feed 保留在设备侧 `~/g3-steam/work/feed`。
3. **20–30 s 周期内看到过一次 `steam=0` 探针读数**（首轮更新重启前进程名计数抓空，第二轮 240 s 内稳定 1+8）；不影响第二轮判据，但后续长采样可用 `pgrep -f` 兜底。
4. **回退**：`rm -rf ~/.local/share/Steam ~/.steam ~/g3-steam`；`apt-get remove libgtk2.0-0t64 libgtk2.0-common`；设备根分区 147 GB 剩余，本轮占用约 7 GB。
