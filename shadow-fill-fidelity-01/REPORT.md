# DP-SHADOW-FILL-FIDELITY-01 — 成交后盘口连续性与可信度验证（UI Finalization 阶段证据）

> 主控裁决：Core 成交后盘口观察主体已通过阶段验收。本轮（UI Finalization）只完成 T0 基准补齐、观察表 / Δ / 状态解释 / 折线图的 Desktop 展示收尾与离线真实 Release 窗口验收，**不重做 Core 观察引擎**。原始模拟成交价、份额、手续费、PnL、Settlement、Shadow Gate、Live 逻辑、Kill Switch 均未改动。本阶段不部署生产 Shadow，不启用 Live，不加载凭据，不下单。

- 仓库：`D:\dev\projects\deep-prediction`
- HEAD：`af7eaa08c3b99247fe9927ec971bd3ed86daee04`
- 证据仓库：不可变证据产物（日志 / 截图 / fixture / 样本）固定在提交 `616f4ee33333f539f4b8a4e7a22899e978902485`；Raw 基址 `https://raw.githubusercontent.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/616f4ee33333f539f4b8a4e7a22899e978902485/shadow-fill-fidelity-01/`。文档/清单后续修正提交见 git 历史，最新版本以 `origin/main` HEAD 为准；各文件下载 SHA256 与本地核对一致，HTTP 200。
- 分支：`main`，tracking `origin/main`；`git rev-list --left-right --count origin/main...main` = `0  34`（behind 0 / ahead 34）。
- 工作区：既有大量未提交脏改动（57 modified / 179 untracked，本会话之前已存在）。本轮改动只落在下表 6 个源码文件；未 `add/commit/push` 主仓库。

---

## A. 边界遵守对照

| 工单禁令 | 本轮执行 | 证据等级 |
| --- | --- | --- |
| 不访问生产 VPS | 未发起任何 SSH/生产连接 | [已实测] |
| 不重启生产 Shadow / 不改生产配置 / 不部署新二进制 | 未触碰服务端 | [已实测] |
| 不启用 Live / 不加载交易凭据 / 不下单 / 不改 Kill Switch | 未进入 execution 路径 | [已实测] |
| 不改策略、信号、cap、模拟成交价、手续费、PnL、Settlement、Shadow Gate | 成交/金额代码路径未改（见 F） | [已实测] 代码层；前后行为对拍见 F |
| 不覆盖用户未提交改动 | 仅在指定文件上追加/最小修改 | [已实测] |
| 主仓库不提交 | 未执行 git add/commit/push | [已实测] |
| 不新增第二条 WS / 常驻服务 / 密集轮询 / 数据库 / MQ | 观察采样复用既有引擎 tick 与已持有 Tracker，无新连接、无后台任务 | [已实测] |
| 不增加保守成交价 P95 / 不做策略优化 / 不扩大研究范围 | 未引入 | [已实测] |
| 不重做 60 例历史对拍 | 按裁决未重跑；既有锁定证据见 F | [已实测] |

## B. 字段映射审查（工单 5.1，沿用阶段结论）

Cohort 行 `track_cell` 原展示 `filled · {net_pnl} U`。追踪绑定关系（源码证据，非按数值猜测）：

- 该数值绑定 `ShadowTrack.net_pnl_usdc`，**单位 U（净 PnL）**，**不是**买入价格，**不是**份额。
- 成交价：`entry_price`（USDC/share）；净份额：`net_shares`；手续费：`fee_usdc`；名义：`notional`；胜负：`won`。
- 成交记录结构 `ShadowTradeRecord`（core `shadow.rs`）顶层为 `tracks: BTreeMap<String, TrackTradeRecord>`；每股/费用/PnL 在 `TrackTradeRecord`（`net_shares` / `fee_usdc` / `net_pnl_usdc: Option<String>`）。

**UI 字段分离**（`desktop/src/views_shadow.rs` `track_detail`）：状态、成交价 (USDC/share)、滑点、净份额 (shares)、名义 (U)、手续费 (U)、净 PnL (U)、模拟胜负、原因各自独立成行；行内摘要由 `filled · {PnL} U` 改为 `filled · 成交价 {entry} · PnL {pnl}`。本轮截图（E.3）中上述字段分列显示，未再出现一个含义不明的 `Filled · 数值 U`。

