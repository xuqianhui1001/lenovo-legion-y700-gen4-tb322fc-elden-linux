# UEFI 离线家务（补丁分级补登 / QEMU 默认镜像提示 / pstore 草稿核查）2027-01-02

> 范围：纯主机离线维护，零设备操作。写路径仅限本单白名单；未改既有 TSV 行、未改 Q-1..Q-6 断言、未外发任何上游材料。

## 1. 补丁目录分级补登（`uefi/versions/patches-uefi-status.tsv`）

**实测分母**：`uefi/mu-silicium/patches/` 下现有 **119** 个目录；补登前 TSV 有 112 行数据，缺 7 个目录。补登后 119/119 覆盖（原有 112 行逐字未动，仅在末尾追加注释 + 7 行新数据）。

> 口径差异说明：任务 brief 写"全 116 目录"、`uefi/README.md` 写"表内 109/116"、`mu-silicium/patches/README.md` 写"现 118 个目录"；现查实际目录数为 **119**（含 `20261226R76/R77/R78` 与本次 7 个）。本单未改 `uefi/README.md`（不在授权写路径），以脚本现查 119 为准。

| 补登目录 | patches | in_recipe | status | 判定依据（现查） | 证据指针 |
|---|---:|---:|---|---|---|
| `20261109-boot-policy-drafts` | 2 | 0 | UNCLEAR | 两份互斥的 loader 正式化静态草案（R63 FAT 文件后门 vs R66 UEFI 变量后门），均未编译、未上机、不在任何 recipe；是否继续合并落地待确认 | `mu-silicium/patches/20261109-boot-policy-drafts/README.md`、`README-r63-formalize.md` |
| `20261110R71-quiet` | 1 | 1 | ACTIVE | pc1 干净世代的屏上静默单点；在 `pc1`/`pc2` 配方内；pc1 已刷 `boot_a`，实测 T_total 37.0 s（p69 129.2 s） | `mu-silicium/patches/pc1-recipe.txt`、`pc2-recipe.txt`、`README.md` §0a |
| `20261110R72-loader-menu` | 1 | 0 | RETIRED | loader 菜单初版；被 R73 取代（按键后 `Timeout=0` 令 `while(Timeout>0)` 立即退出并启动） | `mu-silicium/patches/20261110R73-loader-menu-wait/0001-loadermenu-wait-for-confirm.patch`、`README.md` §0a |
| `20261110R73-loader-menu-wait` | 1 | 0 | ACTIVE | 修 R72 循环条件 bug，按键后停在等待态、Power 确认才启动；Loader-r73（`6e51fc60…`）为 ESP 现役件，2026-11-14 U2 间接形态 14 s 到 SSH PASS | `pitfalls/sessions/295-GRUB大initrd交接坏掉.md`、`mu-silicium/patches/README.md` §0a |
| `20261110R74-memmap-appsfree` | 1 | 1 | RETIRED | EFI-stub 死因判决实验（DXE Heap 之上 612 MiB 标 Conv）；虽在 `pc1m`/`pc2` 配方内，但 pc1/pc2 三发仍掉电、pc1m 扩 Conv 后仍 `broken padding`，内存图太小假设已否证 | `pitfalls/sessions/295-GRUB大initrd交接坏掉.md`、`pc2-recipe.txt`、`pc1m-recipe.txt` |
| `20261114-grub-arming-menu` | 0 | 0 | RETIRED | 2026-11-14 GRUB 嵌入 arming 菜单 cfg（非 patch，无 `.patch`）；三发上机均在 initrd 交接失败、未采用；现菜单由 `grub-esp/scripts` 生成 | `pitfalls/sessions/295-GRUB大initrd交接坏掉.md`、`mu-silicium/patches/20261114-grub-arming-menu/README.md` |
| `20261115R75-apm-trace` | 1 | 1 | RETIRED | 一次性取证插桩（AllocatePages≥1 MiB 打 `[A]`、EBS 打 `[M]`）；仅 `pc1m` 配方，上机屏取证已收口（定位 initrd/GRUB 堆高地址重叠），不进 p69/p71 | `mu-silicium/patches/pc1m-recipe.txt`、`pitfalls/sessions/295-GRUB大initrd交接坏掉.md` |

**可复跑校验**（脚本在允许写目录中）：

```sh
python3 device/out/uefi-retire-20270102/verify-patches-tsv.py
# 实测输出：dirs=119 tsv_rows=119 missing=0 extra=0   (rc=0)
```

脚本同时校验每行 6 列、表头为 `dir/patches/in_recipe/status/reason/evidence`、无重复目录。

## 2. `device/scripts/qemu-full-chain-smoke.sh` 默认 IMAGE 修复

- 现状：第 70 行默认 IMAGE 指向 `device/out/vk188-bootfiles/Image`（已不在盘上）；位置参数 `[IMAGE] [INITRD]` 是既有覆盖入口。
- 修改（仅头注与参数校验，**未触碰 Q-1..Q-6 断言、菜单驱动、断言汇总**）：
  - 保留 `IMAGE=${POSITIONAL[0]:-$DEFAULT_IMAGE}`，显式传参 100% 兼容。
  - 无位置参数且默认文件不存在时，`exit 2` 并清晰报错：
    - 指明默认路径与"旧 vk188 件已清除"；
    - 给出显式传参用法；
    - 按 mtime 倒序列出 `device/out/` 下最多 5 个现有 `Image` 候选（`$ROOT` 现算，不硬编码个人路径）。
  - 不自动选默认内核，避免静默拿错件；显式 `IMAGE` 不存在时也报明确错误 `缺 <path>（位置参数 IMAGE 不存在）`。
