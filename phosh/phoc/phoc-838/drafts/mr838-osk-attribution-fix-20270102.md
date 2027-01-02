# !838 描述中 OSK 3 s 超时归因更正草稿（仅本地，未外发）

- 对象：`World/Phosh/phoc!838` 描述里“带终端与 OSK 旋转 3/11 次仍 `Timeout (3000ms)`（mapped layer surface not acking a second configure）；cause not identified yet”的旧表述。
- 依据：[t136-osk-timeout-attribution-20261226.md](../reports/t136-osk-timeout-attribution-20261226.md) §0/§1、[phoc-3s-osk-ack-attribution-20261226.md](../reports/phoc-3s-osk-ack-attribution-20261226.md) §0/§3.2（2026-12-28 上机 `WAYLAND_DEBUG=client` 已闭环）。
- 结论口径：根因在 stevia 客户端“ack 了第二个 configure 但不产生 commit”（该 configure 尺寸等于客户端刚提交的 buffer 尺寸，GTK3 无 resize/commit 需求；phoc 的 ack 判据是带 ack 的 `wl_surface.commit`）。在 stock `phoc 0.59.0-1` 无任何 `!838` 补丁时同样复现，故不是 `!838` 的回归；修复方向在 stevia 侧 `ack_configure` 后补一次 state-only `wl_surface.commit`。

## 建议替换 `!838` 描述中的对应段落（英文，待用户核对后决定是否更新）

> On-device (single DSI output, main 01b6fde7 + this commit): 11 lock-screen rotations → 0 `Timeout (3000ms)`, 0 assertions, 0 critical in `journalctl -b _COMM=phoc`. With a terminal and the on-screen keyboard open, 3 of 11 rotations can still log `Timeout (3000ms) expired with 1 configures pending`. This is not a regression from this MR: it reproduces with stock phoc 0.59.0-1 without !838. Wayland tracing shows the OSK client acks the second configure but does not commit because that configure echoes the buffer size it just committed; phoc waits for an acking commit. The fix belongs on the stevia client side (state-only `wl_surface.commit` after `ack_configure`). Multi-output and output hotplug not verified on hardware.

## 替换前旧句（留档）

> With a terminal and the on-screen keyboard open, 3 of 11 rotations still log `Timeout (3000ms) expired with 1 configures pending` (mapped layer surface not acking a second configure); same with the split-out behaviour patch, cause not identified yet.

## 边界

- 本文件只作本地草稿；未修改任何上游 MR/issue，未外发邮件或 API 评论。
- 若用户决定更新，只需改 `!838` 描述文字，不需要为此在 `!838` 补 phoc 逻辑；stevia 修复属独立项目/后续件。
