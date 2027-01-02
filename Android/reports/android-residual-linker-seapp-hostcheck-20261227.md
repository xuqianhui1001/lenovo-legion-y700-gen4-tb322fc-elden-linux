# ZUXOS 残留 linker/seapp 报错主机侧版本证据（2026-12-27）

任务：`t-20261226-682e8f`（来源 `Android/android-aslot-redeploy-20261225.md §6.3`）。
方法：**零设备**；从仓内原厂线刷包 `device/backup/official-rom-15.10.259/`（ZUXOS 1.5.10.259，与设备同 build 指纹）
按 LP extents 提取原厂 `product_a` / `vendor_a` / `system_a` / `system_ext_a` / `odm_a`，只读检查 ELF NEEDED 与文件在位性。
（临时解包在 `/tmp/rom682e8f`，检查后已删除。）

## 1. 原厂件证据

| 项 | 读数 |
|---|---|
| 原厂 product_a | ext4，volume `product`；含 `/bin/vendor.qti.qvirt-service_rs`（253,608 B，ELF64 aarch64 PIE，Android 36） |
| 该 ELF 的 NEEDED | 15 条；**第 1 条 = `liblogger.dylib.so`**；另含 `libserde_json.dylib.so`、`libvendor_qti_qvirtvendor_V1.dylib.so`、`libvendor_qti_qvirt_V2.dylib.so`、`libbinder_rs.dylib.so` 等 |
| 原厂 system_a | ext4，volume `system`，`ro.build.display.id=TB322FC_CN_OPEN_USER_Q00041.1_W_ZUXOS_1.5.10.259_ST_260611`；**`/system/lib64/liblogger.dylib.so` 在位**（52,168 B，sha256 `1ce5d900e2d01d0acbbdc14207a8aadb6b8da0093481530c0c42d55a4d6034c8`，mode 0644，selinux label `u:object_r:system_lib_file:s0`） |
| liblogger 自身 NEEDED | `libandroid_logger.dylib.so` / `libenv_filter.dylib.so` / `libstd.dylib.so` / `libc.so` — **4/4 在原厂 system_a `/system/lib64` 均在位** |
| qvirt 其余 NEEDED | 11/15 在 system_a 在位；**`libserde_json.dylib.so`、`libvendor_qti_qvirtvendor_V1.dylib.so`、`libvendor_qti_qvirt_V2.dylib.so` 三件在已提取原厂 product/system/system_ext/vendor/odm 的 `/lib64`、`/system/lib64` 等目录均未命中**（2027-01-03 已补查全量 APEX，仍零命中，见 §2.1） |
| 设备 12-25 logcat 原文 | `CANNOT LINK EXECUTABLE "/product/bin/vendor.qti.qvirt-service_rs": library "liblogger.dylib.so" not found: needed by main executable`（周期性，见 `integrity/evidence/zuxos-risk-20261225/logcat-tail.txt:276,421,489` 等） |

## 2. 结论（可判定部分）

1. **`vendor.qti.qvirt-service_rs` 不是我们的改动引入的新二进制**：原厂 15.10.259 的 `product_a:/bin` 就有它，且同一条 NEEDED `liblogger.dylib.so` 在原厂 ELF 里已存在。因此该周期性 linker 错误的触发源是**原厂件/原厂服务本身**，不是 KSU、debug 补丁或我们写入的库造成。
2. **不能仅用「原厂 ROM 里就没有 liblogger」解释**：原厂 `system_a:/system/lib64/liblogger.dylib.so` 实际在位，且其自身依赖 4/4 完整。若设备真实分区与官方 system_a 一致，理论上可解析；设备当时为何报 not found，主机侧无法再判（可能是运行时 linker namespace/挂载路径、或当时设备 system_a 与官方快照并非逐字节一致）。需设备只读窗口核对 `sha256sum /system/lib64/liblogger.dylib.so` 与 `ls /product/lib64`。
3. **原厂 qvirt 件自身的依赖面也不完整（部分缺件）**：另 3 个 NEEDED（`libserde_json` / `libvendor_qti_qvirtvendor_V1` / `libvendor_qti_qvirt_V2`）在 base 分区及**全量 APEX**（11 个 `.apex` + 23 个 `.capex` 解压后）均零命中；说明这个 binary 在用户 build 里若被拉起，即便补上 liblogger 也会继续缺件（loader 永远无法满足其 NEEDED）→ 更像是**未启用/未随用户 build 完整打包的残留服务**，而非 ZUXOS 桌面功能路径。

### 2.1 2027-01-03 追加：全量 APEX 展开核验（纯离线）