## C. 观察数据结构与落盘（阶段结论 + 本轮 T0 基准）

### C.1 设计要点

- 每条成功 **Filled** 的每条模拟轨道（250ms / 1000ms 各自独立 T0、独立计时）安排 4 个成交后观察点：`+250ms / +1000ms / +3000ms / +10000ms`。**NoMatch 不生成观察序列。**
- **本轮补齐 T0 基准行**：成交当 tick 在同一 T0 快照上落一条 `offset=0`、状态 `T0` 的基准记录，携带 T0 时刻 best bid / best ask / 价差 / 账龄 / 质量 / 代次；4 条 pending 记录镜像 T0 bid/ask 供后续 Δ 计算。T0 使用真正生成该笔模拟成交的 actual sample time，未误用 signal time / eval time / due time。
- 观察复用既有引擎 `advance_time` tick 与 Tracker 已持有 Book；无第二条行情连接、无后台常驻、无密集轮询。
- 每个点同时保留 **计划目标时间** 与 **实际采样时间**：`target_ms` / `observation_offset_ms` / `actual_sample_ms` / `actual_offset_ms`。迟到不涂改目标时刻，单独标记 `LATE`。
- 代次（Generation）与 T0 成交代次比对；不一致记 `GENERATION_MISMATCH`，不得冒充同代次连续观察。
- 窗口关闭 → `MARKET_CLOSED`；无 Tracker 持有目标 token → `BOOK_UNAVAILABLE`；盘口过期/盲 → `STALE`；进程未到点即停 → `SHUTDOWN_BEFORE_SAMPLE`。每个预定点都有明确结果，不静默丢弃。
- 价格/金额走 `money::Decimal`；价差、Δ 与 1U walk VWAP 用 Decimal 运算；f64 仅用于折线图像素投影显示，不进入价格计算。
- 1U 小额可买性参考：仅当 Book 为 `Full` 且深度覆盖 1U 时记录 ask-walk VWAP；深度不足记 `insufficient_depth`。该值只是观察时刻盘口参考，**不是**原始模拟成交，**不是**真实订单回报。

### C.2 落盘文件

- sidecar：`<run_dir>/shadow_fill_observations.jsonl`（append-only，run 独立目录）。
- 写盘路径带与 trades 相同的 run 身份守卫：`guard_observation_line` 盖章 `run_id`；worker 追加前比对嵌入 `run_id`，不一致拒绝写入，不串到别的 run。
- 引擎本地 `PendingObservation` 不落盘；进程崩溃时尚未完成的点允许缺失，由 run 状态与已有记录识别，不引入恢复队列。

### C.3 记录字段（Core `FillObservation`）

`schema_version, run_id, decision_id, slug, market_id, window_start_ms, track_id, delay_track_ms, token_id, side, t0_sample_ms, observation_offset_ms, target_ms, actual_sample_ms, actual_offset_ms, book_timestamp_ms, book_received_ms, book_age_ms, best_bid, best_bid_size, best_ask, best_ask_size, spread, book_quality, book_generation, generation_status, observation_status, missing_reason, one_usd_ask_walk_vwap, one_usd_depth_sufficient, one_usd_walk_levels`。

结构示例：`fixtures/sample-observation.jsonl`；本轮 GUI 离线 fixture（MOCK/UI_TEST，非生产记录）：`fixtures/gui-fixture/local-shadow/runs/dp-fidelity-mock/`。

## D. Core 实现与测试证据

### D.1 改动文件

| 文件 | 大小 B | SHA256 | 说明 |
| --- | --- | --- | --- |
| `crates/core/src/shadow_fill_observation.rs` | 22964 | `e6886527fbddb02bfba3b792c6ed302c4d078d35fac97ec68868505b3655b9b7` | 状态枚举补 `T0` 变体；`PendingObservation.t0_bid/t0_ask`；`build_t0` 基准记录；1U ask walk；内联单测 |
| `crates/core/src/lib.rs` | 2227 | `fa23d163cc13d72b22b8d40f9861bac90a629965d060676dd142fd0eb6eb7379` | 注册 `pub mod shadow_fill_observation;`（未改） |
| `crates/core/src/shadow.rs` | 642392 | `2869f2dfa58c127e78b8c03f8ccdf90fbed732c2134792a341af30016fa78ee1` | `immediate_obs` 字段；成交当 tick 注册 T0 基准并镜像 bid/ask；观察注册 / 推进 / 停机落盘 / sidecar 守卫 |

