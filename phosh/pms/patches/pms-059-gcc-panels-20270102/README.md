# phosh-mobile-settings 0.59.0-1 + gcc-panels 备料（2027-01-02）

对象：Debian 官方源包 `phosh-mobile-settings` `0.59.0-1`（`debian/rules` 28 行，
`debian/control` 136 行，`debian/patches/Disable-language-panel.patch` 28 行）。
目标：不触碰 Phosh、不回退 Phosh，只在 PMS 打包层启用 `gcc-panels`，保留
Debian #1133781 的语言面板禁用补丁，并给出可回退的安装/恢复读回流程。

## 文件

- `0001-debian-rules-enable-gcc-panels.patch`：只改 `debian/rules`，默认传
  `-Dgcc-panels=true`，保留 profile `pkg.phosh-mobile-settings.no-gcc-panels`
  随时切回 `false`。
- `prepare-source.sh`：从 `device/out/pms-ime-20270102/` 的已验源包解包、应用
  Debian patch series 和本补丁、校验静态门；可选 `--subprojects-from` 复制
  T138 缓存中的 `g-c-c` 等 subproject。
- `install-pms-059-gcc-panels.sh`：真机用 `dpkg-divert` + `apt-mark hold`
  安装/检查/恢复脚本，本轮未执行。

## 为什么需要补丁

- 上游 `meson.options:17-18`：`gcc-panels` 默认 `false`。
- Debian `0.59.0-1` 的 `debian/rules` 只设 `-Dman`，未传 `-Dgcc-panels`，因此走默认
  `false`；`debian/control` 的 Build-Depends 也没有补齐 g-c-c subproject 的额外 dev 依赖。
- Debian 唯一补丁 `Disable-language-panel.patch`：在 `src/ui/ms-window.ui` 的
  `MsLangPanel` 上加 `<!-- https://bugs.debian.org/1133781 -->` 与
  `<property name="enabled">False</property>`。它与 `gcc-panels` 的六个页面
  （`wifi/network/bluetooth/wwan/sound/online-accounts`）独立，**必须保留**。
- 上游 `0.59.0` 自带 `debian/rules` 虽然默认 `-Dgcc-panels=true -Dgcc-po=true`，但与
  Debian `0.59.0-1` 打包不同；不能把上游 rules 原样套给发行件。本备料基于 Debian
  源包打最小补丁，只启用 `gcc-panels`，不启用 `gcc-po`（避免 `po/update-gcc-po`
  依赖 `python3-polib` 并在配置期改 `po/`）。

## 依赖清单（启用 `gcc-panels=true` 时）

Debian `0.59.0-1` 的 Build-Depends 已覆盖 PMS 本体；开启 gcc-panels 后 g-c-c
subproject（wrap: GNOME Control Center `50.4`）还需要以下构建依赖（T138 在
0.59 构建中实测补齐的顶层 -dev 包，sid 闭包约 446 包）：

`blueprint-compiler`（程序，>=0.19）、`python3-gi`、`libcolord-dev`、
`libcolord-gtk4-dev`、`libgnome-desktop-4-dev`、`gnome-settings-daemon-dev`、
`libgoa-1.0-dev`、`libgoa-backend-1.0-dev`、`libgcr-4-dev`、`libpwquality-dev`、
`libnma-gtk4-dev`、`libgnome-bluetooth-3.0-dev`、`libgnome-bluetooth-ui-3.0-dev`、
`libtecla-dev`、`tecla`、`libcups2-dev`、`libgnome-bg-4-dev`、`libgnutls28-dev`、
`libavahi-client-dev`、`libgtop2-dev`、`libsecret-1-dev`、`libkrb5-dev`、
`libsmbclient-dev`、`libudisks2-dev`。

（从 g-c-c 50.4 `meson.build` 还可见 `upower-glib`、`gudev-1.0`、`epoxy`、
`polkit-gobject-1`、`mm-glib`、`libwacom` 等依赖；发行版若已装对应 -dev 可不重复。）

subproject 备料：上游 `subprojects/g-c-c.wrap` 固定 `50.4` 并带 3 个
`packagefiles/g-c-c/000{1,2,3}-*.patch`；g-c-c 自身还会解析
`blueprint-compiler`、`libgxdp`（commit `1fe6de7`）等。离线构建使用
`--subprojects-from <T138缓存>`（本机可用目录
`/home/xuqianhui/src/pms-133-adaptive`，含 `subprojects/g-c-c`
`blueprint-compiler` `libgxdp` `gvdb` `libcellbroadcast`）；干净 chroot 则需预先把
这些目录放入 `subprojects/` 或允许 wrap 下载。

## 离线验证（已跑）

```sh
cd /home/xuqianhui/y700-elden
sh phosh/pms/patches/pms-059-gcc-panels-20270102/prepare-source.sh \
  device/out/pms-ime-20270102/prep-verify --force
```

