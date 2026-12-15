# DP-SHADOW-FILL-FIDELITY-ACCEPT-01 — 首批生产真实样本验收报告

| 项 | 值 |
|---|---|
| 工单 | DP-SHADOW-FILL-FIDELITY-ACCEPT-01（生产数据只读审计，高优先级） |
| 审计时间（UTC） | 2026-12-15 07:32:52Z（快照拉取与复算时刻，见 `REPRODUCE.md`） |
| Run ID | `20261214-225644-48cd59c652e4` |
| 部署二进制 SHA256（manifest） | `91ac0ee31a84e82354ab1a10293742977c8f8ffe33a0f7ad87f6114465782dcc` |
| 源码 HEAD | `af7eaa08c3b99247fe9927ec971bd3ed86daee04`（`source_dirty=true`） |
| 策略版本 | `twap-fair-d37198606cb5`；`config_hash=1417bdb18b60`；`schema_version=1` |
| 数据时间范围 | 成交窗口 2026-12-15 00:05:00Z → 06:55:00Z；观察采样 00:09:04.250Z → 07:19:45.004Z |
| 审计性质 | 只读：未停/未重启/未改生产服务，未改生产文件，未回填观察点，未加载凭据，未下单 |

> 本报告所有数字来自 `inputs/` 内已落盘快照的复算；逐 track 明细见 `TRACK_AUDIT.csv`，异常清单见 `ANOMALIES.md`，机器可读汇总见 `SUMMARY.json`。证据等级标记：`[已实测]` 表示由本快照数据直接复算得到；`[未验证]` 表示现有数据不足以证明，未做推断。

---

## A. 结论速览

### A.1 四个验收问题的直接回答

1. **T0 盘口是否有可信证据？** —— **有，但只覆盖 ask 侧与 generation 可对照部分。** `[已实测]`
   54 条已结算 Filled track 的 T0 观察，全部能与账本内 `ExecutionEvidence`（E2，`fill_provable=true`，复算标志全 true，`degradations=[]`，`time.anomaly=null`）在 `actual_sample_ms`、walk `observed_best_ask`、`book_generation` 上一一对应，0 处不匹配；`token_id` 为 evidence 快照指纹前缀。**限制**：evidence walk 只记录 ask 侧深度，T0 bid 没有可对照的 evidence 独立字段，bid 侧不能凭 evidence 反向证明（见 D.3）。

2. **后续盘口是否真的连续、同源、质量合格？** —— **部分是，不能整体称连续合格。** `[已实测]`
   216 个已结算成交后观察点中：181 个同 generation、Full、新鲜（CAPTURED）；11 个 generation 轮替（已被正确标为 `GENERATION_MISMATCH`）；6 个 Blind/陈旧（`STALE`，无价格无 book_age）；18 个采样迟到（`LATE`，85–499ms）；另有 1 条快照出现交叉盘口（bid>ask，C 类）。降级点均按代码状态机如实标记，未被当作同源连续序列。

3. **五时点观察功能有多少条完整通过？** —— **43 条 clean 通过（A），10 条有缺失但可解释（B），1 条异常（C），0 条无法证明（D）。** `[已实测]`
   54 条已结算 track 五时点记录齐全（T0 + 250ms/1s/3s/10s），但"记录齐全"不等于"全部 clean"：A 类 43、B 类 10、C 类 1。另有 1 条尚在结算中的成交链（2 个 track）观察已落盘但账本行未写入，列为 PENDING，不计入 A/B/C/D。

4. **有哪些异常或无法证明项？**
   - **C 类 1 条**：`btc-updown-5m-1797302400` 1000ms，+3000ms 快照 bid 0.89 > ask 0.86，记录 spread −0.03（与 ask−bid 复算一致，是盘口本身交叉，不是 spread 算错）。
   - **B 类降级**：11 个 generation mismatch（10 个 @10s、1 个 @3s）；6 个 STALE/Blind；4 个 generation mismatch 下的单边盘口（仅 bid、ask 空，@10s）。
   - **D 类 0 条**；PENDING 2 个 track（1 条链），T0 暂无法对照 evidence。

