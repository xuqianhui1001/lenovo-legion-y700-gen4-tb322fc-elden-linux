# phoc #438 预算化输出过渡动画（默认值 150 ms 定稿，2027-01-02）

本目录是 [phoc-anim-budget-20270102/](../phoc-anim-budget-20270102/) 的定稿副本：补丁序列与已做四档真机对照的二进制保持同一逻辑，只把 `output-transition-duration` 默认值与对应单测从 `200` 调整为 `150 ms`，对齐上游 `PHOC_ANIM_DURATION_SHIELD_MS = 150`。原目录未改动。

- 上游基线：`World/Phosh/phoc` `main` `0aea1d6de7aa344540e692b3a0e7196f1c5ea957`
- 真机数据与结论：[phoc-438-budget-ab-20270102.md](../../reports/phoc-438-budget-ab-20270102.md) §0 第 5 点
- 补丁序列：沿用原 5 枚（0001–0004 内容不变；0005 重新生成为新提交 `c85e397`）

## 相对 `phoc-anim-budget-20270102/` 的精确改动（仅 0005）

1. commit message：`GSetting (default 200 ms, 0 disables it)` → `default 150 ms`。
2. `data/mobi.phosh.phoc.gschema.xml`：`<key name="output-transition-duration">` 的 `<default>` `200` → `150`。
3. `tests/test-output-transition.c`：`/phoc/output-transition/gsetting` 中首次读取默认值与 `g_settings_reset()` 后的断言 `== 200` → `== 150`；预算边界函数测试仍保留 `200`/`150`/`350` 等自定义配置用例，用于覆盖 400 ms 封顶和 1000 ms 跳过路径。
4. 其余逻辑不变：`0` 关闭、`<400 ms` 保持配置值、`400–999 ms` 封顶 `150 ms`、`≥1000 ms`（含 3 s 事务超时）跳过淡出。

## 本地离线验证（2027-01-02，x86_64 宿主）

私有副本 `device/out/phoc-offline-20270102/anim-src`（`0aea1d6d` + 本目录 5 枚补丁）：

- 干净 `0aea1d6d` 逐枚 `git apply --check` + `git apply`：**5/5 rc=0**。
- meson setup（`-Dembed-wlroots=enabled -Dwlroots:default_library=static -Dwlroots:renderers=gles2 -Dxwayland=disabled -Dtests=true`，`PKG_CONFIG_PATH` 指向本地 wayland-protocols 1.50）+ `meson compile`：**rc=0**（`build-host/src/phoc` sha256 `b8bb30fe…`）。
- `meson test`：**85/99 PASS**；`phoc:output-transition` **5/5 子测试 PASS**（含 gsetting 默认值 150 与 reset 断言）。剩余 14 项为依赖 `WLR_BACKENDS=x11` 的 server 集成测试，本轮宿主内嵌 wlroots 不支持 X11 后端（缺 `xkbcommon-x11` 等宿主依赖），均在创建 server 时报 `Cannot create X11 backend: disabled at compile-time`，与补丁无关。

## 复跑命令

```sh
cd device/out/phoc-offline-20270102/anim-src
export PKG_CONFIG_PATH=/home/xuqianhui/y700-elden/device/out/phoc-offline-20270102/wp-install/share/pkgconfig:$PKG_CONFIG_PATH
meson compile -C build-host
GSETTINGS_SCHEMA_DIR=$PWD/build-host/data GSETTINGS_BACKEND=memory G_DEBUG=gc-friendly,fatal-warnings \
  ./build-host/tests/test-output-transition --tap
meson test -C build-host --print-errorlogs
```
