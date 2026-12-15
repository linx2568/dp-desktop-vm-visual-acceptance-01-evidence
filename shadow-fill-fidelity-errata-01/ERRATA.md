# DP-SHADOW-FILL-FIDELITY-ERRATA-01 — 主控验收补充核对

| 项 | 值 |
|---|---|
| 工单 | DP-SHADOW-FILL-FIDELITY-ERRATA-01（只读审计 + 独立证据仓文档补充） |
| 基于的验收 | DP-SHADOW-FILL-FIDELITY-ACCEPT-01（原始快照未改写） |
| 原始证据提交 | `0bb3ee31187a5c608baecc1693d88345b06c17b2`（数据/脚本快照）；MANIFEST 提交 `0967303fc00f69126514c393391dfa182de7f01e` |
| Run ID | `20261214-225644-48cd59c652e4` |
| 部署二进制 SHA256 | `91ac0ee31a84e82354ab1a10293742977c8f8ffe33a0f7ad87f6114465782dcc` |
| 补充核对时间（UTC） | 2026-12-15 08:10:33Z |
| 性质 | 只读：未停/未重启/未改生产服务，未改生产文件，未回填观察点，未加载凭据，未下单；未修改主项目源码、历史账本或原始审计快照 |

> 本补充只处理 ACCEPT-01 遗留的三项核对。**原始 A/B/C/D 分级与 ACCEPT-01 全部产物保持不变**，本目录为新增补充材料，不覆盖原始快照。`[已实测]` 表示由冻结快照复算；`[未验证]` 表示现有数据不足以证明。

---

## A. A 类延迟细分（LATE breakdown）

### A.1 口径（`[已实测]`，阈值取自源码，未自造）

- LATE 定义：成交后观察点 `actual_sample_ms − target_ms > 50ms`（`LATE_THRESHOLD_MS`，`shadow_fill_observation.rs`）。
- **A-Punctual**：原分级 A，且四个成交后点中 LATE 点数为 0。
- **A-With-Late**：原分级 A，但携带一个或多个 LATE 点。
- **重要澄清：A 不等于"所有观察点都准时命中目标时点"。** A 类只表示 T0 可追溯、身份一致、盘口有效、同源同时钟、无关键字段缺失；A 内仍可有迟到（LATE）点，只是该迟到未把 track 降级到 B/C。

### A.2 汇总（`[已实测]`）

| 细分 | 总数 | 250ms | 1000ms |
|---|---:|---:|---:|
| A 合计（保持原分级） | 43 | 22 | 21 |
| A-Punctual（无 LATE 点） | 30 | 16 | 14 |
| A-With-Late（≥1 LATE 点） | 13 | 6 | 7 |

- A 类内 LATE 点数合计 14（250ms 6 点、1000ms 8 点）；其中 1 条 1000ms track 带 2 个 LATE 点，其余 12 条各带 1 点。
- 全量 LATE 点 18 个的分级分布（与冻结审计一致）：A 14、B 3、C 1。B/C 类的 LATE 点不在本表 A 细分内。
- 逐 track 明细（slug / track / LATE 点数 / 四点状态 / 各点延迟 / 最大延迟）见 `ERRATA_SUPPLEMENT.json` → `section_a.a_with_late_rows`，机器可读计数见 `section_a.by_track`。

### A.3 A-With-Late 清单（13 条，`[已实测]`）

| slug | track | LATE 点数 | 四点状态（250ms / 1s / 3s / 10s） | 最大延迟 (ms) |
|---|---|---:|---|---:|
| `btc-updown-5m-1797293400` | 250ms | 1 | CAPTURED / CAPTURED / CAPTURED / LATE | 311 |
| `btc-updown-5m-1797295200` | 1000ms | 2 | CAPTURED / LATE / LATE / CAPTURED | 132 |
| `btc-updown-5m-1797295500` | 1000ms | 1 | CAPTURED / CAPTURED / LATE / CAPTURED | 289 |
| `btc-updown-5m-1797299100` | 1000ms | 1 | CAPTURED / CAPTURED / LATE / CAPTURED | 167 |
| `btc-updown-5m-1797297000` | 250ms | 1 | CAPTURED / CAPTURED / LATE / CAPTURED | 155 |
| `btc-updown-5m-1797294900` | 1000ms | 1 | CAPTURED / CAPTURED / LATE / CAPTURED | 176 |
| `btc-updown-5m-1797309300` | 1000ms | 1 | CAPTURED / LATE / CAPTURED / CAPTURED | 163 |
| `btc-updown-5m-1797314100` | 250ms | 1 | CAPTURED / LATE / CAPTURED / CAPTURED | 152 |
| `btc-updown-5m-1797295500` | 250ms | 1 | LATE / CAPTURED / CAPTURED / CAPTURED | 254 |
| `btc-updown-5m-1797295200` | 250ms | 1 | LATE / CAPTURED / CAPTURED / CAPTURED | 499 |
| `btc-updown-5m-1797298800` | 1000ms | 1 | CAPTURED / CAPTURED / LATE / CAPTURED | 395 |
| `btc-updown-5m-1797302400` | 250ms | 1 | CAPTURED / CAPTURED / CAPTURED / LATE | 174 |
| `btc-updown-5m-1797314100` | 1000ms | 1 | LATE / CAPTURED / CAPTURED / CAPTURED | 151 |