### A.2 是否达到 Shadow 生产验收标准（初判，待主控裁决）

**有条件通过，不建议按"全部样本干净通过"记验收。** `[已实测]` + `[未验证]`
- 已扎实的部分：T0 证据链在 ask/generation/采样时刻上可追溯；观察 sidecar 为只读记录，未进入成交/结算/手续费/PnL 路径；金额 54/54 复算一致；状态标记与代码阈值一致，未发现漏标 generation 变更或漏标 LATE。
- 需主控决策的部分：1 条交叉盘口快照（C）来源是上游 L1 还是本地快照拼接，本只读审计无法定论；10 条 B 类降级点是否在可接受的 Shadow 观察容忍度内；1 条 PENDING 链待结算后补验。
- 本轮未发现需要立即回滚的正确性缺陷；未修改任何生产代码或配置。

---

## B. 审计范围、输入与身份核对

### B.1 生产只读状态（审计时刻 `[已实测]`）

| 检查项 | 实测值 |
|---|---|
| `dp-shadow.service` | `active` / `running`；MainPID `2215542`；`NRestarts=0`；`MemoryCurrent=52,002,816 B`（约 49.6 MiB，上限 128M） |
| `dp-live.service` | 未运行（`failed`，`Restart=no` 的历史 capped run，非 active） |
| Kill Switch | `engaged=true`（`actor=main-brain`，`engaged_ms=1796829888605`，sequence 1） |
| 生产最新 run | `20261214-225644-48cd59c652e4`，目录 `/var/lib/deep-prediction-shadow/runs/20261214-225644-48cd59c652e4/`，无更新 run |

### B.2 输入文件与双端哈希（`[已实测]`，本地 `inputs/` 与 VPS 一致）

| 文件 | 行数 | 大小 (B) | SHA256 |
|---|---:|---:|---|
| `manifest.json` | 1 | 413 | `857ae3065125ccc041a86c01f103e2ef77434dd040a360cf0aa949661c48cac1` |
| `shadow_trades.jsonl` | 27 | 123,319 | `1242457bcf78cf36a75e57cf12a8e37584c9741c7df725e489be48d1d2984127` |
| `shadow_fill_observations.jsonl` | 280 | 247,742 | `c2db47ef9d271e2aa250fd8fc64d8c2b873f6f7d619e2b31a00110ac27fcd978` |
| `shadow_state.json` | — | 102,938 | `96d9d3f64ad4570ccc1a9922959b9c7486b9daf6199fc274baf7dd3d4cad6544` |
| `shadow_status.json` | — | 11,516 | `39b020ea3aae02d0776fb9b559df42beaaf65043de3a8d2b1272217986b3f492` |

- `shadow_state.json` / `shadow_status.json` 是**实时可变快照**，审计期间其哈希再次漂移属正常；**不能**把该漂移当作账本被改写的证据。账本类文件（trades / observations / manifest）哈希与 VPS 端逐字节一致。
- 本地镜像 `data/local-shadow/runs/20261214-225644-48cd59c652e4/` 存在 trades 账本（哈希一致），但**没有** sidecar `shadow_fill_observations.jsonl`（既有同步机制早于该 sidecar），因此审计输入为 VPS 只读拉取，未把旧镜像当最新数据。`[已实测]`
- observations 为 append-only：首次拉取后生产仍在追加（270 → 280 行）；本报告基于 280 行快照。如需纳入更新样本，须重新拉取、双端哈希核对后复跑脚本（见 `REPRODUCE.md`）。

### B.3 身份与关联关系（`[已实测]`）

- 全部 280 条 observation 的 `run_id` 与 manifest 一致；未混入部署前旧 run、历史账本或测试 fixture。
- 27 条 trade 记录全部 `settled=true`；`ref_source=synthetic-usd`（27/27）；`settlement_source=gamma_outcome_prices`（27/27）。
- 每条 observation 的 `slug / window_start_ms / track_id / token_id / side` 与对应 trade track 一致；未发现跨市场、跨 Token、跨 side 拼接。
- 两条 track（250ms / 1000ms）各自带独立 T0 与独立采样时刻，未互相借用 T0。

---

