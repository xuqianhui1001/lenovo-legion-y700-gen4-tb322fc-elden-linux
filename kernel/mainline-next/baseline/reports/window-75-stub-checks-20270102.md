# 7.5 换基窗口 W：角色通知、qcom VBUS 与 battmgr 离线桩复核（2027-01-02）

**三组主机桩全部通过（普通与 `-O` 各 1 遍），固定对象为 W `9766fd32f903`（tree `4f8a1addca9e`）。** 本批只从只读对象库提取 W 的实际函数并用最小桩编译运行；未改内核树或缓存对象，未构建模块、未启动 QEMU/上机、未外发。`repin-6files-audit-20270102` 指出的三个行为差异有正反例证据，但仍不等于真实硬件、调度时序或固件应答已证实。

## 对象与复跑

仓库根执行：

```bash
python3 -IB kernel/mainline-next/baseline/scripts/test-window-75-stubs.py
python3 -IOB kernel/mainline-next/baseline/scripts/test-window-75-stubs.py
```

- 默认读取 `kernel/cache/src/elden-75-window` 的 `9766fd32f9030364d00c436628d95874263870c5`，先核 tree `4f8a1addca9ea51435575daea93e4567894b89ed`；可用 `--tree DIR` 改读现成目录。
- 提取 `core.c` 的 `__dwc3_set_mode` / `__dwc3_queue_mode` / `dwc3_set_mode` / `dwc3_set_role`，`drd.c` 的 `dwc3_usb_role_switch_set` / `dwc3_mux_role_set`，`dwc3-qcom.c` 的 `dwc3_qcom_set_role_notifier`，`qcom_battmgr.c` 的 current-limit helper、USB setter、is_writeable、enable_worker 与 pdr_notify；以 `cc -std=c11 -Wall -Wextra -Werror` 编译。
- 脚本 SHA-256 `4bde62ceca97aeb6901758876541ecc13b2df5dcc3bb288b83db6b64fd202723`；五份 W 源件合计摘要 `6fc288e99cbae87bb8b3d8859966bcc50de9bbfd4319f94fb59bee5a298efee7`。原始输出见[run.txt](artifacts/window-75-stub-checks-20270102/run.txt)。

## 覆盖与结果