> 注：`1797302400` 250ms 为 A；同 record 的 1000ms 为原 C 类（交叉盘口），未在本表改写。

---

## B. 成交价格（Entry Price）与 T0 盘口 / Evidence walk 复算

### B.1 源码实际成交价逻辑（`[已实测]`，源码路径见 `REPRODUCE.md` 与下文引用）

模拟器沿 ask 档位从低到高累计 `size · price`，直到累计名义本金 ≥ 押注额（`stake_usdc`）：

1. **crossing（穿越档）**：累计越过押注额的那一档；`worst_price` = 穿越档价格（最深成交档）。
2. **FOK 限价**：整笔押注按该穿越档限价成交（不是按市场价任意深度成交）。`entry_price` = 穿越档价格按 tick 精度 HalfEven 舍入后的限价（`shadow.rs:2788–2836`；`strategy_late.rs:714–781`）。
3. **份额**：`gross_shares = Round6(stake / entry_price)`，6dp、HalfEven（`shadow.rs:2803–2805`；`strategy_late.rs:159–177`）。
4. **档位关系**：当只消耗 1 档时，`worst_price == observed_best_ask == levels[0].price`；若消耗多档，entry 等于穿越档（worst），**可能高于** top-of-book ask。entry 不要求等于任一成交后观察点的 ask。
5. Evidence 侧独立重推：`derive_entry_from_levels` 从记录档位重推穿越档价格，与模拟器实际 entry 做 Decimal 数值比较，写入 `recomputation.entry_price`（`shadow_evidence.rs:975–985, 1169–1187`）。

### B.2 复算结果（54 条已结算 Filled track，`[已实测]`，Decimal 比较，份额容差 2e-6）

| 核对关系 | 通过数 / 总数 |
|---|---:|
| `entry_price == walk.worst_price`（穿越档） | 54 / 54 |
| `entry_price == walk.observed_best_ask`（top ask） | 54 / 54 |
| `entry_price == walk.levels[0].price`（首档） | 54 / 54 |
| `entry_price == T0 观察 best_ask` | 54 / 54 |
| `entry_price == T0 观察 one_usd_ask_walk_vwap` | 54 / 54 |
| `gross_shares = Round6(stake / entry_price)` 复算一致 | 54 / 54 |
| `recomputation.entry_price == true`（walk 可重推 entry） | 54 / 54 |
| `fill_provable == true` | 54 / 54 |
| **不匹配 track** | **0** |

- 本批 54 条 `levels_examined` 全部为 1（单档 walk），因此 entry 与 top ask / 首档 / 穿越档 / T0 观察 ask / 1U walk vwap 全部相等；这是**本批样本条件**，不是多档 walk 下的通用等式。多档 walk 时 entry 以 worst（穿越档）为准，可能高于 best ask。
- 逐 track 对照（entry、walk best ask、worst、首档、T0 ask、T0 vwap、复算份额、各布尔标志、关系说明）见 `ENTRY_PRICE_AUDIT.csv`；汇总见 `ERRATA_SUPPLEMENT.json` → `section_b`。
- 未发现 entry 与 evidence walk、T0 盘口的价格冲突；金额复算沿用 ACCEPT-01 结论（54/54 一致）。

### B.3 限制（`[未验证]`，沿用原审计结论）

- Evidence walk 只记录 ask 侧档位；T0 bid 无独立 evidence 对照。
- `real_filled_shares` 仍为 `NOT_AVAILABLE`；`per_level_consumption=NOT_MODELED`，本核对只复算 1U 首档/穿越档价格与模拟器份额，**不声称复算了真实链上成交份额**。
- 后续 Bid/Ask 连续性只能佐证盘口持续性，不能倒推证明 T0 一定可成交。

---

## C. 证据等级语义澄清（避免把 Shadow 模拟成交误读为真实订单）

### C.1 两个互相独立的轴

证据记录分属两个不同维度，**不能互相替代**：

