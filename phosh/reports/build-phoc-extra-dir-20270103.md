# build-phoc-arm64.sh EXTRA_DIR 默认路径与防空校验（2027-01-03）

## 结论

`phosh/scripts/build-phoc-arm64.sh` 单独运行时不再指向拆分前的空目录，也不会在 `EXTRA_N=0` 时静默产出缺少 OSK versiongate 补丁的 `syncobj` 件。

- 默认 `EXTRA_DIR` 改为现址 `ime/phoc-ime/patches/phoc-osk-versiongate-20261111`（1 个 `*.patch`）。
- 脚本入口新增 `--dry-run`（`-n`），无需 root、不触网、不动 chroot/源码，打印解析后的主补丁、额外补丁列表、数量与产物标签。
- `EXTRA_DIR` 不存在或目录中没有 `*.patch` 时非零退出；修复了原 `if [ -d "$EXTRA_DIR" ]` 直接把 `EXTRA_N` 留 0 的静默退化。
- 额外补丁拷贝逻辑改为复用入口处已校验的数组，`EXTRA_N` 与产物标签 `syncobj-osk` 口径一致。

## 验证（主机离线，未改设备、未跑 chroot 编译）

```sh
cd /home/xuqianhui/y700-elden
bash phosh/scripts/build-phoc-arm64.sh --dry-run
# rc=0
# DRY-RUN ok: EXTRA_DIR=.../ime/phoc-ime/patches/phoc-osk-versiongate-20261111 (EXTRA_N=1)
# DRY-RUN patch: .../0001-input-method-relay-activate-osk-on-enable.patch
# DRY-RUN tag: syncobj-osk

EXTRA_DIR=/tmp/nonexistent-patch-dir-xyz bash phosh/scripts/build-phoc-arm64.sh --dry-run   # rc=1
EXTRA_DIR=/tmp/empty-patch-dir-xyz bash phosh/scripts/build-phoc-arm64.sh --dry-run          # rc=1
EXTRA_DIR=phosh/phoc/osk/patches/phoc-osk-versiongate-20261111 bash phosh/scripts/build-phoc-arm64.sh --dry-run  # rc=1

patch --dry-run -p1 -d kernel/cache/build/phoc-src-0.59~rc1/phoc-0.59.rc1 \
  < ime/phoc-ime/patches/phoc-osk-versiongate-20261111/0001-input-method-relay-activate-osk-on-enable.patch
# checking file src/input-method-relay.c; Hunk #1 succeeded at 255 (offset 1 line); rc=0
```

`shellcheck phosh/scripts/build-phoc-arm64.sh` 仅剩改动前的 3 条既有 info（`tar` 变量未引号 ×2、`ls` 建议 find ×1），新增行无告警。

## 边界

- 未重新交叉编译 phoc、未部署、未上机；distro 配方 `build/phoc.sh` 原有的 `EXTRA_DIR` 显式传参与 dry-run 不受影响。
- 关联任务：`t-20270102-64af51`。
