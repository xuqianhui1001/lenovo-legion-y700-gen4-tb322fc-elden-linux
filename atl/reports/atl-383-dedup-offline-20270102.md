# ATL !383 离线补证：GTK4 销毁窗口实证与可逆去重候选（2027-01-02）

**宿主 x86_64 实测：默认 GTK4 关闭会销毁窗口，再次 `present` 命中固定 `Gtk-WARNING`；在 `G_DEBUG=fatal-warnings` 下该警告直接 `SIGABRT`，去掉 fatal-warnings 后窗口 remap 但 `top=0`、第二次关闭不再 unmap，`returned/settled` 仍 `visible=1`。** 这与 [ATL 后继关闭反例](#候选与三臂验证)的 `visible=true` 同形。`hide-on-close` 单变量对照两次关闭都隐藏且保持顶层登记。基于此制备的补丁组在私有宿主前缀重编后，单窗通过 OK 1/1、Cancel 1/1、无按钮 hide 0/1，原实例再 `show()` 后二次 `dismiss()` 回调 1 次且 `visible=false`。

本窗只做 Linux 宿主离线验证，未接触真机、未改原 !383、原源树、共享前缀、原报告或原检查器；候选未上机、未部署、未外发。后续同日 [arm64 私有无头单窗](atl-383-dedup-arm64-20270102.md)用配对 jar 与仅加 `0002` 的 arm64 native 通过三臂及同实例重显再关闭，分母与工具链边界见该报告；仍未更新 MR/未部署，待父审。

## GTK4 独立生命周期（三份各 1 进程 / 1 窗口）

探针仍用原 [probe.c](../api-impl/probes/dismiss-383/gtk-lifetime/probe.c)（present → close → 1.5 s 快照 VMR/top/child → 二次 present → 二次 close），每次在私有 Xvfb、私有会话总线、独立 HOME/运行目录中运行。[运行器](../api-impl/probes/dismiss-383/gtk-lifetime/run.py)现在只把**固定白名单消息**归一化为脱敏 token `Gtk-WARNING:-:shown-after-destroyed`，不保留 pid、时间、路径或任意文本；default 臂只允许这一条已知警告，其他 stderr、未知类别、多条、裁剪或非零退出仍拒收。hide 臂要求 stderr 为空。成功回执尾部记 `stderr_diag=none` 或 `stderr_diag=Gtk-WARNING:-:shown-after-destroyed`。

| 实录 | 运行方式 | 结果与关键读数 |
|---|---|---|
| [default.txt](artifacts/atl-383-dedup-offline-20270102/default.txt) | `run.py default`，同环境未开 fatal-warnings | 首显 `realize → map`；首关 `close-request` 1 次（`requests=1`）后 `unmap → unrealize`，`visible/mapped/realized=0`、`top=0/total=1`。二次 `present` 后 `realize → map`，但 **`top=0/total=1`**；二次 `close-request` 2 次（`requests=2`）后**无 `unmap/unrealize`**，`returned/settled/tail` 均 `visible=1 mapped=1 realized=1 surface=1 top=0`；child `111`。回执 `stderr_diag=Gtk-WARNING:-:shown-after-destroyed`，[严格检查器](../api-impl/probes/dismiss-383/gtk-lifetime/check.py)接受并注明 `second close still visible, mapped, unregistered`。 |
| [default-fatal.txt](artifacts/atl-383-dedup-offline-20270102/default-fatal.txt) / [stderr](artifacts/atl-383-dedup-offline-20270102/default-fatal.stderr) | `run.py default --fatal-warnings` | 停在 [第 10 行 `r2 present` 调用前](artifacts/atl-383-dedup-offline-20270102/default-fatal.txt#L10-L11)：子进程 `rc=-6`，stderr 150 B。日志首错 `first=probe-exit; probe rc=-6 timeout=0 stderr_bytes=150 stderr_diag=Gtk-WARNING:-:shown-after-destroyed`；清场全 `ok`。未保留原文，只留脱敏类别。 |
| [hide.txt](artifacts/atl-383-dedup-offline-20270102/hide.txt) | `run.py hide`（仅 `gtk_window_set_hide_on_close(w, TRUE)` 单变量差异） | 首关 `close-request` 后只 `unmap`，保持 `realized=1`、`top=1/total=2`、`visible=0 mapped=0 surface=0`；二次 `present` 直接 `map`（无需 `realize`）；二次关闭 `requests=2` 后 `unmap → returned`，两轮 `settled/tail` 均 `visible=0 mapped=0 realized=1 surface=0 top=1`，`child-vmr=001`；teardown `unrealize → release → destroy`，弱指针全清空。检查器：`hide: both closes hidden, unmapped, registered`。 |

**原因说明**：GTK4 默认 `gtk_window_close()` 在 `close-request` 返回 `FALSE` 后销毁窗口（`hide_on_close=0` 时 `top` 从 1 变 0、`unmap/unrealize`）。当时进程额外强引用只保住对象内存，不撤销 destroyed 状态；第二次 `gtk_window_present()` 对这种窗口发出固定警告。开 `G_DEBUG=fatal-warnings` 时 GLib 将警告升级为 `SIGABRT`，故 r2 没有 `realize/map/close` 记录；不升级时 GTK 继续走 remap，但窗口不再进入顶层列表，第二次 `gtk_window_close()` 只再发一次 `close-request` 而不撤下 surface，因此 `visible` 保持 1。ATL 原版没有 `hide_on_close`，所以同一实例再 `show()`/`dismiss()` 时 listener 通知并非被吞，而是窗口已处于 destroyed 后的不自洽可见状态。

运行回执记录见 [gtk-lifetime-run.txt](artifacts/atl-383-dedup-offline-20270102/gtk-lifetime-run.txt)。旧窗 [default.txt](artifacts/atl-gtk-lifetime-20270102/default.txt) 未改，两种 Python 模式仍以第 12 行拒收。本段分母是 **3 次独立进程、每次 1 窗**，属于 GTK 探针，不含 JNI、listener 或 ATL 进程。

## 候选与三臂验证

补丁落盘于 [atl-dismiss-dedup-20270102](../api-impl/patches/atl-dismiss-dedup-20270102/README.md)，基于 `/tmp/mr383-merged/src` 两份原源文件（`Dialog.java` `a3224bd3…`、`android_app_Dialog.c` `ad253db3…`），分两个可逆补丁：

- [0001-dialog-dedup-pass.patch](../api-impl/patches/atl-dismiss-dedup-20270102/0001-dialog-dedup-pass.patch)：`Dialog.java` 主线程只在延迟关闭任务的 `nativeClose()` 栈内（`dismissCloseDepth != 0`）忽略 GTK `close-request` 同步回调进来的第二次 `dismiss()`；正常再次 `show()` 后的直接 `dismiss()` 仍正常排队并通知一次。不包住 `hide()`，保留其经原生 `close-request` 产生唯一通知的路径；10 ms 延迟、listener 转发和日志入口不变。
- [0002-gtk-hide-on-close-reuse.patch](../api-impl/patches/atl-dismiss-dedup-20270102/0002-gtk-hide-on-close-reuse.patch)：按上一节 GTK4 实证给原生 Dialog 设置 `hide_on_close=TRUE`，并在 `nativeClose()` 对已隐藏窗口直接返回，避免 `hide()` 后延迟任务再次关闭隐藏窗口而被销毁。这样同一 Java `Dialog` 实例可再次 `show()`/`dismiss()`，且无按钮 `hide()` 仍只通知一次。

补丁正反套：正套后 `Dialog.java` SHA-256 `6440545a…`、`android_app_Dialog.c` `3e06b0e5…`；反套后两份与原件逐字一致（[回归](../api-impl/patches/atl-dismiss-dedup-20270102/test.py)两种 Python 模式各 3/3）。原 !383 与共享前缀未改，`/tmp/mr383-merged/api-impl-rework.jar`、两份原源文件、`/tmp/atlwork/prefix-fixed` 原生库及 `/tmp/atlwork/tree` C 源复核摘要不变。

在 `device/out/atl-383-20270102/` 私有副本内：复制 `/tmp/atlwork/tree`，只对该私有 C 源套 0002 后用私有 build 树 `ninja libtranslation_layer_main.so` 重编（`7a19ac6b…`）；用 `cp -al` 建立私有前缀副本（不写共享 inode，仅替换私有 natives 库），复用原 [build.sh](../api-impl/patches/atl-dismiss-dedup-20270102/build.sh) 在 SDK 35 / build-tools 36.0.0 与私有新目录重编 `api-impl.jar` `6a5ddd81…`（与旧仅 Java 保护 B 件同摘要）和共用 `probe.apk` `38d5ac05…`，原 7 个 class 与 dex 门禁、112 项仅 `classes.dex` 差异检查均通过。私有 Xvfb/DBus/HOME 单窗运行原 [run-x86.sh](../api-impl/probes/dismiss-383/trace/run-x86.sh)，未插桩、未安装、不接真实桌面：

| 动作（同一 APK、原实例累计计数） | [候选回执](artifacts/atl-383-dedup-offline-20270102/candidate-receipt.txt#L1-L27) | 与旧 B 的差异 |
|---|---|---|
| 实例 1 OK `performClick` | `on_close_request` 后 `callback 1 same=true`，`counts 1 1 visible=false` | 与首关 1/1 相同 |
| 实例 1 原对象 `reshow` 后直接 `dismiss` | 第二次 `on_close_request` 后 `callback 2 same=true`，`counts 1 2 visible=false` | 旧 B 为 `visible=true`（[旧第 13 行](artifacts/atl-dialog-dismiss-candidate-20270102/B.txt#L13)） |
| 实例 2 Cancel `performClick` | `callback 1 same=true`，`counts 1 1 visible=false` | 1/1 |
| 实例 3 无按钮 `hide` | `on_close_request` → `hide-return` → `callback 1 same=true`，`counts 0 1 visible=false` | 0/1，保留 hide 路径 |

回执末行 `show=4 hide=1 dismiss_call=7 close_request=4 fatal=0 diagnostics=14`；28 行（27 事件行 + 汇总），`stderr` 仅 run-x86 的摘要行。严格 [check.py](../api-impl/patches/atl-dismiss-dedup-20270102/check.py) 接受本件；旧 B 仍以第 13 行拒收。`diagnostics=14` 只是 ATL `session.log` 宽匹配计数，不等于无警告，也不作为崩溃归因。构建/运行摘要见 [candidate-run.txt](artifacts/atl-383-dedup-offline-20270102/candidate-run.txt)。本段分母为 **宿主 x86_64 1 进程、1 窗、3 个对话框实例**；`Probe.java` 与旧候选共用，不改检查器或日志去重。

## 复跑命令（仓根）

```sh
# GTK4：离线契约 + 两份实录判定；旧窗仍须拒收
p=atl/api-impl/probes/dismiss-383/gtk-lifetime
a=atl/reports/artifacts/atl-383-dedup-offline-20270102
for mode in -IB -IOB; do
    env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 "$mode" -W error::ResourceWarning "$p/test.py" -fv || exit 1
    env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 "$mode" "$p/check.py" default "$a/default.txt" || exit 1
    env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 "$mode" "$p/check.py" hide "$a/hide.txt" || exit 1
    rc=0; env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 "$mode" "$p/check.py" default \
        atl/reports/artifacts/atl-gtk-lifetime-20270102/default.txt || rc=$?
    test "$rc" = 1 || exit 1
done

# 真实 GTK4 两臂与 fatal 诊断（各新建私有 Xvfb/DBus/HOME，约 15 s）
env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 -IB "$p/run.py" default
env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 -IB "$p/run.py" hide
env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 -IB "$p/run.py" default --fatal-warnings || test $? = 1

# 候选：补丁正反套、回执接受与旧反例拒收
q=atl/api-impl/patches/atl-dismiss-dedup-20270102
for mode in -IB -IOB; do
    env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 MERGED=/tmp/mr383-merged python3 "$mode" "$q/test.py" -fv || exit 1
    env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 "$mode" "$q/check.py" "$a/candidate-receipt.txt" || exit 1
done
```

以下仅重建候选（需 `/tmp/mr383-merged`、`/tmp/atlwork/tree`、`/tmp/atlwork/prefix-fixed` 与 SDK 35；输出目录须为新目录，原生库摘要门禁不符时拒绝）：

```sh
q=atl/api-impl/patches/atl-dismiss-dedup-20270102
w=$(mktemp -d "$PWD/device/out/atl-383-20270102/.cand.XXXXXXXX")
cp -a /tmp/atlwork/tree "$w/tree"
(cd "$w/tree" && patch -F0 -p1 --batch --forward -i "$OLDPWD/$q/0002-gtk-hide-on-close-reuse.patch")
ninja -C "$w/tree/build" libtranslation_layer_main.so
cp -al /tmp/atlwork/prefix-fixed "$w/prefix"
rm "$w/prefix/lib/x86_64-linux-gnu/java/dex/android_translation_layer/natives/libtranslation_layer_main.so"
cp "$w/tree/build/libtranslation_layer_main.so" "$w/prefix/lib/x86_64-linux-gnu/java/dex/android_translation_layer/natives/"
chmod 755 "$w/prefix/lib/x86_64-linux-gnu/java/dex/android_translation_layer/natives/libtranslation_layer_main.so"
env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 HOME="$w" TMPDIR="$w" ANDROID_SDK_ROOT="$HOME/android-dev/sdk" \
    bash "$q/build.sh" /tmp/mr383-merged "$w/prefix" "$w/build"
env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 bash atl/api-impl/probes/dismiss-383/trace/run-x86.sh "$w/prefix" "$w/build/B" \
    > "$w/receipt.txt"
env -i PATH=/usr/bin:/bin LC_ALL=C.UTF-8 python3 -IB "$q/check.py" "$w/receipt.txt"
```

## 限制

- 本报告仅宿主 x86_64 离线实证；arm64 私有无头单窗另见[同日报告](atl-383-dedup-arm64-20270102.md)，不并入本报告分母，也不改变原卡 `t-20261226-c48902` 的待父审状态。
- GTK 探针没有 JNI、ATL、JVM 或 APK；ATL 回执来自无插桩旧探针，只核 listener 次数、引用相等与 `isShowing()` 查询，不看屏、不证明用户手势或真实桌面行为。
- 脱敏只保留 GTK 已知固定警告类别；`default` 臂允许并记录该关窗后重显的不自洽状态，不等同“关窗成功”；`hide` 臂才要求 stderr 为空。
- 原 `session.log` 的 14 条宽匹配诊断未逐条归因；私有运行目录及大构建副本已清理，仓内只留上述小体积脱敏证据与补丁/测试。
