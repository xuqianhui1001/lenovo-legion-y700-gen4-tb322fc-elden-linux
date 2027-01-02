# Elden 整树基线与撤件依据

**vk216 的 26 枚日用件在 `f69035c81d74` 上仅 #15 可整撤，#9、#11 换件，23 枚原样重放。** 这是合并窗口的固定对照，不是新发布标签，也不是日用切换决定。窗口试迁未上机、未部署。

## 进度与下一步

**2027-01-02 · 本地逐段核对与主机桩复核。** [双向保留检查](../../build/reports/artifacts/window-75-f69035c/host.txt)仍返回 1：17 个交叉文件中 6 个缺行，21 处均能追到 #9 USB 和 #11 电池替换。逐 hunk 审定与主机桩结果见[6 缺行审定](reports/repin-6files-audit-20270102.md)与[角色/VBUS/battmgr 桩复核](reports/window-75-stub-checks-20270102.md)：固定 W `9766fd32f903` 上三组桩普通与 `-O` 各通过，确认了非 mux glue 错误不返回调用者、mux 失败锁存、qcom 重复通知不缓存、battmgr 非 SM8750 可写与断服回放；硬件并行/固件应答/GPIO/PHY 仍未证实。

下一步固定新目标 SHA、重放系列并复核成品和 QEMU，再由获授权窗口按审定判据做真机核验。**不启动试迁树 W**，也不把旧窗口的 1 枚可撤外推到新基线。

## 对照与复核

- [重新固定目标：版本、系列优先级、26 枚逐件取舍与复核命令](reports/repin-decision-20270101.md) —— 换目标先核 SHA 和维护树，再决定哪些差异值得重做；含清单外 pstore 及后续日用、保护增量。
- [原始清单](../../build/reports/artifacts/daily-elden-20261230T152154Z/B01/series.tsv) · [窗口重放和双向保留结果](../../build/reports/artifacts/window-75-f69035c/host.txt) · [四树试贴矩阵](../../upstream/reports/artifacts/vk216-align-20261231/matrix.tsv) · [六组复核](../../upstream/reports/vk216-p12-20261231.md)。
- [6 缺行审定](reports/repin-6files-audit-20270102.md) · [主机桩复核](reports/window-75-stub-checks-20270102.md) · [桩测试脚本](../scripts/test-window-75-stubs.py)。

本叶只记[路线 C.4](../../upstream/reports/elden-kernel-roadmap-20261231.md)的整树取舍，不提供新的构建输入。单件回移不等于整树升级；日用撤件仍须按[同一候选的验收要求](../../build/drafts/vk214-daily-acceptance.md)重测，不能借用其他版本的启动记录。
