# ATL 去重候选 + 可复用原生窗口（2027-01-02）

面向 D4 合并快照 `/tmp/mr383-merged/src`（`a3224bd3…` Dialog.java、`ad253db3…` android_app_Dialog.c）的最小可逆补丁组。不改原 !383、不改检查器、不去重日志，保留 `Dialog.dismiss()` 的 10 ms 延迟与无按钮 `Dialog.hide()` 路径。

## 变更

- `0001-dialog-dedup-pass.patch`（`Dialog.java`，+12/−1）
  - 仅当主线程且正处在延迟关闭任务的 `nativeClose()` 栈内（`dismissCloseDepth != 0`）时，忽略 GTK `close-request` 同步回调进来的 `dismiss()`；正常再次 `show()` 之后的直接 `dismiss()` 仍会排队并在 10 ms 后通知 listener 一次。
  - `hide()` 不包进深度保护：无按钮关闭仍由原生 `close-request` 转到 `dismiss()`，保留原有单次通知路径。
- `0002-gtk-hide-on-close-reuse.patch`（`android_app_Dialog.c`）
  - 原生 `Dialog` 窗口设置 `gtk_window_set_hide_on_close(dialog, TRUE)`。GTK4 默认关闭会销毁窗口（独立探针实证：再次 `present` 报 “A window is shown after it has been destroyed” 并在 fatal-warnings 下 SIGABRT；即使继续，remap 后 `top=0` 且第二次关闭不再 unmap）。改为隐藏后同一实例可再次 show/dismiss。
  - `nativeClose()` 在窗口已隐藏时直接返回，避免 `hide()` 之后延迟任务再次关闭已隐藏窗口而被 GTK 销毁。

## 验证摘要

- 补丁正反套：`patch -F0 -p1 --forward` 两份后 `Dialog.java` 为 `6440545a…`、`android_app_Dialog.c` 为 `3e06b0e5…`；`-R` 后与原件逐字一致。
- 宿主 x86_64 私有构建：候选 `api-impl.jar` `6a5ddd81…`（与早期仅 Java 保护 B 件同摘要）、`probe.apk` 38d5ac05…、私有重编 `libtranslation_layer_main.so` `7a19ac6b…`。
- 私有 Xvfb/DBus/HOME 单窗：OK 1/1、Cancel 1/1、无按钮 hide 0/1；原实例再次 `show()` 后直接 `dismiss()` 回调 1 次且 1.5 s 后 `visible=false`，`fatal=0`、`close_request=4`、`dismiss_call=7`。回执见 `atl/reports/artifacts/atl-383-dedup-offline-20270102/candidate-receipt.txt`。

```sh
p=atl/api-impl/patches/atl-dismiss-dedup-20270102
python3 -IB "$p/check.py" atl/reports/artifacts/atl-383-dedup-offline-20270102/candidate-receipt.txt
for m in -IB -IOB; do MERGED=/tmp/mr383-merged python3 "$m" "$p/test.py" -fv; done
```

## arm64 候选验证（2027-01-02）

同一 `0001` jar（`6a5ddd81…`）与配对 APK（`38d5ac05…`），配套从 `/tmp/atlwork/tree` 私有副本仅加 `0002` 交叉重编的 arm64 `libtranslation_layer_main.so`（`40eba90f…`），在 arm64 生产私有无头单窗通过 OK/Cancel/hide 三臂与同实例重显再关闭不可见；回执 28 行过 `check.py` 普通/优化 rc=0。制品边界、夹具失败记录与证据见 [atl/reports/atl-383-dedup-arm64-20270102.md](../../../reports/atl-383-dedup-arm64-20270102.md)；设备夹具在 `atl/api-impl/probes/dismiss-383/dedup-arm64/`，回执在 `atl/reports/artifacts/atl-383-dedup-arm64-20270102/arm64-candidate.txt`（`a62eb6e0…`）。
