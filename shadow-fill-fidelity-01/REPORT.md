# DP-SHADOW-FILL-FIDELITY-01 — 成交后盘口连续性与可信度验证（阶段性证据）

> 状态：**本地源码实现 + 离线测试 + Desktop RC 构建已完成并实测**；真实窗口“无观察点”样本已采集（E.3）。成交后盘口时序图、有观察点 fixture 样本、60 例前后逐字节对拍、Shadow Linux RC 二进制指纹 **尚未完成**，逐项标注于 H/I。本阶段不部署生产 Shadow，不启用 Live，不改 Kill Switch。

- 仓库：`D:\dev\projects\deep-prediction`
- HEAD：`af7eaa08c3b99247fe9927ec971bd3ed86daee04`
- 证据仓库：内容证据提交 `5b99a5b389b361f5b0fbcc0522eb791e53657f8f`；文档/清单刷新提交 `1838948a403bcf87e66ab67e7f4aaaa62017a297`。Raw 基址：`https://raw.githubusercontent.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/1838948a403bcf87e66ab67e7f4aaaa62017a297/shadow-fill-fidelity-01/`。日志/截图/样本在 `5b99a5b`、文档/清单在 `1838948`，逐文件下载 SHA256 与本地核对一致，HTTP 200。
- 分支：`main`，tracking `origin/main`；`git rev-list --left-right --count origin/main...main` = `0  34`（behind 0 / ahead 34）
- 工作区：既有大量未提交脏改动（57 modified / 179 untracked，均为本会话之前已存在）。本轮改动只落在下表 6 个文件；未 `add/commit/push` 主仓库。

---

## A. 边界遵守对照

| 工单禁令 | 本轮执行 | 证据等级 |
| --- | --- | --- |
| 不访问生产 VPS | 未发起任何 SSH/生产连接 | [已实测] |
| 不重启生产 Shadow / 不改生产配置 / 不部署新二进制 | 未触碰服务端 | [已实测] |
| 不启用 Live / 不加载交易凭据 / 不下单 / 不改 Kill Switch | 未进入 execution 路径 | [已实测] |
| 不改策略、信号、成交价、手续费、PnL、Settlement、Shadow Gate | 成交/金额代码路径未改（见 F） | [已实测] 代码层；前后逐字节对拍见 F [未验证] |
| 不覆盖用户未提交改动 | 仅在指定文件上追加/最小修改 | [已实测] |
| 主仓库不提交 | 未执行 git add/commit/push | [已实测] |
| 不新增第二条 WS / 常驻服务 / 密集轮询 / 数据库 / MQ | 观察采样复用既有引擎 tick 与已持有 Tracker，无新连接、无后台任务 | [已实测] |
| 不增加保守成交价 P95 / 不做策略优化 | 未引入 | [已实测] |

## B. 字段映射审查（工单 5.1）

Cohort 行 `track_cell` 原展示 `filled · {net_pnl} U`。追踪绑定关系（源码证据，非按数值猜测）：

- 该数值绑定 `ShadowTrack.net_pnl_usdc`，**单位 U（净 PnL）**，**不是**买入价格，**不是**份额。
- 成交价：`entry_price`（USDC/share）；净份额：`net_shares`；手续费：`fee_usdc`；名义：`notional`；胜负：`won`。
- 成交记录结构 `ShadowTradeRecord`（core `shadow.rs`）顶层为 `tracks: BTreeMap<String, TrackTradeRecord>`；每股/费用/PnL 在 `TrackTradeRecord`（`net_shares` / `fee_usdc` / `net_pnl_usdc: Option<String>`）。

**本轮 UI 修正**（`desktop/src/views_shadow.rs` `track_detail`）：把原来成对合并的行拆成独立字段行：

- `状态`、`成交价 (USDC/share)`、`滑点`、`净份额 (shares)`、`名义 (U)`、`手续费 (U)`、`净 PnL (U)`、`模拟胜负`、`原因`。
- 行内摘要（`shadow_ledger.rs` `track_cell`）由 `filled · {PnL} U` 改为 `filled · 成交价 {entry} · PnL {pnl}`，消除“数值到底是价格还是份额还是 PnL”的歧义。

## C. 新观察数据结构与落盘

### C.1 设计要点