| 对象 | 用例 | 观测结果 |
|---|---|---|
| `dwc3` 非 mux 角色切换 | `dwc3_usb_role_switch_set(DEVICE)` 且 glue `pre_set_role` 返回 `-EIO` | setter 仍返回 0；`pre_set_role` 恰 1 次，记录错误 1 次，PM get/put 各 1 次，未调用 `host_exit`；`current_dr_role` 仍 HOST。对应 `drd.c` 改为排队模型后错误不再同步返回调用者。 |
| `dwc3` 非 mux 正常切换 | HOST→DEVICE，glue 成功 | 顺序为 `queue,pm_get,pre_set_role,host_exit,...`；旧角色停机晚于 glue 通知，`set_prtcap` 为 DEVICE，最后 PM put。 |
| `dwc3` 非 mux `set_mode` | 无 role 通知的 `dwc3_set_mode(DEVICE)` | `pre_set_role` 0 次，仍执行 HOST→DEVICE 切换，`requested_role_pending=false`。 |
| mux 同角色同口 | `dwc3_mux_role_set(HOST)` 且当前 desired/active 已经一致 | setter 短路返回 0；无 `queue_work`、无 glue 回调、无 GPIO。 |
| mux 同角色换口 | 当前 HOST 在口 0，改请求口 1 HOST | 顺序 `pm_get,host_exit,check_halted,pre:H,gpio,set_prtcap,phy,phy,host_init,vbus,pm_put`；`pre_set_role` 恰 1 次且参数 HOST，GPIO 切到 1，`active_port=1`，`mux.error=0`。 |
| mux 异角色 | 口 0 HOST→DEVICE | 顺序 `pm_get,host_exit,check_halted,pre:D,set_prtcap,core_reset,vbus,phy,phy,evbuf_setup,gadget_init,pm_put`；未切 GPIO，`pre_set_role` 恰 1 次且参数 DEVICE。 |
| mux glue 失败 | 异角色切换时 `pre_set_role` 返回 `-EIO` | `dwc3_mux_role_set` 返回 `-EIO`；`pre:D` 后未执行 `set_prtcap`，`current_dr_role` 清 0，`mux.error=-EIO`；再次请求直接返回 `-EIO`，不增加 PM 或回调。 |
| mux worker 同角色同口 | 直接运行 `__dwc3_set_mode`，desired==current 且同口、pending=1 | 日志 `pm_get,pre:H,pm_put`；回调恰 1 次，无停机、无 GPIO。 |
| mux 已锁存错误 | `mux.error=-ESHUTDOWN` | 跳过 PM get/put 与 glue 回调，保留原错误值。 |
| `dwc3-qcom` notifier | PM 失败；DEVICE 成功；重复 DEVICE；NONE；HOST | PM 失败返回 `-EIO` 且不改 override/不 put；成功路径每次调用都 PM resume/put 并写 override；重复 DEVICE 不被过滤，累计 override=4、busy=4、put=4。 |
| `dwc3-qcom` 静态 | probe 初始化与 eUSB2 残留 | W 中已无 `current_role`；`dwc3_qcom_vbus_override_enable(qcom, qcom->mode == USB_DR_MODE_PERIPHERAL);` 恰 1 处；`IRQ_TYPE_EDGE_FALLING`/`IRQ_TYPE_EDGE_RISING` 与 `restore_wake_irq_types` 仍在。 |
| `battmgr` SM8750 | 未就绪、负数/非目标属性、GET 负错/正错、DCP、SET 失败、SDP/CDP/PD | `service_up=false` 返回 `-EAGAIN`；校验失败 `-EINVAL`；GET `-EIO` 原样、正数 `-EREMOTEIO`；DCP `-EINVAL` 且无 SET；SET 失败不缓存；三种白名单类型成功后缓存 123；is_writeable 仅目标属性为真。 |
| `battmgr` 非 SM8750 | 同 setter 与 is_writeable | 不再因变体拒绝：`service_up=false` 仍 `-EAGAIN`；就绪时只发一次 SET 并透传 `-ETIMEDOUT`；负数/非目标属性仍 `-EINVAL` 且不发 SET；成功后不置 `current_limit_set`；is_writeable 为真。 |
| `battmgr` 回放 worker | 通知请求失败、无缓存、回放成功、回放遇 DCP 拒绝 | 请求失败只记 error、不调限流 helper；无缓存时不读不写；缓存后断服恢复会再 GET USB_ADAP_TYPE 并 SET 123，CDP 成功无告警，DCP 失败记 warning且不 SET；全程持锁并按路径释放。 |
| `battmgr` pdr_notify | UP / DOWN | UP 置 `service_up=true` 并 schedule；DOWN 清 `service_up=false` 且不再 schedule。 |

## 说明与限制

- 桩只验证从 W 源码提取函数的控制流、返回值、顺序与缓存行为。qcom notifier 测试替换了 `dwc3_qcom_vbus_override_enable`，只核其 enable 参数与 PM 计数，未验寄存器位值。未覆盖 `drd_work` 在真实工作队列上的异步时序、多核并发、`service_up` 在锁外检查与 teardown 的竞态窗口、真实固件应答长度/属性解析、GPIO/PHY/PM Runtime 硬件、eUSB2 中断以及 USB 角色切换实体行为。
- `qcom_battmgr_request_property` 在主机桩中被替换，因此固件应答 `-EPROTO`/`-EREMOTEIO` 的生成路径不在本脚本内；本脚本验证的是 setter/回放层对其返回值与 `service_up` 的处理。该边界沿用既有 [port-test.py.txt](../../../build/reports/artifacts/window-75-f69035c/port-test.py.txt) 的主机桩范围。
- 未改 `kernel/cache/src/elden-75-window`、`kernel/usb/`、`kernel/power/`、任何已投递快照或签收；未启动 W 试迁树。条件项 `t-20270102-107964` 仍保持 `[需后续上机]`，真机验证须另获窗口，不以本轮离线结果代签。
- 下一步仍是 [进度与下一步](../README.md)：固定新目标 SHA、重放系列并复核成品与 QEMU，再由获授权窗口按[6 缺行审定](repin-6files-audit-20270102.md)的判据做真机核验。
