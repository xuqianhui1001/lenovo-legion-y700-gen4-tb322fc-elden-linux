# Droidloom 上游跟读 · 2027-01-02（release 74 → 75/76 现查与升级风险）

> 上一轮基线 = [droidloom-upstream-follow-20261228.md](droidloom-upstream-follow-20261228.md)（12-28 现查，v0.1.0-74 齐平；设备在役 74）。
> **边界**：零设备动作（未 ssh/adb/fastboot/qdl）、零外发（未评论/未开 issue/未发 PR）、零 git push；只读网络（`GH_TOKEN` 从 `~/.config/pi-auto/tokens.env` 现读，不打印/不落盘）；临时源码树与下载包已清理，只留文本证据。
> 现查时间窗 = **2027-01-02T15:59–16:12Z**；证据原件 = `droidloom/reports/artifacts/droidloom-follow-20270102/`。

## 0 结论（先数字）

| 项 | 本轮读数 [实测] | 判 |
|---|---|---|
| 上游最新 release | **`v0.1.0-76`**，published `2027-01-01T16:43:52Z`（比 12-28 的 74 多 2 代：75/76） | 有更新 |
| tag / `main` HEAD | `v0.1.0-76 = 9ab5e101cf4d8fcadbf73e97d4befc02ebcc19f3`（「Package release 76」）；`main` HEAD 同 commit，`74..76` 无额外提交 | 齐平 |
| `74 → 75 → 76` 距离 | `74..75` **44 commits**、`75..76` **14 commits**，合计 **58 commits / 295 files / +15 941 −4 604** | 大增量 |
| 上游已收口我方问题 | **#206 相机帧率/朝向** `closed 2027-01-01T16:58:11Z`，bot 明说 fixed in **0.1.0-76**（上游自写版本，未用我方补丁）；同批 **#205**（IME show request，75 的 `92e929f`）、**#218**（numpad 键被拒，76 的 `07c73a2`）、**#221**（75 的 QPR2 binder 冻结进程崩溃，76 的 `94b4fb8`）、**#460/denial**（done 无 preedit 残留，76 的 `2e605e5`） | 76 对我方价值明显 |
| 仍 open 的我方 issue | `#121` 传感器 HAL/端点（open / c=1 / updated 12-13，零回复）；`#106` Debian/arm64 打包（open / c=1 / updated 12-06，零回复） | 维持不催 |
| keep 面 @76 | `text_input.rs` `held`=0；全树 `key_target`=0；`packaging/` 无 debian；`android.hardware.sensors` 全树 0 命中；`droidloom-image-0.1.0-76` 的 `.PKGINFO` `depend = droidloom-base=0.1.0-75` | 0002/0003 仍需要；升级包袱变了 |
| 本地补丁 0002/0003 @76 | 干净 `v0.1.0-76` 树 `git apply --check` **rc=0 / rc=0**，按序 apply **rc=0 / rc=0**；改 `main.rs +11/−3`、`text_input.rs +63/−2` | 直接可重打 |
| 打补丁 76 单测（宿主 x86_64） | `cargo test --locked -p droidloom-wayland --bin droidloom-wayland` → **143 passed / 0 failed / 2 ignored**；`text_input::tests` **12/12**（含 0002 自带 `t38_withholds_disable_while_entered_and_holds_state` 与 76 新增 preedit 两测） | PASS（未交叉编译，未上机） |
| **74 → 76 升级风险** | 76 image 依赖 **`droidloom-base=0.1.0-75`**（aarch64 包 **1 036 450 978 B ≈ 1.0 GB**），75 把 Android 17 迁到 **QPR2（2026-12 安全级）**；release 75 顶部告警「**Do not roll back to an earlier release once you have updated: you can lose your Android apps and data**」 | **不是 74 那种只换 runtime/image 的小升级**；需裁决 + 数据备份/重置方案 |
| 本轮外发 / 设备动作 | **0 / 0** | — |

**一句话**：上游 75/76 把 #206、#205、#218、#221 等问题修了，本地 0002/0003 对 76 仍干净可打且单测全绿；但 76 强制换 Android 17 QPR2 base（~1 GB，且上游警告升级后不可回滚），**升 76 应作为待裁决策而不是无人值守直接执行**。

## 1 上游现查（时间 / URL / 命令 / 数字）

URL = `https://github.com/denialwm/droidloom`（API = `https://api.github.com/repos/denialwm/droidloom`，经 `gh api`）。

