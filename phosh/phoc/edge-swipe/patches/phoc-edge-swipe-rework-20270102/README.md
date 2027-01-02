# phoc !829 edge-swipe rework（仅 gesture 层，2027-01-02）

将原 `wip/edge-swipe-back`（[phoc-edge-swipe-20261128/](../phoc-edge-swipe-20261128/)）按 guidog 在 `!829` 的 6 条行内意见重写为**不带 consumer 的纯 gesture 补丁**，基线为本地最新 `phoc` `main` `0aea1d6d`（2026-12-27）。原补丁目录未改动，未外发、未推送。

## 产物

- 干净补丁系列（基线 `0aea1d6d`，按顺序应用）：
  - `0001-gesture-Add-PhocGestureEdgeSwipe.patch`：新增 `src/gesture-edge-swipe.c`、`src/gesture-edge-swipe.h`，并在 `src/meson.build` 加入源列表。**不修改 `src/cursor.c`**，不注册监听、不调用 `phoc_view_close()` / `send_touch_cancel()`，无任何动作执行者。
  - `0002-tests-Add-PhocGestureEdgeSwipe-tests.patch`（2027-01-03）：新增 `tests/test-gesture-edge-swipe.c`（12 项手势单测）并在 `tests/meson.build` 加 1 行；应用在 `0001` 之后。
  - 两枚补丁在干净 `0aea1d6d` 上依次 `git apply --check` + `git apply` 均 rc=0；私有副本编译与单测见下。
- 手势测试专项报告（2027-01-03）：[phoc-829-gesture-tests-20270103.md](../../reports/phoc-829-gesture-tests-20270103.md)。

## guidog 6 条行内意见逐条闭环

| # | 意见（note） | 原问题 | rework 闭环位置 |
|---|---|---|---|
| 1 | 2966911：版权头 | `Copyright (C) 2026 Phoc Contributors` | `.c`/`.h` 均改为 `Copyright (C) 2026 The Phosh Developers`（`SPDX-License-Identifier: GPL-3.0-or-later`） |
| 2 | 2966912：GObject class doc 位置不对 | 类文档写在 `.h` 的 `_new` 前 | 类文档 `PhocGestureEdgeSwipe:` 移到 `.c` 私有结构上方；`.h` 只保留 `PhocGestureEdgeSwipeClass`/`PhocGestureEdgeSwipeEdge` 枚举文档 |
| 3 | 2966913：缺少手势接受/拒绝阈值 | 只靠 `emitted` 布尔在阈值处 emit，不维护 accept/deny 状态 | `handle_event()`：TOUCH_UPDATE 中满足 `inward >= max(min-threshold, extent * threshold-fraction) && inward > fabs(tangential)` 时 acceptance：`phoc_gesture_set_sequence_state(..., CLAIMED)` 并 emit `edge-swipe-begin`；移动方向背离边缘（`inward <= -threshold`）或沿边无向内进展（`inward <= 0 && fabs(tangential) >= threshold`）时 rejection：`...DENIED` 并 `phoc_gesture_reset()`；未达阈值就抬手也在 TOUCH_END 标记 `DENIED`；类文档写明判定口径 |
| 4 | 2966914：需处理所有屏幕边缘 | 枚举只有 LEFT/RIGHT，逻辑只判断左右 | `PhocGestureEdgeSwipeEdge` 扩为 `LEFT/RIGHT/TOP/BOTTOM`；`get_edge()` 计算触点到四条边距离并取最近边（在 `edge-width` 带内才接受），`get_motion()` 按边换算 inward/tangential，输出 extent 按左右取宽、上下取高 |
| 5 | 2966915：阈值应做类属性 | `#define MIN_THRESHOLD_PX 32.0` / `THRESHOLD_FRACTION 0.25` 硬编码 | 删除两个 `#define`；新增 GObject 属性 `min-threshold`（double，默认 `32.0`）与 `threshold-fraction`（double，默认 `0.25`），连同 `edge-width`（默认 `16`）在 `class_init` 安装、`init` 初始化、`set/get_property` 读写 |
| 6 | 2966916：破坏分层与信号命名 | cursor 回调里 `send_touch_cancel()` + `phoc_view_close()`，信号叫 `"back"` | 删除全部 cursor 接入/动作执行；信号改为状态语义的 `edge-swipe-begin`（参数 edge）、`edge-swipe-update`（参数 edge、归一化 progress）、`edge-swipe-end`（参数 edge、cancelled）；手势只检测并发出状态，不消费/操作触摸序列或视图；总结 note 2966917 的“先只做 gesture 本身（无 consumer）”同样满足 |

## 本地离线验证（2027-01-02，x86_64 宿主）

- 补丁卫生：`git diff --check` rc=0；新 `.c` 过 `.gitlab-ci/uncrustify.cfg`（`uncrustify -q -c ... -f src/gesture-edge-swipe.c | diff -u` 无差异）；`.h` 的 uncrustify 0.78 解析报错与仓库既有 `gesture-swipe.h` 同型（`G_DECLARE_DERIVABLE_TYPE` 宏 `frame parenthesis count`），非本补丁新增问题。
- 干净 `0aea1d6d` `git apply --check` + `git apply`：**rc=0**。
- 私有副本 `device/out/phoc-offline-20270102/edge-src`（同基线，含 `0001` + `0002`）：meson setup + `meson compile -C build-host`：**rc=0**；`meson test -C build-host gesture-edge-swipe`：**1/1 OK，12/12 TAP 通过**（`properties`、`accept-left`、`accept-all-edges`、四类拒绝、对角向内、cancel、第二指取消、其它序列忽略、自定义阈值/band）。
- `meson test`：**85/99 PASS**；14 项失败仍全是依赖 `WLR_BACKENDS=x11` 的 server 集成测试（本机内嵌 wlroots 未编 X11 后端，报 `Cannot create X11 backend: disabled at compile-time`），与 gesture/测试代码无关。新测在编译期 `WLR_HAS_X11_BACKEND=0` 时自动改用 `headless`，上游 CI 有 X11 后端时沿用 `meson test` 的 `x11` 环境。
- 严格限制：未上机验证；测试只覆盖 `PhocGestureEdgeSwipe` 状态机与属性，不覆盖真实触摸设备/消费端；未外发、未推送、未 resolve 上游线程。

## 复跑命令

```sh
export PKG_CONFIG_PATH=/home/xuqianhui/y700-elden/device/out/phoc-offline-20270102/wp-install/share/pkgconfig:$PKG_CONFIG_PATH
cd /home/xuqianhui/y700-elden/device/out/phoc-offline-20270102/edge-src
meson compile -C build-host
meson test -C build-host --print-errorlogs gesture-edge-swipe
meson test -C build-host --print-errorlogs
```