- 从原厂 259 包按 LP extents 重新提取 `system_a`（`12,273,176,576 B`，ext4 干净，`12273176576 == LP 分区大小`），核对 `/system/apex` 共 34 件：11 个 `.apex`（payload 为 Stored，原镜像字节可直接检索）+ 23 个 `.capex`。
- `.capex` 的 `original_apex` 是 Deflate 压缩的，因此逐件 `unzip -p original_apex` 解压后检索（未落盘全量展开）。
- 在 11 个 `.apex`（整镜像原始字节 grep）与 23 个 `.capex` 解压后的 `original_apex` 中，`libserde_json.dylib.so`、`libvendor_qti_qvirtvendor_V1.dylib.so`、`libvendor_qti_qvirt_V2.dylib.so` **全部零命中**。
- `liblogger.dylib.so`：`/system/lib64/liblogger.dylib.so` 为 52,168 B，sha256 `1ce5d900e2d01d0acbbdc14207a8aadb6b8da0093481530c0c42d55a4d6034c8`（与 §1 一致）；其 4 个 NEEDED 中 `libandroid_logger.dylib.so`（52,856 B）、`libenv_filter.dylib.so`（54,808 B）、`libstd.dylib.so`（915,488 B）在位，`libc.so` 为指向 bionic 的符号链接。另在 `com.android.configinfrastructure.capex` 的 payload `/lib64/liblogger.dylib.so` 有同尺寸同 sha 副本（52,168 B，sha 相同），不影响“默认命名空间可从 `/system/lib64` 解析”的结论。
- `libbinder_rs.dylib.so` 在 `/system/lib64` 在位（134,424 B）。
- 结论：原厂 259 用户 build 的整个 `system_a`（含全部 APEX）都不包含 qvirt 的这 3 个 NEEDED，**不是“藏在上游 APEX 未展开”**；结合 12-25 设备 logcat，该服务属于残留/不可用组件。设备侧“为何当时报 liblogger not found”仍需 Android 只读窗口核 sha/路径（本轮未上机）。
4. **seapp context 报错**（`vendor.qti.frameworks.utils` 一次）：本轮无原厂运行日志/crash 快照可比，主机侧无法判定是否原厂既有；保留为**未证实**，需在纯净原厂或无 KSU 对照启动时抓同窗 logcat 对照。

## 3. 建议（设备窗口）

- 只读核：`sha256sum /system/lib64/liblogger.dylib.so`（期望 `1ce5d900…6034c8`）、`ls -l /product/lib64 /product/bin/vendor.qti.qvirt-service_rs`、`getprop ro.build.display.id`；若设备文件缺失/不符，说明设备 system_a 与官方 15.10.259 不是同一快照（非 KSU 单变量）。
- 若要与「原厂既有」做单变量：切回无 KSU 原厂 boot_a/vbmeta_a（需用户批准窗口）抓一轮 logcat，统计 `vendor.qti.qvirt-service_rs` 与 seapp 两行是否同频出现。
- 本报告不改任何设备/分区，不清理设备日志。

## 4. 复现命令（主机侧只读）

```sh
# 临时目录解压 super_3/4/6/7 + 符号链接 1/2/5/8，再按 LP extents 提取：
ROM_DIR=/tmp/rom682e8f python3 Android/scripts/android-lpdump.py --extract product_a vendor_a system_a system_ext_a odm_a --outdir /tmp/rom682e8f/parts
debugfs -R "dump /bin/vendor.qti.qvirt-service_rs /tmp/qvirt" /tmp/rom682e8f/parts/product_a.img
readelf -d /tmp/qvirt | grep NEEDED
debugfs -R "dump /system/lib64/liblogger.dylib.so /tmp/liblogger" /tmp/rom682e8f/parts/system_a.img
sha256sum /tmp/liblogger

# 2027-01-03 追加：APEX 全量检索（.apex 的 payload 为 Stored，直接 grep 原镜像；.capex 需解压 original_apex）
pat='libserde_json\.dylib\.so|libvendor_qti_qvirtvendor_V1\.dylib\.so|libvendor_qti_qvirt_V2\.dylib\.so'
LC_ALL=C grep -aobE "$pat" /tmp/rom682e8f/parts/system_a.img   # 应无输出
for n in $(debugfs -R 'ls /system/apex' /tmp/rom682e8f/parts/system_a.img 2>/dev/null | tr -s ' ' '\n' | grep '\.capex$'); do
  debugfs -R "dump /system/apex/$n /tmp/$n" /tmp/rom682e8f/parts/system_a.img 2>/dev/null
  unzip -p /tmp/$n original_apex | LC_ALL=C grep -aobE "$pat" && echo "HIT $n"
  rm -f /tmp/$n
done
```
