# 设备侧 gaming x86 兼容层：glibc-rootfs 重建 + box64 真机探针 — 2027-01-02

> 类型：**设备上机工程执行**（未外发、未改系统分区/槽/显示链；仅 /root/glibc-rootfs 目录）
> 前置：[x86-host-rebuild-20261228.md](x86-host-rebuild-20261228.md)、[x86-dyn-elf-baseline-20270102.md](x86-dyn-elf-baseline-20270102.md)
> 设备：Y700（SM8750, `Lenovo Legion Y700 Gen4`）aarch64，内核 `7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb`
> 证据目录：`gaming/steam-x86/reports/artifacts/x86-device-probe-20270102/`

---

## 0. 结论（数字先行）

| 项 | 结果 |
|---|---|
| 设备侧 rootfs | **已重建** `/root/glibc-rootfs`（ubuntu-base 24.04.5 arm64 + box64 0.4.5 deb 解包 + 探针/DSO），来自宿主 `out/glibc-rootfs`（150 MB） |
| 静态 x86_64 探针 | **通过（真机）**：`probe_rc=0`、`--fail` 透传 `rc=7`、stderr 0 字节 |
| 动态 x86_64 PIE + x86_64 DSO | **通过（真机）**：`dso_value=5a5a1234`、`probe_rc=0`/`--fail rc=7`、stderr 0 字节 |
| box64 DSO 加载路径 | `Using emulated /usr/lib/x86_probe/libx86probe.so`（非 wrapped）；libc/ld-linux 走 `native(wrapped)` |
| box64 | **0.4.5** `Box64 arm64 v0.4.5 4a7c358a7 with Dynarec built on Dec 15 2026 00:22:11`；8 核、pagesize 4096、Dynarec ASIMD/AES/CRC32/PMULL/ATOMICS/SHA/USCAT/FLAGM/LRCPC/LRCPC2/FCMA |
| 宿主/设备镜像一致性 | box64、`probe`、`probe-dyn`、`libx86probe.so` sha256 与宿主构建一致（见 `versions.txt`） |
| 屏态收尾 | `screen_teardown=N/A`（chroot CLI 探针，不启 GUI、不切屏，无屏态变更） |
| 未证实/未做 | Wine/Hangover/PE、GL/Vulkan/X11 非 wrapped 库、多级依赖/TLS/dlopen、Steam/Proton 实际启动、性能读数 |

**执行路径**：真机 aarch64 `chroot /root/glibc-rootfs` → 原生 aarch64 `box64`（Dynarec）→ x86_64 探针/DSO（单层转译，无 qemu）。

---

## 1. 可复现命令

```sh
# 宿主先构建 prefix（如未构建）
EVIDENCE_DIR=gaming/steam-x86/reports/artifacts/x86-dyn-baseline-20270102 \
  timeout 300 bash gaming/steam-x86/scripts/host-x86-prefix-rebuild.sh

# 设备上机（整机独占租约；脚本自行 tar|ssh 部署 + bind-mount + 探针断言）
cd <repo>
EVIDENCE_DIR=gaming/steam-x86/reports/artifacts/x86-device-probe-20270102 \
  dev-lease run gaming:x86-device-probe -s y700 -- \
  bash gaming/steam-x86/scripts/device-x86-probe.sh

# 复用设备上已部署 rootfs 重跑探针
SKIP_DEPLOY=1 EVIDENCE_DIR=... dev-lease run ... -- bash gaming/steam-x86/scripts/device-x86-probe.sh
```

脚本行为：
1. `tar -C out -czf - glibc-rootfs | ssh root@192.168.7.1` 解到 `/root/glibc-rootfs.tmp` 后原子替换（`rm -rf` 旧目录）。
2. 设备侧对 `/dev /proc /sys /dev/shm /dev/pts /run` 幂等 bind-mount，`timeout -k 5` 限时，`chroot` 内跑 box64。
3. 断言静态/动态正例 `rc=0`、`--fail` `rc=7`、stderr 空、`BOX64_LOG=1` 出现 `Using emulated .*libx86probe\.so`，证据统一落 `.txt`。

---

## 2. 观测输出（artifacts 原样）

`probe.stdout.txt`（`probe.rc.txt=0`）：

```
probe=x86_64-box64
argv0=/root/probe-x86_64
argc=1
uname.sysname=Linux
uname.machine=x86_64
pointer_bits=64
endian=little
checksum=2e762cc25e116f20
probe_rc=0
```

`probe-dyn.stdout.txt`（`probe-dyn.rc.txt=0`）：

```
probe=x86_64-box64-dyn
argv0=/root/probe-dyn-x86_64
argc=1
uname.sysname=Linux
uname.machine=x86_64
pointer_bits=64
dso=x86_64-shared
dso_value=5a5a1234
checksum=2e762cc25e116f20
probe_rc=0
```

反例 `probe-fail` / `probe-dyn-fail`：同输出 `argc=2`、`probe_rc=7`，`rc.txt=7`，stderr 0 字节。

`box64-log-dyn-stderr.txt`（`BOX64_LOG=1`）关键行：

```
[BOX64] Dynarec for ARM64, with extension: ASIMD AES CRC32 PMULL ATOMICS SHA1 SHA2 USCAT FLAGM LRCPC LRCPC2 FCMA
[BOX64] Running on - with 8 cores, pagesize: 4096
[BOX64] Using emulated /usr/lib/x86_probe/libx86probe.so
[BOX64] Using native(wrapped) libc.so.6
[BOX64] Using native(wrapped) ld-linux-x86-64.so.2
```

设备身份 `device-uname.txt`：`Linux elden 7.4.0-rc6-debug-vk189-suspend-rustbinder-g0c176e8fd5eb ... aarch64`；`dt_model=Lenovo Legion Y700 Gen4`。

---

## 3. 脚本改动

| 文件 | 改动 |
|---|---|
| `gaming/steam-x86/scripts/device-x86-probe.sh`（新） | 宿主驱动：部署 `out/glibc-rootfs` 到设备并经 chroot 跑静态/动态探针与 DSO 日志断言，落 `.txt` 证据；`screen_teardown=N/A` |
| `gaming/steam-x86/scripts/win-x86-rootfs.sh` | 更新头注：设备侧 `/root/glibc-rootfs` 已于 2027-01-02 重建（原 STALE 2026-11-29 注保留历史说明） |

---

## 4. 残留 / 下一步

1. **Steam / Proton 实际启动仍未做**：设备 `/root` 下未见 Steam 树（`/root/.local/share/Steam` 不存在）；需先恢复 ARM64 Steam 树与 Proton-CachyOS 部署，再在图形会话（standalone Xwayland）记录启动日志/截图。真登录/2FA 仍为人工门，不代做。
2. **Wine / Hangover / PE 未部署**：r91 S3 未做；`win-x86-run.sh` 的 cgroup pids 上限在设备上可验证，但当前无 Wine 二进制。
3. **兼容层范围**：仅验证单层 x86_64 DSO + wrapped libc；GL/Vulkan/X11 等非 wrapped 库、C++/libstdc++、dlopen/TLS 未验。
4. **性能**：未计时；Dynarec 真机功能通过不代表游戏可玩。
5. **设备 rootfs 常驻**：`/root/glibc-rootfs`（约 150 MB）保留供后续 Wine/Steam 验证；如需回收可直接删除该目录。
