# Stevia：客户端 ack 后补状态提交候选在完整 S1 离线矩阵复验（2027-01-03）

**在 `layer_surface_configure()` 的 `ack_configure` 后无条件补一次 `wl_surface_commit()`（无 buffer），私有宿主夹具完整 10 轮 S1 矩阵中 7 轮候选（`fix-*`）全部 `hit=1`、`flags=-`、超时 0，`fix-newim-1/2` 与 `fix-mapped-1` 原先的 3 条 `Timeout (3000ms)` 全消；4/4 次失名恢复输入仍转发 `v`；插桩内层 Phoc 对这 3 个 G2 窗口均判 `window=one-commit-paid`、`wires_after_ack=1`、`timeouts=0`，且注入提交与上次提交之间 `attach` 数为 0。** 这是宿主离线候选验证：未上机、未部署、未外发，未修改 Phoc，也未把该候选作为上游修复签收。

[配对实验前轮](stevia-s3-pair-20270103.md) · [S3 同版插桩实跑](stevia-s3-run-20270102.md) · [S1 原基线](stevia-replug-20270101.md) · [候选补丁](../patches/stevia-ack-commit-20270103/0001-contrib-layersurface-commit-state-after-ack-configure.patch) · [完整 runs.tsv](artifacts/stevia-s3-clientfix-20270103/runs.tsv) · [协议/控制摘录](artifacts/stevia-s3-clientfix-20270103/events.txt) · [输入 SHA256](artifacts/stevia-s3-clientfix-20270103/inputs.txt)

## 1 候选与私有构建

只改 `src/contrib/layersurface.c` 的 `layer_surface_configure()`：`zwlr_layer_surface_v1_ack_configure (surface, serial);` 后若 `priv->wl_surface` 非空则调用 `wl_surface_commit (priv->wl_surface);`。理由是 Wayland 侧 `ack_configure` 要在后续 `wl_surface.commit` 才生效；当 configure 尺寸与客户端刚提交的 buffer 相同时 GTK 不重绘，于是没有 commit，布局事务保持 pending。候选不按 serial 或环境变量筛选，适用于每次 configure；补丁源自未修改上游 `0.59.0`（`cd4d168b`）对 `A` 树的唯一差异。

私有目录 `device/out/stevia-s3-clientfix-20270103/work/`：

- `base`：上游 Stevia 0.59.0 源码（与上轮 `base` 一致），`build-base/src/phosh-osk-stevia` SHA256 `d8f90bab…32eca76`。
- `A`：在 `base` 上先应用既有 [input-surface 候选](../patches/stevia-input-surface-20270101/input-surface.patch)，再应用本轮 ack 后提交补丁；`layersurface.c` SHA256 `02fb23d4…cbf78a`，`build-A/src/phosh-osk-stevia` SHA256 `c645448e…b25e`。
- 夹具沿用 `device/out/stevia-s3-20270102/work/` 的 `root/foot/click/links` 与 `replug-run.py`（仅把 inner Phoc 指向同版 Debian 0.59.0-1 加 S3TRACE 的私有件 `bin/phoc-s3trace`，SHA256 `692e59d2…617a0`）；outer 保持发行件 `root/usr/bin/phoc`。私有交叉构建全程无 sudo、无系统根改动、未改共享源码树。

```bash
W=/home/xuqianhui/y700-elden/device/out/stevia-s3-clientfix-20270103/work
clean=(env -i PATH=/usr/bin:/bin LANG=C.UTF-8 HOME="$W/home" TMPDIR="$W/home" \
  XDG_DATA_DIRS=/opt/elden/arm64-sid/usr/share:/usr/share)
cd "$W"; ulimit -c 0
for b in A base; do
  "${clean[@]}" meson setup "build-$b" "$b" --cross-file "$W/cross.ini" \
    --wrap-mode=nodownload -Dtests=false >"setup-$b.log" 2>&1
  "${clean[@]}" ninja -C "build-$b" -j 8 src/phosh-osk-stevia data/gschemas.compiled \
    >"compile-$b.log" 2>&1
done
for tag in fix-burst-1 fix-closed-1 fix-newim-1 fix-mapped-1 base-burst-1 \
           base-closed-1 base-healthy-1 fix-healthy-1 fix-closed-2 fix-newim-2; do
  bin=A; [[ $tag == base-* ]] && bin=base
  "${clean[@]}" timeout -k 8 75 /usr/bin/python3 -B "$W/replug-run.py" "$W" \
    "$W/$tag" A withdraw-name --trace-lifecycle \
    --osk-bin "$W/build-$bin/src/phosh-osk-stevia" >"$tag.log" 2>&1 || true
done
(cd "$W" && "${clean[@]}" python3 -B \
  /home/xuqianhui/y700-elden/phosh/stevia/scripts/stevia-353/check-replug.py \
  "$W" events.txt >runs.tsv) || true
```

## 2 完整 10 轮 S1 矩阵结果