| 项 | 读数 | 原始输出 |
|---|---|---|
| 仓元数据 | `pushed_at=2027-01-01T16:43:52Z`、`open_issues_count=55`、`forks_count=68`、`size=6685` | `repo-meta.json` |
| 最新 release 列表 | 76 `2027-01-01T16:43:52Z` / 75 `2026-12-29T20:42:46Z` / 74 `2026-12-25T19:17:08Z` / … | `releases.txt` |
| tags | `v0.1.0-76=9ab5e10…`、`v0.1.0-75=a19998f…`、`v0.1.0-74=268b228…` | `tags.txt` |
| `main` HEAD | `9ab5e10…` `2027-01-01T16:29:22Z` `Package release 76` | `main-head.txt` |
| 75/76 全文 | 已取回（见下两节要点） | `release-75.txt`、`release-76.txt` |
| `74..76` 提交/体量 | 58 commits；295 files +15 941 −4 604 | `diff-74-76.txt`、`distance-74-76.txt` |
| 关注 issue 状态 | #206 closed c=2；#121 open c=1；#106 open c=1；#119/#130/#136 closed（不变） | `issue-*.tsv`、`comment-206.txt` |
| 12-28 后新 issue | 50 条（`#146`…`#240` 归档条目混入，实际新开看 created），见 §3 | `issues-since-1228.tsv` |
| involves 我方 | 14 条（#206/#130/#121/#119/#112/#111/#106/#79/#75/#74/#69/#67/#65/#48），无新点名 | `involves-us.tsv` |

### 1.1 release 75（2026-12-29T20:42:46Z）要点

- 顶部警告：**升级后不要回滚到更早版本，可能丢 Android 应用和数据**。
- **Android 17 QPR2**（2026-12 安全级，`bbaa878`/`1166551`/`c828492` 等）；gapps 改 EROFS overlay（`0862d2e`）；可选 `droidloom-microg`（`37e5dd5`）。
- 输入/IME：`ime: keep a show request until the field is editable`（`92e929f`，修 **#205**，Android 侧 `EditorVisibility.java`，不触 `text_input.rs`）；`input: fingers come from a touchscreen Android lists`（`f27b439`）。
- 宿主/runtime：`supervisor: leave no empty loop devices`（`49794e0`）；`alarm`、`identity`、`keymint relay`、`contacts`、`isolated_root`、clipboard/keyguard 等大量改动。
- 打包：`depends` 从 `gcc-libs` 改 **`libgcc`**（`82d8f5b`，修 #200）；`droidloom-base` aarch64 由 49 → **75**（1 036 450 978 B）。

### 1.2 release 76（2027-01-01T16:43:52Z）要点

- **webcams**：`cameras behind PipeWire's libcamera nodes reach Android`（`60b6aec`）→ 修 **#206**（缺速率 raw/MJPEG 保留、声明平滑速率的模式优先、朝向读 node info，上游自写实现）。
- **输入**：`every key of the host keyboard reaches Android apps`（`07c73a2`，修 **#218** numpad；输入 ABI **10 → 11**，key 记录带 `LOCK_CAPS/LOCK_NUM`，**presenter 与 image 必须同版本**）；`a scroll carries the held modifier keys`（`7ce2594`，属 **#208**）。
- **IME**：`text input: a done without a preedit removes the last one`（`2e605e5`，fcitx 删掉组合串最后一个字母时残留；`text_input.rs` 新增 `composing` 状态与两测试）。
- **崩溃/解码/显示**：`binder: Android starts where the kernel cannot report frozen processes`（`94b4fb8`，修 **#221**）；V4L2 播放/seek 修复（`073a986`）；minigbm YV12 msm（`aa5a813`）；`App size` 按屏/自定义密度（`d8d7f37`，#202）；home 宽窗布局（`fefbb0e`，#198）；通知声音/DND/静音（`a0f1a05`/`03feb67`/`6df7afb`）；keymint RKP 属性。

## 2 keep 面与本地补丁对 76 的预检

命令（干净解包 `git archive v0.1.0-76`，`preflight-76/src` 为临时树，已删；输出保留）：

```sh
git apply --check droidloom/local-patches/patches/droidloom-67/0002-*.patch   # rc=0
git apply --check droidloom/local-patches/patches/droidloom-67/0003-*.patch   # rc=0
git apply 0002 && git apply 0003                                              # rc=0 / rc=0
cargo test --locked -p droidloom-wayland --bin droidloom-wayland               # 143 passed / 0 failed / 2 ignored
cargo test --locked -p droidloom-wayland --bin droidloom-wayland text_input::tests  # 12 passed
```

