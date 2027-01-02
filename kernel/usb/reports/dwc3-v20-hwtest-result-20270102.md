# dwc3 v20 WP3 硬件验证结果（2027-01-02）

> 性质：**真实 Y700 Gen4（SM8750）双口物理插拔实测**（b 槽闸 `fb-boot.sh` RAM 启动两次，零刷写 boot/GPT/固件；
> 两次均已 reboot 回生产核 vk189，pstore=0）。工具链与离线/QEMU 状态见
> [dwc3-v20-20270102/README.md](../../dwc3/usb/drafts/dwc3-v20-20270102/README.md) 和
> [dwc3-v20-hwtest/README.md](../scripts/dwc3-v20-hwtest/README.md)。
> **WP3 结论：13/13 PASS**（两个可信单 boot_id 会话合并，报告逐项标注证据来源）。
> 未发信；未签 DCO；已发 v19 与本地 S1 保持原样；`v20-0000-cover-letter.patch` 的
> `@@V20_HWTEST_PENDING@@` 占位保留未动，实测段成品在
> [cover-letter-snippet.txt](artifacts/dwc3-v20-hwtest-20270102/cover-letter-snippet.txt) 供人工审阅后填入。

## 1. 实测件（候选包指纹）

- 源码：`gregkh/usb` `usb-testing` = `4282ca8931bb8199f569bb2bb46752b22b6b31f4` + v20 4 枚
  （[dwc3-v20-20270102](../../dwc3/usb/drafts/dwc3-v20-20270102/)）+ WP3 板级 DTS
  （[board-dts-4282ca89.patch](../scripts/dwc3-v20-hwtest/board-dts-4282ca89.patch)）。
- Kconfig：`hwtest.fragment` 含 `bdc91a9cf2` 补充的 `# CONFIG_QCOM_WDT is not set` 与
  `# CONFIG_ARM64_BTI_KERNEL is not set`（SM8750 Secure Boot 下 `watchdog@16410000` MMIO 读会触发 PSHOLD 复位；
  BTI 与 vk189/v19 对齐），以及关键驱动全 `=y`、`KPROBES=y`/`KRETPROBES=y`/`KPROBE_EVENTS=y`。
- 实际 RAM 启动的候选包（`device/out/dwc3-v20-hwtest/bundle/`，已过 `SHA256SUMS` 校验）：

| 件 | 大小 / 数量 | sha256 |
|---|---|---|
| `boot-elden-dwc3v20-hwtest.img`（header v2，UTS `7.4.0-dwc3v20-hwtest+`） | 86,773,760 B | `154ecb3ce032e66c05f985f977b342b5b5ea6dbc1d457828a2fa22eb36d4453e` |
| `modules-7.4.0-dwc3v20-hwtest+.tar.gz` | 1,523 个 `.ko` | `45b4d8a452d9fcfd3fa4641e9c819265bbcb457f8404c08cecf6135a4ec842c6` |
| `sm8750-lenovo-elden.dtb` | 156,652 B | `c79eb136821a54c32643297323b94841e7fcf9136b51cc330153e2a6722078e6` |
| `ramdisk-vk181-working.cpio.gz` | — | `3282ae6c0c4dbf2de55ad1be3b04f9a4ec1db9478ce2b8c6b1c5b38cf9b0706e` |

- 构建前置均已验证：`System.map` 18/18 非内联 kprobe/kretprobe 符号断言 PASS；板 DTB 图审计
  （`hs-mux-h2-dtb.py`，7 条互指边，无 `port-select-gpios`）PASS；`dt_binding_check` +
  `hs-mux-schema-test.py --board` 8/8 PASS；QEMU 全链 **FULL-CHAIN PASS (4/4)**（13 s）；
  `dwc3-v20-hwtest-selftest.py` 13/13 case PASS。
- 工具链提交：`70416ab6e4`（整套工具链/候选包装脚本）、`4ce35da534`（补测合并 `--merge-run`、
  deploy/boot UX 修复 + 实时 `REATTACH` 看板）、`bdc91a9cf2`（hwtest.fragment WDT/BTI 修正）。

## 2. 两次真实插拔会话（均单 boot_id）

