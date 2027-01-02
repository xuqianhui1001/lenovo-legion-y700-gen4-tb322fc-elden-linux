# H09 统一冻结输入、槽位退出码与 D02 身份路径收口（2027-01-02）

**离线收口：D00/D02 在同一套冻结 H09 目录各自前检 1/1，sensor stage/remove 槽位失败均拒收，D02 复制身份程序路径 1/1，回归分组全部通过。** 未接触真机、租约、调度器或历史 RUN；未执行 git add/commit/push/checkout/reset/stash。共享仓内其他 worker 的未提交文件未触碰。

## 改动

### 1. H09 冻结目录解耦（消除 window.sh 与 inputs.sha256 冲突）

- [launch-daily-d00.py](../scripts/launch-daily-d00.py#L823) 的 D00 窗口和清单改读 `device/out/daily-<RUN>/H09/D00/window.sh` 与 `kernel/build/reports/artifacts/daily-<RUN>/H09/D00/inputs.sha256`；D02 继续使用 H09 顶层的 `window.sh`（`6e1d378f90a8`）与 `inputs.sha256`（含 D02 启动器）。
- [d00-window.sh](../scripts/d00-window.sh#L4) 只接受 `$O/H09/D00/window.sh`，D00 仍只走 `launch-daily-d00.py --held D00`。
- 同一 `H09/result.md` 可同时锚定 D00/D02 两套窗口与清单；D00 清单仍精确 23 件，D02 顶层清单不再被 D00 精确集合占用。
- 新离线测试 [test-d00-h09-unify.py](../scripts/test-d00-h09-unify.py)：同一 frozen H09 目录先后跑 `launch-daily-d00.py --check D00` 与 `launch-daily-d02.py --check D02`，结果 `same-h09 D00=1 D02=1 conflict=0`。

### 2. 槽位命令退出码核验

- 将 [sensor-slot.patch](../patches/d00-stage-admission/sensor-slot.patch) 等价合入 [d00-sensor.sh](../scripts/d00-sensor.sh#L35-L40)：`slot=$(qbootctl -a && printf .) || exit 65` 并核对完整输出与 LF；该检查位于 `stage`/`remove` 分支之前，两条路径共用。合并后脚本 SHA-256 与补丁候选 `7b07ed5033366e9b1714991725e67167c81fac3311efab114f1d72adf7184daa` 相同。
- [d00-probe.sh](../scripts/d00-probe.sh#L37-L40) 的远程 `read.sh` 改为同样保存 `qbootctl` 状态并校验完整首行，去掉 `qbootctl | head -1` 隐藏首项退出码。
- [launch-daily-d00.py](../scripts/launch-daily-d00.py#L389-L392) 的 `IDENTIFY` 不再用 `qbootctl -a | head -1`：先取命令输出并核命令码与精确槽位行，再输出该行，保持后续 7 行身份解析不变。
- 新回归 [test-d00-sensor-remove-slot.py](../scripts/test-d00-sensor-remove-slot.py) 在独立 bwrap 中令 `qbootctl` 输出正确槽位但退出 37，验证 `remove` 返回 65、查询恰 1 次且三件已装文件保持不变，结果 `remove-slot=37 rc=65 query=1 preserved=3`。原 [test-d00-sensor-slot.py](../scripts/test-d00-sensor-slot.py) 改为直接验证已合并脚本的 stage 两时序（37→65、0→到达 mkdir 桩 97），2/2。

### 3. D02 复制身份程序的仓根定位

- [elden-bt-identity.py](../../wifi-bt/scripts/elden-bt-identity.py#L33-L45) 增加 `repository_root()`：优先使用显式 `REPO_ROOT`，否则从脚本自身路径逐级寻找同时含 `device/backup` 与 `kernel/wifi-bt/scripts/elden-bt-identity.py` 的仓根并校验；找不到或显式路径不合格时报错，不再盲目用 `parents[3]` 拼出多一层 `device`。
- 新离线单测 [test-daily-d02-identity.py](../scripts/test-daily-d02-identity.py)：源位置、复制到 `device/out/daily-fixture/D02/identity.py`、显式 `REPO_ROOT` 各 1 例，无效/越界 3 例，结果 `identity-root source=1 copied=1 explicit=1 invalid=3`。不读取任何设备备份内容。

## 离线回归结果（普通与 -O 分开）

命令均在仓根执行：

```bash
set -o pipefail
s=kernel/build/scripts
python3 -IB "$s/test-daily-d00.py"                         # 41/41
python3 -IB "$s/test-daily-d00-transport.py"               # 5/5
python3 -IB "$s/test-d00-receipt.py"                       # 9/9
python3 -IB "$s/test-d00-inflight.py"                      # 1/1
python3 -IB "$s/test-d00-writer-fence.py"                  # 1/1
python3 -IB "$s/test-d00-stage-admission.py"               # 3/3
python3 -IB "$s/test-d00-sensor-slot.py"                   # 2/2
python3 -IB "$s/test-d00-sensor-remove-slot.py"            # 1/1
python3 -IB "$s/test-d00-h09-unify.py"                     # 1/1
python3 -IB "$s/test-daily-d02-identity.py"                # 1/1
for f in -IB -IOB; do python3 "$f" "$s/test-daily-h09-review.py"; done   # 各 9/9
for f in -IB -IOB; do python3 "$f" "$s/test-d00-interrupt.py"; done      # 各通过
bash -n "$s/d00-window.sh" && bash -n "$s/d00-probe.sh" && dash -n "$s/d00-sensor.sh"
```

| 组 | 结果 | 说明 |
|---|---|---|
| test-daily-d00.py | 41/41（普通模式） | 含真实槽位查询 stub 的正常 stage/remove 与 40 反例 |
| test-daily-d00-transport.py | 5/5（普通模式） | 只读原控制器；超时/TERM/丢回执/落位丢失/正常 |
| test-d00-receipt.py | 9/9（普通模式） | 正常 1、stage 坏回执 4、remove 坏回执 4 |
| test-d00-inflight.py | 1/1（普通模式） | 修正新 `IDENTIFY` 与 D00 窗口路径后的控制轨迹摘要 `0690d32b…` |
| test-d00-writer-fence.py | 1/1（普通模式） | 新 18 件输入 pin `a9954f2e…`（父验同步 `test-d00-inflight.py` 终版与 `device-ctl who --linux-only` 落地后摘要），协作写者互斥通过 |
| test-d00-stage-admission.py | 3/3（普通模式） | 原 bad-slot/close/writer 全部通过 |
| test-d00-sensor-slot.py | 2/2（普通模式） | 合并后的 stage 失败 37 拒收与成功 0 到达 mkdir 桩 |
| test-d00-sensor-remove-slot.py | 1/1（普通模式） | 新增 remove 槽位失败拒收 |
| test-d00-h09-unify.py | 1/1（普通模式） | 新增同 H09 D00/D02 双前检 |
| test-daily-d02-identity.py | 1/1（普通模式） | 新增复制仓根定位单测 |
| test-daily-h09-review.py | 9/9（-IB）、9/9（-IOB） | 历史 pin 用 `a1725fe7e0f6` 归档源复核；另断言当前已授权的 identity 变更不能改写旧 pin（仍拒收） |
| test-d00-interrupt.py | 通过（-IB 与 -IOB） | 信号交界回归，两种模式不合计 |

## 说明与限制

- `test-daily-h09-review.py` 因 [elden-bt-identity.py](../../wifi-bt/scripts/elden-bt-identity.py) 属于旧 36 源 pin，按新职责改为从 Git 历史提交 `a1725fe7e0f6` 读取旧 36 源字节做历史包一致性复核；对当前工作树运行旧备料器仍必须因 `worktree drift`/`source pin drift` 拒收（已单列用例）。未修改 `prepare-daily-h09-review.py`、历史报告或任何旧 RUN 归档/签收件。
- 本次全部是 Linux 宿主 bwrap/离线 Python 回归；真实 SSH、真机服务、设备槽位命令行为、传感器物理状态、调度器与恢复均未验证。D00 新批仍为 **0/4**，未上机、未部署。
- 未修改授权白名单外文件；其他并行 worker 在 `atl/`、`ime/`、`integrity/`、`phosh/`、`kernel/upstream/` 等处的改动未触碰。
