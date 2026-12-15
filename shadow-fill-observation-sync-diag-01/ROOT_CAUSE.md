# DP-DESKTOP-FILL-OBSERVATION-DIAG-01 — 根因报告

**任务性质**: 只读端到端诊断。未重启/替换生产 Shadow，未改策略、成交记录、PnL、手续费或结算逻辑，未修改生产文件，未清理 Desktop 缓存或本地 mirror，未使用 MOCK fixture 冒充真实数据，未提交修复，未修改主项目工作树，未 add/commit/push。

**目标 run**: `20261214-225644-48cd59c652e4`
**生产 Shadow 二进制 SHA256**: `91ac0ee31a84e82354ab1a10293742977c8f8ffe33a0f7ad87f6114465782dcc`
**复现所用 Desktop Release EXE SHA256**: `c8f892a5837de78a1ae097cc3b192a47492e38e6c629833ff8b50c2cb55197ac`
**数据时间范围**: 该 run 启动 2026-12-14 22:56:44 CST；本地 mirror 快照 2026-12-15 16:29:06 CST；VPS 只读探测 2026-12-15 17:05 CST。

---

## 一、结论（先回答工单第六节的最终问题）

**唯一主因：同步发布层漏把观察 sidecar 复制进本地 mirror。**

SCP 一键同步把远端整个 run 目录递归拉到本地暂存（landing），观察文件 `shadow_fill_observations.jsonl` **已经落到暂存目录**；但随后负责校验、暂存、原子发布的 `shadow_sync::sync_run_inner` 只复制三哈希必需文件（manifest / state / status）和可选账本 `shadow_trades.jsonl`，**复制集合里没有 observations sidecar**。暂存目录发布后即被丢弃，sidecar 从未进入 `runs/<run_id>/`。Desktop 读取本地 mirror 时 `observations_path.is_file()` 为假，观察文本为空串，`attach_observations` 挂载到 0 条；`observations_for` 对每条 track 返回空，UI 渲染固定文案「历史记录 / 无观察数据」。

**排除项（均有实测证据）:**

- **不是 EXE 旧了**：运行实例 PID 14840 的 Path 与最新 Release 产物一致，全量 SHA256 与工单指纹 `c8f892a5…197ac` 吻合；采样前无残留旧进程。详见 `DESKTOP_RUNTIME.txt`。
- **不是选中了旧 run**：Desktop 选中的就是目标生产 run `20261214-225644-48cd59c652e4`，账本 32 行来自该 run 的 mirror 目录；概览截图显示其 run_id、镜像路径、二进制前缀与同步状态。
- **不是关联键错误**：写入端与读取端关联键一致（`slug` + `track_id`）。在已拉到 landing 的 sidecar 上，两条抽样成交的四条 track 都能按 `(slug, track_id)` 命中 5 条记录，`run_id` 等于目标 run。关联键本身可匹配。
- **不是 UI 漏读或读取分支错误**：读取链路（`main.rs` 取文件 → `attach_observations` 按 run 过滤分组 → `views_shadow.rs` 空集合渲染文案）完整存在且被自带测试覆盖；它在文件缺失时按设计返回空，而不是读错字段。
- **不是 Desktop 未刷新缓存**：sidecar 在 mirror 目录上物理不存在，不存在“已同步但 UI 缓存旧”的前提；重新读取/重启不会凭空生成文件。

**四个最终问题的回答:**

