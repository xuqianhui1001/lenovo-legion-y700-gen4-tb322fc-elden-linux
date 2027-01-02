# iio-sensor-proxy !422 投递件归档（2027-01-03）

!422 已被 !423 取代并于 2026-12-29 23:52 UTC 关闭（note `3882610`，源分支保留 `427c5ded`）。本目录只收口本地投递件与反例补丁；报告与 `reports/artifacts/` 证据留在原位。

逐文件原始路径、字节数与 SHA-256 见 [MANIFEST.tsv](MANIFEST.tsv)（12 项，含 9 个投递草稿、CI 最小补丁、保留前台的阴性对照补丁、`reply-422.md`）。

## 同时改动的指针

- `sensors-userspace/README.md` 的 !422 投递回读链接改指本归档。
- `sensors-userspace/reports/iio-442-ci-421-20261229.md` 的最小补丁与投递记录链接改指本归档。
- `sensors-userspace/reports/iio-rebase-421-422-20261229.md` 的 `negative-keep-422-wrapper.patch` 链接改指本归档。
- `upstream/versions/upstream-watch.tsv` 的 `sensors-iio-ci-ssc-server-422` 行 `local_artifacts` 改指本归档，并保留仍留在原位的报告/证据路径。

## 历史回执字段不可变

以下 JSON 的 `draft` 或来源说明仍记录移动前的原路径，按历史回执不改写；对应内容在本归档中可按 `MANIFEST.tsv` 的 `orig_path` → `archive_path` 与 SHA-256 复核：

| 回执/证据 | 锁定的原路径 | 归档路径 |
|---|---|---|
| `sensors-userspace/reports/artifacts/iio-ci-ssc-server-20261229/mr/{preflight,postflight,latest}.json` | `sensors-userspace/drafts/iio-ci-ssc-server-20261229/mr-description.md` | `drafts/iio-ci-ssc-server-20261229/mr-description.md` |
| `sensors-userspace/reports/artifacts/iio-rebase-421-422-20261229/outbound/422/{preflight,postflight,latest}.json` | `sensors-userspace/drafts/iio-rebase-421-422-20261229/reply-422.md` | `drafts/iio-rebase-421-422-20261229/reply-422.md` |
| `sensors-userspace/reports/artifacts/iio-421-integration-20261230/outbound/dedup.json`（来源说明文本） | `iio-ci-ssc-server-20261229/dedup.json` | `drafts/iio-ci-ssc-server-20261229/dedup.json` |

`!421` 仍在途，`drafts/iio-rebase-421-422-20261229/reply-421.md` 原位保留、未移动。
