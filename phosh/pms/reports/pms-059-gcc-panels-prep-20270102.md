# PMS 0.59.0-1 源包备料与 gcc-panels 可回退启用准备（2027-01-02）

**仅离线。** 已取得 Debian 官方 `phosh-mobile-settings 0.59.0-1` 源包并核对
`debian/rules`、`debian/control`、`debian/patches`；产出可回退的最小 rules 补丁、
源包准备脚本与安装/恢复脚本，静态验证 **PASS（4/4 门）**，真机/构建 0 次。
负结果：源包没有单独的 `-Dgcc-panels=false` 补丁，也没有 Debian 构建日志；`false`
来自 `meson.options` 默认值 + rules 未传选项。未执行完整编译（留待另获准窗口）。

## 1 源包获取与实测读数

拉取位置：[device/out/pms-ime-20270102/](../../../device/out/pms-ime-20270102/)（DSL
直连 Debian 归档成功，未用 snapshot；未导入/校验维护者 PGP 公钥，仅对 `.dsc` 内
sha256 做逐件校验）。

| 文件 | 大小/行数 | SHA-256 |
|---|---|---|
| `phosh-mobile-settings_0.59.0-1.dsc` | 3511 B | `5bc1b79ca9d1762a84b8d9b957204adf1af5278f131dda9618e8d33a5f1574e6` |
| `phosh-mobile-settings_0.59.0.orig.tar.xz` | 547120 B | `7cc9ab37efa218f392f3bc3b02ef621049eb69c6efeba2cb7f4e236c4ab79b89`（与 .dsc 一致） |
| `phosh-mobile-settings_0.59.0-1.debian.tar.xz` | 22476 B | `fa472565ceef0092702fdc78ce6a94d506b4d75db5b359a782197635b78be23e`（与 .dsc 一致） |
| `debian/rules` | 28 行 | 只设 `-Dman=true/false`，**未传 `-Dgcc-panels` / `-Dgcc-po`** |
| `debian/control` | 136 行 | Build-Depends 无 `blueprint-compiler`、`libnma-gtk4-dev` 等 g-c-c 额外 dev |
| `debian/patches/series` | 1 行 | 仅 `Disable-language-panel.patch` |
| `debian/patches/Disable-language-panel.patch` | 28 行 | 在 `src/ui/ms-window.ui` 的 `MsLangPanel` 加 `<!-- https://bugs.debian.org/1133781 -->` 与 `<property name="enabled">False</property>` |

准确结论：

- 上游 `meson.options:17-18`：`option('gcc-panels', type: 'boolean', value: false)`；
  因此 Debian `0.59.0-1` 的 `debian/rules` 未传该选项时，实际构建为
  `gcc-panels=false`。**Debian 没有补丁去写 `-Dgcc-panels=false`**；补丁只有
  #1133781 的语言面板禁用一项，不能把上游 rules（默认 true + gcc-po=true）套给发行件。
- #1133781 的准确改动仅在 UI 模板：`MsLangPanel` 的 `enabled=False`，与
  `gcc-panels` 控制的六个 `MsPanel`（`sound/wifi/network/bluetooth/wwan/online-accounts`）
  相互独立。本备料保持该 Debian 补丁应用，不触碰 Phosh。

## 2 现装原件复核（只读仓内留件）

对同摘要原件
[`orig-phosh-mobile-settings.bin`](artifacts/pms-418-rework-device-20261226/orig-phosh-mobile-settings.bin)复跑：

- SHA-256 `765a0acfe356be9d66ed6e93ae25fc46b2191ebe151bcab70c26ca499d2a7a77`
  （789608 B）；`aarch64-linux-gnu-objdump -d --disassemble=ms_cc_panels_add_all`
  仍为 `0x3fdc0: bti c; 0x3fdc4: ret`（8 B，空函数）。
- `gresource extract` 的内嵌 `ms-window.ui` SHA-256
  `56d191accfa65e3dabe3c1af235a168cd7a7891c28a3de3da1b55592fbb8c289`
  （上游 0.59.0 同名模板 `7a16f5e2ad78c17ec5f24bbebcd8353a8d8dcc494016265a055b59a85e9044f4`），
  20 个 `AdwViewStackPage`；`language`（`MsLangPanel`）与 `sound/wifi/network/bluetooth/wwan/online-accounts`
  七项初始 `enabled=False`。

