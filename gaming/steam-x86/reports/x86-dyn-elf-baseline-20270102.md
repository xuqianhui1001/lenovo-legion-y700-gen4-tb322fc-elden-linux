# 主机 gaming x86 兼容层：动态 ELF / x86_64 DSO 基线（box64）— 2027-01-02

> 类型：**host-only 工程执行**（零设备动作、零外发）
> 上位：`gaming/README.md` 进度（"先补动态程序基线"）；前置：[x86-host-rebuild-20261228.md](x86-host-rebuild-20261228.md)
> 证据目录：`gaming/steam-x86/reports/artifacts/x86-dyn-baseline-20270102/`

---

## 0. 结论（数字先行）

| 项 | 结果 |
|---|---|
| 动态 ELF 判据 | **通过（宿主侧）**：x86-64 dynamic PIE（`PT_INTERP=/lib64/ld-linux-x86-64.so.2`）由 box64 运行，`rc=0`、`--fail` 透传 `rc=7`、stderr 0 字节 |
| x86_64 DSO 判据 | **通过（宿主侧）**：自建 `libx86probe.so` 经 `RUNPATH /usr/lib/x86_probe` 加载，`dso_value=5a5a1234`；`BOX64_LOG=1` 明确 `Using emulated /usr/lib/x86_probe/libx86probe.so` |
| libc 路径 | `Using native(wrapped) libc.so.6` / `ld-linux-x86-64.so.2`（box64 内置 wrapped 符号表） |
| box64 | **0.4.5** `Box64 arm64 v0.4.5 4a7c358a7 with Dynarec built on Dec 15 2026 00:22:11`（Dynarec 日志在案） |
| 静态探针回归 | 仍通过：`probe_rc=0` / `--fail rc=7` / stderr 0 字节 |
| 设备侧 | **未上机**（硬边界：零设备动作；平板 chroot 重建仍未做） |
| Wine / Hangover / PE | **未部署、未证实** |
| FEX | **未部署**（仅对照，不排期） |

**执行路径不变**：宿主 x86_64 → `qemu-aarch64`（`QEMU_LD_PREFIX=<prefix>`）→ box64（aarch64）→ x86_64 动态探针 + x86_64 DSO（双层模拟，仅证明功能可达，不代表性能）。

---

## 1. 可复现命令

```sh
cd <repo>
EVIDENCE_DIR=gaming/steam-x86/reports/artifacts/x86-dyn-baseline-20270102 \
  timeout 300 bash gaming/steam-x86/scripts/host-x86-prefix-rebuild.sh
```

一轮跑完 S1 rootfs（ubuntu-base 24.04 arm64）→ S2 box64 deb（Pi-Apps `box64-generic-arm` 最高版本）→ S3 动态基线：

1. `gcc -O2 -s -fPIC -shared gaming/steam-x86/scripts/x86-probe-lib.c -o out/libx86probe.so`
2. `gcc -O2 -s gaming/steam-x86/scripts/x86-probe-dyn.c -Lout -lx86probe -Wl,-rpath,/usr/lib/x86_probe -o out/x86-probe-dyn-x86_64`
3. 装 `$PREFIX/usr/lib/x86_probe/libx86probe.so` 与 `$PREFIX/root/probe-dyn-x86_64`
4. 跑正例/`--fail`，断言 `rc=0/7` 且 stderr 空；再以 `BOX64_LOG=1` 抓日志断言 `Using emulated .*libx86probe\.so`
5. 静态探针（`x86-probe.c`）回归不变

---

## 2. 身份与 sha256

| 对象 | 值 |
|---|---|
| 宿主 | `Linux 7.0.0-56-generic x86_64`；Ubuntu 26.04.1 LTS（glibc 2.43 编译，探针仅需到 `GLIBC_2.34`） |
| `libx86probe.so` | `ce0f5915a9ce969dd16e0802125b5f3a6c7089ae783c787417df4a493fb09401`（x86-64 shared object） |
| `probe-dyn-x86_64` | `86a6f8dafda3134400cc4138e8b73ad4c6d097e1835b92d2b077d45ce38e02aa`（x86-64 PIE, interp `/lib64/ld-linux-x86-64.so.2`, RUNPATH `/usr/lib/x86_probe`） |
| 动态探针源码 | `96de52ef686b563c41f9a1a0c63eeabf58056997b00988f33b48bd3ca737b425` |
| box64 deb sha256 | `23b48c6e24890c102b23940f8afcc0dd17f4666809ed995cc3902b534c2308dd`（同前） |
| box64 二进制 sha256 | `58e26dabbff224b34abcdd55418386fe54584c11d5e85d8a65d3827c0176e059`（同前） |
| ubuntu-base 24.04.5 arm64 | `a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2`（同前） |

`versions.txt` / `sha256.txt` 里已记录全量路径与校验值。

---

## 3. 观测输出（artifacts 原样）

`probe-dyn.stdout.txt`（`probe-dyn.rc.txt=0`）：