- 验证实测（主机离线）：

```sh
bash -n device/scripts/qemu-full-chain-smoke.sh          # rc=0
bash device/scripts/qemu-full-chain-smoke.sh             # rc=2；列出当前候选（含 gtk4-row-vk218.../Image、daily-elden.../neg/Image）
bash device/scripts/qemu-full-chain-smoke.sh device/out/gtk4-row-vk218-20261231T061644Z/Image /nonexistent-initrd
# rc=2 且报 "缺 /nonexistent-initrd" ⇒ 通过了 IMAGE 存在性检查，显式位置参数兼容
bash device/scripts/qemu-full-chain-smoke.sh /nonexistent/Image  # rc=2，报位置参数 IMAGE 不存在
bash uefi/grub-esp/scripts/selftest-uefi-scripts.sh       # pass=35 fail=0, rc=0
```

- **后续复验（2027-01-02T16:10Z，纯主机离线，改动落盘后新跑）**：
  - 默认全链臂（显式传 vk218 形状 Image 65364480 B + `device/out/initramfs-slim.cpio.gz`）：`== FULL-CHAIN PASS (4/4)`（J1–J4 全绿，12 s）。
  - 菜单 QMP 全臂（`--menu-qmp` 正臂 + wrong-entry + timeout + reboot-no-linux）：`result=PASS`，Q-1..Q-6 全绿，`qemu_system_aarch64_residual_procs=0`，末行 `== GRUB-MENU QMP PASS`。
  - 证据：[qemu-fullchain-verify.txt](artifacts/uefi-housekeeping-20270102/qemu-fullchain-verify.txt)、[qemu-menu-summary.txt](artifacts/uefi-housekeeping-20270102/qemu-menu-summary.txt)。本轮仍为 L2 主机轨，零设备操作，不替真机 HIL。

当前候选中的 `device/out/gtk4-row-vk218-20261231T061644Z/Image` sha256 =
`411782781119f20d2753f16a63f4f7022c63ec40896ee47133bf6df0b729eddf`（与
[2026-12-31 夹具验收报告](uefi-grub-menu-fixture-20261231.md) §2 记录一致）。

## 3. `uefi/drafts/pstore-mu-uefi-initrd-overlap-20261231/` 草稿完整性核查

目录 3/3 文件在位：

| 文件 | 大小 | 核查结果 |
|---|---:|---|
| `ISSUE-DRAFT.md` | 2356 B | 完整：标题 + 观察现象（含守卫核 dmesg 两行与未守卫回落对照）+ 设备/固件 sha + 复现步骤 + likely cause + AI 披露；对应复现报告 [pstore-mu-uefi-initrd-overlap-repro-20261231.md](pstore-mu-uefi-initrd-overlap-repro-20261231.md) 已在 `reports/` |
| `GATE.txt` | 3188 B | 门禁已跑：`github/issue rc=0 (FAIL=0 WARN=8 SKIP=0)`；命令、读数、查重决策齐全 |
| `dedup.json` | 724 B | 完整 JSON：state=all / 全历史 / issue+PR+branch；命中 #12（UFSDxe，无关）并记录 `new:` 决策 |

**未闭环项（外发前必做，本单未改草稿/未外发）**：

1. `GATE.txt` 记录 receipt `20261231T132236Z-github-issue.json`，TTL 4 h（2026-12-31 21:22 +08 生成，早已过期）⇒ 外发前须重跑 `upstream-gate` 并核对新鲜 receipt。
2. WARN=8（U1 落点组件名未出现在正文、U3 无 reuse、U4 查重命中但已选 new、U6 缺 channel-evidence、U7 长度超软线 49 行/2352 字符、U10 无 Signed-off-by、U12 缺 flood-evidence）——均非 FAIL，但外发前需用户确认是否补强。
3. 目录内无 `SENT.md`/outbound 回执，`upstream-watch.tsv` 行也标 `watch` + "仅本地草稿和预检，未开 issue" ⇒ 与"未外发"一致；外发须用户二次核对 + send-gate。

结论：**本地草稿与预检材料完整（3/3），未处于可立即外发状态**（门禁过期 + WARN 待用户确认）。本单只读核查，未触碰草稿文件。

## 4. 首错、负结果与限制

- **首错**：本次新建的校验脚本最初按中文列名断言表头，而 TSV 实际表头是英文 `reason/evidence`，首跑 `AssertionError`；改为英文列名后重跑 119/119 PASS（脚本已落盘可复跑）。
- **分母差异**：brief/README 的 116、118 与现查 119 不一致，已如实记录；未改 `uefi/README.md`（越白名单）。
- **负结果**：默认 IMAGE 不会自动猜内核，仍要求显式传参；无参时只给候选提示并 rc=2。
- **限制**：本单初验只做了 `bash -n` + 参数分支 + `selftest-uefi-scripts.sh`（35/0）；随后补跑完整 QEMU 默认全链 4/4 与菜单 QMP 6/6（见 §2 后续复验，仅 L2 主机轨）；未接触任何真机/设备命令。
- 证据产物：[verify-patches-tsv.py](../../device/out/uefi-retire-20270102/verify-patches-tsv.py)。
