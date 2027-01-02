# device/ — 设备主题（设备口径、控制脚本、证据与构建面）

> 2026-12-25 重整：跨主题内容已吸收回各主题目录（Android / phosh / kernel / uefi / waydroid /
> droidloom / ime / gaming），上游跟进闭环抽到顶层 `upstream/`；Linux 发行版面（原
> `rootfs/` `initramfs/` `packaging/`）抽到顶层 `distro/`。本目录只保留「怎么和设备打交道」
> 的设备自身内容，不放「设备上装什么」。

## 进度与下一步

**2027-01-02 · 设备调度。** [who --linux-only](patches/who-linux-only/0001-device-ctl-who-linux-only.patch)已在本地接入 [device-ctl](scripts/device-ctl)，只查指定 SSH 目标，不回退到 adb 或 fastboot。[限定首读](scripts/test-who-linux-only.py) 14+20 例、[中断与后代退出](scripts/test-who-supervisor.py) 3/3、[调度](scripts/test-hw-scheduler.py) 46/46、[队列](scripts/test-hw-queue.py) 4/4 均为宿主隔离测试。旧报告的“仅验补丁副本”是前一阶段。

**2027-01-02 · 真机限定首读组件。** 在 `dev-lease` 独占与仓内桥锁下，真实只读 `who --linux-only` 返回 `who=linux_b`；无锁、漏传 `TAB`、替代目标均固定拒绝。持锁窗口内桥锁、`device-lock.sh --status` 与竞争 `dev-lease run` 均互斥，退出后租约和桥锁归零。见[真机组件验证](reports/who-linux-only-real-20270102.md)。仅为组件验证，生产首窗仍 0/1。

**2027-01-02 · 设备级故障隔离。** [持久化隔离记录](reports/device-quarantine-20270102.md)接入[锁库](scripts/lib-device-lock.sh)：按 `TAB` 落到用户状态目录，跨进程/重启保留；`device_lock_acquire`（含 `DEVICE_LOCK_HELD=1` 嵌套）、`device-lock.sh --status`、`who`/`who --linux-only` 均先拒绝，仅显式 `device-quarantine.sh clear --reason` 解除。[离线回归](scripts/test-device-quarantine.py) 5/5，限定 who 套件 14+20 例，监督 3/3、调度 46/46、队列 4/4、fixture 32/32、device-ctl 102/102。仅宿主离线；`dev-lease` 自身入口未接该记录，真机重启与隔离实测未做。

**2027-01-02 · 隔离门补齐其余宿主入口。** 审计并堵住 [fixture-run 取锁](scripts/fixture-run.sh)、[fb-boot](scripts/fb-boot.sh)、firmware-audit/swap、devlogs、gui-freeze-watch、linux-state-audit、preinstall-soname 回退裸 ssh、zero-to-desktop、device-regression 及 bl-preunlock/bl-unlock/arm-console 等直接 `ssh`/`adb`/`fastboot` 入口绕过隔离记录的问题；`--dry-run`/`--list`/`--selftest` 等离线模式仍可用。见[其余入口隔离补齐](reports/device-quarantine-entrypoints-20270102.md)。[隔离回归](scripts/test-device-quarantine.py) 7/7（含 15 入口零客户端调用与离线模式）、fixture 32/32、device-regression 49/49、fb-boot 4/4、who 套件与调度/队列回归无漂移。`dev-lease` 自身仍不读隔离记录，仍需 host-budget 接入；仅宿主离线，真机隔离实测未做。

**2027-01-02 · dev-lease 接入隔离记录。** 外部 host-budget 的 [dev-lease](../../agent-utility/local-scripts/host-budget/lib/dev_lease.py) 新增可选 `quarantine` 绝对路径配置，并在本机 y700 配置指向默认隔离记录；`run`/`take`（含 `recover`）在取板锁、排队、碰桥锁前与发布租约前均按存在性 fail closed，等待者在获准前复查且不执行命令。[离线回归](../../agent-utility/local-scripts/host-budget/test/test_dev_lease.py) 19/19（普通与优化）、android 确认 12/12、smoke/b2 均过。见[集成报告](reports/dev-lease-quarantine-20270102.md)。仍未在真实状态目录设记录或做真机跨入口实测；状态查询仍可能显示 `free`，以 `run` 拒绝为准。