```
probe=x86_64-box64-dyn
argv0=/home/xuqianhui/y700-elden/out/glibc-rootfs/root/probe-dyn-x86_64
argc=1
uname.sysname=Linux
uname.machine=x86_64
pointer_bits=64
dso=x86_64-shared
dso_value=5a5a1234
checksum=2e762cc25e116f20
probe_rc=0
```

`probe-dyn-fail.stdout.txt`（`probe-dyn-fail.rc.txt=7`）：同输出但 `argc=2`、`probe_rc=7`，退出码 7 透传成功。
`probe-dyn.stderr.txt` / `probe-dyn-fail.stderr.txt` 均 0 字节。
`box64-log-dyn-stderr.txt`（`BOX64_LOG=1`）关键行：

```
[BOX64] Dynarec for ARM64, with extension: ASIMD AES CRC32 PMULL ATOMICS SHA1 SHA2 USCAT FLAGM LRCPC LRCPC2 FCMA
[BOX64] Using emulated /usr/lib/x86_probe/libx86probe.so
[BOX64] Using native(wrapped) libc.so.6
[BOX64] Using native(wrapped) ld-linux-x86-64.so.2
```

**旁证（wrapped libc 不需要 x86_64 libc6 文件）**：本轮先试过下载 noble amd64 `libc6` 解入 prefix，随后在隐藏 `usr/lib/x86_64-linux-gnu` 的情况下简单动态探针仍 `rc=0`，且 `strace` 未见打开 x86_64 libc/ld-linux 文件 ⇒ box64 走内置 wrapped 符号表。该下载步骤已从脚本移除（不保留无用依赖与误导性证据）；只有非 wrapped 的 x86_64 库（如未来 Wine/GL）才会走文件加载。

---

## 4. 脚本/夹具改动

| 文件 | 改动 |
|---|---|
| `gaming/steam-x86/scripts/x86-probe-lib.c`（新） | x86_64 共享库夹具：`probe_dso_value()` 返回 `0x5a5a1234` |
| `gaming/steam-x86/scripts/x86-probe-dyn.c`（新） | 动态 PIE 探针：打印 uname/指针位/`dso_value`，支持 `--fail` 退出码 7 |
| `gaming/steam-x86/scripts/host-x86-prefix-rebuild.sh` | 增 S3 动态编译/安装/正反例/`--fail`/stderr 空/emulated DSO 日志断言；证据文件统一改 `.txt` 后缀（仓根 `.gitignore` 对 artifacts 仅放行文本类）；`versions.txt`/`sha256.txt` 增 DSO 与动态探针字段 |
| `gaming/steam-x86/scripts/fetch-x86-assets.sh` | 未改（临时加的 libc6-amd64 分支已撤回） |
| `gaming/steam-x86/scripts/win-x86-run.sh` | 未改（设备侧专用） |

落盘边界：`out/`、`pkgs-x86/` 仍被 `.gitignore` 排除；入库仅脚本、探针源码、文本证据与本报告。

---

## 5. 未证实 / 残留风险

1. **设备侧未上机**：真机 aarch64（SM8750）`chroot /root/glibc-rootfs box64 …` 未做；宿主双层模拟（qemu-aarch64 + box64）**不代表设备性能/兼容性**。
2. **动态基线范围有限**：只覆盖单层 x86_64 DSO + libc（wrapped）符号解析；未覆盖多级依赖、TLS/thread-local、dlopen、C++/libstdc++、以及 GL/Vulkan/X11 等非 wrapped x86_64 库的 emulated 加载。
3. **Wine / Hangover / PE 未部署**：r91 S3 未做；`win-x86-run.sh` 的 fork 风暴防护（cgroup pids）在宿主仍无法验证（无 cgroup 权限 / `unshare -Ur` 被拒）。
4. **FEX**：按 r91 仅对照，未部署、零实测（状态词：未证实）。
5. **静态探针旧证据命名**：`x86-host-rebuild-20261228/` 旧目录保留原始命名（未追溯改名）；新脚本证据统一 `.txt`，新目录按新命名落盘。

---

## 6. 证据清单

`gaming/steam-x86/reports/artifacts/x86-dyn-baseline-20270102/`：

- `versions.txt`（宿主/qemu/box64/探针/DSO 版本、文件类型、interp、RUNPATH、需要的 GLIBC 版本）
- `sha256.txt`（box64 deb/二进制、静态探针、DSO、动态探针及 prefix 内副本）
- `probe.stdout.txt` / `probe.stderr.txt` / `probe.rc.txt`（静态正例 0）
- `probe-fail.stdout.txt` / `probe-fail.stderr.txt` / `probe-fail.rc.txt`（静态反例 7）
- `probe-dyn.stdout.txt` / `probe-dyn.stderr.txt` / `probe-dyn.rc.txt`（动态正例 0）
- `probe-dyn-fail.stdout.txt` / `probe-dyn-fail.stderr.txt` / `probe-dyn-fail.rc.txt`（动态反例 7）
- `box64-log-dyn-stderr.txt`（`BOX64_LOG=1`：Dynarec + emulated DSO + wrapped libc 行）
