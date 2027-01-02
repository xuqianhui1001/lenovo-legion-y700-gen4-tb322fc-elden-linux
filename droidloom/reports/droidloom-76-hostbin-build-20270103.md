# droidloom 76 宿主件离线交叉构建（0002/0003 重打，host-only 备料）

> 来源 = [01-02 上游跟读](droidloom-upstream-follow-20270102.md) §4 建议：升 76 待裁，若决定升则先做隔离预演。
> 本轮 = 无人值守推进该主题的**可离线验证部分之一**：只对 76 源树重打 0002/0003 并产出 aarch64 宿主三件备料。
> **边界**：零设备动作（未 ssh/adb/fastboot/qdl/device-lock）、零外发（未 comment/未 push 上游）、未下载 1 GiB base 75、未写 76 升级脚本、未改在役 74 产物、未改 `local-patches/patches/droidloom-67`。证据原件 = `droidloom/reports/artifacts/droidloom-76-hostbins-20270103/`。

## 0 结论（先数字）

| 项 | 本轮读数 [实测] | 判 |
|---|---|---|
| 76 source 包 | `droidloom-source-0.1.0-76.tar.gz` 4 852 319 B；本地 sha256 **`df977ec4…08af`** = `artifacts/…/packages-assets.tsv` 记录 | 物料一致 |
| 0002/0003 重打 | 对 76 release 源树 `git apply --check` rc=0 / rc=0，按序 apply rc=0 / rc=0（源树在仓外 `/tmp/droidloom-76-build`） | 原样可打 |
| 补丁面 | `text_input.rs` sha `483f7cf7…`、`main.rs` sha `1abb00b4…`；`held` 命中、`key_target` 命中 | 0002/0003 在树 |
| 宿主单测（x86_64） | `cargo test --locked -p droidloom-wayland --bin droidloom-wayland` → **143 passed / 0 failed / 2 ignored**（含 `t38_withholds_disable_while_entered_and_holds_state ... ok`） | PASS |
| aarch64 交叉构建 | `cargo build --release --locked --offline --target aarch64-unknown-linux-gnu -p droidloom-supervisor -p droidloom-wayland` rc=0（47.40 s） | 产物已出 |
| 可部署产物 | `device/out/droidloom-76/runtime-bins/{droidloomd,droidloom-wayland,droidloom-supervisor}` + `SHA256SUMS` + `ARCH.txt` + `BUILD-INFO.txt` | **未上机** |
| 产物 ELF | 三件 `ELF64 aarch64 PIE`、interpreter `/lib/ld-linux-aarch64.so.1`、max **GLIBC_2.39 ≤ 设备 2.41**、not stripped | 可进 74 设备 glibc 环境 |
| QEMU 只读自检 | `droidloomd`/`droidloom-supervisor` `--help` rc=0；`droidloom-wayland --help` 不支持（20 s 超时，首行 ABI 字符串已输出，动态加载可起） | 基本可加载 |
| 工具链偏差 | 使用 `RUSTUP_TOOLCHAIN=stable`（rustc 1.101.0）；1.93.0 未装 aarch64 rust-std（上轮预检后清理），未为此联网安装 | 记录备查 |
| 未做 | 未下 76 runtime/image/base 75（~1 GB）、未派生 76 升级脚本、未做数据备份/回滚演练、未上机 | 仍待裁 |

## 1 构建命令（可复现）