### D.2 测试结果（`cargo test --lib`）

- **851 passed / 0 failed / 7 ignored**（37.18s；日志 `logs/core-test.log`）。
- 日志哈希：`f142f62877b63472cd11a054c9cf809d89e065248cfb550930928466730bd63c`（68547 B）。
- 本轮 T0 相关用例：
  - `t0_baseline_records_fill_instant_l1_and_zero_offset`：T0 行 offset=0、状态 T0、bid/ask 至少其一存在。
  - `observations_register_four_per_filled_track...`：每条成交轨落 5 条（T0 + 4 后填点），偏移升序 `[0,250,1000,3000,10000]`；1000ms no_match 不注册。
  - `observations_left_pending_at_shutdown...`：停机前未到期后填点记 `SHUTDOWN_BEFORE_SAMPLE`；T0 已在成交当 tick 落盘，不在 pending 内。

## E. Desktop 实现与测试证据

### E.1 改动文件

| 文件 | 大小 B | SHA256 | 说明 |
| --- | --- | --- | --- |
| `desktop/src/shadow_ledger.rs` | 80705 | `b2e9593df4a19b3a8838615426b5f7a7c11f871e007c7f42c334b621555a0238` | `ShadowObservation` 反序列化、按 `(slug, track_id)` 分组、`attach_observations`（run_id 过滤）；`sorted_observations`（T0 在前）、`observation_price`（Decimal 解析）、`price_delta`（Decimal 精确相减）；内联单测 |
| `desktop/src/main.rs` | 89691 | `d550a36fceeaeb4647be122d21b22b19db794ff8839d4f2fcac016edddfe8158` | 读取 sidecar（缺失留空）并 `attach_observations`（未改） |
| `desktop/src/views_shadow.rs` | 50469 | `ff367e56d9276f2bc006b338e3f89f4d83313dc0f6fb4b70449157881edd0bb1` | 五时点观察表、ΔBid/ΔAsk、状态中文解释、Bid/Ask 折线图、免责文案；无观察显示“历史记录 / 无观察数据” |

### E.2 测试结果（`cargo test`，desktop crate）

- **175 passed / 0 failed / 1 ignored**（0.91s；日志 `logs/desktop-test.log`）。
- 日志哈希：`be7d96ef5eb95eb00cff2c6363af8d93afb14b1465a2db1814850268777da9da`（16851 B）。
- 本轮新增 2 例：`observation_price_and_delta_use_exact_decimal`（+0.020 / -0.030 / None 分支，Decimal 精确相减）；`observations_sort_t0_first`（`[250,0,1000]` → `[0,250,1000]`）。

### E.3 真实 Release 窗口离线验收 `[已实测]`

Release 二进制在本地真实启动，环境变量指向离线 MOCK fixture 镜像（`DEEP_PREDICTION_SHADOW_MIRROR` + `DEEP_PREDICTION_DESKTOP_OFFLINE=1`），不探测生产 VPS。fixture run `dp-fidelity-mock` 含 4 条记录：完整五时点、部分缺失、代次变化、无侧car 历史记录，覆盖工单要求的全部展示分支。

窗口：`deep-prediction · 只读监控`；DPI 144 / scale 1.5，PrintWindow 捕获，2182×1406，非 HTML/拼图。