1. **T0 盘口是否有可信证据？** 生产侧有。VPS 与 landing sidecar 中 T0 记录齐全（抽样四条 track 均有 T0，bid/ask/账龄/质量/generation 可复算，见 `SELECTED_TRACK_TRACE.csv`）。但这些证据**没有被同步到 Desktop 读取的本地 mirror**，所以当前 Desktop 界面看不到。
2. **后续盘口是否连续、同源、质量合格？** 生产 sidecar 中可观察到状态混合：多数 `CAPTURED/FULL/GENERATION_MATCHED`，抽样里存在 `STALE`（+3s）与 `GENERATION_MISMATCH`（+10s，generation 320→321 / 324→325）。连续性与质量判定沿用前轮 ACCEPT-01 / ERRATA-01 结论；本工单只定位 Desktop 不显示的原因，不重新分级生产样本。
3. **五时点观察功能有多少条完整通过？** 本工单不在 Desktop 侧复算完整率（本地缺 sidecar，无法在界面上复现）；前轮冻结快照为 54 条已结算 track、280 条观察、A43 / B10 / C1 / D0。当前 VPS 侧已增长到 340 条观察、34 条账本（探测时点），完整率需待 sidecar 可同步后按前轮口径复算。
4. **有哪些异常或无法证明项？** 见第五节。
5. **当前 Fill Fidelity 是否达到 Shadow 生产验收标准？** 生产采集/记录侧的证据链在前轮已验收；**Desktop 展示侧不达标**——它无法向操作员呈现已存在的观察证据，根因是同步发布漏搬 sidecar。这是展示/同步链路缺陷，不构成对生产成交或观察采集正确性的否定。

---

## 二、工单第二节四个前置问题的实测回答

### A. 运行的 EXE 是否为最新 Release

采样时刻（复现前）进程枚举无任何 Desktop 进程。诊断启动的 Release 实例:

| 项 | 值 |
|---|---|
| PID | 14840 |
| 进程 Path | `<repo>\desktop\target\release\deep-prediction-desktop.exe` |
| 启动时间 | 2026-12-15 16:57:52 CST |
| 大小 | 28,410,880 B |
| LastWriteTime | 2026-12-15 06:54:22 |
| SHA256 | `c8f892a5837de78a1ae097cc3b192a47492e38e6c629833ff8b50c2cb55197ac` |

磁盘另有 debug 构建（63,254,528 B，2026-12-13）与旧 release 副本（11,647,488 B，2026-11-29），采样时刻均无进程持有。未误开旧目录 EXE。

### B. 当前 Desktop 选中的 run_id

选中 `20261214-225644-48cd59c652e4`，即目标生产验收 run。概览界面与账本路径均显示该 run_id；账本来源字段标注「最新 run 20261214-225644-48cd59c652e4」。

### C. 本地 mirror 是否存在该 run 的 sidecar

