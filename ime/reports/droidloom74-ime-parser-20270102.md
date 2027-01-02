# Droidloom 74 `dumpsys input_method` 字段核对与离线脱敏解析器（2027-01-02）

**离线交付。** 核对 AOSP Android 14/16/17 三个 tag 的
`InputMethodManagerService.dump()` 与 `InputMethodBindingController.dump()`；
新增 [解析器](../scripts/parse-droidloom-ime.py) 与
[严格单测](../scripts/test-parse-droidloom-ime.py)，共 **19** 个用例，
`python3 -IB` 与 `python3 -IOB` 均 **19/19 OK**。本轮零设备操作。

## 1 AOSP 真实输出形态（非推测）

来源：`android.googlesource.com/platform/frameworks/base` 对应 tag 的
`services/core/java/com/android/server/inputmethod/`（只读拉取）：

| 版本 tag | 选中/当前字段与真实缩进 | 源码位置 |
|---|---|---|
| `android-14.0.0_r1` | `  mCurMethodId=<id>`（= `getSelectedMethodIdLocked()`）；`  mCurId=<id> mHaveConnection=... mBoundToMethod=... mVisibleBound=...`（**同行多键**，`mCurId` 可为 `null`） | `InputMethodManagerService.java:6054,6063` |
| `android-16.0.0_r1` | `  UserId=<n>` 下的 `mBindingController.dump(pw, "      ")` 输出 `      mSelectedMethodId=<id>`、`      mCurId=<id>`（各一行，6 空格前缀） | `InputMethodManagerService.java:6146-6170`；`InputMethodBindingController.java:748-765` |
| `android-17.0.0_r1` | 同样 `UserId=<n>` 结构；`      mSelectedImeId=<id>`、`      mCurImeId=<id>`（6 空格前缀） | `InputMethodManagerService.java:6540-6566`；`InputMethodBindingController.java:1319-1339` |

补充事实：

- Android 16/17 的 `mSelectedMethodId`/`mSelectedImeId` 是**选中绑定**目标，
  `mCurId`/`mCurImeId` 是**当前连接**的 IME；源码注释明确二者在切换过程中可暂时
  不同（A17 `InputMethodBindingController.java:128-154`），所以解析器分别输出
  `selected` 与 `current`，不互相替代。
- 多用户：A16/17 在并发多用户模式下可输出多个 `  UserId=<n>` 段；普通模式只输出
  当前用户一段。A14 没有该分段，字段在顶层。
- A14 的 `mCurId` 出现在同行非首字段位置；A16/17 的 selected 字段新增了
  `mSelected*` 键名和更深的缩进。上次生产窗只查 `mSelectedMethodId=`/
  `mSelectedInputMethodId=`/`mCurMethodId=`/`mCurId=` 的行首匹配，**没覆盖
  Android 17 的 `mSelectedImeId=`/`mCurImeId=`**；若 74 运行时对应 A17，这就是
  0 匹配的直接解释（未经新窗口确认，不把推断当结论）。同仓旧报告里也确实记录过
  `mSelectedImeId` / `mCurImeId` 读数。

## 2 解析器行为

[`parse-droidloom-ime.py`](../scripts/parse-droidloom-ime.py)：仅标准库；读取
`dumpsys input_method`（stdin 或文件），输出最小字段：

```text
user=0 selected=com.android.droidloom.ime/.HostInputMethod current=com.android.droidloom.ime/.HostInputMethod
```

- 默认文本一行/用户；`--json` 输出 `[{"user":0,"selected":"…","current":"…"}]`。
  缺失/`null` 用 `-`（JSON 为 `null`）；无 `UserId=` 的 A14 段 `user=-`。
- 只接受**行首第一 token 是已知键**的字段行（支持同 tab/空格缩进、CRLF、同行多
  `k=v`）；键：selected = `mCurMethodId`/`mSelectedMethodId`/`mSelectedImeId`/
  `mSelectedInputMethodId`，current = `mCurId`/`mCurImeId`。