| 判据 | 76 读数 | 说明 |
|---|---|---|
| `git grep -n held v0.1.0-76 -- …/text_input.rs` | **0 命中（rc=1）** | 0002 仍非空；76 的 #205 修在 Android 侧 `EditorVisibility`（保留 show request），与宿主 `held`/强制 `enable()` 互补，不替代 0002 |
| `text_input.rs::update()` 过滤条件 | 仍 `Some(editor.task) == focused_task`，无 `focused_task.is_none_or(...)` | 0002 的 T43b（OSK 占焦点死锁）仍需要 |
| `git grep -n key_target v0.1.0-76` | **0 命中（rc=1）** | 0003 仍需要；76 `KeyboardHandler` 仍直接用 `self.focused`，`set_controller_focus` 的新语义不替代 0003 |
| 0002/0003 apply | `rc=0 / rc=0`；`main.rs +11/−3`、`text_input.rs +63/−2` | 76 新增 `composing` 字段在 `TextInput` 结构体/构造/`update` 附近，hunk 自动错位成功 |
| `text_input::tests` | **12/12**（含 `t38_withholds_disable_while_entered_and_holds_state`、`a_done_alone_removes_the_preedit_once`、`another_editor_does_not_inherit_a_preedit`） | 0002 与 76 新 preedit 修复共存，宿主单测全绿 |
| 全 `droidloom-wayland` 单测 | **143 passed / 0 failed / 2 ignored** | 0003（`main.rs`）编译并通过整套宿主单测；**未做 aarch64 交叉编译/产物** |
| `packaging/` debian、`android.hardware.sensors` | 均 **0 命中** | #106/#121 上游仍未动 |

注意：76 的输入 ABI 11 改了 `encode_key` 签名与 `decode` 锁位；0003 只改 `KeyboardHandler` 的目标选择，不改协议编码，故文本上/编译上都兼容；但**不能只换宿主 runtime 而保留 74 image**（ABI 不匹配）。

## 3 issue 现查（12-28 之后）

- **#206**：`closed 2027-01-01T16:58:11Z`（c=2）。bot 收口评论：fixed in `0.1.0-76`，「Camera modes without a frame rate are kept, MJPEG included, and a mode that states a smooth rate wins over one of the same size that states none. Front and back now come from the node's own info. Thanks … We wrote our own version and have not run it on your tablet, so please reopen this if a camera is still missing or faces the wrong way.」见 `comment-206.txt`。=> 我方 [74 相机报告](droidloom-74-camera-20261228.md) 的本地兼容补丁（#206）在 76 官方 broker 中已上游化；74 专用 wrapper 升级前应先 `disable`，76 原生相机/朝向**未上机验证**。
- **#205**：`closed 2026-12-30T00:21:27Z`（c=1），bot 指 fixed in 75（`92e929f`）。对应 Firefox 页面字段 OSK 请求被丢弃；**未上机验证**。
- **#121 / #106**：仍 open，零回复，不催。（#121 在 75/76 树仍无 `android.hardware.sensors` 命中。）
- **#218**：`closed`（bot 2027-01-01T16:29:45Z，随 76 `07c73a2`）。
- **#221**：`closed 2027-01-01T16:58:14Z`（75 QPR2 binder 崩溃，76 `94b4fb8`）。
- 12-28 后与我方可能有交集的新 issue（只登记，不外发）：`#207`（Back/导航注入缺失）、`#208`（pinch-to-zoom/touchpad 手势，7ce2594 已修部分）、`#223`（相机：NixOS 路径与 portrait 回退旋转）、`#227/#228/#229`（OSK 与 text-input-v3/Fcitx/Phosh 行为，输入家族）、`#233`（webcam full-range YUV 转换）。完整列表 `issues-since-1228.tsv`。

## 4 74 → 76 升级包袱与裁决点（未执行任何设备/上游动作）