**2027-01-03 · 隔离门再补两处入口。** [check-device-deployed.py](scripts/check-device-deployed.py) 真跑改经 `device-lock.sh` 并按实际目标设 `TAB`，共享锁与隔离记录先于 SSH/落盘生效（`--input` 离线复算保持可用）；[gui-stress.sh](scripts/gui-stress.sh) 在日志目录与预告睡眠前过隔离门。见[隔离门再补两处](reports/device-quarantine-deployed-gui-20270103.md)。[隔离回归](scripts/test-device-quarantine.py) 普通/优化各 8/8（17 个调用场景），fixture 32/32、device-regression 49/49、fb-boot 4/4。仅宿主离线；无真实状态目录操作，真机跨入口实测未做。

**下一步：生产只读首窗 0/1。** 按[首窗清单](reports/hw-scheduler-decision-20270102.md#首个实机小窗的上线清单非执行指令)仍需板侧原子独占领取、续持与到期冻结，故障后全局隔离的真机跨入口实测，以及同包 J1–4 QEMU 与独立恢复路径；满足前不接真机首窗。同一启动内记录身份、熄屏 Off/4、远端残留、进程退出与释放；回执不明不重放。此项只验调度器，不阻塞其他真机任务。

## 目录

- [设备与槽位](docs/DEVICE/README.md) · [能力核对](docs/DEVICE/CAPABILITIES.md) · [资源](docs/RESOURCES/README.md) · [上机入口](docs/RUNBOOK-BRINGUP/README.md)。
- `scripts/`：设备控制/串口/闪存写读/取证/回归/根镜像构建脚本（`device-ctl`、`device-lock.sh`、
  `device-quarantine.sh`、`device-job.sh`、`trial.sh`、`iterate.sh`、`flash-b.sh`、
  `slot-switch.sh`、`slot-attr.py`、`gpt-slot-*.py`、`linux-gpt-apply.sh`、`serial-*.sh`、
  `qemu-full-chain-smoke.sh`、`device-regression.sh`、`env-build.sh`、`build-boot.sh`…）。
  `fastboot boot` 统一入口 = `fb-boot.sh`（槽闸 `fb_boot_guard`，离线自检 `fb-boot-selftest.sh`）；
  `device-ctl who` 会打印 active 槽与 fastboot boot 风险。
  共享库 `lib-*.sh`；子目录 `tools/`（avbtool、apk-install 等）、`probes/`、`ramoops-forensics/`。
- `pitfalls/`：踩坑条目（`sessions/`，只追加历史档案）；查询 `device/scripts/pitfall query <关键词>` 默认查近 14 天，`--all` 含历史，
  索引 `device/pitfalls/PITFALLS-INDEX.md`。`pitfalls.db` 为本地可重建索引，不入库。
- [设备专题报告](reports/README.md)：[无人值守边界](reports/unattended-device-decision-20261231.md)、[工作树与分支整合](reports/repo-slim-audit-20261230.md)、设备实验和夹具；崩溃取证脚本见 [forensic-channel.sh](../forensic/scripts/forensic-channel.sh)。
- [版本记录](versions/)与保留的归档供对照和恢复；[轮换与取回](reports/rotation-decision-20270102.md)。
- [备份记录](backup/)：解锁前文本证据；镜像大件不入库。
- `out/`：`*.manifest` 构建身份账（其余内容不入库）。
- `assets/`：`gpt-dual18/` canonical LUN0 GPT 双表（18 项双轨，2027-01-02 现场读回；原厂 ROM 资产目录本地 ignore）。
- `reference/`：设备侧上游/厂商对照快照。
- `drafts/`：跨项目上游跟踪面 `freedesktop-upstream-20261221/`。
- 其余本地产物、备份、工作树、日志和外部软链不入库。

## 边界

- 发行版根/initramfs/用户态包：`distro/`；原生 Android / GPT / 槽位 / EDL 工具：`Android/`；UEFI/GRUB/引导链：`uefi/`；
  内核构建与子系统脚本：`kernel/`；用户态桌面：`phosh/`；容器：`waydroid/` `droidloom/`；
  IME：`ime/`；游戏/输入：`gaming/` `atl/`；上游修复跟进与退役闭环：`upstream/`。
- 设备现态判据 = `device/scripts/device-ctl who`（含 active 槽/风险行；a=Android 时 fastboot boot 会卡 logo）；
  写分区/GPT/槽/固件前必须先备份现读。
