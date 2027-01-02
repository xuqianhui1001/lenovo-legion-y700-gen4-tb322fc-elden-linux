# Y700 是否需要 Git 子仓库？（2027-01-02）

**现在保留一个整机集成仓，16 个主题按目录维护；不把它们改成 submodule，也不在目录里各自初始化 Git。** 一次改动经常需要同时固定设备控制、构建输入、装机内容和验收记录。拆开后要先发布各仓，再更新版本组合，反而难以回答“这次验的是哪一套”。

这和上游独立开发不冲突。Linux、Phoc 等源码继续在各自上游树或 fork 工作；本仓留基线、下游差异、配方、设备证据和投递回执。此前分出的 ATL、gaming、IME、Phosh、Waydroid 已于 12 月 22 日在 `c3e33951d5` 并回（[ATL 迁移记录](../../atl/MIGRATION.md) · [IME 迁移记录](../../ime/MIGRATION.md)）。[按主题整理](reorg-topic-split-coarse-20261226.md)解决的是查找问题，不要求分开发布。

## 什么需要一起变更

以 `75693579e4` 为固定快照，不计未提交文件、缓存或其他工作树。

- **提交。** 最近 200 个非合并提交（12 月 31 日至 1 月 2 日），199 个涉及现有主题，**74 个跨主题（37.2%）**。其中 42 个同时改设备和内核，24 个同时改取证和内核，两组可重叠。排除改动超过 30 个路径的提交后仍有 66/182。这个短窗口包含整理和文档提交，不是长期比例，也不说明每次都必须联动。
- **实际依赖。** 其他 13 个主题有 157 个 Shell/Python 脚本提到 `device/scripts/`（含注释，不代表调用次数）。[打包入口](../scripts/build-boot.sh)同时调用[内核检查](../../kernel/build/scripts/assert-kernel-sane.sh)和[发行版 initramfs 构建](../../distro/scripts/build-initramfs.sh)；[旋转夹具](../../phosh/shell/phosh-2018/scripts/phosh-2018-fixture.sh)同时用[传感器替身](../../sensors-userspace/scripts/sensorproxy-mock.sh)和[屏幕收尾](../scripts/fixture-screen-teardown.sh)。
- **仓库级检查。** [退役检查](../../upstream/scripts/upstream-retire-check.py)和[报告链接检查](../scripts/test-report-links.py)读取根仓 Git 索引。换成 submodule 后根仓只看到 gitlink，里面的补丁和证据会漏扫或报缺失。还需重做干净检出、跨仓版本锁定和回滚测试。
- **体积。** 15,220 个路径按 blob 原始长度合计 391.1 MiB，其中目录名为 `artifacts`、`evidence` 或 `trials` 的占 314.7 MiB（80.5%）。这是路径统计，不是可删容量、压缩包或历史大小。按主题拆仓不会减少全套检出的总量。优先沿用[证据轮换与取回规则](rotation-decision-20270102.md)，保留被测试、回滚和签收使用的原件；可再生大件与[构建缓存](../../kernel/build/versions/cache-ledger.tsv)分开管理。

## 两个隔离实验

在临时目录用 `git archive` 取固定快照，不带本机挂载或工作树改动：

| 取出的内容 | 实测 | 意义 |
|---|---|---|
| [内核构建检查入口](../../kernel/build/scripts/kbuild-sanity.sh) | 单取时软链目标不存在；补入 [device 实现](../scripts/guard/build-sanity.sh)后可解析 | 依赖跨越主题边界；只验证路径，未编译内核 |
| [ATL 的 GTK 生命周期探针](../../atl/api-impl/probes/dismiss-383/gtk-lifetime/)四个文件及[一份固定样本](../../atl/reports/artifacts/atl-gtk-lifetime-20270102/default.txt) | 保持 ATL 内部相对路径，在独立目录执行 `python3 -IB api-impl/probes/dismiss-383/gtk-lifetime/test.py`，14/14 通过 | 只有该离线测试可单独复跑，不代表完整 ATL 可独立构建、部署或通过设备验收 |

## 什么时候再拆

- **并行开发**用同仓分支和工作树，各线就近更新进度。共用设备仍须串行持锁；增加仓库不能增加硬件窗口。
- **外部复用**先试单向导出小组件，优先上面的 ATL 探针及必要测试数据，不同步整条 ATL 线。只在出现第二个实际使用方、独立维护和发版需求，且干净环境能独立构建测试后，再考虑独立仓。主仓按版本或提交消费，保留一次回退到旧版本的验证，不能两边同时维护源文件。
- **权限不同**时单独存放原始设备材料，主仓只保留可公开的脱敏结论、摘要和验证方法。仅把公开材料切成几个仓库不能实现访问隔离。

<details>
<summary>复算统计（仓根，只读，需包含该提交及历史）</summary>

```python
from subprocess import check_output

def git(*args):
    return check_output(['git', *args], text=True)

rev = '75693579e4'
topics = set(git('ls-tree', '-d', '--name-only', rev).splitlines())
rows = git('log', '-200', '--no-merges', '--no-renames', '--format=%x1e',
           '--name-only', '-z', rev).split('\x1e')[1:]
sample = []
for row in rows:
    paths = [p.lstrip('\n') for p in row.split('\0') if p.strip('\n')]
    owners = {p.partition('/')[0] for p in paths} & topics
    if owners:
        sample.append((len(paths), owners))
for limit in (None, 30):
    sets = [t for n, t in sample if limit is None or n <= limit]
    print(len(sets), sum(len(t) > 1 for t in sets),
          sum({'device', 'kernel'} <= t for t in sets),
          sum({'forensic', 'kernel'} <= t for t in sets))
blobs = git('ls-tree', '-rlz', rev).rstrip('\0').split('\0')
sizes = [line.split(None, 4)[3:] for line in blobs]
print(len(sizes), sum(int(n) for n, _ in sizes), sum(int(n) for n, p in sizes
      if {'artifacts', 'evidence', 'trials'} & set(p.split('/')[:-1])))
hits = git('grep', '-IlF', 'device/scripts/', rev, '--', '*/scripts/*.sh',
           '*/scripts/*.py', ':(exclude)device/**').splitlines()
print(len(hits), len({p.split(':', 1)[1].partition('/')[0] for p in hits}))
```

</details>