- 每条成功 **Filled** 的每条模拟轨道（250ms / 1000ms 各自独立 T0、独立计时）安排 4 个观察点：`+250ms / +1000ms / +3000ms / +10000ms`。**NoMatch 不生成观察序列。**
- 观察复用既有引擎 `advance_time` tick 与 Tracker 已持有 Book；无第二条行情连接、无后台常驻、无密集轮询。
- 每个点同时保留 **计划目标时间** 与 **实际采样时间**：`target_ms` / `observation_offset_ms` / `actual_sample_ms` / `actual_offset_ms`。迟到不涂改目标时刻，单独标记 `LATE`。
- 代次（Generation）与 T0 成交代次比对；不一致记 `GENERATION_MISMATCH`，不得冒充同代次连续观察。
- 窗口关闭 → `MARKET_CLOSED`；无 Tracker 持有目标 token → `BOOK_UNAVAILABLE`；盘口过期/盲 → `STALE`；进程未到点即停 → `SHUTDOWN_BEFORE_SAMPLE`。每个预定点都有明确结果，不静默丢弃。
- 价格/金额走 `money::Decimal`；f64 经最短往返字符串解析；价差与 1U walk VWAP 用 Decimal 运算，不引入 f64 价格计算。
- 1U 小额可买性参考：仅当 Book 为 `Full` 且深度覆盖 1U 时记录 ask-walk VWAP；深度不足记 `insufficient_depth`。该值只是观察时刻盘口参考，**不是**原始模拟成交，**不是**真实订单回报。

### C.2 落盘文件

- 新 sidecar：`<run_dir>/shadow_fill_observations.jsonl`（append-only，run 独立目录）。
- 写盘路径带与 trades 相同的 run 身份守卫：`guard_observation_line` 盖章 `run_id`；worker 追加前比对嵌入 `run_id`，不一致拒绝写入，不串到别的 run。
- 引擎本地 `PendingObservation` 不落盘；进程崩溃时尚未完成的点允许缺失，由 run 状态与已有记录识别，不引入恢复队列。

### C.3 记录字段（Core `FillObservation`）

`schema_version, run_id, decision_id, slug, market_id, window_start_ms, track_id, delay_track_ms, token_id, side, t0_sample_ms, observation_offset_ms, target_ms, actual_sample_ms, actual_offset_ms, book_timestamp_ms, book_received_ms, book_age_ms, best_bid, best_bid_size, best_ask, best_ask_size, spread, book_quality, book_generation, generation_status, observation_status, missing_reason, one_usd_ask_walk_vwap, one_usd_depth_sufficient, one_usd_walk_levels`。

示例样本：`fixtures/sample-observation.jsonl`（4 点：CAPTURED / LATE / BOOK_UNAVAILABLE / SHUTDOWN_BEFORE_SAMPLE）。

## D. Core 实现与测试证据

### D.1 改动文件

| 文件 | 大小 B | SHA256 | 说明 |
| --- | --- | --- | --- |
| `crates/core/src/shadow_fill_observation.rs` | 18391 | `78437D9DD1E260D48401C4C3EE656D1F72CD6742C81D1C795B79094CE2962892` | 新增：状态枚举 / PendingObservation / FillObservation / TrackerSnapshot / build_captured / build_missing / 1U ask walk / 6 个内联单测 |
| `crates/core/src/lib.rs` | 2227 | `FA23D163CC13D72B22B8D40F9861BAC90A629965D060676DD142FD0EB6EB7379` | 注册 `pub mod shadow_fill_observation;` |
| `crates/core/src/shadow.rs` | 639353 | `0EB976179826A79B654A56544205D339620D5EF530369DFB27B0AD12A588DC57` | StepEvents.observations、pending_obs、注册观察、advance_observations、drain_remaining_observations、guard_observation_line、sidecar 写入与 runner flush |

### D.2 测试结果（`cargo test --lib`）

- **850 passed / 0 failed / 7 ignored**（40.9s 量级；日志 `logs/core-test.log`）。
- 日志哈希：`2A099B880472AED75770AE3E045B5E91597393A8BA2945766F171B8B126E6FB9`（68450 B）。
- 本轮新增观察相关用例：
  - 模块内 6 例：四点偏移常量、Full 盘口记录 L1 与 1U 参考、迟到保留 target、代次变化不冒充连续、过期盘口 STALE、缺失记录保留 T0/target。
  - 引擎级 2 例：
    - `observations_register_four_per_filled_track_keep_target_and_actual`：250ms 成交轨注册 4 点、1000ms no_match 不注册；target/actual 分别保留；成交轨份额/费用/PnL 仍在。
    - `observations_left_pending_at_shutdown_are_recorded_not_dropped`：停机前未到期点记 `SHUTDOWN_BEFORE_SAMPLE`，保留 T0/target，无盘口字段。

