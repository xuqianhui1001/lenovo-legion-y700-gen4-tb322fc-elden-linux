# H09 审阅 v2：授权身份迁址纳入新 pin，hapticd 可复现构建复核（2027-01-02）

**离线收口：当前 36 源包通过新 pin 审阅，旧 `a1725fe7e0f6` 源包仍按历史 pin 复核并被当前基线拒收；hapticd 两次从源码交叉构建逐字一致且匹配 MANIFEST，普通/优化回归各 10/10。** 未接触真机、租约、调度器或真实 RUN；未外发。D00/D02 新批仍为 **0/4**。

## 1. 审阅基线

- 旧历史 pin `c9f34228fb3e6bda0a60b137c37aaf12cf40efbe22aad6b41761013f312a8e55` 对应提交 `a1725fe7e0f6`，只保留作历史重建复核；当前 `prepare-daily-h09-review.py` 不再把它当可发布基线。
- 当前 36 源包新 pin `97eaf01f2ba377effffc3da56fb91c9fa434be371afda706d7fd33f9f28cc0e3`，唯一相对旧 pin 的变化是已授权的 [elden-bt-identity.py](../../wifi-bt/scripts/elden-bt-identity.py) `repository_root()` 迁址修复。
- `inspect` 改为正向核验新身份定位契约：存在 `repository_root`、`REPO_ROOT`、同时检查 `device/backup` 与 `kernel/wifi-bt/scripts/elden-bt-identity.py`，且不再含旧 `parents[3]` 拼接；旧源注入仍以 `reassess identity lookup` 拒收。
- 新增 review 字段 `d02_required.hapticd.build_sha256` 记录已复核的 AArch64 构建摘要；`identity.py` 状态保持 source-only。

## 2. hapticd 交叉构建复核

仓根两次独立临时目录重建并 strip，产物与既有件、MANIFEST 行逐字一致：

```sh
aarch64-linux-gnu-gcc -static -O2 -Wall -Wextra -o "$t/h" kernel/haptics/scripts/elden-hapticd.c
aarch64-linux-gnu-strip "$t/h"
sha256sum "$t1/h" "$t2/h" device/out/hapticd/elden-hapticd
```

三者均为 `aca55cb143fd0506991e8031fe059b8213f8fc7f5a3e08fa0eef34d645a47bf3`（`cmp` 相等），与 [MANIFEST.tsv](../../../distro/packaging/elden-userland/MANIFEST.tsv) 的 `/usr/local/bin/elden-hapticd` 一致。

## 3. 审阅包与回归

```bash
python3 -IB kernel/build/scripts/prepare-daily-h09-review.py h09-review-local02
python3 -IB kernel/build/scripts/test-daily-h09-review.py
python3 -IOB kernel/build/scripts/test-daily-h09-review.py
```

- `device/out/h09-review-local02/review.json`（目录 0700、文件 0600）SHA-256 `c1d1152502fdc36b115650056c03df16cc907af461ebcba98f610bb66b06fd91`，`source_pin` 为新 pin，`historical` 12/12、`d02_required` 23 项。
- [test-daily-h09-review.py](../scripts/test-daily-h09-review.py) 普通与优化各 **10/10**：两次构建逐字一致；历史源包被 `source pin drift` 拒收；旧 identity 文本被 `reassess identity lookup` 拒收；覆盖/路径穿越/改补丁/注桩/多缺件/旧窗口均拒收；当前包 CLI 成功且与内存构建一致。
- 同步回归：`test-d00-h09-unify.py` 1/1、`test-daily-d02-identity.py` 1/1、`test-d00-sensor-slot.py` 2/2、`test-d00-sensor-remove-slot.py` 1/1、`test-d00-writer-fence.py` 1/1、`test-d00-stage-admission.py` 3/3、`test-d00-inflight.py` 1/1、`test-daily-d00.py` 通过。

## 4. 并发设备提交后的输入 pin 同步

设备侧提交 `49e5af74a3` 在 `device-ctl`/`lib-device-lock.sh` 加入 quarantine 入口守卫后，18 件只读隔离输入的旧 pin `a9954f2e…` 已不匹配。按当前字节重算为 `e48d9056909a936753bb763ed732a666e9e53d53c79d6adaa568549fcee69d3e`，同步更新 [test-d00-writer-fence.py](../scripts/test-d00-writer-fence.py) 的 `PIN` 与 [test-d00-stage-admission.py](../scripts/test-d00-stage-admission.py) 对前者文件摘要的 pin；原行为断言未放宽，3 组时序仍 3/3 通过。

## 5. 限制与下一步

- 仍是 Linux 宿主离线审阅与编译，不含真实设备、SSH、租约、槽位命令或服务行为；当前 review 只是可复核文本包，不授权启动。
- 仍未解决：D02 非桩探针/真实操作者绑定、D00/D01/D02 同批实机入口与独立恢复实证；需另开 RUN。设备仍在线但未占用。
- 证据见 [verification.txt](artifacts/daily-h09-review-v2-20270102/verification.txt)。