| 轴 | 标签（本补充采用） | 含义 | 不表示什么 |
|---|---|---|---|
| **数据来源轴**：记录在哪里产生 | `LIVE_PRODUCTION_SHADOW` | 记录由运行在生产 VPS 上的 **Shadow（纸面）进程**发出，订阅的是真实 venue WebSocket 行情；run_id、服务状态、盘口帧都是生产环境真实采集的。 | 不代表有真实订单被提交或成交；Shadow 路径不连接下单/签名/SDK 提交路径。 |
| **执行证据轴**：成交可被复现的强度 | `E2_SIMULATED`（记录内 `evidence_level="E2"`，label `Snapshot-Reproducible`） | 模拟器在**已落盘快照**上的 walk 可以离线重推：穿越档价格、份额可由记录档位复算。 | **不证明该成交在真实市场一定可成交**；不是 venue 确认成交。 |

### C.2 EvidenceLevel 枚举与标签（源码 `shadow_evidence.rs:60–99`）

| 级别 | label | 状态 |
|---|---|---|
| E0 | Unverified | 无可执行证据 |
| E1 | Incomplete Evidence | 有证据但不足以重建 walk |
| E2 | Snapshot-Reproducible | 快照 walk 可离线复推；**源码注明：这不证明成交在真实市场可达** |
| E3 | Externally Corroborated | 需 tracker 外部佐证；阶段 1 **未实现** |
| E4 | Venue-Confirmed | 由 venue 确认；**未实现** |

本批 54 条已结算 track 的执行证据均为 **E2**；`degradations=[]`、`time.anomaly=null`、`fill_provable=true`。

### C.3 Manifest 中 `LIVE_VENUE` 的确切含义

- `LIVE_VENUE` 是**清单（Manifest）级别的来源标签**，表示该产物/记录是从**线上生产部署只读读取**（真实 run、真实 venue 行情、真实服务状态）。它描述的是**产物出处**。
- 它**不等于** `LIVE_VENUE_VERIFIED`，也**不等于** E4 `Venue-Confirmed`：
  - 没有任何链上成交回报或订单确认被采集；`real_filled_shares=NOT_AVAILABLE`。
  - `fill_provable` 只是分类标志，按源码注释**永不参与**信号、成交、entry 价格或 PnL 判定（`shadow_evidence.rs:1190–1196`）。
  - 本批 `dp-live` 未运行、Kill Switch 保持 `engaged=true`、未加载交易凭据、未提交/取消任何订单。
- 标签对照：账本/观察记录 = 来源 `LIVE_PRODUCTION_SHADOW` + 执行证据 `E2_SIMULATED(E2)`；Manifest 内文件标 `LIVE_VENUE` 仅指产物来自线上生产；脚本/测试为 `UNIT`；哈希文件为 `CHECKSUM`。

### C.4 口径保留

- 本补充不改写 ACCEPT-01 报告、CSV、JSON 中的等级用词；以上为对其语义的澄清与归档说明。
- Markout/观察侧盘口仅为指示值，不是真实退出 PnL；观察 sidecar 不进入成交、结算、手续费或 PnL 路径。

---

## D. 未决项（沿用原审计，本轮不闭环）

1. PENDING 链 `btc-updown-5m-1797318900`（2 track）：账本行/evidence 未落盘，待结算记录实际写入后补做 T0 evidence 对照与金额复算。
2. C 类交叉盘口 `1797302400` 1000ms @+3000ms（bid 0.89 > ask 0.86）：来源保持**未验证**，不推测上游 L1 交叉还是本地快照拼接，交主控结合上游行情裁决。
3. T0 bid 侧无 evidence 对照；`real_filled_shares` NOT_AVAILABLE。
4. 无部署前账本逐字节快照，账本不变性仅为逻辑/数值一致性结论。
5. 生产仍在追加观察；更新样本须重新拉取、双端哈希核对后复跑脚本。

## E. 红线遵守确认（`[已实测]`）

- 未启用 `dp-live`；未解除 Kill Switch；未加载交易凭据；未提交/取消真实订单。
- 未重启或替换生产 Shadow 二进制；未修改策略、信号、cap、成交价、手续费、PnL、结算或 Gate。
- 未新增 WebSocket、常驻服务、数据库或后台轮询；未清理历史数据；未回填旧成交、未伪造观察点。
- 未向主项目 `add/commit/push`；原始 ACCEPT-01 快照与既有未提交改动保持原样。本补充材料仅提交到独立证据仓。

## F. 交付物

| 文件 | 内容 |
|---|---|
| `ERRATA.md` | 本补充报告（A 细分 / B 价格复算 / C 语义澄清 / 未决项 / 红线） |
| `ERRATA_SUPPLEMENT.json` | 机器可读补充统计：A-Punctual/A-With-Late 细分、B 价格复算汇总与逐 track 行 |
| `ENTRY_PRICE_AUDIT.csv` | 54 条 track 成交价 vs walk / T0 盘口逐行对照 |
| `SHA256SUMS` | 补充材料与引用原始输入的哈希 |
| `MANIFEST.json` | 补充清单：来源、等级语义、文件哈希、指向原始快照的提交锚点 |
| `scripts/errata-audit.ps1` | 本次补充复算脚本（只读，基于冻结快照） |