| 截图 | 记录（slug 尾段） | 观察序列读数 | 证据等级 |
| --- | --- | --- | --- |
| `screenshots/obs-full-5points.png` | `1797277800`（DOWN，filled @0.55） | T0 0.54/0.55；+250ms 0.54/0.55；+1s 0.53/0.54；+3s 0.53/0.55；+10s 0.52/0.54，四点全“已捕获”；ΔBid/ΔAsk 相对 T0；Bid 绿 / Ask 红折线连续 | UIA_LIVE / SCREENSHOT（MOCK fixture） |
| `screenshots/obs-partial-missing.png` | `1797278100`（DOWN，filled @0.54） | T0 0.53/0.54；+250ms 已捕获；+1s 无盘口（`BOOK_UNAVAILABLE`，no tracker held target token）；+3s 代次变化（`GENERATION_MISMATCH`，generation differs from T0）；+10s 停机前未采样（`SHUTDOWN_BEFORE_SAMPLE`，engine stopped before planned sample）；缺失点断线不插值 | UIA_LIVE / SCREENSHOT（MOCK fixture） |
| `screenshots/obs-generation-mismatch.png` | `1797278400`（UP，filled @0.52） | T0 0.51/0.52；后四点全部“代次变化”，原因 `book generation differs from T0 generation`；价格仍列出但明确标记代次不连续 | UIA_LIVE / SCREENSHOT（MOCK fixture） |
| `screenshots/obs-legacy-no-observation.png` | `1797278700`（UP，两轨 no_match） | 两轨成交后盘口观察均显示“历史记录 / 无观察数据”，无折线、无编造快照 | UIA_LIVE / SCREENSHOT（MOCK fixture） |
| `screenshots/cohort-record9-no-observation.png` | 本地正式镜像脱敏副本（阶段验收留存） | 250ms filled @0.55，份额 1.777273，费 0.022500002250，净 PnL +0.777273 赢；1000ms no_match `needed 0.570 > cap 0.550`；两轨均“历史记录 / 无观察数据” | UIA_LIVE / SCREENSHOT（本地正式镜像） |

截图读数与原始成交字段分列一致：记录 1 成交价 0.55 / 净份额 1.777273 / 名义 1.0 / 手续费 0.0225 / 净 PnL +0.777273；记录 2 0.54 / 1.851852 / 1.0 / 0.0220 / +0.851852；记录 3 0.52 / 1.923077 / 1.0 / 0.0208 / +0.923077。字段语义分离，未把 PnL 当作价格。

### E.4 展示规则与免责标注

- 观察表列：时点 / Bid / Ask / ΔBid / ΔAsk / 价差 / 账龄 / 质量 / 状态。T0 行为 Δ 基准；任一侧缺失时 Δ 显示 `—`，不用 Ask 或 signal-time 价格顶替。
- 状态中文解释：`T0 成交基准`、`已捕获`、`迟到`、`盘口过期`、`代次变化`、`无盘口`、`窗口已关闭`、`停机前未采样`。
- 折线图：Bid 绿、Ask 红；缺失点中断线段，不跨点连线、不插值；x 轴固定 `[0,250,1000,3000,10000]`。
- 固定免责文案（界面实测）：“Bid/Ask 折线为成交后盘口估值观察，缺失点断开连线、不做插值；Δ 相对 T0 成交基准。盘口估值不代表实际平仓收益，也不能证明 T0 一定可以真实成交。”
- Markout 类数值仅作为盘口估值观察，界面不称作实际平仓收益。

## F. 成交 / 份额 / 手续费 / PnL 不变性

- **[已实测] 追加式变更**：本轮为新增观察模块、新增引擎字段、新增 sidecar 文件与展示层；未修改 `ShadowTradeRecord` 结构、其序列化字段、份额/费用/PnL/Settlement 计算路径。Core 851 例与 Desktop 175 例锁定既有成交/费用/PnL 行为。
- **60 例前后逐字节对拍**：按本轮裁决未重做；本环境也未保留改动前 60 例 baseline 账本/二进制。如需严格逐字节对拍，需主控批准后用既有 60 例 fixture 重跑影子回放，导出 `shadow_trades.jsonl` 与留存 baseline 做哈希/行级 diff。
- 离线 MOCK fixture 三条成交记录的成交价、份额、手续费、PnL 与账本写入值逐字段一致（E.3 读数），未因观察链路被改写。

## G. RC 构建指纹

### G.1 Desktop Release EXE（本地 Windows，已实测）

- 路径：`D:\dev\projects\deep-prediction\desktop\target\release\deep-prediction-desktop.exe`
- 大小：**28,410,880 B**
- SHA256：`09888f7f2373c9d9190d166a06508ed5d41b5f3ae73a61eaa68148bc57d7fe5f`
- 构建 profile：release（优化）；构建命令 `cargo build --release`（desktop/，jobs=4）。
- 说明：此为本机本地 RC 产物，**未**部署到任何生产环境。

### G.2 Shadow Linux Release Candidate（[未验证]）

