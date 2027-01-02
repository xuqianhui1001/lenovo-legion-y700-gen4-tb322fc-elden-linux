# Stevia S3：末 ack 后补一次 state-only 提交的配对实验（2027-01-03）

**私有宿主夹具 4 轮：不提交基线 newim/mapped 两轮均 3 s 超时且唯一等待项为已销毁的 G2；只在末 ack 后、销毁前补一次无新 buffer 的 `wl_surface.commit` 后，newim/mapped 两轮均 `one-commit-paid`、`timeouts=0`，不再超时。** 这验证了[上一轮缺口](stevia-s3-run-20270102.md)的因果链：G2 在末 ack 后没有主面提交，布局事务才停在已销毁层上。客户端补提交只是诊断配对，不是候选修复；未改 Phoc，未上机、未部署。

[分析器](../scripts/stevia-353/check-s3.py) · [配对检查器](../scripts/stevia-353/check-s3-pair.py) · [客户端诊断补丁](../patches/stevia-s3-pair-20270103/0001-contrib-layersurface-add-private-S3-pair-state-only-commit-diagnostic.patch) · [夹具改动](artifacts/stevia-s3-pair-20270103/fixture-replug-run.diff) · [S1 检查器](../scripts/stevia-353/check-replug.py)

## 输入、边界与诊断闸门

- 复用[上一轮](stevia-s3-run-20270102.md)的 Debian 0.59.0-1 插桩内层 Phoc（SHA256 `692e59d2…617a0`）与私有夹具，仅替换 inner；四轮 `parent.log` 的 `S3TRACE` 计数均为 0，outer 未被替换。工具链、sysroot 与构建差异限制同上轮（无窗口系统/真机、关闭 Xwayland、gles2-only）。
- 基线 Stevia 二进制沿用上一轮 A 构建（SHA256 `d00509fe…ae09`）；配对构建只在私有副本 `device/out/stevia-s3-pair-20270102/work/A/src/contrib/layersurface.c` `layer_surface_configure()` 的 `ack_configure` 后加环境变量闸门：仅当配置 serial 等于 `STEVIA_S3_ACK_SERIAL` 时打印 `S3PAIR state-commit` 并直接调用 `wl_surface_commit()`，无 `attach`，随后仍由原有路径 ack/关闭。配对二进制 SHA256 `90a3e047…114f`。`replug-run.py` 私有副本只改两处：inner Phoc 绝对路径与把该环境变量传入私有总线子进程，见[夹具改动](artifacts/stevia-s3-pair-20270103/fixture-replug-run.diff)。
- 刺激、外屏关闭顺序、`--allow-replacement`、OSK 候选和私有总线会话均未改；仅运行 `newim`、`mapped` 各基线/配对 1 窗。四轮运行器、OSK 均 rc=0。基线/配对使用同一私有工作树和 home，各自结果目录独立。

```bash
cd /home/xuqianhui/y700-elden
W=$PWD/device/out/stevia-s3-pair-20270102/work
BASEBIN=$PWD/device/out/stevia-s3-20270102/work/build-A/src/phosh-osk-stevia
clean=(env -i PATH=/usr/bin:/bin LANG=C.UTF-8 HOME="$W/home" TMPDIR="$W/home" \
  XDG_DATA_DIRS=/opt/elden/arm64-sid/usr/share:/usr/share)
for m in newim mapped; do
  timeout -k 8 120 "${clean[@]}" python3 -B "$W/replug-run.py" "$W" \
    "$W/base-$m-1" A withdraw-name --trace-lifecycle --osk-bin "$BASEBIN"
done
timeout -k 8 120 env -i PATH=/usr/bin:/bin LANG=C.UTF-8 HOME="$W/home" TMPDIR="$W/home" \
  XDG_DATA_DIRS=/opt/elden/arm64-sid/usr/share:/usr/share STEVIA_S3_ACK_SERIAL=29 \
  python3 -B "$W/replug-run.py" "$W" "$W/pair-newim-1" A withdraw-name --trace-lifecycle
timeout -k 8 120 env -i PATH=/usr/bin:/bin LANG=C.UTF-8 HOME="$W/home" TMPDIR="$W/home" \
  XDG_DATA_DIRS=/opt/elden/arm64-sid/usr/share:/usr/share STEVIA_S3_ACK_SERIAL=32 \
  python3 -B "$W/replug-run.py" "$W" "$W/pair-mapped-1" A withdraw-name --trace-lifecycle
s=phosh/stevia/scripts/stevia-353
for r in base-newim-1 pair-newim-1 base-mapped-1 pair-mapped-1; do
  python3 -B "$s/check-s3.py" "$W/$r/phoc.log"
done
python3 -B "$s/check-s3-pair.py" "$W/pair-newim-1"
python3 -B "$s/check-s3-pair.py" "$W/pair-mapped-1"
```

## 结果