## E. Desktop 实现与测试证据

### E.1 改动文件

| 文件 | 大小 B | SHA256 | 说明 |
| --- | --- | --- | --- |
| `desktop/src/shadow_ledger.rs` | 78527 | `C5B41F6AA26ABDC02E64E8B3B5DAC1CFCD39574D5DC02BE1A28277768B7EFE71` | `ShadowObservation` 反序列化、按 `(slug, track_id)` 分组、`attach_observations`（按 run_id 过滤）、`observations_for`、`SelectedRun.observations_path`、3 个内联单测 |
| `desktop/src/main.rs` | 89691 | `D550A36FCEEAEB4647BE122D21B22B19DB794FF8839D4F2FCAC016EDDDFE8158` | 读取 sidecar（缺失留空）并 `attach_observations` |
| `desktop/src/views_shadow.rs` | 42143 | `8C6142EB395D1986968EE28D3FFA802F0AB5E35A4421C5E0AC46A6E7F71D7AD7` | `track_detail` 拆字段行 + 观察区块；无观察显示“历史记录 / 无观察数据”，不编造历史快照 |

### E.2 测试结果（`cargo test`，desktop crate）

- **173 passed / 0 failed / 1 ignored**（0.95s；日志 `logs/desktop-test.log`）。
- 日志哈希：`929E8122AA95B76E9099D4C9EBD91D73DF5B0D929E5ABC9E03F23A689C8C94E1`（16209 B）。
- 本轮新增 3 例：按 slug+轨道分组并按 run 过滤；旧记录无 sidecar 留空不编造；no_match 轨不挂观察链。

### E.3 真实窗口实测（无观察点样本）`[已实测]`

Release 二进制在本地真实启动，读取本地正式镜像 `data/local-shadow/runs/20261214-144804-082badaa045b/`（生产只读脱敏副本，非合成）。打开 Shadow → Cohort Explorer → 第 9 行（DOWN，250ms filled @0.55，1000ms no_match）。

截图：`screenshots/cohort-record9-no-observation.png`（2182×1406，DPI 144 / scale 1.5，PrintWindow 捕获，非 HTML/拼图）。

截图读数（与工单附图一致）：

- 250ms 轨道：状态 `filled`；成交价 (USDC/share) `0.55`；滑点 `0.00`；净份额 (shares) `1.777273`；名义 (U) `1.000000`；手续费 (U) `0.022500002250`；净 PnL (U) `+0.777273`；模拟胜负 `赢`；成交后盘口观察 `历史记录 / 无观察数据`。
- 1000ms 轨道：状态 `no_match`；成交价/滑点/净 PnL/胜负 `N/A`；净份额/名义/手续费 `0`；原因 `needed 0.570 > cap 0.550`；成交后盘口观察 `历史记录 / 无观察数据`。
- 列表单元格标签（AX 实测文本）：`250ms 模拟 filled · 成交价 0.55 · PnL 0.777273 U`，成交价与 PnL 已分开标注。

该 run 无观察 sidecar，故界面按设计显示“历史记录 / 无观察数据”，未编造历史快照。

### E.4 当前 UI 形态与未实现项（如实说明）

- 观察区当前为 **逐点行列表**：`+offset · bid/ask/价差/账龄/quality/状态` + 缺失原因；末尾固定提示“成交后盘口观察仅为盘口估值参考，不代表原始成交或实际订单回报，也不能证明 T0 一定可真实成交”。
- **尚未实现**（工单 5.2/5.3，留待主控决策）：
  - Bid/Ask 时间变化图（缺失点不连线、不插值）。
  - `ΔBid / ΔAsk` 相对 T0 的变化、简明解释标签（报价持续 / 快速变化 / 盘口过期 / 代次变化 / 后续观察缺失）。
  - Markout 必须标注“盘口估值参考，不是实际可平仓利润”。
  - “有观察点” populated-sidecar UI 样本（需离线 fixture sidecar，标注 MOCK/UI_TEST，不冒充生产数据）。
