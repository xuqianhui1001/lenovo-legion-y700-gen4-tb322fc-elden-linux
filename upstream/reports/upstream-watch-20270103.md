# upstream-watch 现查（2027-01-03，离线复核 + 只读联网扫描）

命令：`python3 upstream/scripts/upstream-watch.py --check --json`（只读扫描，未 `--emit-tasks`、未发信、未碰设备）

## 数字

- `checked=31, actionable=6, error=0, skipped=19`；`--validate` rows=50 OK。
- 5 项与 2026-12-27 已处理结论一致（证据指纹未变，对应任务 `t-20261227-*` 已 done 并轮换），本轮不重复建单：
  - `phosh-app-grid-preload`：issue#607 closed；mr!2022 merged `76dda83206fb`；c7d8f097 不在 v0.59.0（compare 75）。
  - `phosh-app-grid-overshoot`：mr!2007 merged `ce5350cedb7b`；0c31539a 不在 v0.59.0（compare 31）。
  - `gmobile-elden-panel-131`：mr!131 merged `1ef79d06bd4a`；4865aa8d 不在 v0.7.5（compare 1）。
  - `gtk-gtk4-shell-api`：mr!10010 opened；mr!9851 opened；mr!10387 merged `ce40c24363e9`；issue#2132 opened。
  - `phosh-2005-power-mode`：mr!2005 merged `754124168d60`；该 commit 不在 v0.59.0（compare 86）。
- 1 项新事件：`droidloom-webcam-libcamera`
  - 扫描证据：`issue#206 closed; branch main head 9ab5e101cf4d`。
  - 对账 [Droidloom 上游跟读](../../droidloom/reports/droidloom-upstream-follow-20270102.md)：#206 于 `2027-01-01T16:58:11Z` closed，上游 `0.1.0-76`（main `9ab5e101cf4d`）用自写实现修复，未采用我方 0001/0002；76 原生双摄/朝向未上机，升 76（强制 Android 17 QPR2 base、不可回滚）待人工裁决。
  - 台账更新：`upstream/versions/upstream-watch.tsv` 该行 `state` `upstream-pending` → `temporary`，`retire_when` 改为“Droidloom 0.1.0-76 上机后 stock broker 双摄 Back/Front 与 Camera2 preview/JPEG 均通过”，notes 补 2027-01-03 现查与证据路径；在役 74 仍用本地兼容补丁，不退役。

## UNCHANGED 摘要

31 项 checked 中其余 25 项为 UNCHANGED（pms!418、phoc!838、stevia!350、wayland-protocols#343、atl!383、ime#57、droid-juicer!46、gtk4-layer-shell#134、pipewire#5659、hexagonrpc#31/#33、phosh!2018、phoc#829/#437、gtk!10837/#8610、ATL 8 MR、audioreach-topology#99、iio-sensor-proxy #378/#383/#441/#437/#415/#442/#443 等）；19 项 skipped（8 项 retired、manual 及无 GitHub token 行）。

## 退役棘轮（只读）

`python3 upstream/scripts/upstream-retire-check.py --check` → `registered=200 unregistered=0 retirable=8`，rc=0。（8 项 retirable 均为既有 retired 行提示，非新增未登记。）
