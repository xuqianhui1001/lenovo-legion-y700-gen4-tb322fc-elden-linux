# 宿主中文输入栈只读就绪核查（2027-01-02，Droidloom 74）

**2 个只读窗：宿主单栈判据 FAIL=0，pipe 候选后端可执行且对 `nihao`/`ni` 实出中文候选；cell 的 selected/current 仍为 HostInputMethod（前窗已核）。中文实际上屏/退格/焦点仍未测，且不靠安装 Trime APK。** 证据：[宿主检查窗](artifacts/ime-hoststack-ro-20270102/window.txt)、[候选后端窗](artifacts/ime-hoststack-ro-20270102/helper-window.txt)、[检查输出](artifacts/ime-hoststack-ro-20270102/hoststack-check.txt)、[熄屏读回](artifacts/ime-hoststack-ro-20270102/teardown/restore/screen-teardown.txt)。

## 1 门禁与窗记录

- 两窗均 `dev-lease run ... -s y700 --mode exclusive --wait 60 --ttl 10m` 前台持租约（`DEVICE_LOCK_HELD=1`、`SERIAL=HA2EXB0E`），首步 [device-ctl `who`](../../device/scripts/device-ctl)（隔离工作站 adb，PATH 无 adb）：`TB322FC/elden`、`host=elden`、Linux `_b`。
- 两窗前后的身份/屏态一致：DT `lenovo,elden,qcom,sm8750`、UTS `7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb`、ROOT `/dev/sda17`、`Active slot: _b`、同窗 boot 摘要 `1a729a1d87bc0d9b`、DSI-1 `dpms=Off`、背光 1 个且 `bl_power=4`。第一窗结束由 `ime-single-stack.sh` 统一收尾：`screen_teardown=PASS`、`drm_dpms=Off`/`bl_power=4`/`fb_blank=4`。
- 两窗都只读：未装/卸包、未切换 IME、未启停服务、未写设备配置、未输入、未上传、未连接 cell 内部。工作站临时命令日志与 `/tmp/.c1lock` 已删；两窗退出后 `dev-lease status -s y700 --json` 均 `leased=0 free=1 leases=0 queue=0`。

## 2 宿主中文输入栈（窗 1）

[`ime-single-stack.sh --check`](../../ime/zh-ime/scripts/ime-single-stack.sh) 自动判 `状态=stock`（设备无 `/usr/local/bin/phosh-osk-stevia`、无 `Completers.Rime` schema；仅表示脚本分支，不推断二进制组成）：

| 判据 | 读数 |
|---|---|
| C1 | `OK [stock]` `screen-keyboard-enabled=true`（system-db 已锁） |
| C2 | `OK [stock]` `Completers default=pipe`；`Pipe command=/usr/local/bin/elden-rime-completer`（存在且可执行） |
| C3 | `SKIP [stock]` `Completers.Rime user-data`（0.59 无该 schema，N/A） |
| C4/C5/C6 | `SKIP [obsolete]`（旧 fcitx5/focusd 单栈路，stock 不判） |
| C7 | `OK [stock]` `osk-stevia` 在跑（pid=2351）、持有 `sm.puri.OSK0`、本 boot 无 `Input method unavailable` |
| C8/C9 | `SKIP [overlay]`（stock 分支不判本地 lfb / `ELDEN_PINYIN_LIMIT` 项） |

汇总 `结果: 单栈成立（FAIL=0 SKIP=6）`，hoststack rc=0。注意此判据只证宿主 OSK/pipe 配置与进程在，**不证键盘弹出或候选上屏**（脚本自身也标注人看判据）。

## 3 pipe 候选后端（窗 2）

窗 1 的 `Pipe command=` 输出带中文括注，首个解析把路径误截为缺失（`window.txt` 中 `HELPER_PATH=MISSING` 为本地解析缺陷，非设备缺件）。窗 2 直接核对 `/usr/local/bin/elden-rime-completer`：

- ELF 64-bit aarch64 PIE、0755（`SIZE=72480 MODE=755`），SHA-256 前缀 `21b8133f75d12bc44a27efb9d112a364`。
- `printf 'nihao\n' | timeout 10 /usr/local/bin/elden-rime-completer` 前 5 行：`你好`、`妳好`、`逆号`、`拟好`、`你`。
- `printf 'ni\n' | ...` 前 5 行：`你`、`拟`、`尼`、`泥`、`呢`。
- `/etc/environment` 无 `ELDEN_PINYIN_LIMIT`（Rime helper 路径不需要该变量）。
- 本地仓留件 `zh-ime/patches/zh-ime-rime-20261123/verify/aarch64/elden-rime-completer` 为 708,448 B、SHA-256 `cd8f7ffc1e90…`，与设备在役件不同；只记录差值，不推断组成或来源。

## 4 结论与未完成

- **宿主侧中文候选链已就绪**：OSK Stevia 在跑并持有 IM 槽；completer=pipe 指向可执行的 Rime helper；非私密拼音输入实出中文候选。结合 [前窗 cell selected/current 核查](droidloom74-ime-selected-20270102.md)，Droidloom 74 的文本输入路径是 host OSK → `zwp_text_input_v3` → headless `HostInputMethod`，**不需要、也不应为此安装 Trime/Fossify 图形 IME**（图形 Android IME 窗口只在 cell 合成器，宿主不可见，见 pitfall #753）。
- **仍未测**：cell 应用文本框中中文候选实际显示、提交上屏、退格与焦点切换/回收。下一步需亮屏交互窗：在 cell 应用的非私密测试输入框持宿主键盘焦点，用宿主 OSK 实打拼音并读回 cell 文本；注入触摸能否到达 OSK layer 存在 [#755](../../phosh/pitfalls/sessions/594-uinput注入触摸到不了宿主OSK层表面.md) 与 [#849](../../device/pitfalls/sessions/849-device-ctl-tap坐标系错-uinput-touch只认VS_W环境变量.md) 两套未复核口径；自动化前须先做落点标定，否则用真手指。任务板 `t-20261226-435c54` 保持待后续上机。
