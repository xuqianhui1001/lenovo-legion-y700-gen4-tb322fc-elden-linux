# 隔离门再补两处宿主入口（check-device-deployed / gui-stress，2027-01-03）

**宿主离线回归；未上机、未在真实状态目录设记录；生产首窗 `t-20270102-818f60` 仍为 0/1。** 前轮[其余入口隔离补齐](device-quarantine-entrypoints-20270102.md)后复查 `device/scripts` 发现两处漏网：只读探针 `check-device-deployed.py` 直接 `subprocess` 调 `ssh`，既未取共享桥锁也不查隔离记录；`gui-stress.sh` 虽最终经 `device-lock.sh` 被拦，但在隔离检查前先创建 `device/logs/gui-stress-*` 并预告睡眠 5 秒。

## 改动

- [check-device-deployed.py](../scripts/check-device-deployed.py)：真跑模式先按实际 `--user@--host` 设 `TAB`，经 `device-lock.sh` 重新执行自身，再读取 vk 账本或发起 SSH；因此隔离记录与共享锁都在任何客户端调用/报告落盘前生效。`DEVICE_LOCK_HELD=1` 继承锁时仍由库先查隔离。`--input` 离线复算与 `--help` 不取锁、不查隔离，保持离线可用；目标不再由环境 `TAB` 决定，避免隔离 key 错位。
- [gui-stress.sh](../scripts/gui-stress.sh)：在创建日志目录和 5 秒预告前 `device_quarantine_check`，隔离时立即 rc=1、零设备调用、不落日志目录；其余设备访问仍经 `device-lock.sh`。
- [test-device-quarantine.py](../scripts/test-device-quarantine.py)：隔离入口清单加入上述两项；新增独立用例验证 `check-device-deployed.py` 在共享锁被占时以 `device busy` 失败且零 SSH 调用、释放后只对指定目标调用一次，隔离下 `--input` 仍返回 PASS 且零调用。

## 验证

仓根干净环境分开执行：

```sh
env -i PATH=/usr/bin:/bin LC_ALL=C python3 -IBS device/scripts/test-device-quarantine.py
env -i PATH=/usr/bin:/bin LC_ALL=C python3 -OIBS device/scripts/test-device-quarantine.py
env -i PATH=/usr/bin:/bin LC_ALL=C device/scripts/fixture-run.sh --selftest
env -i PATH=/usr/bin:/bin LC_ALL=C device/scripts/device-regression.sh --selftest
env -i PATH=/usr/bin:/bin LC_ALL=C bash device/scripts/fb-boot-selftest.sh
```

- `test-device-quarantine.py` 普通 / 优化各 **8/8**（原 7 项 + 新增锁与离线用例，入口场景扩至 17 个调用）。
- `fixture-run.sh --selftest` **32/32**、`device-regression.sh --selftest` **49/49**、`fb-boot-selftest.sh` **4/4**。

## 未证与下一步

1. 仅私有临时目录内的客户端桩验证；未在真实 `$HOME` 设隔离记录、未真机重启或跨入口（裸 `adb`/`fastboot`/`dev-lease`）实测。
2. `driver-snapshot.sh` / `elden-to-bootloader.sh` 是设备侧脚本，`serial-*` 只读本机串口，不在宿主隔离门内；其余离线构建/自检脚本无需设备访问。
3. 生产首窗仍缺板侧原子独占领取、租约续持与到期冻结、故障后全局隔离真机跨入口实测、同包 J1–4 QEMU 与独立恢复路径及有序收验触发器；`t-20270102-818f60` 保持 **0/1**。
