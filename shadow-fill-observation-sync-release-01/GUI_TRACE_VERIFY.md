# RELEASE-01 正式 EXE GUI 验收记录

验收二进制：正式 EXE（SHA256 `00c10ce9…39dd3`，PID 26672），从正式路径启动。
验收数据：本地生产 mirror run `20261214-225644-48cd59c652e4`（非 MOCK fixture）。
对照基准：FIX-01 `OBSERVATION_TRACK_TRACE.csv`（20 行逐笔跟踪）。

## 1. 选中 run 与账本概览

- 界面显示最新 run `20261214-225644-48cd59c652e4`，账本 39 行。
- 指标：Filled 250ms 轨道 39 / 1000ms 轨道 38；No match 250ms 0 / 1000ms 1；
  Wins 38 / 37；Losses 1 / 1；模拟净 PnL 250ms 15.136099 / 1000ms 15.810905。
- 本地 mirror 中仅有该 run 与旧 run `20261214-144804-082badaa045b`，无更新的合法 run。
- Sidecar：`shadow_fill_observations.jsonl` 340,838 B / 385 行 /
  SHA256 `f7ddf98f92e1e19f59e5faf9c490d45c1220043ba7e56c9282e1e13e08e507f7`，
  与 sync manifest 的 `observations_record_count=385`、`observations_size_bytes=340838`、
  `observations_sha256`、`observations_sync_status=synced` 一致。

## 2. 抽样成交一：`btc-updown-5m-1797322200`（UP，账本行 32）

账本：250ms 成交价 0.72，手续费 0.014000001120，净 PnL +0.369445；
1000ms 成交价 0.70，手续费 0.014999995500，净 PnL +0.407142。

| 时点 | 250ms Bid/Ask | 250ms 状态 | 1000ms Bid/Ask | 1000ms 状态 |
| --- | --- | --- | --- | --- |
| T0 | 0.71 / 0.72 | Full · T0 成交基准 | 0.69 / 0.70 | Full · T0 成交基准 |
| +250ms | 0.71 / 0.72 | 已捕获 | 0.68 / 0.69 | 已捕获 |
| +1s | 0.68 / 0.69 | 已捕获 | 0.68 / 0.69 | 已捕获（6ms） |
| +3s | 0.69 / 0.70 | 已捕获 | 0.67 / 0.68 | 已捕获（4ms） |
| +10s | 0.95 / 0.96 | 代次变化（0ms） | 0.95 / 0.96 | 代次变化（303ms） |

与 trace 一致；+10s 代次变化（GENERATION_MISMATCH）原样保留，未隐藏整组。

## 3. 抽样成交二：`btc-updown-5m-1797321900`（DOWN，账本行 31）

账本：两轨道成交价 0.74，手续费 0.012999996620，净 PnL +0.333783。

| 时点 | 250ms Bid/Ask | 250ms 状态 | 1000ms Bid/Ask | 1000ms 状态 |
| --- | --- | --- | --- | --- |
| T0 | 0.73 / 0.74 | Full · T0 成交基准 | 0.73 / 0.74 | Full · T0 成交基准（16ms） |
| +250ms | 0.73 / 0.74 | 已捕获（1ms） | 0.73 / 0.74 | 已捕获（0ms） |
| +1s | 0.73 / 0.74 | 已捕获（1ms） | 0.73 / 0.74 | 已捕获（9ms） |
| +3s | N/A / N/A | Blind · 盘口过期 | N/A / N/A | Blind · 盘口过期 |
| +10s | 0.99 / N/A | 代次变化（9ms） | 0.99 / N/A | 代次变化（14ms） |

与 trace 一致；+3s Blind（盘口过期/STALE）无盘口不断言价格，+10s 代次变化 ask 侧缺失原样展示。

## 4. 状态与未改动项核对

- 两轨道（250ms / 1000ms）独立关联，未串线。
- T0、+250ms、+1s、+3s、+10s 五时点均显示；降级状态（Blind 盘口过期、代次变化）未被隐藏，未插值、未伪造。
- 成交价、手续费、PnL 与 FIX-01 trace 及账本一致，本轮未重算或修改历史 PnL。
- 旧 run `20261214-144804-082badaa045b`：源端与 mirror 均无 sidecar，manifest 标
  `observations_file_present=false` / `observations_sync_status=absent`，读侧归入“源端无观察文件”。
- 同步发布路径与分级空态由 FIX-01 测试覆盖（core 21 / 858 passed，desktop 177 passed，gate 通过）；
  本轮正式 EXE 是已验收 RC 的逐字节提升，未重新编译、未改策略/价格/手续费/结算逻辑。
- 本验收未点击“立即同步”拉取生产 VPS，避免改动本地 mirror；本地 sidecar 与 manifest 已一致。

## 5. 截图清单

- `GUI_EVIDENCE/formal-shadow-overview.png`：正式 EXE Shadow 概览（run、39 行、Filled 39/38）。
- `GUI_EVIDENCE/formal-detail-1797322200-header.png`：2200 UP 决策头部（slug、账本来源 run、两轨道成交价）。
- `GUI_EVIDENCE/formal-detail-1797322200-both-tracks.png`：2200 双轨道五时点表。
- `GUI_EVIDENCE/formal-detail-1797321900-header.png`：1900 DOWN 决策头部。
- `GUI_EVIDENCE/formal-detail-1797321900-both-tracks.png`：1900 双轨道五时点表。