| 项 | 74（在役） | 76 | 判读 |
|---|---|---|---|
| base 依赖 | `droidloom-image-0.1.0-74` → `base=0.1.0-49` | `droidloom-image-0.1.0-76` → **`base=0.1.0-75`** | 必须换 base；`droidloom-base-0.1.0-75-aarch64` **1 036 450 978 B**（sha `d4a5d5df…`），比 74 的 vendor 73 MiB 大得多 |
| Android 版本 | Android 17（SDK 37，12-28 读数） | 75 起 **Android 17 QPR2**（2026-12 安全级） | Android framework/root 大更新；数据兼容/回滚行为需验证 |
| 回滚告警 | — | release 75 顶部：**升级后不可回滚，可能丢 Android 应用和数据** | 不能沿用「装坏就回滚 74」的旧假设；需先 `droidloomctl backup` / 明确 reset-data 方案并有本人在场决策 |
| 包依赖 | `depend = glibc gcc-libs …` | `depend = glibc libgcc …`（`82d8f5b`） | 打包元数据差异；我方走 tarball 直装不受 pacman 影响 |
| aarch64 76 物料 | — | runtime 13 020 715 B sha `ca016a4e…`；image 67 459 623 B sha `e8da5609…`；gui 9 416 944 B；base 75 1 036 450 978 B sha `d4a5d5df…` | 已与 GitHub asset digest 逐项核对（runtime/image 本地下载后 sha 相等，随后已删包） |
| 官方 76 runtime 9 件 | — | 9 件 max GLIBC ≤ **2.39**（`runtime-76-bins.txt`；droidloomd/wayland/supervisor 分别 `e1bc3375…`/`71c56045…`/`d3bd09c9…`） | 三个宿主件仍需用 0002/0003 重编（包内是上游原件）；`droidloom-gui` 不在本轮下载，未复核其 GLIBC（74 期为 2.43 不可装） |
| 本地补丁产物 | `device/out/droidloom-74/runtime-bins/` | **未构建 76 产物** | 若裁升级，需对 76 交叉编译 3 件并生成新 upgrade 脚本（含 base 75 安装与数据策略） |

**建议裁决**：先停在 74，或在有备份/本人在场的独立窗口评估 75/76 升级；不要无人值守直接换 base。若后续决定升 76，先做隔离预演（下载 4 件物料 → `git apply` 0002/0003 → aarch64 编译 3 件 → 生成升级脚本与数据备份/回滚演练），再上机验相机 #206、IME #205/#460、键盘 #218、启动 #221。

## 5 未证实 / 未上机 / 边界

- 未上机：76 的任何设备行为（Android 17 QPR2 启动、base 75 挂载、相机原生 #206 前后摄/朝向、IME 中文候选/上屏/退格/焦点、numpad/NumLock、传感器仍 -19）。
- 未构建：76 aarch64 产物（仅宿主 x86_64 单测）；未下 76 source/gui 包（gui GLIBC 未知）；未做 76 升级脚本/预演/回滚演练。
- 未外发：未评论 #206/#121，未开新 issue；#206 上游已自行关闭，无触发回复需求。
- 零 git commit/push（证据与报告留工作树，由父会话核对后处理）。

## 6 证据清单（`droidloom/reports/artifacts/droidloom-follow-20270102/`）

| 路径 | 内容 |
|---|---|
| `repo-meta.json`、`releases.txt`、`tags.txt`、`main-head.txt` | 上游元数据 / 最新 release / tags / main HEAD |
| `release-75.txt`、`release-76.txt` | 75/76 release 全文 |
| `diff-74-76.txt`、`distance-74-76.txt` | `74..76` 提交列表、numstat、计数与 shortstat |
| `issue-*.tsv`、`comment-206.txt`、`involves-us.tsv`、`issues-since-1228.tsv`、`recent-comments.tsv` | 关注 issue 状态、#206 收口评论、涉我方列表、12-28 后 issue 扫描 |
| `keep-surface-76.txt` | `held`/`key_target`/debian/sensors grep 与 74..76 相关文件日志 |
| `preflight-76.txt`、`preflight-76-diffstat.txt` | 0002/0003 对干净 76 树的 check/apply 与 diffstat |
| `test-76-text-input.log`、`test-76-wayland-all.log` | 打补丁 76 的 `text_input::tests` 12/12 与全 wayland 单测 143 passed / 0 failed / 2 ignored |
| `packages-assets.tsv`、`aarch64-74-76-assets.tsv`、`runtime-76-pkginfo.txt`、`image-76-pkginfo.txt`、`runtime-76-bins.txt` | packages release 资产、aarch64 74–76 件与 SHA、76 runtime/image `.PKGINFO`（image 的 `depend = droidloom-base=0.1.0-75`）、9 件 GLIBC/sha |