| 会话 | boot_id | watch 行数 / 跨度 | 独立判据 | 说明 |
|---|---|---|---|---|
| 第一次完整窗口（归档 `supplement1-c1326cc7`） | `c1326cc7-70ee-44aa-988b-57bffcddcd69` | 423 行 / 232.98 s | 11/12（仅缺 C5c；C7 在该次独立评估时为 SKIPPED，收尾已补测恢复） | 四格单口枚举全部取得；L→S / S→L 各 3 次顺次换口；4 个双伙伴重叠窗口、**5 次 `usb_hs_mux_set_role() -> -EBUSY (-16)`**；3 个重叠窗口活动口零扰动；两次“拔原活动口后等待口不自动接管”（续插 6.5 s / 10.9 s 仍保持 `gpio29=out low`）；最后重插了原活动口 port0 而非被阻塞口，故 C5c 缺“peer 独立拔出后重新插入接管” |
| 补充窗口（归档 `primary-ce8b8eb6`） | `ce8b8eb6-e4e2-4773-acc2-8d7749907265` | 181 行 / 100.3 s | 11/13（缺 C1S / C2L，由第一次窗口合并；C5c/C7 本会话 PASS） | 定向补齐 C5c：port0 device 活跃时短边 port1 OTG 接入 → 2 次 `-EBUSY (-16)`；拔掉 port0 后 port1 保持 `gpio29=out low`、`udc=not attached` 约 14.8 s 不自动交接；port1 独立拔出（`role=NONE`）后重新插入短边同一口 → `gpio29=out high`、`mux_gpio_set state=1`、xHCI 枚举 `1-1(24a9:205a@480)`，完成接管；同时补齐 C1L、C2S、双向顺次换口、稳定性与恢复 |

合并后（`verdict.json` / `merged-report.md`）：**PASS (13/13)**；跨两会话可信来源合并的判据为
`C1S_short_device`、`C2L_long_host`（来自第一次窗口），其余 11 项在补充窗口直接 PASS。

## 3. 验收矩阵（合并 13/13 PASS）

| Check | Verdict | 证据摘要 |
|---|---|---|
| `V0_identity` | PASS | UTS=`7.4.0-dwc3v20-hwtest+`；每个会话均单一 boot_id；3 个 usb_role switch（`a600000.usb-role-switch`、`usb-hs-mux-port0/1-role-switch`）`waiting_for_supplier=0`；`/sys/class/mux/muxchip0` 在；`kallsyms` 含 `usb_role_switch_register_group` |
| `C1L_long_device` | PASS | port0 device：73 samples，`gpio29=out low`、UDC `configured`/`high-speed` |
| `C1S_short_device` | PASS | port1 device：7 samples，`gpio29=out high`、UDC `configured`/`high-speed`（第一次窗口 `c1326cc7`） |
| `C2L_long_host` | PASS | port0 host：47 samples，`gpio29=out low`，xHCI 枚举 `2-1(24a9:205a@5000)`（SuperSpeed U 盘，第一次窗口） |
| `C2S_short_host` | PASS | port1 host：22 samples，`gpio29=out high`，xHCI 枚举 `1-1(24a9:205a@480)`（high-speed U 盘） |
| `C3_gpio29_tracking` | PASS | 两会话 GPIO29 共 8 次 `out low`/`out high` 翻转，稳态矛盾 0 |
| `C4_swap_long_to_short` | PASS | 洁净 `port0 -> 全拔(detach) -> port1` 顺次换口（补充窗口 1 次 + 第一次窗口 3 次） |
| `C4_swap_short_to_long` | PASS | 洁净 `port1 -> 全拔(detach) -> port0` 顺次换口（补充窗口 1 次 + 第一次窗口 3 次） |
| `C5a_overlap_ebusy` | PASS | 双伙伴重叠窗口共 5 个，kretprobe 捕获 **7 次** `usb_hs_mux_set_role() -> -EBUSY (-16)`（第一次 5 次 + 补充 2 次） |
| `C5b_overlap_undisturbed` | PASS | 重叠期间活动口会话零扰动（UDC `configured` 保持、`gpio29` 不翻转） |
| `C5c_no_live_handover` | PASS | 原活动口拔出后等待口未自动抢占（`gpio29` 维持、无 UDC/枚举）；等待口独立 detach 再 reattach 后成功接管（`gpio29` 翻转 + U 盘枚举） |
| `C6_stability` | PASS | 两会话均 0 panic / Oops / BUG；0 非显示栈 WARNING；0 usb-hs-mux/dwc3 error；预期显示栈 `drm_crtc_wait_one_vblank` WARN 226+111=337 条；良性 `request ... was not queued to ep3in` 4+1=5 次（各对应 device 口拔出） |
| `C7_production_recovery` | PASS | 已 reboot 回生产核 `7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb`（最新 boot_id `780817b5-d255-403c-b6c3-d72a522dd555`，第一次恢复为 `5a434497-...`）；Active slot `_b`；`pstore_count=0`；device-lock free |