- 值必须是 `包/类` 形态（允许 `.HostInputMethod` 这类点开头类名，单侧最长 200）；
  其余一律丢弃且不回显。含控制字符或 >64 KiB 的行直接忽略。日志前缀、prose、
  非法字符、超长、隐私文本均不进入 stdout/stderr。
- 同用户同槽出现**不同有效值**时 fail-closed：stderr 只打印通用冲突提示，stdout
  为空，退出码 3；无选中/空输入退出码 0（空输入输出为空）。I/O/用法错误退出码 2。
- 限制：这是格式/脱敏解析器，不认证系统 dump 的真实性；能往系统 dump 注入整行
  `mSelectedImeId=合法值` 的特权进程不属于本工具信任边界外可防范围。选中值仍需
  结合 `settings get secure default_input_method` 与 `ime list -s -a` 交叉核对。

## 3 单测与实测分母

[`test-parse-droidloom-ime.py`](../scripts/test-parse-droidloom-ime.py) 19 个用例覆盖：
A14 缩进+同行多键、A16 `mSelectedMethodId/mCurId`、A17
`mSelectedImeId/mCurImeId`、同行 selected+current、legacy 别名/tab/CRLF、
多用户段、无选中 `null`、空输入/空白、只有 UserId 无字段、仅 selected/仅 current、
日志前缀/prose/非法值/控制字符/超长行注入噪声、隐私文本不回显、冲突 fail-closed、
同值重复、文件参数/缺文件/坏参数。

```sh
cd /home/xuqianhui/y700-elden
python3 -IB ime/scripts/test-parse-droidloom-ime.py
python3 -IOB ime/scripts/test-parse-droidloom-ime.py
```

实测：`-IB` 19 tests OK rc=0；`-IOB` 19 tests OK rc=0（未产生 pyc）。**首错记录**：
首版 IME ID 正则不接受点开头的类名（如 `.HostInputMethod`），且测试 helper 未把
str 入参编码为 bytes，导致首轮 3 fail/13 error；已修正并复跑全绿。

## 4 下一次生产只读窗口命令

前提：另获授权并持有设备租约，平板 Linux 侧**既有** adb 服务与唯一目标 transport
已核（`device` 状态、transport ID 唯一，遵循上次生产窗报告，不自动启动/重连 adb）。
宿主机侧只保留解析器输出，不落盘完整 `dumpsys input_method`：

```sh
# 宿主先确认解析器可用（离线）：
cd /home/xuqianhui/y700-elden
python3 -IB ime/scripts/parse-droidloom-ime.py <<'EOF'
  mSelectedImeId=com.android.droidloom.ime/.HostInputMethod
  mCurImeId=com.android.droidloom.ime/.HostInputMethod
EOF

# 只读窗口：经既有 adb 服务对唯一 transport 取 dump，直接管道过解析器
# （不保存原始完整输出；只打印 user/selected/current 三列）
adb -s 10.177.0.2:5555 exec-out dumpsys input_method \
  | python3 -IB ime/scripts/parse-droidloom-ime.py --json

# 若窗口只允许 shell 端最小过滤，也可先在 cell 过滤字段行，再经同一解析器：
adb -s 10.177.0.2:5555 shell \
  'dumpsys input_method | grep -E "^[[:space:]]*(mCurMethodId|mSelectedMethodId|mSelectedImeId|mSelectedInputMethodId|mCurId|mCurImeId)="' \
  | python3 -IB ime/scripts/parse-droidloom-ime.py
```

读回判据：`selected` 应等于 `settings get secure default_input_method` 或给出其
实际绑定差异；`current` 可与 `selected` 不同（切换中），需与 `mInputShown` 等
独立读取分开记录。中文候选/提交上屏/退格/焦点切换仍需另开交互窗。

## 5 限制与未执行

- 本轮 0 窗口、0 设备查询；未重取 74 的 Android 版本/运行输出，不能断言上次
  0 匹配的唯一原因。
- 解析器只提取 IME ID，不提取 `mInputShown`/窗口可见性/候选状态，也不读取任何
  文本输入。
- 测试为纯离线合成正反例，覆盖三个 AOSP tag 的 dump 源码格式与注入噪声；不替代
  下一次生产窗实机复核。