## 3 交付备料

[备料目录](../patches/pms-059-gcc-panels-20270102/README.md)：

- `0001-debian-rules-enable-gcc-panels.patch`：只改 `debian/rules`，默认加
  `-Dgcc-panels=true`，保留 `pkg.phosh-mobile-settings.no-gcc-panels` profile
  切回 false；不启用 `gcc-po`（避免 `python3-polib` 与配置期改 `po/`）。
- `prepare-source.sh`：校验源包 sha256 → 解 orig+debian → 应用 Debian patch series
  → 应用本补丁 → 静态门（rules/默认值/config 宏/XML 中语言页仍 False 且带 #1133781）。
  可选 `--subprojects-from <T138缓存>` 离线放入 `g-c-c`、`blueprint-compiler`、
  `libgxdp`、`gvdb`、`libcellbroadcast`。
- `install-pms-059-gcc-panels.sh`：设备端 `--check` / `--install` / `--restore`，
  采用 `dpkg-divert --package elden-pms-gcc-panels-override --divert
  /usr/bin/phosh-mobile-settings.dpkg-dist --rename` + `apt-mark hold
  phosh-mobile-settings` + 安装后 sha/strings 读回；恢复时撤销 hold/divert 并回读
  stock sha `765a0acf…`、无 divert/hold、`dpkg -V` rc=0。本轮未执行真机分支。

依赖清单（详见备料 README）：Debian Build-Depends 之外需按 T138 实测补
`blueprint-compiler`、`python3-gi`、`libcolord*-dev`、`libgnome-desktop-4-dev`、
`gnome-settings-daemon-dev`、`libgoa*-dev`、`libgcr-4-dev`、`libpwquality-dev`、
`libnma-gtk4-dev`、`libgnome-bluetooth*-dev`、`libtecla-dev`/`tecla`、`libcups2-dev`、
`libgnome-bg-4-dev`、`libgnutls28-dev`、`libavahi-client-dev`、`libgtop2-dev`、
`libsecret-1-dev`、`libkrb5-dev`、`libsmbclient-dev`、`libudisks2-dev` 等；
g-c-c subproject 固定 `50.4` 并带上游 3 个 packagefiles 补丁。

## 4 离线验证（可复跑）

```sh
cd /home/xuqianhui/y700-elden
sh phosh/pms/patches/pms-059-gcc-panels-20270102/prepare-source.sh \
  device/out/pms-ime-20270102/prep-verify --force
```

实测结果（2027-01-02）：源包 sha 校验 2/2 PASS；Debian patch
`Disable-language-panel.patch` 1/1 applied；本 rules 补丁 1/1 applied；4 项静态
门（`-Dgcc-panels=true` + escape profile、`meson.options` 默认 false、config 宏/
函数存在、`MsLangPanel enabled=False` 且含 #1133781 标记）全 PASS，末行
`RESULT: PASS`，rc=0。已留 staged 树于
`device/out/pms-ime-20270102/prep-verify/phosh-mobile-settings-0.59.0/`。

**首错记录**：首次运行 `prepare-source.sh` 失败于 `missing debian/patches/series`——
Debian `.debian.tar.xz` 顶层是 `debian/` 而 orig 顶层是 `phosh-mobile-settings-0.59.0/`，
脚本初版把两者解到同一层；已改为先解到临时目录再替换 `$SRC/debian`。
第二次失败于 XML 检查未计入 ElementTree 默认丢弃的注释节点，已改为同时检查原文
#1133781 标记 + XML `enabled=False`，三次运行 PASS。

## 5 未执行与限制

- 未运行设备命令（无 lease/adb/ssh/fastboot），未安装/回退任何包，未改 Phosh。
- 未在本轮执行 `dpkg-buildpackage` 或 chroot 构建（需额外 dev 包与 ≥内存/时间，
  不属于 45 分钟离线备料范围）；后续构建后须按 README 检查 `CcWifiPanel` 等
  特征串、`ms_cc_panels_add_all` 反汇编不再 8 B、内嵌模板语言页仍禁用。
- 源包 PGP 签名未做独立密钥校验；依赖包名来自 Debian control + T138 实测，
  干净 sid 环境构建时仍需按实际包名复核。