- **设计约束**：T0 的 L1 bid/ask 当前未写入 sidecar（成交证据另存），因此“相对 T0 的 Δ”在现有记录上无法直接计算；若要支持，需要先在 T0 证据中补存 L1 快照，属另行批准的变更。

## F. 60 例成交行为对拍状态

- **[未验证] 前后逐字节对拍**：本环境未保留改动前的 60 例成交 baseline 账本/二进制；本地正式镜像仅 12 条已结算成交（`data/local-shadow/runs/20261214-144804-082badaa045b/shadow_trades.jsonl`），无 60 例 fixture 基线可做前后 diff。
- **已有替代证据 [已实测]**：
  - 本轮为 **追加式** 变更：新增模块、新增引擎字段、新增 sidecar 文件；未修改 `ShadowTradeRecord` 结构、其序列化字段、份额/费用/PnL/Settlement 计算路径。
  - Core 850 例锁定既有成交/费用/PnL 行为；其中含 fixture 驱动的策略连续跑、sweep↔backtest 等价性既有用例。
- **待补**：如需严格逐字节对拍，需在主控批准后用既有 60 例 fixture 重跑影子回放，导出 `shadow_trades.jsonl` 与留存 baseline 做哈希/行级 diff。

## G. RC 构建指纹

### G.1 Desktop Release EXE（本地 Windows，已实测）

- 路径：`D:\dev\projects\deep-prediction\desktop\target\release\deep-prediction-desktop.exe`
- 大小：**28,274,688 B**
- SHA256：`8686D279100BD6000E49A84661EBCA39DB19F9D5EB4837F1A037E8F43072CE45`
- 构建 profile：release（优化）；构建命令 `cargo build --release`（desktop/，jobs=4）。
- 说明：此为本机本地 RC 产物，**未**部署到任何生产环境。

### G.2 Shadow Linux Release Candidate（[未验证]）

- 按项目纪律，Shadow 服务端二进制在 WSL2 Alpine 原生 musl 构建（静态 ELF）。本轮 **未** 在该链路构建 RC，故无 Linux RC 指纹。
- 部署生产 Shadow 需主控另行批准；本轮未上传、未替换 `/usr/local/bin/deep-prediction`。

## H. 证据清单与哈希

| 路径 | 大小 B | SHA256 | 证据等级 |
| --- | --- | --- | --- |
| `logs/core-test.log` | 68450 | `2A099B880472AED75770AE3E045B5E91597393A8BA2945766F171B8B126E6FB9` | UNIT/CORE TEST |
| `logs/desktop-test.log` | 16209 | `929E8122AA95B76E9099D4C9EBD91D73DF5B0D929E5ABC9E03F23A689C8C94E1` | UNIT/DESKTOP TEST |
| `fixtures/sample-observation.jsonl` | 3235 | `DB893201966D2C516D6A55E141E4CF4B0800E77349B2BE67A3E5DC6BBB5AB606` | SAMPLE（结构示例，非生产记录） |
| `screenshots/cohort-record9-no-observation.png` | 156004 | `24E33FFF07D2BEB5A19AF5A37A211351ECBEA93B73B417BF22524B9D4783622B` | UIA_LIVE / SCREENSHOT（真实 Release 窗口，本地正式镜像，无观察点样本） |
| Desktop EXE（见 G.1） | 28274688 | `8686D279…CE45` | RC BUILD |

## I. 待主控决策 / 未完成项

1. 真实窗口 GUI 截图：**无观察点样本已采集**（E.3 / H 表）；**有观察点 populated-sidecar 样本未采集** [未验证]，需离线 fixture sidecar，标注 MOCK/UI_TEST，不冒充生产数据。
2. 5.2/5.3 增强：时序图、ΔBid/ΔAsk、解释标签、Markout 免责标注——是否纳入下一轮，需主控裁决；T0 L1 快照补存是 Δ 计算的前置条件。
3. 60 例前后逐字节对拍：需既有 fixture 与留存 baseline，批准后重跑回放并出哈希/行级 diff。
4. Shadow Linux RC 二进制指纹：待 Alpine/WSL 构建链路执行，部署另行批准。
5. 本轮观察功能 **未在生产启用**；上线属独立批准事项。