## C. 统计汇总

### C.1 总体计数（`[已实测]`）

| 统计项 | 数量 |
|---|---:|
| Filled 成交记录数（trade） | 27 |
| Filled track 总数（250ms + 1000ms） | 54（27 / 27） |
| Observation 总数 | 280 |
| T0 观察记录 | 56（54 已结算 + 2 PENDING） |
| 已结算成交后观察点 | 216 |
| T0 有效（可对照 evidence） | 54 / 54 |
| 完整五时点 track（已结算） | 54 / 54 |
| 部分时点缺失 track（已结算） | 0 |
| PENDING 链 / track（账本行未写入） | 1 / 2 |
| 金额复算通过 track | 54 / 54 |
| Evidence 等级 E2 | 54 / 54 |

### C.2 成交后观察状态分布

**已结算 54 条 track（216 个成交后点）：**

| 状态 | 点数 | 延迟 min / p50 / p90 / max (ms) | 平均延迟 (ms) | 含义 |
|---|---:|---|---:|---|
| CAPTURED | 181 | 0 / 2 / 10 / 46 | 4.7 | 同 generation、Full、新鲜、在阈值内采样 |
| LATE | 18 | 85 / 174 / 395 / 499 | 222.5 | 采样晚于目标 >50ms，已正确标记 |
| STALE | 6 | 39 / 320 / 789 / 789 | 363.8 | Blind 或 book 陈旧，无价格、无 book_age |
| GENERATION_MISMATCH | 11 | 0 / 6 / 225 / 225 | 26.7 | 与 T0 generation 不同，已正确标记 |

**PENDING 链（8 个成交后点，不计入上表）：** CAPTURED 6、STALE 1、GENERATION_MISMATCH 1。

**全量已结算成交后点延迟：** n=216，p50=3ms，p90=111ms，p99=499ms，max=789ms，平均 33.9ms。`[已实测]`

未出现 `BOOK_UNAVAILABLE` / `MARKET_CLOSED` / `SHUTDOWN_BEFORE_SAMPLE`。

### C.3 分级结果

| 等级 | 总数 | 250ms | 1000ms | 判定标准（工单第七节） |
|---|---:|---:|---:|---|
| A 通过 | 43 | 22 | 21 | T0 可追溯、身份一致、盘口有效、同源同时钟、无关键字段缺失 |
| B 有缺失但可解释 | 10 | 5 | 5 | T0 可信，后续点因明确原因降级/缺失 |
| C 异常 | 1 | 0 | 1 | 时间错误 / 身份错配 / generation 处理错误 / 盘口不可能值 / 计算错误 / 关联冲突 |
| D 无法证明 | 0 | 0 | 0 | 数据不足以证明 T0 采样、身份、质量或成交价可信 |
| PENDING（不参与 A–D） | 2 | 1 | 1 | sidecar 已写，账本行/evidence 尚未写入 |

### C.4 胜负与金额（`[已实测]`）

- track 胜负：胜 52 / 负 2（唯一负单 `btc-updown-5m-1797293100`，两条 track 同负）。
- 本 run `fee_rate=0.05`（crypto V2）；stake=1.00 USDC；share 精度 6dp，HalfEven 舍入。
- 27 条记录侧别：Down 30 / Up 26（含 PENDING 2 条 Down）。

---

## D. T0 成交可信度重点检查

### D.1 T0 与 Evidence 的对照（`[已实测]`）

对每条已结算 track，脚本将 T0 观察与 `tracks.<delay>.evidence` 逐项核对：

| 对照字段 | 结果 |
|---|---|
| `t0_sample_ms` = evidence `time.actual_sample_ms` | 54/54 一致，0 处 `T0_SAMPLE_MISMATCH` |
| T0 `best_ask` = evidence `walk.observed_best_ask` | 54/54 一致，0 处 `T0_ASK_MISMATCH` |
| T0 `book_generation` = evidence `book.book_generation` | 54/54 一致，0 处 `T0_GEN_MISMATCH` |
| `token_id` 是 evidence `snapshot_fingerprint` 前缀 | 54/54 一致，0 处 `TOKEN_FINGERPRINT_MISMATCH` |
| `side` / `slug` / `run_id` 身份 | 54/54 一致 |
| evidence 等级 / `fill_provable` / 复算标志 / degradations / time.anomaly | 全部 E2、true、全 true、空、null |

