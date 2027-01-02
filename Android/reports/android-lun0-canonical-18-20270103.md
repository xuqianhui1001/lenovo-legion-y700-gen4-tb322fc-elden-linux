# LUN0 GPT canonical 定盘：18 项双系统布局（2027-01-03）

## 结论

LUN0 canonical 自 2027-01-03 起 = **18 项双系统布局**，表件在 `device/assets/gpt-dual18/`。12-18 的 Denial 16 项只留历史，不再作为 canonical；旧护栏若按 Denial 表 `restore --apply` 会把 `userdata` 缩到 64 GiB 并删掉 `linux17`/`pstoreblk`/`rawdump`/`pstoredump`，不得再用。

本轮只做主机侧与只读现场核验，**未写设备、未动 GPT、未切槽**。

## 现场只读复核（2027-01-03 00:xx CST）

- 持 `dev-lease --mode read` 用 `device/scripts/device-ctl who` 核机：`HA2EXB0E`，在线 Linux，active `_b`；`blockdev --getss /dev/sda` = 4096。
- 从 `/dev/sda` 只读 LBA0..5 与 `backup_lba-4..backup_lba`（`BLBA=123871231`）取回主/备表；读回落在 `device/backup/HA2EXB0E-16+512/gpt-20270102/`（本地备份，不入库）。
- 主表 sha256 `d903f4bbe71aaabea9e44aba955e87cbe846762b51cdf61adeb568e88da01fc6`，备表 `bd68a8331ad953bd3c06d9aa832bd566fd6b17e6945fa7fb4eaa9a970f846766`；两份条目一致、CRC 有效，共 18 项：

| # | 分区 | LBA | 大小 |
|---|---|---|---|
| 0..8 | `proinfo` / `lenovolock` / `lenovocust` / `lenovoraw` / `ssd` / `persist` / `misc` / `keystore` / `frp` | 6..90503 | 小分区 |
| 9 | `super` | 90504..5857671 | 22.00 GiB |
| 10..11 | `vbmeta_system_a` / `vbmeta_system_b` | 5857672..5857703 | 各 64 KiB |
| 12 | `metadata` | 5857704..5874087 | 64 MiB |
| 13 | `rawdump` | 5874088..5939623 | 256 MiB |
| 14 | `pstoredump` | 5939624..5970343 | 120 MiB |
| 15 | `userdata` | 5972392..73277434 | 256.75 GiB |
| 16 | `linux17` | 73277435..123871226 | 193.00 GiB |
| 17 | `pstoreblk` | 5970344..5972391 | 8 MiB |

- 无 `denial`、无 `eldenesp`；`linux17` 到 `123871226`，`pstoreblk` 位于 `pstoredump` 与 `userdata` 之间。
- 与 12-25 `redeploy-20261224/` 备份比较：同为 18 项几何，仅 `vbmeta_system_a` 的 entry byte6（A/B 槽属性）从 `0x4b` 变为 `0x0b`（切槽/ABL 写 success 位），不是布局漂移。

## 脚本与文档同步

- `device/assets/gpt-dual18/`：新增现场读回的 canonical 主/备表 + `SHA256SUMS`；移除旧 `gpt-denial-limbus64/`。
- `Android/scripts/elden-gpt-guard.py`：canonical 指向 `gpt-dual18`；比对几何/idx/type/GUID/静态 flags 与头字段，`_a`/`_b` 的 byte6 差异仅提示；`--restore` 仍须显式 `--apply`。自测补槽属性变化正例。
- `Android/scripts/make-stock-guarded-xml.py`：canonical 路径从失效的 `device/docs/DEVICE/...` 改为 `device/assets/gpt-dual18`；受保护区改为 `linux17`/`pstoreblk`（保留 `eldenesp` 防御项）；对原厂 259 XML 实测生成成功（保留 40 条、剥 GPT 2 条、丢 patch 26 条）。
- `Android/scripts/android-linux-coexist-check.py`：契约补 `metadata`/`pstoreblk` 精确区间，输出动态条目数（18）；对现盘 rc=0。
- `Android/scripts/t2-stock-lun45.sh`：LUN0 护栏注释改为 18 项 canonical 与 `linux17/pstoreblk` 保护。
- `Android/docs/android-device-layout.md`、`Android/scripts/README.md`、`Android/README.md`、`device/README.md`、`device/docs/DEVICE/README.md`、`Android/reference/android-toolchain-and-tools.md`：更新 canonical 路径、LBA 边界与已完成状态。

## 复验

```sh
python3 Android/scripts/elden-gpt-guard.py --self-test
python3 Android/scripts/make-stock-guarded-xml.py --self-test
python3 Android/scripts/android-linux-coexist-check.py --gpt device/assets/gpt-dual18/gpt0_main0.bin
python3 Android/scripts/elden-gpt-guard.py check \
  --main device/assets/gpt-dual18/gpt0_main0.bin \
  --backup device/assets/gpt-dual18/gpt0_backup0.bin
```

结果：两个自测 PASS；共存契约 rc=0；canonical 校验 PASS；12-25 备份因槽属性差异出提示但 PASS；旧 Denial 16 项表仍报 DRIFT（rc=1）。

## 未做 / 后续

- 本轮未写设备、未动 GPT、未重建/恢复 `vendor_a` debug 三块。
- `vendor_a` 3 个 debug 块已于 2026-12-26 D1 批次按真实 LP extents 回写原厂 pre 并读回，a 槽进 ZUXOS 桌面且 adb 在线（见 [D1 设备报告](../../device/reports/device-d1-ondevice-20261226.md)）；因此“先确认 adb 通道再恢复 vendor_a”的旧待办作废。
- a 槽 KSU root 仍从未在 Android userspace 验证；旧 r121 计划前提已变，离线复核见 [状态对账](android-baseline-state-20270103.md)。
