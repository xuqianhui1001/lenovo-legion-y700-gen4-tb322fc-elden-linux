# Stevia S3：Debian 0.59.0-1 同版插桩 Phoc 宿主实跑（2027-01-02）

**源包 1/1 取得并核验；6 个插桩目标文件相对上游 v0.59.0 为 5 个逐字相同加 1 个新增头文件；无特权交叉编译出带 `S3TRACE` 的内层 Phoc（SHA256 `692e59d2…7a0`）；私有夹具仅替换 inner 后 newim、mapped 各 1/1 窗 rc=0。`check-s3.py` 2/2 退出 0，两轮都判 `timeout=1 owner=G2 G2=dead`、`final=aborted`、`window=ack-no-commit`，符合[否证判据](stevia-s3-trace-20270102.md#下一次怎样否证)中“支持该次 G2 残留”的四项同时条件。** `check-replug.py` 的 S1 时序命中 2/2（`hit=1`），但两轮均带 `timeout` 标志——这是 S3 要观测的布局事务超时，不是无异常通过。未上机、未部署，未验证配对 state-only 提交、其它模式或实体热插拔。

[源包核对](artifacts/stevia-s3-run-20270102/source-check.txt) · [工具链与 SHA256](artifacts/stevia-s3-run-20270102/inputs.txt) · [S3 判别 newim](artifacts/stevia-s3-run-20270102/check-s3-fix-newim-1.txt) / [mapped](artifacts/stevia-s3-run-20270102/check-s3-fix-mapped-1.txt) · [S1 摘录](artifacts/stevia-s3-run-20270102/check-replug-extract.txt) · [单窗 TSV](artifacts/stevia-s3-run-20270102/check-replug-single.tsv) · [补丁](../patches/stevia-s3-trace-20270102/phoc-v0.59.0.patch) · [分析器](../scripts/stevia-353/check-s3.py) · [S1 检查器](../scripts/stevia-353/check-replug.py) · [源码包](../../../device/out/stevia-s3-20270102/src/phoc_0.59.0-1.dsc) · [插桩件](../../../device/out/stevia-s3-20270102/build/src/phoc)

## 1. Debian 0.59.0-1 源包核对

从 `https://deb.debian.org/debian/pool/main/p/phoc/` 只读下载到私有目录 `device/out/stevia-s3-20270102/src/`：`phoc_0.59.0-1.dsc`、`phoc_0.59.0.orig.tar.xz`、`phoc_0.59.0.orig.tar.xz.asc`、`phoc_0.59.0-1.debian.tar.xz`。三个数据文件的 SHA256 与 `.dsc` 签名内 `Checksums-Sha256` 全部相符（orig `cbaa103b…2e07`、debian `b76e9eea…a246`）。`dpkg-source -x --no-check` 展开到 `phoc-0.59.0-debian/`；其 `debian/changelog` 为 `0.59.0-1`。

```bash
mkdir -p device/out/stevia-s3-20270102/src && cd device/out/stevia-s3-20270102/src
base=https://deb.debian.org/debian/pool/main/p/phoc
for f in phoc_0.59.0-1.dsc phoc_0.59.0.orig.tar.xz phoc_0.59.0.orig.tar.xz.asc phoc_0.59.0-1.debian.tar.xz; do
  curl -fsSL --max-time 120 -O "$base/$f"
done
sha256sum -c <<'EOF'
cbaa103be9252b9a9fe0c8fa0afd0334aaca0e9e417ae304065ac1d95db02e07  phoc_0.59.0.orig.tar.xz
b76e9eea44966f925df54c2485b1edd6ee33e53d77fbaa99cb3182789405a246  phoc_0.59.0-1.debian.tar.xz
EOF
dpkg-source -x --no-check phoc_0.59.0-1.dsc phoc-0.59.0-debian
```

- `debian/patches/series` 只有 `Apply-upstream-patches.patch`，该补丁只改 `subprojects/wlroots-0.20.x/` 的 `wlr_text_input_v3.h`、`wlr_layer_shell_v1.c`、`wlr_text_input_v3.c`，不改 `src/`。
- 与本地只读 Git 对象 `v0.59.0^{commit}` = `caebbe49fc18ae34af73e8517ced4313000ab65c` 的 `git archive` 相比（排除 `debian/`、`subprojects/`），源文件零差异，仅多 `dpkg-source` 的 `.pc/`。
- 5 个修改目标文件在 Debian 展开树与上游 v0.59.0 间 SHA256 逐一相同：`layer-surface.c`、`layer-surface.h`、`layout-transaction.c`、`layout-transaction.h`、`server.c`；第 6 个 `src/s3-trace.h` 两边都不存在，由插桩新增。
- 在隔离 `GIT_CEILING_DIRECTORIES` 的全新 Debian 0.59.0-1 副本上，`phoc-v0.59.0.patch` 的 `git apply --no-index --check --whitespace=error-all`、正套、反套检查、反套均 rc=0，反套后与初始树 0 行差异；正套后再正套 rc=1 被拒。补丁无需适配版。

## 2. 无特权构建与符号核验

全程仅在 `device/out/stevia-s3-20270102/` 内写，无 sudo、无系统根改动、无共享源树改动。把补丁用 `patch --batch --fuzz=0 -p1` 套到 Debian 0.59.0-1 副本 `src/instr/`，以宿主交叉工具链和只读 `/opt/elden/arm64-sid` sysroot 配置：

```bash
meson setup build src/instr --cross-file cross.ini --wrap-mode=nodownload \
  --default-library=static -Dembed-wlroots=enabled \
  -Dwlroots:default_library=static -Dwlroots:renderers=gles2 \
  -Dxwayland=disabled -Dtests=false -Dman=false
ninja -C build -j16 src/phoc
```

本机 `meson 1.10.1`、`ninja 1.13.2`、`aarch64-linux-gnu-gcc 15.2.0`、`qemu-aarch64 10.2.1`；sysroot 提供 `wlroots-0.20 0.20.2`、`gmobile 0.7.5`、`glib 2.90.1` 等。Debian 包同样使用内嵌静态 wlroots，因此构建也嵌入带 Debian text-input v2 补丁的 `subprojects/wlroots-0.20.x`，未用发行件替代。

产物为 aarch64 ELF，SHA256 `692e59d22b47b8d1ab3666a07ad585f9385e4b4a4db1fc86bdb1256186e617a0`，`strings` 含 `S3TRACE %u %li %s`，`nm` 有 `phoc_s3_request` / `phoc_s3_trace`，大小 7,456,848 字节（带 debug_info，未 strip）。

**构建差异限制**：为匹配可用 sysroot 和夹具路径，显式关闭 Xwayland、只启用 gles2 渲染器。与发行件 NEEDED 相比少了 `libvulkan.so.1`、`libxcb-errors.so.0`、`libxcb-ewmh.so.2`、`libxcb-icccm.so.4`、`libxcb-res.so.0`、`libxcb-composite.so.0`。夹具本来就用 `--no-xwayland` 和 `WLR_RENDERER=pixman`；插桩涉及的 6 个 `src/` 文件与 0.59.0-1 源一致，但该件不是与 Debian 二进制逐字/逐依赖等价的替代，不能外推到 Xwayland/Vulkan 路径。

## 3. 私有夹具与实跑判别

夹具副本在 `device/out/stevia-s3-20270102/work/`：`root/usr/bin/phoc` 保持发行件 SHA256 `0f2b6bd8f46276631332b63a9c587f29c5004ef83365a0f98ba165651b6ec882` 只作 outer；Stevia A 按原流程套 `stevia-input-surface-20270101/input-surface.patch` 后交叉构建，`A/src/pos-app.c` SHA256 `e23f6d34…e382`。仅对生成出来的私有 `replug-run.py` 做两行改动：新增 `inner_phoc` 并只把 inner `daemon('phoc', ...)` 指向插桩件，见[夹具改动 diff](artifacts/stevia-s3-run-20270102/inner-phoc-fixture.patch)。两轮 `parent.log` 的 `S3TRACE` 计数均为 0，确认 outer 未被替换。刺激脚本、外屏关闭顺序、`withdraw-name` 触发、OSK 候选和私有总线会话均未改。

复跑命令（仓根，私有目录可重建；只读 sysroot）：

```bash
s=phosh/stevia/scripts/stevia-353
d=$PWD/kernel/cache/build/stevia-353-20261229
W=$PWD/device/out/stevia-s3-20270102/work
clean=(env -i PATH=/usr/bin:/bin LANG=C.UTF-8 HOME="$W/home" TMPDIR="$W/home" XDG_DATA_DIRS=/opt/elden/arm64-sid/usr/share:/usr/share)
"${clean[@]}" python3 -B "$PWD/device/out/stevia-s3-20270102/work/replug-run.py" \
  "$W" "$W/fix-newim-1" A withdraw-name --trace-lifecycle --osk-bin "$W/build-A/src/phosh-osk-stevia"
"${clean[@]}" python3 -B "$PWD/device/out/stevia-s3-20270102/work/replug-run.py" \
  "$W" "$W/fix-mapped-1" A withdraw-name --trace-lifecycle --osk-bin "$W/build-A/src/phosh-osk-stevia"
python3 -B "$s/check-s3.py" "$W/fix-newim-1/phoc.log"
python3 -B "$s/check-s3.py" "$W/fix-mapped-1/phoc.log"
```

本轮实跑分母：newim 1/1、mapped 1/1，运行器与 OSK 均 rc=0。

|样本|`check-replug` extract|`check-s3.py`|超时归属与关键账|结论|
|---|---|---|---|---|
|fix-newim-1|`hit=1`, `flags=timeout`, order `+NGRACWDNGR-D+NGRATD`, IM `47,55,53`, `ack_commits=29:0`|rc=0|`T3 timeout=1 owner=G2 G2=dead arm_us=3000229`；`C2/G2/L2 adds=1 notifies=0 final=aborted last=29 raw=29 wires_after_ack=0 mapped_at_send=0 destroy_output=2`，`window=ack-no-commit`|支持 G2 残留|
|fix-mapped-1|`hit=1`, `flags=timeout`, order `+NGRACWDNGRACWDT`, IM `47,55`, `ack_commits=32:0`|rc=0|`T4 timeout=1 owner=G2 G2=dead arm_us=3002087`；`C2/G2/L2 adds=2 notifies=1 final=aborted last=32 raw=32 wires_after_ack=0 mapped_at_send=1 ever_mapped=1 destroy_output=0`，`window=ack-no-commit`|支持 G2 残留|

两轮都同时看到判据的四项：末号与 raw ack 相同（29/29、32/32）；ack 后至销毁无该主面 `commit`（`wires_after_ack=0`，newim #131 ack→#132 destroy、mapped #144 ack→#147 destroy）；内部 destroy 早于 timeout（#132→#223、#147→#150，约 3.00 s 后超时）；同一事务 `T` 的唯一等待项就是已销毁的 G2，没有别层余项。`check-s3.py` 退出 0 只说明输入账本自洽、分类成立，不等于无超时；本轮确实各有 1 次 `Timeout (3000ms)` 告警。完整脱敏 S3TRACE 原始行与逐事件账本见 [newim trace](artifacts/stevia-s3-run-20270102/s3trace-fix-newim-1.log) / [mapped trace](artifacts/stevia-s3-run-20270102/s3trace-fix-mapped-1.log) 及两份 `check-s3-*.txt`。

## 4. 首错、负结果与限制

- **首错**：首次在共享仓内的私有副本直接执行 `git apply --no-index`，补丁没有落到副本（`src/s3-trace.h` 不存在、构建后 `strings` 查 `S3TRACE` 为 0 才发现）。改为 `patch --batch --fuzz=0 -p1` 重打并重编后符号出现；之后用 `GIT_CEILING_DIRECTORIES` 把副本与共享仓隔离再以 `git apply --no-index` 复核正反套，均 rc=0/被拒 1。
- **检查器边界**：`check-replug.py` 命令行入口要求完整 10 轮矩阵；本轮按任务只跑 newim、mapped 各 1 窗，改用其未修改的 `extract()` 原函数逐轮产出 flags 与摘录，没有伪造完整矩阵。两轮 `flags=timeout`，因此不能报“check-replug 全过”；`hit=1` 仅说明 S1 时序命中。
- **未验证**：只替换了 inner Phoc，未做 state-only 配对提交、client 无新 buffer 反证、其它 S1 模式、实体热插拔或真机；未证明候选修复行为或最终用户可见恢复；不声称官方 Debian 二进制可复现（构建选项有上述 NEEDED 差异）。未调用 sudo、未触碰真机与共享源码树。