T0 观察由成交同一 `now_ms` 与同一 tracker 快照构建（`shadow_fill_observation.rs` T0 构造路径，`observation_offset_ms=0`、`target_ms=t0_sample_ms`），不是 signal time / evaluation time / due time 的替代。`[已实测]`（源码路径见 `REPRODUCE.md`）

### D.2 T0 盘口完整性（`[已实测]`）

- 56 条 T0（含 PENDING 2）`book_quality` 全部 `Full`；`book_age_ms` 0–448ms；bid、ask 双侧均存在。
- 成交要求双侧 Full 新鲜；本批 T0 无 Blind / Degraded。

### D.3 未验证项（`[未验证]`）

- **T0 bid 侧无 evidence 对照**：evidence walk 只保留 ask 侧档位与 `observed_best_ask`，未记录 best bid。因此 T0 bid 价格/数量无法用 evidence 独立复算，只能确认观察记录自身存在且双侧非空。
- **walk 深度档位容量**：evidence `levels` 为 1 档、`per_level_consumption=NOT_MODELED`、`real_filled_shares=NOT_AVAILABLE`；本审计只核对 1U walk 首档 ask 与 entry_price，不声称已复算真实链上成交份额。
- 后续 Bid/Ask 连续性只能佐证盘口持续性，**不能倒推证明 T0 一定可成交**。

---

## E. 后续盘口连续性、同源与质量检查

### E.1 基础行情有效性（`[已实测]`）

- 无负尺寸、无非数值价格、无身份错配；除下述 1 条交叉盘口外，双侧存在的记录均 bid ≤ ask。
- Spread 复算：`spread = ask − bid`（Decimal，6dp）；记录值与复算值偏差 ≤ 1e-6 的 54/54 一致，0 处 `SPREAD_MISMATCH`。
- 缺失字段保持缺失：STALE 点 bid/ask/size/spread/book_age 均为空，**未默认为 0**，未插值、未用邻近点替代。

### E.2 盘口质量与阈值（`[已实测]`，阈值取自源码，未自造）

| 规则 | 源码口径 | 位置 |
|---|---|---|
| 观察偏移 | T0 + `[250, 1000, 3000, 10000]` ms | `shadow_fill_observation.rs:26` `OBSERVATION_OFFSETS_MS` |
| LATE 阈值 | `actual_offset − target_offset > 50ms` | `shadow_fill_observation.rs:31,270` `LATE_THRESHOLD_MS` |
| Stale 上限 | `book_age_ms > max_book_stale_ms`（默认 5000ms） | `shadow_fill_observation.rs:269`；默认 `shadow.rs:2464` |
| 状态优先级 | Blind/Stale → generation mismatch → late → captured | `shadow_fill_observation.rs:272–280` |
| Generation 判定 | T0 generation 与当前 generation 任一缺失则不判 mismatch；两者都在且不等则 mismatch | `shadow_fill_observation.rs:264–267` |

- 18 条 LATE 全部 >50ms 且被正确标记；无 `delay>50ms 却标 CAPTURED`，也无 `delay≤50ms 却标 LATE`。
- 11 条 generation 变更全部标为 `GENERATION_MISMATCH`；无 `gen 不同却未标记`（`GEN_NOT_FLAGGED` = 0）。

### E.3 Generation 连续性（`[已实测]`）

- 11 个 mismatch 点：10 个在 @10000ms，1 个在 @3000ms；generation 普遍为 T0+1 的轮替（如 T0 gen 41 → 观察 gen 42；166→167；170→171；189→190；214→215）。
- 轮替后的盘口不被解释为同一行情的连续序列；其 `GENERATION_MISMATCH` 状态与缺失原因已落盘。
- 4 条 mismatch 下的单边盘口（仅 bid 0.99、ask 空，@10s）：`1797305700` 两条 track、`1797310500` 两条 track。这类记录价格侧不完整，归入 B 类可解释降级，不作为有效双侧盘口估值。

