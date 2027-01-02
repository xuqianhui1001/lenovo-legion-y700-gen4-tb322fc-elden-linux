# 主线 7.5 换基：replay-stable-merge-gate 6 缺行文件逐 hunk 审定（2027-01-02）

**结论：在只读对象库 `kernel/cache/src/elden-75-window` 上复跑双向保留门，结果与既有记录一致：17 个交叉文件中 11 个保行、6 个缺行，`rc=1`。6 个文件共缺 21 个行实例（我方 16、上游 5），全部落在两枚窗口替换件（#9 USB、#11 电池）与上游 A→T 角色通知/通用限流改写的交界处；逐 hunk 阅读未发现未被解释的整段丢失。存在需复核的行为差异（非 mux `pre_set_role` 错误不再返回调用者、qcom notifier 不再缓存/过滤角色、battmgr 取消 SM8750-only 可写限制），已列判据，交给 t-20270102-107964 做离线/后续上机验证。本批只读核对，未改内核树，未启动 W 上机、未重编、未外发。**

## 1. 固定对象与复跑

| 角色 | commit | 说明 |
|---|---|---|
| A 原上游 | `8e6c3adc3a617e5bc13163945af4cbece30ee0f3` | 原父树基点 |
| D 日用对照 | `69c52fc0380212b626d5ee5d3fe4b1ee96a75790` | A + v3 + 26 枚 |
| T 7.5 窗口 | `f69035c81d74357401522b7e4275fa6d7f482a85` | A 后 3,271 提交的固定上游对照 |
| W 窗口产物 | `9766fd32f9030364d00c436628d95874263870c5` | T + v3 + 23 原件 + #9/#11 替换件；tree `4f8a1addca9ea51435575daea93e4567894b89ed` |

只读复跑命令（仓库根）：

```sh
export GIT_NO_LAZY_FETCH=1 GIT_NO_REPLACE_OBJECTS=1
python3 -B kernel/build/scripts/replay-stable-merge-gate.py \
  --tree kernel/cache/src/elden-75-window \
  --our-base 8e6c3adc3a617e5bc13163945af4cbece30ee0f3 \
  --our-head 69c52fc0380212b626d5ee5d3fe4b1ee96a75790 \
  --new-base f69035c81d74357401522b7e4275fa6d7f482a85 \
  --merged 9766fd32f9030364d00c436628d95874263870c5
# 预期 6 个文件缺行，rc=1
```

门只查“新增行存在性”，不判位置/语义；精确行比较会把缩进、参数名或注释措辞差异报成缺行，所以下表同时给出 W 中的实际代码。原始门输出与逐 hunk 行清单见 [gate.txt](artifacts/repin-6files-audit-20270102/gate.txt) 与 [missing-lines.tsv](artifacts/repin-6files-audit-20270102/missing-lines.tsv)。窗口历史构建/QEMU 记录见 [window-75-f69035c host.txt](../../../build/reports/artifacts/window-75-f69035c/host.txt) 与 [vk216-window-75](../../../build/reports/vk216-window-75-20261231.md)，本轮未重跑构建或 QEMU。

## 2. 六文件总表