`prepare-source.sh` 依次核对 Debian 源包 sha256、解包、应用
`Disable-language-panel.patch` 与 `0001-debian-rules-enable-gcc-panels.patch`，
并断言：rules 含 `-Dgcc-panels=true` 且保留 escape profile、meson.options 默认仍
`false`、config 宏存在、XML 中 `MsLangPanel enabled=False` 且带 #1133781 注释。

## 构建（2027-01-03 已在 arm64 sid chroot 离线验证 PASS，1114/1114）

实测结果与读数见 [pms-059-gcc-panels-build-20270103.md](../../reports/pms-059-gcc-panels-build-20270103.md)（源包暂存后复用 T138 依赖树构建，未上机）。复跑时可用干净 Debian arm64 chroot（已装齐上列 Build-Depends/依赖，nocheck）：

```sh
cd device/out/pms-ime-20270102/prep-verify/phosh-mobile-settings-0.59.0
DEB_BUILD_OPTIONS=nocheck dpkg-buildpackage -b -us -uc -aarm64
```

或沿用 T138 的 chroot helper（需要把 T138 源码树的 `_buildenv/native-pms.ini` 一并提供）：

```sh
sudo -n /usr/local/sbin/elden-chroot-build \
  /home/xuqianhui/y700-elden/device/out/pms-ime-20270102/prep-verify/phosh-mobile-settings-0.59.0 \
  --name pms-059-gcc-panels \
  --subprojects-from /home/xuqianhui/src/pms-133-adaptive \
  -- --native-file /build-pms-059-gcc-panels/src/_buildenv/native-pms.ini \
     -Dintrospection=false -Dman=false -Dgcc-panels=true
```

产物验收读回：`strings <bin> | grep -E 'CcWifiPanel|CcNetworkPanel|CcBluetoothPanel|CcSoundPanel'`
≥1，`aarch64-linux-gnu-objdump -d --disassemble=ms_cc_panels_add_all <bin>`
不再只有 8 B（应为真实注册循环），且 `gresource extract <bin> .../ms-window.ui`
解析后 `language` 页仍 `enabled=False`；其余 6 页初始 `False` 由注册函数运行时置 TRUE。

## 安装与回退（`install-pms-059-gcc-panels.sh`，真机需另获授权）

安装前：`apt-mark showhold`、`dpkg-divert --list /usr/bin/phosh-mobile-settings`
应为空；记录当前 `/usr/bin/phosh-mobile-settings` sha256（发行件应为
`765a0acfe356be9d66ed6e93ae25fc46b2191ebe151bcab70c26ca499d2a7a77`，789608 B）。

```sh
# 设备上（把自编件放 /tmp/phosh-mobile-settings.new）
sh install-pms-059-gcc-panels.sh --install /tmp/phosh-mobile-settings.new
# 读回应见：
#   /usr/bin/phosh-mobile-settings = 自编件 sha(4 MB 级)
#   /usr/bin/phosh-mobile-settings.dpkg-dist = 765a0acf…（789608 B）
#   divert: 已在位 (elden-pms-gcc-panels-override)
#   hold: 已在位
```

回退 / 恢复读回（任一路径）：

```sh
# 1) 脚本路线（撤销 hold + divert，原件从 .dpkg-dist 回到 /usr/bin）
sh install-pms-059-gcc-panels.sh --restore
# 2) 手工路线（与既有 T138/PITFALLS #654 口径一致）
pkill -TERM -x phosh-mobile-se || true
apt-mark unhold phosh-mobile-settings
rm -f /usr/bin/phosh-mobile-settings
dpkg-divert --package elden-pms-gcc-panels-override \
  --divert /usr/bin/phosh-mobile-settings.dpkg-dist --rename --remove \
  /usr/bin/phosh-mobile-settings
# 若 .dpkg-dist 丢失或篡改，再安装发行件：
# apt-get install --reinstall -y phosh-mobile-settings
```

恢复读回四件套：

```sh
sha256sum /usr/bin/phosh-mobile-settings
# 期望 765a0acfe356be9d66ed6e93ae25fc46b2191ebe151bcab70c26ca499d2a7a77
dpkg-divert --list /usr/bin/phosh-mobile-settings
apt-mark showhold | grep -x phosh-mobile-settings || echo not-held
dpkg -V phosh-mobile-settings; echo rc=$?
# 期望：无 divert 行、not-held、dpkg -V rc=0、无 .dpkg-dist 残留
```

## 限制（本轮离线）

- 未执行设备操作（无 lease/adb/ssh/fastboot），未构建二进制，未修改任何 Phosh 文件。
- 未取得 Debian 构建日志；由源包 `debian/rules` + `meson.options` 默认值 + 现装
  原件 ELF/gresource 三方对账。完整编译依赖清单来自 T138 实测记录，需在后续构建
  窗口复核 sid 包名。