### E.4 时间准确性（`[已实测]`）

- 每个成交后点 `target_ms = t0_sample_ms + observation_offset_ms`，54/54 一致，0 处 `TARGET_MISMATCH`。
- 延迟分布见 C.2；p99=499ms，最大 789ms（STALE 点）。阈值依据：LATE 50ms 来自源码；stale/fresh 以 5000ms 上限为准，STALE 点本身已因 Blind/陈旧被降级，不再按延迟单独判过/不过。

### E.5 缺失记录（`[已实测]`）

- 已结算 54 条 track 五时点无缺失（`partial=0`）。
- 6 个 STALE 点与 4 个单边点属于"有记录、但价格侧不可用"，不是缺行；缺失原因写入 `missing_reason`。
- 未发现 `BOOK_UNAVAILABLE` / 关窗 / 停机未采样类缺失。

---

## F. 数值与账本不变性复算

### F.1 复算公式（源码口径，Decimal / HalfEven，`[已实测]`）

- `gross_shares = Round6(stake / entry_price)`（`shadow.rs:2803–2805`）
- `fee_shares = gross · rate · (1 − p)`；`net_shares = Round6(gross − fee_shares)`（`shadow.rs:2824–2831`）
- `raw_notional = Round6(gross · p)`；`notional = min(raw_notional, stake)`（`shadow.rs:2813–2821`）
- `fee_usdc = gross · rate · p · (1 − p)`（`fees.rs:159–165` `taker_fee`）
- `PnL`：胜 `net_shares − notional`；负 `0 − notional`。

### F.2 复算结果（`[已实测]`）

- 54/54 track 的 entry_price、gross_shares、net_shares、notional、fee_usdc、net_pnl_usdc 复算一致（容差：份额 2e-6、费用 1e-7），0 处 `MONEY_MISMATCH` / `PNL_MISMATCH`。
- observation sidecar 仅用于记录与展示：成交 walk、evidence、金额、PnL 均来自成交时刻的 tracker 快照与账本路径；sidecar 不回读进成交、结算、手续费或 PnL 计算。`[已实测]`（注册发生在成交判定之后，`shadow.rs:5519` 起；sidecar 独立文件 `shadow_fill_observations.jsonl`，`shadow.rs:60`）

### F.3 不变性限制（`[未验证]`）

- 本轮没有部署前账本逐字节快照可供逐字段 diff；F.2 为**逻辑与数值一致性**复算结果，不声称已证明历史账本绝对未被改写。
- 账本字段保持原有语义分离：Status、Entry Price、Stake、Net Shares、Fee、Net PnL；观察侧的 Bid/Ask、ΔBid/ΔAsk、Markout 只作盘口估值观察。
- **Markout 为盘口指示值，不是真实平仓收益**；本报告未使用任何观察侧价格计算退出 PnL。

---

## G. 逐 track 分级结果

完整明细见 `TRACK_AUDIT.csv`（56 行：54 已结算 + 2 PENDING）。

### G.1 C 类（1 条）

| trade_id | track | entry | T0 bid/ask/gen | 异常点 | 明细 |
|---|---|---:|---|---|---|
| `btc-updown-5m-1797302400` | 1000ms | 0.83 | 0.82 / 0.83 / gen 128 | +3000ms | bid 0.89 > ask 0.86，spread −0.03；Full、age 1ms、gen 128 同源；+10s LATE 99ms |

- 交叉发生在 +3000ms 快照；记录 spread 与 `ask−bid` 复算一致，属盘口本身交叉，非 spread 算术错误。同 record 的 250ms track 为 A（五时点双侧正常）。
- 来源判定（上游 L1 交叉 vs 本地快照拼接）`[未验证]`，需主控结合上游行情另行裁决。

### G.2 B 类（10 条，明细见 `ANOMALIES.md`）

| slug | 250ms | 1000ms | 主要降级点 |
|---|---|---|---|
| `1797293100` | B | B | STALE@3000；GENMISMATCH@10000 |
| `1797305700` | B | B | STALE@3000；GENMISMATCH@10000（单边） |
| `1797306000` | B | B | STALE@1000 / @3000；GENMISMATCH@3000、@10000 |
| `1797307800` | B | B | GENMISMATCH@10000 |
| `1797310500` | B | B | GENMISMATCH@10000（单边） |