| 轮次 | `check-s3.py` | 超时 | `check-replug` extract | 窗口 |
|---|---|---:|---|---|
| base-newim-1 | `T3 timeout=1 owner=G2 G2=dead arm_us=3000328`；G2 `adds=1 notifies=0 final=aborted last=29 raw=29 wires_after_ack=0` | 1 | `hit=1, flags=timeout, ack_commits=29:0` | `ack-no-commit` |
| pair-newim-1 | G2 `adds=1 notifies=1 final=notified last=29 raw=29 wires_after_ack=1` | 0 | `hit=1, flags=-` | `one-commit-paid` |
| base-mapped-1 | `T4 timeout=1 owner=G2 G2=dead arm_us=3001431`；G2 `adds=2 notifies=1 final=aborted last=32 raw=32 wires_after_ack=0` | 1 | `hit=1, flags=timeout, ack_commits=32:0` | `ack-no-commit` |
| pair-mapped-1 | G2 `adds=2 notifies=2 final=notified last=32 raw=32 wires_after_ack=1` | 0 | `hit=1, flags=-` | `one-commit-paid` |

四轮 `check-s3.py` 均退出 0（账本自洽）；基线每窗有 1 条 `Timeout (3000ms)`，配对两窗 0 条。[基线 server 账](artifacts/stevia-s3-pair-20270103/check-s3-base-newim-1.txt) / [配对 server 账](artifacts/stevia-s3-pair-20270103/check-s3-pair-newim-1.txt) / [S1 基线摘录](artifacts/stevia-s3-pair-20270103/check-replug-base.txt) / [S1 配对摘录](artifacts/stevia-s3-pair-20270103/check-replug-pair.txt)。

**客户端无新 buffer 与无更新 configure 的证据**：`check-s3-pair.py` 同时检查 `osk.log`（`WAYLAND_DEBUG=client`）与 `phoc.log`，配对两窗均输出 `pair-ok … state-only=1 timeout=0`：

- newim：`zwlr_layer_surface_v1#62.ack_configure(29)` 后紧跟 `S3PAIR state-commit serial=29` 和 `wl_surface#53.commit()`；该面上次提交到注入提交之间 `attach` 数为 0；注入提交后才 `zwlr_layer_surface_v1#62.destroy()`，且该层生命周期内无新 configure。服务端同号 current=29，`T3 notify 1->0`、`clear` 均早于 `destroy`，`timeouts=0`。
- mapped：`ack_configure(32)` 后紧跟 `S3PAIR state-commit serial=32` 和 `wl_surface#58.commit()`；上次提交（带 buffer）到注入提交之间 `attach` 数为 0；注入提交后才 `closed()`/销毁，层生命周期内无新 configure。服务端同号 current=32，`T4 notify 1->0`、`clear` 早于 `detach/unmap/destroy`，`timeouts=0`。

完整证据：[配对 newim](artifacts/stevia-s3-pair-20270103/check-pair-newim-1.txt) / [配对 mapped](artifacts/stevia-s3-pair-20270103/check-pair-mapped-1.txt) / [四轮 S3TRACE 摘录](artifacts/stevia-s3-pair-20270103/) / [输入 SHA256](artifacts/stevia-s3-pair-20270103/inputs.txt)。对两种基线运行同一检查器均因 `S3PAIR marker=0` 退出 1，确认不会把未注入轮误判为配对通过。

## 判读与限制

1. 两种模式都在“只补一次状态提交、无新 buffer、无新 configure”后从 `ack-no-commit`/超时变为 `one-commit-paid`/无超时；这与[!838 归因更正草稿](../../phoc/phoc-838/drafts/mr838-osk-attribution-fix-20270102.md)“OSK 3 s 超时来自 ack 后没有提交，而非 mapped 面未 ack 第二次 configure”一致。
2. 这不是修复验收：诊断补丁由环境变量指定 serial，只在末 ack 后人工注入；未证明客户端默认应在每次 ack 后主动状态提交，也未实现 Phoc 侧对已销毁 pending 层的处理。两窗只覆盖 `newim`、`mapped`，未跑其它 S1 模式、真实客户端自然路径、实体撤屏重插、输入恢复或真机；无 Xwayland/Vulkan 路径。
3. “无新 buffer”由客户端协议日志确认两次提交之间无 `wl_surface.attach`；未检查 GDK 内部缓冲状态或渲染结果。`check-s3-pair.py` 只接受单进程、单次注入、同连接 G2 的这段时序，不代替完整 S1 矩阵。

## 下一步

- 决定修复归属：客户端在 ack 后状态提交，还是 Phoc 不把已销毁/未映射 pending 层留在等待集合；先以本配对为最小回归，再补其它 S1 模式对照。
- 仍未完成：[实体撤屏重插与输入恢复](stevia-replug-20270101.md)与 `t-20270102-f125bd` 的实机窗口；本轮不代替上机。