**不存在。** mirror 目录 `data\local-shadow\runs\20261214-225644-48cd59c652e4\` 仅含:

| 文件 | mirror 字节 | mirror 行 | mirror SHA256 |
|---|---:|---:|---|
| manifest.json | 413 | 12 | `857ae306…48cac1` |
| shadow_state.json | 103,105 | 3699 | `94e2d85f…13bd0b5` |
| shadow_status.json | 11,522 | 462 | `1dda716d…5371d` |
| shadow_trades.jsonl | 146,259 | 32 | `4c54707d…2836170` |
| **shadow_fill_observations.jsonl** | **MISSING** | **0** | **MISSING** |

对照（详见 `RUN_SYNC_AUDIT.csv`）:

| 侧 | observations 字节 | 行 | SHA256 |
|---|---:|---:|---|
| VPS（只读探测） | 301,094 | 340 | `f0762e90…b97a2` |
| landing（SCP 暂存） | 292,219 | 330 | `5b822979…3308af` |
| local mirror | **缺失** | 0 | MISSING |

landing 与 mirror 的四个已复制文件哈希完全一致；差异只在 observations sidecar。landing 是 16:29 拉取时的旧快照，其后 VPS 账本 32→34、观察 330→340，属正常生产写入，不是复制损坏。

### D. 两条抽样成交在 mirror / landing 上的关联结果

用户当前界面具体选中哪两行无法从后台读取；按 mirror 账本最新两条已结算记录作为代表:

- `btc-updown-5m-1797322200`（Up，账本第 32 行）
- `btc-updown-5m-1797321900`（Down，账本第 31 行）

逐条 track 跟踪见 `SELECTED_TRACK_TRACE.csv`。摘要:

| trade_id | track | mirror 观察行数 | landing 观察行数 | T0 | 关联失败原因 |
|---|---|---:|---:|---|---|
| btc-updown-5m-1797322200 | 250ms | 0 | 5 | 有 | mirror 缺 sidecar；landing/VPS 按 `(slug, track_id)` 命中 |
| btc-updown-5m-1797322200 | 1000ms | 0 | 5 | 有 | 同上 |
| btc-updown-5m-1797321900 | 250ms | 0 | 5 | 有 | 同上 |
| btc-updown-5m-1797321900 | 1000ms | 0 | 5 | 有 | 同上 |

mirror 侧 0 行是**文件未同步**，不是记录缺失、不是键不匹配。

---

## 三、沿链路检查（A. EXE → B. 同步层 → C. 数据关联 → D. UI 逻辑）

### A. EXE

已在第二节 A 实测：运行实例即最新 Release，路径、哈希、启动时间一致；无旧进程残留。

### B. 同步层（主因所在）

链路代码位置（本轮实测行号）:

1. `desktop/src/shadow_sync_action.rs:174` `pull_and_publish`
   - `:183` 暂存根 `landing_root()/runs`
   - `:193-197` `scp -r` 把远端 `<run_id>` 整目录递归拉到 landing —— **sidecar 在此阶段到达本地**。
   - `:201` 调 `shadow_sync::sync_run(&local_run, &mirror, None)` 做校验/暂存/发布。
2. `crates/core/src/shadow_sync.rs`
   - `:27-30` 常量: `MANIFEST_FILE` / `TRADES_FILE` / `STATE_FILE` / `STATUS_FILE`。
   - `:35` `REQUIRED_FILES = [MANIFEST_FILE, STATE_FILE, STATUS_FILE]`。
   - `:357-376` 复制三个必需文件到 staging（三哈希夹逼）。
   - `:381-397` 可选复制 `TRADES_FILE`。
   - `:400` 对 staging 重新校验；`:404-415` 原子发布 staging → `runs/<run_id>/`。
   - 全文 grep `observation` 零命中：**没有 sidecar 常量，没有 sidecar 复制分支，sidecar 不进 staging，发布后随 landing 旧目录清理丢弃**。
3. `sync-manifest.json` 该 run 记录字段: `status=synced`、`record_count=32`、`trades_file_present=true`，无任何 observations 字段——同步结果上看不出 sidecar 缺失。

补充: 更早的 run `20261214-144804-082badaa045b` 在 landing 与 mirror 均无 observations，属观察功能上线前的旧 run，符合「旧 run 无 sidecar」的预期分支，不是本次缺陷样本。

### C. 数据关联

写入端 `crates/core/src/shadow_fill_observation.rs`:
- `:98/:126` `slug`；`:123` `run_id: Option<String>`；`:132` `track_id`。
- `:307-311 / :392-396 / :441-445` 构造时 `slug = pending.slug`、`track_id = pending.track_label`；落盘记录带 `run_id`。

读取端 `desktop/src/shadow_ledger.rs`:
- `:610` `observations_path = dir.join("shadow_fill_observations.jsonl")`。
- `:1013` `attach_observations(text, run_id_filter)`：坏行跳过，按 `run_id` 过滤，`:1031` 以 `(slug, track_id)` 分组。
- `:1039` `observations_for(record, label)` 按同一键取 track 链。
- 自带测试 `observations_are_grouped_by_slug_and_track_and_filtered_to_run` 等覆盖分组、run 过滤与 track 隔离。

抽样 sidecar 记录核对: `run_id=20261214-225644-48cd59c652e4`、`slug=btc-updown-5m-1797322200`、`track_id=250ms/1000ms`，与账本 `slug` 一致。**写入字段与读取字段一致，键可匹配。**

### D. UI 显示逻辑

- `desktop/src/main.rs:733-737`: `run.observations_path.is_file()` 为真才读文件，否则 `obs_text` 为空串；随后 `attach_observations(&obs_text, Some(&run.run_id))`。
- `desktop/src/views_shadow.rs:891-897`: `obs_rows.is_empty()` 时渲染 `kv("成交后盘口观察", "历史记录 / 无观察数据", Tone::Muted)`；非空才渲染五时点表。

缺失时该文案同时被用于「旧 run 本就无 sidecar」和「当前 run 有 sidecar 但没同步过来」两种情形，界面上无法区分。

---

## 四、四类 UI 状态的归类判定

工单 §三.D 要求区分:

| 状态 | 本案是否成立 | 证据 |
|---|---|---|
| ① 旧 run / 历史记录，确实没有 sidecar | 否 | 选中的是新 run；VPS 侧该 run 存在 340 条观察 |
| ② 当前 run 有 sidecar，但选中记录未匹配 | 否 | landing sidecar 上抽样四条 track 按键均命中 5 行；键一致 |
| ③ sidecar 文件未同步 | **是（主因）** | mirror 目录无 sidecar；landing 有、mirror 无；同步发布复制集合不含 sidecar |
| ④ sidecar 已同步但 Desktop 未重新加载 | 否 | mirror 物理缺文件，无已同步数据可被缓存；读取分支在文件缺失时才返回空 |

另有需注意的展示语义问题（非本次根因，但影响排障）: 状态 ① 与 ③ 在界面文案上不可区分，操作员看到「历史记录 / 无观察数据」无法判断是旧 run 还是同步漏文件。

---

## 五、异常与未验证项

### 已确认异常
- **E-1（同步漏搬 sidecar）**: `shadow_sync.rs` 复制集合缺少 `shadow_fill_observations.jsonl`，导致所有新 run 的观察证据止步于 landing，不进 mirror。生产/VPS 侧文件完好。
- **E-2（同步清单不可见 sidecar 状态）**: `sync-manifest.json` 无 observations 存在性字段，sidecar 缺失在同步结果上不可见。
- **E-3（空态文案不可区分）**: 旧 run 缺 sidecar 与新 run 漏同步共用同一文案，排障时易误判为「历史数据无观察」。

### 未验证 / 保留项
- 用户当前屏幕实际选中的两行未能从后台读取；本报告以 mirror 最新两条已结算记录为代表。结论对全 run 成立（sidecar 整文件缺失，与具体选中行无关）。
- landing 是 16:29 旧快照，VPS 其后继续写入；当前 VPS 侧观察完整率/分级未在本轮复算。
- 抽样四条 track 的 `STALE` / `GENERATION_MISMATCH` 状态沿用前轮口径，本工单不重新判定盘口质量等级。
- 未检查 Desktop 是否存在其他本地缓存目录会二次掩盖文件缺失；读取链路实测以 mirror 目录文件存在性为准，未发现独立观察缓存。

---

## 六、证据清单

| 文件 | 内容 |
|---|---|
| `DESKTOP_RUNTIME.txt` | 运行 EXE 路径 / PID / 启动时间 / 哈希 / 其他副本 |
| `RUN_SYNC_AUDIT.csv` | VPS / landing / mirror 三侧五文件字节、行数、SHA256、备注 |
| `SELECTED_TRACK_TRACE.csv` | 两条成交 × 两条 track 的关联键、T0 字段、四时点状态、延迟、结论 |
| `GUI_EVIDENCE/gui-shadow-overview-selected-run.png` | Release GUI 概览：选中目标 run、mirror 路径、32 行、二进制前缀、synced |
| `GUI_EVIDENCE/gui-row32-1797322200-detail.png` | Release GUI 决策详情：成交价/份额/手续费/PnL 正常，两轨道「成交后盘口观察 / 历史记录 / 无观察数据」 |
| `scripts/vps-snapshot.json` | VPS 只读探测测得的文件字节/行/哈希（探测时点） |
| `scripts/build-artifacts.ps1` | 本地复算 CSV 的脚本（只读 mirror + landing） |
| `scripts/capture-window.ps1` | 独立进程窗口捕获 helper（PrintWindow + DPI 缩放，带超时由调用方控制） |

截图为真实 Release 二进制读取本地真实 mirror 所得；未使用 MOCK fixture。

## 七、红线遵守声明

本轮未启用 dp-live，未解除 Kill Switch，未加载交易凭据，未真实下单/撤单/改权限；未重启或替换生产 Shadow 二进制；未改策略、价格、手续费、PnL 或结算逻辑；未新增 WebSocket/服务/数据库/daemon/后台轮询；未修改历史账本、回填旧成交或伪造观察点；未为测试制造生产成交；未修改主项目工作树，未 add/commit/push，未发布新版本。发现的缺陷仅在本报告记录复现路径与影响范围，交主控决策。