### G.3 PENDING（2 track / 1 链，不参与 A–D）

| slug | track | T0 | 后续状态 | 原因 |
|---|---|---|---|---|
| `1797318900` | 250ms | 存在（Full，Down） | CAPTURED×3，STALE@10000 | 账本成交记录/evidence 尚未写入 |
| `1797318900` | 1000ms | 存在（Full，Down） | CAPTURED×3，GENMISMATCH@10000（单边 bid 0.99） | 同上 |

该链窗口 07:15:00Z，观察采样至 07:19:45Z；待其账本行落盘后须补做 T0 evidence 对照与金额复算。

---

## H. 异常与无法证明项清单

`[已实测]` 完整清单见 `ANOMALIES.md`（24 条异常/提示：C 1、B 21、P 2）。汇总：

| 代码 | 级别 | 数量 | 说明 |
|---|---|---:|---|
| `CROSSED_BOOK` | C | 1 | `1797302400` 1000ms @3000 交叉盘口 |
| `GENMISMATCH@10000` | B | 10 | @10s generation 轮替，已标记 |
| `GENMISMATCH@3000` | B | 1 | @3s generation 轮替，已标记 |
| `ONESIDED@10000` | B | 4 | mismatch 下仅 bid、ask 空，@10s |
| `STALE@1000` | B | 1 | Blind/陈旧，无价格 |
| `STALE@3000` | B | 5 | Blind/陈旧，无价格 |
| `PENDING_LEDGER` | P | 2 | 账本行未写入，T0 暂不可对照 |

**D 类（无法证明）：0 条。**
未发现：身份错配、T0/sample 时刻错配、未标记的 generation 变更、未标记的 LATE、spread 算术错误、负尺寸、非数值价格、金额/PnL 不一致。

---

## I. 限制、未验证项与红线遵守

### I.1 本轮未验证 / 需后续跟进

1. PENDING 链 `1797318900` 结算后的 T0 evidence 对照与金额复算。
2. C 类交叉盘口 `1797302400` +3000ms 的上游来源（上游 L1 交叉 / 快照拼接）。
3. T0 bid 侧缺 evidence 对照（D.3）；真实链上成交份额 `real_filled_shares` 仍为 NOT_AVAILABLE。
4. 账本未做部署前逐字节 diff（F.3）。
5. 本报告基于 280 行快照；生产仍在追加，更新样本须重拉复算。

### I.2 红线遵守确认（`[已实测]`）

- 未启用 `dp-live`；未解除 Kill Switch（仍 `engaged=true`）；未加载交易凭据；未提交/取消任何真实订单。
- 未重启或替换生产 Shadow 二进制；未修改策略、信号、cap、成交价、手续费、PnL、结算或 Gate。
- 未新增 WebSocket、常驻服务、数据库或后台轮询；未清理历史数据；未回填旧成交、未伪造观察点。
- 未 `add/commit/push` 主项目；未覆盖既有未提交改动（工作树中既有的 `M AGENTS.md`、`exec_cmd.rs`、`main.rs`、`admission.rs` 等保持原样）。
- 未对代码缺陷做修复；发现的问题仅按复现步骤、影响范围与证据记录在本报告，交主控决策。

### I.3 交付物清单

| 文件 | 内容 |
|---|---|
| `REPORT.md` | 本报告 |
| `SUMMARY.json` | 机器可读汇总 |
| `TRACK_AUDIT.csv` | 56 行逐 track 审计 |
| `ANOMALIES.md` | 异常/降级/PENDING 明细 |
| `audit_raw.json` | 脚本原始输出（track 行 + 异常 + 汇总） |
| `REPRODUCE.md` | 复算方法、代码版本、阈值、公式与命令 |
| `SHA256SUMS` | 输入与审计产物哈希 |
| `inputs/` | 只读拉取的生产快照副本 |
| `scripts/` | `audit.ps1`、`generate-deliverables.ps1` |