- 按项目纪律，Shadow 服务端二进制在 WSL2 Alpine 原生 musl 构建（静态 ELF）。本轮 **未** 在该链路构建 RC，故无 Linux RC 指纹。
- 部署生产 Shadow 需主控另行批准；本轮未上传、未替换 `/usr/local/bin/deep-prediction`。

## H. 证据清单与哈希

| 路径 | 大小 B | SHA256 | 证据等级 |
| --- | --- | --- | --- |
| `logs/core-test.log` | 68547 | `f142f62877b63472cd11a054c9cf809d89e065248cfb550930928466730bd63c` | UNIT/CORE TEST（851 passed） |
| `logs/desktop-test.log` | 16851 | `be7d96ef5eb95eb00cff2c6363af8d93afb14b1465a2db1814850268777da9da` | UNIT/DESKTOP TEST（175 passed） |
| `fixtures/sample-observation.jsonl` | 3235 | `db893201966d2c516d6a55e141e4cf4b0800e77349b2be67a3e5dc6bbb5ab606` | SAMPLE（结构示例，非生产记录） |
| `fixtures/gui-fixture/local-shadow/sync-manifest.json` | 129 | `f5476df9d15f92793aafe74e6efafcfed3ed073e1058b7fb9ce15708475f52e7` | MOCK/UI_TEST fixture |
| `fixtures/gui-fixture/local-shadow/runs/dp-fidelity-mock/manifest.json` | 232 | `7514aa7f3521227f8d41a72540ab8766f3780f41dd0af0c0ab7f3b12e7e5cf4f` | MOCK/UI_TEST fixture |
| `fixtures/gui-fixture/local-shadow/runs/dp-fidelity-mock/shadow_trades.jsonl` | 2380 | `d200409d0f3d3394f73809c49e53082d455f1e142da73f8f21310401bab88dbe` | MOCK/UI_TEST fixture |
| `fixtures/gui-fixture/local-shadow/runs/dp-fidelity-mock/shadow_fill_observations.jsonl` | 11447 | `edc9338b08ad320cb22f759c7de700e987439872d77bbc4ca43b02993875872e` | MOCK/UI_TEST fixture |
| `screenshots/obs-full-5points.png` | 160707 | `9d1b34e98d0783c5dfe735c6d289fb57241b10be1248e50cc3acb05077736e05` | UIA_LIVE / SCREENSHOT（完整五时点，MOCK fixture） |
| `screenshots/obs-partial-missing.png` | 148702 | `40274908ecb9efb95053cabc7a4a52a05d156812ef741009cbfe3d9bb14b6820` | UIA_LIVE / SCREENSHOT（部分缺失 + 代次变化 + 停机未采样，MOCK fixture） |
| `screenshots/obs-generation-mismatch.png` | 172141 | `0b1dfabc5c25c2d54f4d7d3e5e8d7ee5508d1cb3c35cb71f0b89f32bc641498d` | UIA_LIVE / SCREENSHOT（全代次变化，MOCK fixture） |
| `screenshots/obs-legacy-no-observation.png` | 136772 | `cc40bcafa43547a64f774ab8d92a88471351cb553fe8495d4f5d9f5793f86cfb` | UIA_LIVE / SCREENSHOT（无观察历史记录，MOCK fixture） |
| `screenshots/cohort-record9-no-observation.png` | 156004 | `24e33fff07d2beb5a19af5a37a211351ecbea93b73b417bf22524b9d4783622b` | UIA_LIVE / SCREENSHOT（本地正式镜像，无观察点样本） |
| Desktop EXE（见 G.1） | 28410880 | `09888f7f…7fe5f` | RC BUILD |

## I. 待主控决策 / 未完成项

1. 60 例前后逐字节对拍：需既有 fixture 与留存 baseline，批准后重跑回放并出哈希/行级 diff（本轮按裁决未重做）。
2. Shadow Linux musl RC 二进制指纹：待 Alpine/WSL2 构建链路执行，部署另行批准。
3. 本轮观察功能 **未在生产启用**；Shadow 部署、Live、Kill Switch 变更均属独立批准事项。
4. 折线图在高 DPI / 多窗口缩放（125%/150%/200%）下的布局与命中区域，本轮以 144 DPI / 1.5 实测为准；若后续改动桌面布局，需按 GPUI UI 集成测试与 UIA 复查。
