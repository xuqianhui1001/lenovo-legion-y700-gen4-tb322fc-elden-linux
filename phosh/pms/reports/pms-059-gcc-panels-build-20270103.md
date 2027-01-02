# PMS 0.59.0-1 启用 gcc-panels：arm64 构建与注册函数验证（2027-01-03，纯离线）

**Debian 官方源包 `phosh-mobile-settings 0.59.0-1` + `0001-debian-rules-enable-gcc-panels.patch` 在 arm64 sid chroot 构建 PASS（1114/1114）。产物有六个 Cc 面板类，`ms_cc_panels_add_all` 从发行件的 8 B 空函数变为 93 行真实注册循环；内嵌模板摘要与 stock 完全一致，language 页仍 `enabled=False` 且保留 #1133781 标记。** 本轮未上机、未安装、未回退，Wi-Fi Settings 实际落页仍 0/1。

## 1 构建

- 源树：[prepare-source.sh](../patches/pms-059-gcc-panels-20270102/prepare-source.sh) 重新暂存到 `device/out/pms-ime-20270102/build-prep/phosh-mobile-settings-0.59.0`（Debian 源包 sha 校验 2/2、Debian `Disable-language-panel.patch` 1/1、本 rules 补丁 1/1，静态门 `RESULT: PASS`）。
- 环境：`/opt/elden/arm64-sid`（Debian forky/sid，`qemu-aarch64` 用户态仿真）。subprojects 从 T138 缓存 vendor（`g-c-c`、`blueprint-compiler`、`libgxdp`、`gvdb`、`libcellbroadcast`）；`_buildenv` 复制自 T138 配方并只改构建路径（`/build-pms-059-gcc-panels`）。**依赖树复用 T138 已解包的 `/build-pms-133/src/_deps-sid` 与 `/build-phosh-t120` uninstalled 件；本轮未新建空 chroot、未用 apt 安装依赖，因此是“干净 Debian 源包 + 既有构建依赖树”，不是全空环境。** subprojects 中保留了 T138 的本地构建解卡改动（g-c-c 两处 `gdesktop-enums.h` 副本、blueprint-compiler 版本/shebang），不属于上游源改动。
- 命令：

```sh
sudo -n /usr/local/sbin/elden-chroot-build \
  device/out/pms-ime-20270102/build-prep/phosh-mobile-settings-0.59.0 \
  --name pms-059-gcc-panels \
  -- --native-file /build-pms-059-gcc-panels/src/_buildenv/native-pms.ini \
     -Dintrospection=false -Dman=false -Dgcc-panels=true
```

- meson 配置读数：`Use GCC panels: YES`，`Use GCC po: NO`；`gcc-panels: true`；g-c-c/blueprint/gvc/gvdb/libcellbroadcast/libgxdp 全部 YES。
- ninja 末行：`[1114/1114] …` → `RESULT: PASS`。日志：[build-console.log](artifacts/pms-059-gcc-panels-build-20270103/build-console.log)。

## 2 产物读数

- 产物：`src/phosh-mobile-settings`，`4142584 B`，AArch64 PIE ELF（含 debug_info 未 strip），SHA-256 `8f52839e958d4e5f6c2cdb38a035a49f17a6a6054e381af01dd0230ff1c8b85f`。副本留在 `device/out/pms-ime-20270102/build-out/phosh-mobile-settings`（不随 Git 分发）。
- 特征类（`strings -a` 词边界匹配）：`CcWifiPanel`、`CcNetworkPanel`、`CcWwanPanel`、`CcBluetoothPanel`、`CcSoundPanel`、`CcOnlineAccountsPanel` 全部出现；另有既有 `Ms*Panel`。**没有 `MsApplicationsPanel`**——Debian 0.59.0 源包本身不带应用面板（那是 T138 分支历史），不算本件回归缺项。见 [verify.txt](artifacts/pms-059-gcc-panels-build-20270103/verify.txt)。
- `aarch64-linux-gnu-objdump -d --disassemble=ms_cc_panels_add_all` 共 **93 行**，含 `panel_data` 表循环、按需调用 `static_init_func`、`g_object_new` 构造面板、隐藏多余 headerbar、`ms_window_insert_cc_panel`；对照发行件只有 `bti c; ret` 8 B。见 [ms_cc_panels_add_all.disasm.txt](artifacts/pms-059-gcc-panels-build-20270103/ms_cc_panels_add_all.disasm.txt)。
- NEEDED 库与 T138 同一组 g-c-c 新增依赖：`libaccountsservice.so.1`、`libnm.so.0`、`libnma-gtk4.so.0`、`libmm-glib.so.0`、`libgoa-1.0.so.0`、`libgoa-backend-1.0.so.2`、`libgcr-4.so.4`、`libgnome-bluetooth-ui-3.0.so.13`、`libgsound.so.0`、`libyaml-0.so.2` 等；`libpms-1.0.so.0` 同 soname。**本轮未在真机重核这些库；安装前须按 T138 口径在设备 `ldconfig -p` 逐项确认。**

## 3 内嵌模板

`gresource extract <bin> /mobi/phosh/MobileSettings/ui/ms-window.ui`：

- SHA-256 `56d191accfa65e3dabe3c1af235a168cd7a7891c28a3de3da1b55592fbb8c289`，27626 B，与现装发行件完全相同；20 个 `AdwViewStackPage`。
- `language`（`MsLangPanel`）初始 `enabled=False` 且原文保留 `https://bugs.debian.org/1133781`；`sound/wifi/network/bluetooth/wwan/online-accounts` 六页初始仍为通用 `MsPanel` `False`，按源码口径由 `ms_cc_panels_add_all` 运行时替换启用。见 [ms-window.ui.parse.txt](artifacts/pms-059-gcc-panels-build-20270103/ms-window.ui.parse.txt)。
- 构建输入摘要见 [inputs.txt](artifacts/pms-059-gcc-panels-build-20270103/inputs.txt)。

## 4 限制与下一步

- 仅编译与静态/ELF/gresource 核对；未运行 `meson test`，未运行 `dpkg-buildpackage` 完整 Debian 包流程，未生成 `.deb`。
- 未取设备租约、未安装/回退、未改 Phosh；安装/恢复脚本本分支未执行。
- 后续真机窗口：先核设备 NEEDED 库，再用 `install-pms-059-gcc-panels.sh --install` 装件并读回 divert/hold/sha，从 Wi-Fi 状态页点 `Wi-Fi Settings` 验 PMS Wi-Fi 落页，再核 Bluetooth、Sound 与 `--restore` 回 stock sha `765a0acf…`。应用页不属 Debian 0.59.0 源包，不作为本件验收项。