| 文件 | 缺行 | 来源补丁/上游变更 | T/W 处置 | 风险判读 | 后续验证判据 |
|---|---|---|---|---|---|
| `drivers/usb/dwc3/core.c` | 上游 2 | A→T 上游角色通知延后（关联 `71854c6951d9`） | **有意改写**：W #9 加 `&& !mux`、错误保存并 `goto out`；mux 在另一路径通知 | 中：mux 通知晚于 T；非 mux 错误只记日志不返回 | 桩记录 pre_set_role 次数/参数/顺序；非 mux 失败注入；mux 换口/换角色仅停机检查后一次通知；后续真机休眠拔插/双口 |
| `drivers/usb/dwc3/core.h` | 我方 1 | 本地 #9 [daily 0001](../../../usb/patches/daily-elden-20261230T044140Z/H05/0001-dual-role-ucsi.patch) | **上游+替换件措辞等价**：W 注释拆成 T 的两行 + 返回契约；`int (*pre_set_role)` 在 W | 低：纯注释措辞 | 静态核 W 保留 `int (*pre_set_role)` 与返回零/负错误契约；W 历史编译已列出 `core.o` |
| `drivers/usb/dwc3/drd.c` | 我方 1 | 本地 #9 同件 | **有意替换**：T/W `usb_role_switch_set` 改排队 `dwc3_set_role`；mux 用 `queue+flush` 并回读 `mux->error` | 中：非 mux 调用者不再同步返回 `pre_set_role` 错误（D 返回，W/T 返回 0） | 桩注入非 mux glue 失败确认返回 0 且日志报错；mux 失败确认返回负值；后续真机查失败隔离/恢复 |
| `drivers/usb/dwc3/dwc3-qcom.c` | 上游 1 | A→T 角色通知注释（同批 `71854c6951d9` 关联） | **有意替换**：#9 删 `current_role` 缓存/赋值，notifier 每次按 `next_role` 调 VBUS override；保留 eUSB2 唤醒 | 中：同角色重复通知多一次 PM get/put 与 override 写；probe 初始 override 仅 `PERIPHERAL` 置位 | 桩按 HOST/DEVICE/NONE 调用核 override 位与返回值；重复同角色；三种 dr_mode probe；后续真机核 VBUS/eUSB2 休眠唤醒 |
| `drivers/usb/roles/class.c` | 我方 3（2 个 hunk） | 本地 #9 同件 | **上游等价替代**：A→T 已把 registered 检查移入锁并用 `goto unlock`；W 保留 #9 endpoint 查找，T 还在 unregister 加锁 | 无：错误码/锁语义相同，unregister 同步更强 | 静态核 W 三处锁内检查；离线并发桩 set/get 与 unregister 同时跑，确认成对解锁、返回 `-EOPNOTSUPP`/`USB_ROLE_NONE` |
| `drivers/power/supply/qcom_battmgr.c` | 我方 11 + 上游 2 | 本地 #11 [daily 0003](../../../power/patches/daily-elden-20261230T044140Z/H05/0003-sm8750-battmgr.patch) + A→T `be5e7367bceb` | **有意替换 + 等价保留**：W #11 保留 SM8750 校验/应答/缓存回放，取消 SM8750-only；非 SM8750 保留上游通用 setter，缩进致逐行判缺 | 中：非 SM8750 由 `-EOPNOTSUPP` 变可写并直发 SET；`service_up` 检查移到锁外，与 teardown 有窗口（`request()` 另有 `client_gone`） | 主机桩覆盖 SM8750 成功/拒绝/失败不缓存、service_up、非 SM8750 直发 SET、回放 worker；后续真机核 500mA 成功/断服/100 被拒/恢复重发与固件应答 |

## 3. 逐文件、逐 hunk

缺失行以下均按 `git diff A D -- <file>`（我方）或 `git diff A T -- <file>`（上游）的 `+` 行对比 W 树多集得到；hunk 头保留原编号。

### 3.1 `drivers/usb/dwc3/core.c`（上游缺 2 行）

hunk：`@@ -169,15 +195,23 @@ static void __dwc3_set_mode(struct work_struct *work)`

```c
	if (notify_glue)
		dwc3_pre_set_role(dwc, requested_role);
```