## 4. kprobe / kretprobe 遥测（两会话合并，468 events / 33 组）

17 个探针（14 entry + 3 kretprobe）在两会话中全部注册成功并命中：

| 探针 | 第一次 | 补充 | 合计 |
|---|---:|---:|---:|
| `usb_hs_mux_set_role` / `_ret` | 38 / 38 | 12 / 12 | 50 / 50 |
| `usb_role_switch_set_role` / `_ret` | 68 / 68 | 22 / 22 | 90 / 90 |
| `mux_control_deselect` | 6 | 2 | 8 |
| `mux_control_select_delay` / `_ret` | 6 / 6 | 2 / 2 | 8 / 8 |
| `mux_gpio_set` | 6 | 2 | 8 |
| `dwc3_set_role` | 30 | 10 | 40 |
| `__dwc3_set_mode` | 25 | 9 | 34 |
| `dwc3_qcom_set_role_notifier` | 25 | 9 | 34 |
| `dwc3_gadget_exit` / `dwc3_gadget_init` | 5 / 5 | 1 / 1 | 6 / 6 |
| `dwc3_host_exit` / `dwc3_host_init` | 5 / 5 | 1 / 1 | 6 / 6 |
| `dwc3_set_prtcap` / `dwc3_core_soft_reset` | 10 / 10 | 2 / 2 | 12 / 12 |
| `-EBUSY (-16)` 返回（`usb_hs_mux_set_role_ret`） | 5 | 2 | **7** |

## 5. 证据归档与复现

- 仓库归档：`kernel/usb/reports/artifacts/dwc3-v20-hwtest-20270102/`
  - `merged-report.md`、`verdict.json`、`cover-letter-snippet.txt`
  - `primary-ce8b8eb6/`（补充会话原始 `baseline.txt`、`watch.tsv`、`kprobe.log`、`kprobe-setup.log`、
    `dmesg-full.txt`、`dmesg-filtered.log`、`dmesg-stats.txt`、`events.log`、`progress.{txt,json}`、`recovery.txt`）
  - `supplement1-c1326cc7/`（第一次完整会话完整同套日志）
- 本机 `device/out/dwc3-v20-hwtest/runs/` 保留同内容原始收割目录与 `20270102T143821Z` 合并评测产物。
- 复现命令（均相对仓库根）：
  1. `kernel/usb/scripts/dwc3-v20-hwtest.sh prepare`（重建候选包 + DTB/schema/QEMU 门禁）
  2. `kernel/usb/scripts/dwc3-v20-hwtest.sh deploy`（一次性写 `/lib/modules/<UTS>` + UTS 守卫采集服务）
  3. `SER=HA2EXB0E kernel/usb/scripts/dwc3-v20-hwtest.sh boot`（b 槽闸 RAM 启动，零刷写）
  4. 自主插拔后插回长边 NCM 线 `ssh root@192.168.7.1 'sync; systemctl reboot'` 回生产核
  5. `kernel/usb/scripts/dwc3-v20-hwtest.sh collect`（或缺项补测后加 `--merge-run <前次run目录>`）

## 6. 未做 / 剩余人工门

- **WP4（未执行，需用户本人）**：审阅 [cover-letter-snippet.txt](artifacts/dwc3-v20-hwtest-20270102/cover-letter-snippet.txt)
  后替换 `v20-0000-cover-letter.patch` 的 `@@V20_HWTEST_PENDING@@`；为 4 枚 v20 补丁签署本人
  `Signed-off-by`；跑 `send-gate.sh check` 并在明确确认收件人/定稿后经 `send-gate.sh send --yes` 发送。
  本轮未发任何邮件、未代签 DCO。
- 本机 `device/out/dwc3-v20-hwtest/` 产物为 gitignore，证据已按上文归档进 `kernel/usb/reports/artifacts/`。
- 已知非阻断现象：`depmod` 对仅含 `.ko` 的模块 tar 提示缺 `modules.order`/`modules.builtin*` 警告（无害）；
  无显示栈测试核黑屏 + 显示栈 vblank WARN 为预期现象。
