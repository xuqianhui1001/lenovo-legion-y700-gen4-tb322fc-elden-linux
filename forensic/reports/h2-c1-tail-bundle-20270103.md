# H2-C1 K4 候选离线包：仅替换带 0003+0004 的观察器模块（2027-01-03）

**为 [K4 预审](h2-c1-tail-isolate-20270103.md)补出“独立新包 + 全套模块”的离线候选：`v2k4` 包只把独立的 `h2_blk_late.ko` 换成 0003+0004 构建件（`7b1794…`），Image、启动件、1513 模块 tar、`h2.sha256` 和 readback 全部与冻结 v2 包逐字节相同。** bundle 审计 7/7（新包与旧 v2 包都过）、宿主回归 11/11、full-chain 4/4；新模块摘要与 K4 两轮 QEMU 9/9 所测完全相同，两轮归档 `--replay` 仍通过。**仍为离线候选，未上机、未部署、未写入任何清单或生产，`t-20270102-5e941e` 的现场准入不变。**

## 候选包与摘要

本地包在 `device/out/h2-ufs-late-v2-k4/bundle/`，源码/构建目录在同级 `mod/`（均不入库）；模块用[内核构建入口](../../kernel/build/scripts/build-kernel.sh)在 v2 冻结树 `device/out/h2-ufs-late-v2-k` 上 `M=… modules` 重编，宿主 `build-slot` 可用（`PATH` 含 `host-budget`）。源文件在 `device/out/h2-ufs-late-v2-k4/mod/` 依次应用 [0003](../../kernel/usb/patches/h2-ufs-late/0003-h2-tail-debug.patch) 与 [0004](../../kernel/usb/patches/h2-ufs-late/0004-h2-tail-pid1-isolation.patch)，摘要与 K4 记录一致。

| 项 | SHA-256 / 判读 |
|---|---|
| 补丁后 `h2_blk_late.c` | `ed188e5ea09b077882e0284c3d79c666b8e763d73987ae2b9ebdb560beec88ca` |
| 新 `h2_blk_late.ko` | `7b1794363742e268aafe234f2ac430207bc23b13435ef5c2051a3ebae05e612c`；vermagic `7.4.0-rc7-h2-c1-ufs2+ SMP preempt mod_unload aarch64` |
| 新 manifest `SHA256SUMS` | `6e6c309ee21cef81d75cac6cfb92edadcb065af8f699c50ad8f9bbc37d947dbf`（只改 `h2_blk_late.ko` 一行，副本见 [bundle-SHA256SUMS.txt](artifacts/h2-c1-tail-bundle-20270103/bundle-SHA256SUMS.txt)） |
| 旧 v2 manifest | `f5898276…` 与旧 witness `fea26487…` 保持原样；新包其余文件与 v2 硬链接/同字节 |
| 未变的 Image / C1 候选 | `0d62a2a8…` / `3d9261e4…`（C1 仍只追加 32 B `plymouth.ignore-serial-consoles`） |
| 未变的启动件 / 模块 tar / `h2.sha256` | `00c7b1bc…` / `602e1453…` / `25a41d70…`；readback kernel/ramdisk/dtb 同 v2 |

[h2_ufs_bundle.py](../../kernel/usb/scripts/h2_ufs_bundle.py) 新增 `--variant v2k4`：沿用 v2 的 Image/IKCONFIG/C1/vermagic/符号 pin，只 pin 新 manifest 与 `bundle_dir=h2-ufs-late-v2-k4`；[合成回归](../../kernel/usb/scripts/h2_ufs_bundle_test.py)加 1 项（`v2k4` 只改 witness manifest pin）后 11/11。

## 复核与结果

仓根，只读离线：

```sh
export PATH="$HOME/agent-utility/local-scripts/host-budget:$PATH"
python3 -B kernel/usb/scripts/h2_ufs_bundle_test.py
t=$(mktemp -d); trap 'rm -rf -- "$t"' EXIT
python3 -B device/scripts/boot-img-cmdline.py \
  device/out/h2-ufs-late-v2-k4/bundle/boot-h2-ufs2.img \
  --append plymouth.ignore-serial-consoles -o "$t/c1.img"
python3 -B kernel/usb/scripts/h2_ufs_bundle.py --variant v2k4 "$t/c1.img"
python3 -B forensic/scripts/h2-ufs-tail-qemu.py --replay \
  forensic/reports/artifacts/h2-c1-tail-isolate-20270103/guests-1.json
python3 -B forensic/scripts/h2-ufs-tail-qemu.py --replay \
  forensic/reports/artifacts/h2-c1-tail-isolate-20270103/guests-2.json
```

- `v2k4`、`v2` 审计均 rc=0：`bundle 7/7, Image + IKCONFIG 8/8, 1513 modules + 3 indices, 11 depmod files, 1346 edges, witness 1`（[audit.txt](artifacts/h2-c1-tail-bundle-20270103/audit.txt)、[audit-v2.txt](artifacts/h2-c1-tail-bundle-20270103/audit-v2.txt)）。
- 宿主回归 11/11（[regress.txt](artifacts/h2-c1-tail-bundle-20270103/regress.txt)）；同 Image/ramdisk 的 UEFI/GRUB full-chain 4/4（[fullchain.txt](artifacts/h2-c1-tail-bundle-20270103/fullchain.txt)）。
- 新模块与 K4 两轮 QEMU 的 `7b1794363742…` 逐字节同摘要（[identity.txt](artifacts/h2-c1-tail-bundle-20270103/identity.txt)），因此 K4 的 9/9×2、PID 1 非干扰与 [宿主 4/4](artifacts/h2-c1-tail-isolate-20270103/host-test.txt)仍关联到本候选包；两轮 `--replay` 复跑 rc=0。本轮没有重跑 QEMU boot/写入，仍不代表真机根因、真实 UFS/掉电持久性或独立复位可用性。

## 仍未完成 / 边界

- 这只补了 K4 报告列出的“独立新包 + 全套模块”离线备料；**没有进入任何上机清单、部署脚本或生产启动件**，不解除 `t-20270102-5e941e` 的独立审包/全量备份回滚/观察器扰动与恢复读回/独立复位/逐轮批准等条件。
- 没有取设备租约、没有设备命令或设备临时件，也没有改变 A4.C/F、B7.HW、B18/B19、K3 原件或旧 v2 包；候选包只留在本地 `device/out/`（按容量回收规则可重建），报告只记录其 manifest 与模块摘要。