| 样本 | run/osk rc | hit | order | `v` 转发 | 超时 | check-replug flags |
|---|---|---|---:|---:|---:|---|
| fix-burst-1 | 0/0 | 1 | `+NGRACWDT` | — | 0 | `-` |
| fix-closed-1 | 0/0 | 1 | `+NGRACWD-+NGRATD` | 1 | 0 | `-` |
| fix-closed-2 | 0/0 | 1 | `+NGRACWD-+NGRATD` | 1 | 0 | `-` |
| fix-healthy-1 | 0/0 | 1 | `+NGRA-D+NGRATD` | — | 0 | `-` |
| fix-mapped-1 | 0/0 | 1 | `+NGRACWDNGRACWDT` | — | 0 | `-` |
| fix-newim-1 | 0/0 | 1 | `+NGRACWDNGR-D+NGRATD` | 1 | 0 | `-` |
| fix-newim-2 | 0/0 | 1 | `+NGRACWDNGR-D+NGRATD` | 1 | 0 | `-` |
| base-burst-1 | 1/−6 | 1 | `+NGRACWDT!!` | — | 0 | `exit`（负控，同旧基线） |
| base-closed-1 | 1/−6 | 1 | `+NGRACWD-!!` | — | 0 | `exit`（负控，同旧基线） |
| base-healthy-1 | 0/0 | 1 | `+NGRA-D+NGRATD` | — | 0 | `-` |

- 对比[上一轮完整矩阵](artifacts/stevia-replug-20270101/runs.tsv)：`fix-mapped-1` 的 `timeout` 由 1→0（旧 `ack_commits=32:0`）、`fix-newim-1/2` 的 `timeout` 由 1→0（旧 `ack_commits=29:0`）；其余 7 轮的行内容（`hit/order/输入/负控`）不变。7 个 `fix-*` 候选轮全部 `flags=-`，`check-replug.py` 唯一非零原因仍是 2 个原版（无 input-surface 补丁）负控的 `exit` 标志，非本轮回归。
- 4 个恢复输入候选轮 `sent=received=text_v3=1`；`fix-mapped-1`、`fix-burst-1` 双撤和 `fix-healthy` 对照仍 rc=0。所有日志 `CRITICAL=0`、`assertion=0`（原版负控只计其既有断言退出）。

## 3 服务端与协议侧证据

- 用同版插桩 inner 对 `fix-newim-1`、`fix-newim-2`、`fix-mapped-1` 跑 `check-s3.py`，3/3 输出 `window=one-commit-paid`、`wires_after_ack=1`、`timeouts=0`、`final=notified`；分别 `adds=1 notifies=1 last=29 raw=29`、`adds=1 notifies=1 last=29 raw=29`、`adds=2 notifies=2 last=32 raw=32`。对应上轮同窗口为 `ack-no-commit`、`timeouts=1`。证据：[newim-1](artifacts/stevia-s3-clientfix-20270103/check-s3-fix-newim-1.txt) / [newim-2](artifacts/stevia-s3-clientfix-20270103/check-s3-fix-newim-2.txt) / [mapped-1](artifacts/stevia-s3-clientfix-20270103/check-s3-fix-mapped-1.txt)。
- 客户端协议日志确认补的提交紧跟 ack，且与同面上次提交之间 `attach=0`（状态提交、无新 buffer）：`fix-newim-1` role #62 serial 29/#53、`fix-newim-2` serial 29/#60、`fix-mapped-1` serial 32/#53，均 `attach=0`，见[状态提交摘录](artifacts/stevia-s3-clientfix-20270103/state-only-evidence.txt)。`check-s3.py` 对其余非 G2 模式的窗口按其设计报 “select exactly one connection with G2 / missing G2 IM end”，不作 G2 判读。

## 4 首错、判读边界与下一步

- **首错**：首轮 10 个样本全部 rc=1，日志为 `ModuleNotFoundError: No module named 'replug'`——新私有副本只复制了 `replug-hold.py` 与 `replug-run.py`，漏复制生成的 `replug.py`；补齐该生成件后原样重跑得到上表，候选未因该错误改动。
- **判读**：支持“修复归属在客户端 ack 后提交”而不是仅让 Phoc 退账：候选在 7 个 S1 候选轮中直接使 3/3 超时窗口消失且保留输入恢复；Phoc 侧把待 ack 层在销毁时退账仍未实现/未验证，而且生产 `PhocLayoutTransaction` 只有计数器，无法按层幂等退账（超时 abort 后层上的 `pending_serial` 也不清零），若要单独上游化需先补按层所有权跟踪，不能直接减计数。
- **限制**：仅 x86_64 宿主离线、私有嵌套夹具、关闭 Xwayland/Vulkan 的构建组合；未验证真实客户端渲染结果、其他客户端、其他模式（如 `rot`/`anim-*` 全套）、实体撤屏重插与输入恢复、真机部署或与 `!838`/Stevia 上游 MR 的关系；PMS/Phoc 其它待办未触碰，未改任务板历史签收。下游上机仍见 `t-20270102-f125bd` 与 [S1 上机计划](stevia-replug-20270101.md)。