- 来源：A→T 上游 7.5 窗口的角色通知延后（DWC3 延后角色通知，关联 [71854c6951d9](../../../build/reports/vk216-window-75-20261231.md)；浅历史只有合并快照，提交号来自既有查证记录）。
- W 实际（[W #9 替换件](../../../usb/patches/window-75-f69035c/0009-dual-role-ucsi.patch)）：
  - 非 mux：`if (notify_glue && !mux) { ret = dwc3_pre_set_role(dwc, requested_role); if (ret) { dev_err(...); goto out; } }`，保留上游“在 drd_work 内、同模式提前退出前通知”的语义并补错误处理。
  - mux：先取 `mux_port/mux_role`；同角色同口走 `if (mux) ret = dwc3_pre_set_role(dwc, mux_role);`；异角色/换口在 `dwc3_host_exit()/dwc3_gadget_exit()` 以及 `dwc3_check_halted()` 之后调用 `dwc3_pre_set_role(dwc, mux_role)`。
- 风险/判据：mux 下通知时机较 T 晚到旧控制器停机之后（这是 #9 的刻意顺序）；典型 mux 路径 `notify_glue` 不走该分支，若未来同时存在 extcon/普通 role_switch 与 mux 需复核 `requested_role` 是否被 `mux_role` 覆盖。**判据**：离线桩对非 mux 角色切换/失败注入查 `pre_set_role` 调用与错误路径；mux 同角色换口、异角色切换、同角色不换口分别确认回调一次、参数为选中角色、先停机后通知；后续 t-20270102-107964 上机验休眠拔插与双口切换。

### 3.2 `drivers/usb/dwc3/core.h`（我方缺 1 行）

hunk：`@@ -1001,14 +1001,34 @@ struct dwc3_scratchpad_array {`

```c
 * @pre_set_role: Prepare a role transition; return zero or a negative error
```

- 来源：本地 #9 daily `H05/0001-dual-role-ucsi.patch`（把 `pre_set_role` 改为返回 int 并更新内核文档）。
- W 实际：T 已把注释改为 `@pre_set_role: Notify glue of role switch notifications, called from / drd_work so that it does not run during system sleep`；W #9 追加 `Return zero on success or a negative error on failure.`，且 `int (*pre_set_role)(...)` 与 `static inline int dwc3_pre_set_role()` 均在 W。逐行门因 D 的原句被拆分改写而报缺。
- 风险/判据：无行为变化。**判据**：静态断言 W 的 `struct dwc3_glue_ops` 与 inline 包装仍为 int 返回并保留契约；W 历史 `.config`/build.log 已编过 `core.o`、`drd.o`、`dwc3-qcom.o`。

### 3.3 `drivers/usb/dwc3/drd.c`（我方缺 1 行）

hunk：`@@ -468,7 +470,9 @@ static int dwc3_usb_role_switch_set(struct usb_role_switch *sw,`

```c
	ret = dwc3_pre_set_role(dwc, role);
```

- 来源：本地 #9 daily 同件（原来同步调用 `dwc3_pre_set_role()` 并把错误返回给 `usb_role_switch_set_role()` 调用者）。
- W 实际：采用 T 的 `dwc3_set_role(dwc, mode, role); return 0;`，角色通知进入 `system_freezable_wq` 的 `drd_work`；mux 另由 `dwc3_mux_role_set()` 在 `mux->lock` 下 `queue_work()+flush_work()` 后返回 `READ_ONCE(mux->error)`。因此 D 的那一行在 T/W 被上游排队模型替代，而不是丢失。
- 风险/判据：**非 mux** 角色切换中 glue 的 `pre_set_role` 失败现在只在 worker 打 `role notification failed` 日志，调用者拿到 0；D 原本会同步返回负错误。这是相对 D 的语义变化（与采纳上游 T 一致），本板 mux 路径仍能经 `mux->error` 返回。**判据**：桩让非 mux glue 返回 `-EIO`，断言 `usb_role_switch_set_role()` 返回 0、日志有错误、无状态机继续错误；mux glue 返回错误时断言 setter 返回同负值且后续请求被拒绝；后续上机验证失败后角色/端口隔离与恢复。

### 3.4 `drivers/usb/dwc3/dwc3-qcom.c`（上游缺 1 行）

hunk：`@@ -578,10 +661,7 @@ static void dwc3_qcom_set_role_notifier(struct dwc3 *dwc, enum usb_role next_rol`

```c
	/* Role changes are serialized by dwc->mutex in drd_work */
```

- 来源：A→T 上游 7.5 窗口（角色通知延后后，把旧注释“callback protected internally by mutex lock”改成 drd_work 序列化说明；与 `71854c6951d9` 关联）。
- W 实际：[W #9 替换件](../../../usb/patches/window-75-f69035c/0009-dual-role-ucsi.patch) 删除 `qcom->current_role` 字段、probe 缓存初始化与赋值，并把 notifier 重写为：
  `ret = pm_runtime_resume_and_get(qcom->dev); if (ret < 0) return ret; dwc3_qcom_vbus_override_enable(qcom, next_role == USB_ROLE_DEVICE); ...; return 0;`
  probe 改为 `dwc3_qcom_vbus_override_enable(qcom, qcom->mode == USB_DR_MODE_PERIPHERAL);`。T 的 eUSB2 唤醒中断类型/IRQ 恢复代码在 W 中保留。
- 风险/判据：行本身是注释，但 W 的 notifier 行为差异真实存在：T 会因 `current_role == next_role` 提前返回；W 每次通知都会 PM resume/put 并重写 override，且初始 OTG/HOST 的 override 置位条件较 T 简化。**判据**：离线桩对 HOST/DEVICE/NONE 及重复同角色调用核 override 位、PM 引用计数与 errno；probe 三种 `dr_mode` 与 eUSB2 中断静态验证；后续上机核双口 VBUS override、同角色换口、休眠唤醒与 IRQ 类型恢复。

### 3.5 `drivers/usb/roles/class.c`（我方缺 3 行，2 个 hunk）

hunk 1：`@@ -79,10 +79,11 @@ int usb_role_switch_set_role(struct usb_role_switch *sw, enum usb_role role)`

```c
		mutex_unlock(&sw->lock);
		return -EOPNOTSUPP;
```

hunk 2：`@@ -107,10 +108,14 @@ enum usb_role usb_role_switch_get_role(struct usb_role_switch *sw)`

```c
		mutex_unlock(&sw->lock);
```

- 来源：本地 #9 daily 同件（把 `!sw->registered` 检查从锁外移入 `sw->lock`，失败时解锁并返回）。
- W 实际：A→T 上游已独立做了同一修复，写法是 `if (!sw->registered) { ret = -EOPNOTSUPP; goto unlock; }` / `role = USB_ROLE_NONE; goto unlock;`，并在 `usb_role_switch_unregister()` 增加 `mutex_lock()` 后置 `registered=false` 再解锁（等待在途 set/get）。W 采用 T 实现，同时保留 #9 的 endpoint 查找 `usb_role_switch_at_endpoint()`。
- 风险/判据：无功能退化，统一解锁且 unregister 锁更强。**判据**：静态核 W 的 set/get/unregister 均在锁内检查 `registered`；离线并发桩在 set/get 同时 unregister，确认不泄漏锁、返回 `-EOPNOTSUPP`/`USB_ROLE_NONE`、无 UAF；W 历史 build.log 已编过 `drivers/usb/roles/class.o`。

### 3.6 `drivers/power/supply/qcom_battmgr.c`

#### 我方 hunk（缺 11 行）

hunk：`@@ -1044,6 +1067,67 @@ static int qcom_battmgr_usb_get_property(struct power_supply *psy,`

来源：本地 #11 [daily 0003](../../../power/patches/daily-elden-20261230T044140Z/H05/0003-sm8750-battmgr.patch)（新增 `qcom_battmgr_set_usb_current_limit()`、SM8750-only `qcom_battmgr_usb_set_property()` 与 `qcom_battmgr_usb_is_writeable()`）。W 采用 [窗口 #11 替换件](../../../power/patches/window-75-f69035c/0011-sm8750-battmgr.patch)，逐行对应如下：

| 缺失行（D 原文） | W/T 实际 | 判读 |
|---|---|---|
| `const union power_supply_propval *val)` | `... *pval)` | 参数名不同，类型/顺序等价 |
| `if (battmgr->variant != QCOM_BATTMGR_SM8750)` / `return -EOPNOTSUPP;` | 删除该限制；`if (battmgr->variant == QCOM_BATTMGR_SM8750) helper(...) else 直接 request_property(...)` | **有意取消**：窗口 #11 让所有变体走上游通用 setter，只对 SM8750 保留额外校验/缓存；非 SM8750 由拒绝变可写 |
| `if (psp != POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT \|\| val->intval < 0)` | 原样保留，仅 `val`→`pval` | 保留参数校验 |
| `if (!battmgr->service_up) {` / `ret = -EAGAIN;` | T/W 在加锁前 `if (!battmgr->service_up) return -EAGAIN;` | 错误码相同；检查从锁内移到锁外（`client_gone`/`request()` 另有锁内检查），留下与 teardown 的短窗口，需验证 |
| `ret = qcom_battmgr_set_usb_current_limit(battmgr, val->intval);` | SM8750 分支调用同一 helper（仅 `pval` 名字） | 保留 SM8750 路径；其他变体走上游直接 SET |
| `battmgr->usb.requested_current_limit = val->intval;` / `battmgr->usb.current_limit_set = true;` | `if (!ret) { requested_current_limit = pval->intval; current_limit_set = true; }`（仅 SM8750） | 成功才缓存，保留 #11 的回放语义 |
| `return battmgr->variant == QCOM_BATTMGR_SM8750 &&` / `psp == POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT;` | `return psp == POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT;` | **有意取消**变体限制，所有变体该属性可写；回调对非 SM8750 的 `BATTMGR_USB_PROPERTY_SET` 仍按 T 设 `error=0` |

风险：除 `service_up` 锁序外，行为差异集中在“其他变体现在可写输入限流”，这是 #11 替换件的明确设计（复用上游 `be5e7367bceb`），但对 D 的旧调用方是行为变化；SM8750 的 `GET USB_ADAP_TYPE` + SDP/CDP/PD 白名单、应答校验（`-EPROTO`/`-EREMOTEIO`）和 `current_limit_set` 回放仍在。

#### 上游 hunk（缺 2 行）

hunk：`@@ -1066,6 +1151,33 @@ static const struct power_supply_desc sc8280xp_usb_psy_desc = {`

```c
	ret = qcom_battmgr_request_property(battmgr, BATTMGR_USB_PROPERTY_SET,
					    USB_INPUT_CURR_LIMIT, pval->intval);
```

- 来源：A→T 上游 7.5 窗口通用 USB 限流 setter（[be5e7367bceb](../../../build/reports/vk216-window-75-20261231.md)；既有转录见 [upstream patch](../../../power/drafts/charger-icl-20261125/upstream-be5e7367bceb.patch)）。
- W 实际：非 SM8750 `else` 分支保留同一调用，只是缩进多一层（`ret = qcom_battmgr_request_property(battmgr, BATTMGR_USB_PROPERTY_SET,` 行相同，续行多一个 tab）；SM8750 分支在 helper 先 `GET USB_ADAP_TYPE` 校验 SDP/CDP/PD 后执行同一 `SET USB_INPUT_CURR_LIMIT`。故上游通用能力未丢，精确行门因缩进与分支包装报缺。
- 风险/判据：低；非 SM8750 调用语义等价，SM8750 额外校验是 #11 既有保留。**判据**（离线主机桩优先，复跑既有 [port-test 记录](../../../build/reports/artifacts/window-75-f69035c/port-test.py.txt) 并补覆盖）：SM8750 三种 SDP/CDP/PD 成功缓存、DCP 拒绝无 SET、失败不缓存、`service_up=false` 返回 `-EAGAIN`、负数/非目标属性 `-EINVAL`、`is_writeable` 真；非 SM8750 只发一次 `SET USB_INPUT_CURR_LIMIT` 并透传错误；固件应答长度/属性错误 `-EPROTO`、result 非零 `-EREMOTEIO`；回放 worker 断服后重发已成功限流；后续真机按 [icl-replay 判据](../../../reliability-next/charge-limit/reports/icl-replay-decision-20261231.md)核 500 mA 成功→断服→100 被拒→恢复重发，不把缓存当实际电流。

## 4. 复核边界与下一步

- 本次只读 `kernel/cache/src/elden-75-window` 的 A/D/T/W 对象；没有改 `kernel/usb/`、`kernel/dwc3/`、`kernel/build/`、缓存树或任何已投递快照；没有设备/租约/上机，没有验证 W 的 QEMU/实机，只引用既有 [host.txt](../../../build/reports/artifacts/window-75-f69035c/host.txt) 的历史编译与端口桩记录。
- 该对象库为 16 个快照提交的浅历史，`git log A..T -- <file>` 只返回合并快照，无法从本地对象拆出每个上游 commit；上游来源以 `A→T` diff 与仓库既有查证记录交叉标注，不把合并提交当作 `Fixes:`。
- 双向保留门是弱判据且按精确行匹配，不能替代语义审阅；本报告已把 21 个缺行实例逐 hunk 归因，仍不能证明所有窗口行为等价。特别是 3.1/3.3 的 mux 与非 mux 错误/时序差异、3.4 的 notifier 重复通知与初始化差异、3.6 的非 SM8750 可写域变化，均应由 t-20270102-107964 在离线桩/QEMU 或后续获授权的真机窗口按上表判据核验。
