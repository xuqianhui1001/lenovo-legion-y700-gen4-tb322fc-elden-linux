# phoc !829：PhocGestureEdgeSwipe 手势专项测试（2027-01-03，纯离线）

**在 `0001` gesture 补丁后新增 `0002` 测试补丁，12 项 `PhocGestureEdgeSwipe` 单测全部通过；整仓 `meson test` 85/99 PASS，14 项失败仍是宿主未编 wlroots X11 后端的既有环境阻塞。**

- 补丁目录：[phoc-edge-swipe-rework-20270102/](../patches/phoc-edge-swipe-rework-20270102/)
- 新增补丁：[0002-tests-Add-PhocGestureEdgeSwipe-tests.patch](../patches/phoc-edge-swipe-rework-20270102/0002-tests-Add-PhocGestureEdgeSwipe-tests.patch)（`tests/test-gesture-edge-swipe.c` + `tests/meson.build` 加 1 行；基线 `0aea1d6d` 上接 `0001` 后 `git apply --check` + `git apply` rc=0）
- 证据：[12 项 TAP](artifacts/phoc-829-gesture-tests-20270103/test-gesture-edge-swipe.tap) · [完整日志](artifacts/phoc-829-gesture-tests-20270103/test-gesture-edge-swipe.log) · [整仓 meson test 摘要](artifacts/phoc-829-gesture-tests-20270103/meson-test-summary.txt) · [输入 SHA256](artifacts/phoc-829-gesture-tests-20270103/inputs.txt)

## 覆盖范围

| 测试用例 | 断言要点 |
|---|---|
| `properties` | `edge-width=16`、`min-threshold=32`、`threshold-fraction=0.25` 默认值与 set/get |
| `accept-left` | 左边缘 band 内 touch begin 仅激活不接受；未达 `max(32,width*0.25)=256` 不 begin；达阈值 claim 并发 `edge-swipe-begin(LEFT)`；后续 update 进度 0.5/超界钳到 1.0；end 发 `edge-swipe-end(cancelled=FALSE)` |
| `accept-all-edges` | 四边各自最近边判定与垂直 extent 阈值（左右 256、上下 192），begin/end 携带对应 edge |
| `reject-outside-band` | 画面中央 begin 不激活、无信号 |
| `reject-away-from-edge` | 背离边缘达 `-threshold` 即 denied，无 begin/end |
| `reject-along-edge` | 沿边移动且无向内进展达阈值即 denied |
| `diagonal-requires-inward` | 向内达阈值但 `inward <= |tangential|` 不接受；转为向内占优后接受 |
| `reject-end-before-threshold` | 未达阈值抬手标记 denied，无任何 begin/update/end |
| `cancel-after-accept` | 接受后 TOUCH_CANCEL 发 `edge-swipe-end(cancelled=TRUE)` |
| `second-touch-cancels` | 已接受时第二指 begin 取消手势并清空跟踪，后续原指事件被忽略 |
| `ignores-other-sequences` | 其它 touch id 的 update/end 不改变跟踪序列 |
| `custom-properties` | `edge-width=8` 边界（9 拒、8 收）；`min-threshold=64, threshold-fraction=0.01` 阈值 64；`min-threshold=10, threshold-fraction=0.5` 阈值 512（511 不接、512 接） |

测试直接在 server 内构造 `PhocEvent` 调 `phoc_gesture_handle_event()`，不依赖 Wayland 客户端；用 `[output:*%*%*] mode=1024x768` 配置一个确定尺寸的输出，并等待输出就绪。为可在无 X11 后端的宿主跑通，仅当编译期 `WLR_HAS_X11_BACKEND == 0` 时把 `WLR_BACKENDS` 覆盖为 `headless`；上游 CI 编有 X11 后端时沿用 `meson test` 的 `x11` 环境。

## 验证

```sh
cd /home/xuqianhui/y700-elden/device/out/phoc-offline-20270102/edge-src
meson compile -C build-host
meson test -C build-host --print-errorlogs gesture-edge-swipe   # 1/1 OK, 12/12 TAP ok
meson test -C build-host --print-errorlogs                      # 85/99 PASS, 14 FAIL = X11 backend disabled
```

干净应用复验（临时 worktree `0aea1d6d`，用后已移除）：

```sh
for p in phosh/phoc/edge-swipe/patches/phoc-edge-swipe-rework-20270102/000*.patch; do
  git apply --check "$p" && git apply "$p"
done   # 0001+0002 均 rc=0
```

## 限制与下一步

- 仅 x86_64 宿主离线测试；未上机、未修改真机、未推送、未 resolve 上游线程。
- 14 项既有失败均为宿主内嵌 wlroots 无 X11 后端（`Cannot create X11 backend: disabled at compile-time`），与 `0002` 无关；本轮未安装依赖伪造通过。
- 仍需人工/上游决定是否把 `0002` 与 `0001` 一起推送 !829，或在 MR 中作为测试补充；未验证真实触摸设备/真机手势路径与消费端（本补丁仍无 consumer）。