```sh
# 下载后的源包已核 sha（gh release download / assets 下载）；解包到仓外
rm -rf /tmp/droidloom-76-build && mkdir -p /tmp/droidloom-76-build
tar -xf /tmp/dl-droidloom-76/droidloom-source-0.1.0-76.tar.gz -C /tmp/droidloom-76-build --strip-components=1
cd /tmp/droidloom-76-build
P=/home/xuqianhui/y700-elden/droidloom/local-patches/patches/droidloom-67
git apply --check "$P"/0002-local-keep-the-host-text-input-enabled-while-Android.patch
git apply --check "$P"/0003-local-route-keys-to-the-task-whose-surface-holds-the.patch
git apply "$P"/0002-local-keep-the-host-text-input-enabled-while-Android.patch
git apply "$P"/0003-local-route-keys-to-the-task-whose-surface-holds-the.patch

export RUSTUP_TOOLCHAIN=stable
REPO=/home/xuqianhui/y700-elden
SYSROOT="$REPO/device/out/sysroot-trixie-arm64"
export ELDEN_AARCH64_SYSROOT="$SYSROOT" PKG_CONFIG_ALLOW_CROSS=1
export PKG_CONFIG_SYSROOT_DIR="$SYSROOT"
export PKG_CONFIG_LIBDIR="$SYSROOT/usr/lib/aarch64-linux-gnu/pkgconfig:$SYSROOT/usr/share/pkgconfig"
export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER="$REPO/kernel/cache/build/tools/aarch64-cc-sysroot.sh"
export CC_aarch64_unknown_linux_gnu="$CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER"
export RUSTFLAGS="-L $SYSROOT/usr/lib/aarch64-linux-gnu"
export CARGO_TARGET_DIR=/tmp/droidloom-76-build-target CARGO_BUILD_JOBS=4
cargo build --release --locked --offline --target aarch64-unknown-linux-gnu -p droidloom-supervisor -p droidloom-wayland
```

宿主单测时 unset 上述交叉 env 并另设 `CARGO_TARGET_DIR=/tmp/droidloom-76-host-target`。

## 2 产物（`device/out/droidloom-76/runtime-bins/`，gitignored）

| 件 | 大小 | max GLIBC | sha256 |
|---|---:|---|---|
| `droidloomd` | 6 751 488 B | GLIBC_2.39 | `c693d21144bebd36088a36849167dcddf1cdff0a78882a4ed7366e6081eeed3d` |
| `droidloom-wayland` | 11 333 016 B | GLIBC_2.39 | `b263240784f55c1f2e7d7ce60ab6f06aaa9ff6b333975352caae1ac61c096418` |
| `droidloom-supervisor` | 3 620 280 B | GLIBC_2.39 | `6ca14ae1d327cf318168551d4e89df147ed0aadf316ad701939fb52c16db1745` |

`sha256sum -c SHA256SUMS` 3/3 OK。

## 3 未完成 / 待裁

- **74→76 升级仍待用户裁决**：76 强制 Android 17 QPR2 base `0.1.0-75`（~1.0 GB）且上游警告升级后不可回滚；需数据备份/本人在场窗口评估，不能无人值守直换。
- 若裁决升级，剩余 host-only 备料：下载并核 4 件 76 物料（含 base 75）→ 确认 76 `droidloom-gui` GLIBC（上轮未知，仍不装）→ 派生 `droidloom-76-upgrade.sh`（新增 base 75 安装与数据备份/回滚策略）→ 隔离预演；产物可直接取本目录三件。
- 上机未验：76 原生相机 #206 前后摄/朝向、IME #205/#460、键盘 #218、启动 #221 均未上机；74 在役不动。
- 传感器 #121 / 传感器 -19 需本人在场窗口（`t-20261226-8bd3a3`）；中文实输待交互窗（`t-20261226-435c54`）。

## 4 证据清单（`droidloom/reports/artifacts/droidloom-76-hostbins-20270103/`）

| 路径 | 内容 |
|---|---|
| `source-tree.txt` | source 包 sha、补丁面两文件 sha、`held`/`key_target` 命中计数 |
| `toolchain.txt` | stable rustc/cargo、aarch64 gcc、sysroot libc 路径 |
| `test-wayland.txt` | 宿主 `droidloom-wayland` 全量单测输出（143 passed / 0 failed / 2 ignored） |
| `artifacts.txt` | 产物 `SHA256SUMS` 与 `ARCH.txt` |
| `qemu-help.txt` | 三件 QEMU `--help` 冒烟读数 |
