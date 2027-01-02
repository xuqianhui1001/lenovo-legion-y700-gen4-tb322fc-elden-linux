# Droidloom 74 选中/当前 IME 只读核查（2027-01-02，Android 17）

**1 个完成窗，2 孔读全：Android 17 pull 下 `selected` 与 `current` 均读到，且都等于默认 IME。** 中文候选、上屏、退格和焦点切换**未测**。脱敏原始证据 [window.txt](artifacts/droidloom74-ime-selected-20270102/window.txt)，两个本地脚本前置错误见 [pre-attempts.txt](artifacts/droidloom74-ime-selected-20270102/pre-attempts.txt)。

## 窗与门禁

[15:55:26–27 UTC](artifacts/droidloom74-ime-selected-20270102/window.txt#L1-L21) 单窗 `dev-lease run elden:droidloom74-ime-ro -s y700 --mode exclusive --wait 60 --ttl 10m -- …`，租约前台持 `DEVICE_LOCK_HELD=1`、fd9/桥锁，`SERIAL=HA2EXB0E`。首步 [device-ctl `who`](../../device/scripts/device-ctl)（PATH 隔离工作站 adb）回 `TB322FC/elden`、`host=elden`、Linux `_b`、`无 adb 命令`。前后均核：DT `lenovo,elden`+`qcom,sm8750`、UTS `7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb`、ROOT `/dev/sda17`、`Active slot: _b`、同一 boot 摘要 `17a5bfb504625278`、`DSI-1 dpms=Off`、背光 `bl_power=4` 且 1 个。退出回读 `leased=0 free=1 leases=0 queue=0`；工作站临时命令日志已删。

## cell 读数

设备侧只查既有 adb 服务与状态，不启动/重连 adb、不落 complete dump、不上传/不改配置/不启停服务/不唤屏/不输入。

| 项 | 本次读数 |
|---|---|
| 既有 adb 服务 | `adb` comm 1 个；5037 仅 IPv4 回环监听 1 个、其他 0；监听归属 adb owner 1；`host:devices-l` 仅 `10.177.0.2:5555` `device`、transport ID 1 |
| Android 版本 | release **17**，SDK **37** |
| 默认 IME | `com.android.droidloom.ime/.HostInputMethod` |
| 可用 IME 列表 | `org.fossify.keyboard/.services.SimpleKeyboardIME`、`com.android.droidloom.ime/.HostInputMethod` |
| `dumpsys input_method` 过滤字段 | `UserId=0`；`mSelectedImeId=com.android.droidloom.ime/.HostInputMethod`；`mCurImeId=com.android.droidloom.ime/.HostInputMethod`（同值出现两次，解析器去重） |
| [解析器](../../ime/scripts/parse-droidloom-ime.py) `--json` | `[{"user":0,"selected":"com.android.droidloom.ime/.HostInputMethod","current":"com.android.droidloom.ime/.HostInputMethod"}]`（rc=0） |

结论：在本次读数时刻，用户 0 的系统选中绑定（`mSelectedImeId`）与当前连接（`mCurImeId`）一致，均为 `HostInputMethod`，也与默认设置一致。A17 实际字段名命中 `mSelectedImeId`/`mCurImeId`；上一窗过滤只查 `mSelectedMethodId`/`mCurId` 等旧键名，零匹配由此得到实机解释，不再是推断。旧 `mSelectedImeId` 同名键与本窗一致。

## 边界与未完成

- 只证明**字段级绑定**一致；未读取/未保存完整 dump（cell 端按已知键名和 `UserId=` 提取有界 token 后传输，再交本地解析器校验）。
- 未测中文候选、提交上屏、退格、焦点切换，也未有文本输入；`mInputShown`/候选状态未读取。`t-20261226-435c54` 保持待后续上机，下一步另开交互窗，按任务板 `t-20261226-435c54` 验收用非私密测试串做实际输入并回收 IME 状态。
- 首两个前置尝试均为本地脚本缺陷（`who` 输出字符串误判；`host:devices-l` 少读前置 `OKAY`），未执行 cell shell，租约均已释放；最终窗一次完成。
