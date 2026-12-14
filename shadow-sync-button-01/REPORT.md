# DP-SHADOW-SYNC-BUTTON-01 — 生产 Shadow 诊断与 Desktop 一键同步按钮验收

- 工单：DP-SHADOW-SYNC-BUTTON-01
- 仓库：`D:\dev\projects\deep-prediction`，branch `main`，HEAD `af7eaa08c3b99247fe9927ec971bd3ed86daee04`（ahead 34 / behind 0）
- 证据时间：2026-12-15 凌晨（CST）；生产诊断时刻以远端 journal/status 为准
- 结论口径：`[已实测]` = 本轮在真实运行的 Release 二进制或只读 SSH 上直接观测到；`[未验证]` = 未在本轮复现/未取到现场证据，需后续确认。
- 本轮**未** add/commit/push 主项目仓库；仅向本证据仓库提交。

---

## 1. 任务与范围

### 1.1 目标
- A. 只读诊断生产 Shadow 最近 12 小时为何本地看不到最新记录；用既有只读同步链路把当前生产 run 拉回本地，经三哈希校验、原子发布并刷新 Desktop。
- B. 在 Desktop Shadow 页增加真正的一键生产数据同步按钮：SSH 发现最新有效 run → 只读取数 → 本地 staging → 三哈希校验 → 原子发布 → 自动刷新；含五态状态机、单飞防重复点击、离线闸、零成交兼容、失败保留 last-good、新 run 失败不得拿旧 run 冒充最新。
- C. 离线测试覆盖九类场景；D. 严格生产隔离；E. 交付诊断报告、前后计数对照、按钮实测截图、成功/失败测试证据、Release EXE 指纹、Git 工作区变化。

### 1.2 明确未做（范围限制）
未重启 `dp-shadow`、未改生产配置、未部署新二进制、未启 Live、未动 Kill Switch、未加载交易凭据、未下真实订单、未改策略/信号/成交价/手续费/PnL 公式、未删旧账本、未建后台常驻同步服务、未加 MCP。

---

## 2. A. 生产端 12 小时只读诊断 `[已实测]`

### 2.1 服务与运行身份
| 项 | 值 | 证据 |
|---|---|---|
| 服务 | `dp-shadow.service` = `active` | `systemctl is-active` |
| MainPID | `2210016` | `systemctl show` |
| NRestarts | `0` | `systemctl show` |
| 进入运行时间 | `2026-12-14 22:48:04 CST` | `ActiveEnterTimestamp` |
| 内存 | `34,836,480` B（约 33.2 MiB） | `MemoryCurrent` |
| run_id | `20261214-144804-082badaa045b` | 远端 `manifest.json` |
| started_at | `2026-12-14T14:48:04.706+00:00` | manifest |
| strategy | `twap-fair-d37198606cb5` | manifest |
| config_hash | `1417bdb18b60` | manifest |
| git_commit | `af7eaa08…`，`source_dirty=true` | manifest |
| binary_sha256 | `483d38f27c00f6755b57b186ca4c3f0c061bfa883cb28e88aad7f323fa22dd4f` | manifest |
| ref_source / settlement_mode | `synthetic-usd` / `gamma` | `shadow_status.json` |
| stake / virtual_max_loss | `1.00` USDC / `2.00` USDC | status |

### 2.2 行情与预热状态 `[已实测]`
| 项 | 值 |
|---|---|
| `ws_book_connected` | `true` |
| `ws_ref_connected` | `true` |
| `warmed_up` | `true` |
| `warmup_windows` | `12` |
| `windows_observed` | `66` |
| 当前窗口 slug | `btc-updown-5m-1797278700` |

### 2.3 决策 / 成交 / 结算计数（远端 status 轨道）`[已实测]`
| 轨道 | signals | filled | no_match | wins | losses | pending | net_pnl_usdc |
|---|---:|---:|---:|---:|---:|---:|---:|
| 1000ms | 10 | 8 | 2 | 7 | 0 | 1 | `1.556010` |
| 250ms | 10 | 10 | 0 | 9 | 0 | 1 | `2.603819` |

`recent_trades` 共 10 条：**9 条已结算**，1 条窗口 `1797278400` 尚未结算（`settled=false`，两条轨道均 filled，`net_pnl=null`）。

### 2.4 日志健康（12 小时窗口）`[已实测]`
| 计数 | 值 |
|---|---:|
| `ERROR` 行 | `0` |
| `WARN` 行 | `499` |
| 含 `connected` 子串行 | `1381` |

> 说明：`connected` 为子串匹配，含周期性 book 复位重连；`disconnected` 字样在本轮远端日志中未匹配到（措辞与早期快照不同），不据此断言零断连。book WS 历史上观察到周期性 reset 并自恢复；ref WS 无断连记录。`[未验证]`：12h 内每条重连的精确起止时刻与最长断连时长，本轮未逐条回捞。

### 2.5 六分类归因
| 候选分类 | 是否成立 | 依据 |
|---|---|---|
| 没有市场数据 | **否** | book/ref WS 均 connected，`windows_observed=66`，行情通道在线 |
| 正常预热中 | **否** | `warmed_up=true`，`warmup_windows=12`，已越过预热阶段 |
| 已有决策但没有模拟成交 | **否** | 两轨道均有 filled 记录（1000ms 8 / 250ms 10） |
| 已有成交但没有结算 | **否** | `recent_trades` 中 9 条已结算；仅最新 1 条待结算，属正常在途 |
| **已产生记录但本地尚未同步** | **是** | 远端记录链路健康、0 ERROR；本地镜像此前停留在旧快照，差距来自本地未拉取，而非生产端未生成 |
| 记录生成链路故障 | **否** | 服务 active、无重启、无 ERROR、state/status 文件持续更新 |

**结论 `[已实测]`：问题不在生产端缺数据，而在本地镜像未及时同步；记录生成链路未故障。** Desktop 之前为空不能作为生产端无数据的依据。

### 2.6 准入拒绝原因 `[部分未验证]`
- 本轮 fresh 回捞到的 12h 准入 episode 日志以 `silence`、`l1_gap` 为主要 reason（按腿/episode 逐条记录）。
- 更早快照（19:46 CST）的聚合拒绝原因计数：`price_band 112`、`book_health 44`、`edge 34`、`socket_down 24`、`warmup 15`、`fidelity 12`、`silence 2`、`l1_gap 1`。**该组数字来自前一时刻快照，本轮未在 fresh 窗口复核，标记 `[未验证]`。**

---

## 3. 本地同步前后记录计数对照 `[已实测]`

### 3.1 本地正式镜像路径
`D:\dev\projects\deep-prediction\data\local-shadow\`（锚定已解析数据根，不依赖启动 CWD；见 `desktop/src/state.rs::resolve_shadow_mirror`）。

### 3.2 时间线与计数
| 时刻 (UTC) | 动作 | record_count | trades_file | previous_good_at | 备注 |
|---|---|---:|---|---|---|
| `2026-12-14 17:02:24` | 更早一次本地快照 | 0 | 否 | — | 3 窗口、0 成交的旧缓存 |
| `2026-12-14 19:49:31` | 既有 CLI `sync-shadow` 拉取并三哈希发布 | 8 | 是 | `17:02:24` | 首次把生产 run 发布到正式镜像 |
| `2026-12-14 20:06:06` | Desktop 内一键同步（按钮路径） | 9 | 是 | `19:49:31` | 成功后自动重解析镜像，cohort 刷新到 9 条 |

当前本地 `sync-manifest.json`（发布后实测）：
```json
{
  "updated_at": "2026-12-14T20:06:06.946069800+00:00",
  "runs": {
    "20261214-144804-082badaa045b": {
      "run_id": "20261214-144804-082badaa045b",
      "status": "synced",
      "last_synced_at": "2026-12-14T20:06:06.946041900+00:00",
      "previous_good_at": "2026-12-14T19:49:31.099953900+00:00",
      "record_count": 9,
      "last_record_time": "2026-12-14T19:59:00.933+00:00",
      "manifest_started_at": "2026-12-14T14:48:04.706+00:00",
      "strategy_version": "twap-fair-d37198606cb5",
      "config_hash": "1417bdb18b60",
      "error": null,
      "trades_file_present": true
    }
  }
}
```
本地 `shadow_trades.jsonl` 行数：**9**（与远端已结算快照一致；待结算的第 10 条尚未写入 jsonl）。

### 3.3 同步后 Desktop cohort（实测截图读数）`[已实测]`
| 指标 | 值 |
|---|---|
| 新版记录 | 9 条 |
| Settled / Pending | 9 / 0 |
| UP / DOWN | 2 / 7 |
| Side → Winner | 9 胜 / 0 负 |
| direction_agree | 9 是 / 0 否 |
| 250ms Filled / No match / Wins | 9 / 0 / 9 |
| 1000ms Filled / No match / Wins | 7 / 2 / 7 |

> 远端 status 轨道 1000ms filled=8、250ms filled=10，比 cohort 各多 1：差额即那条**待结算**记录（未进 `shadow_trades.jsonl`）。cohort 只统计已结算快照，与文件口径一致，不是丢单。

---

## 4. B. Desktop 一键同步按钮实现 `[已实测]`

### 4.1 界面位置与既有布局保留
- 按钮落在 Shadow 页 header 的 `page_action` 区，与既有「刷新」并排；**未改动** Shadow 汇总、图表、成交表格布局。
- 按钮三态：运行中 `btn_disabled("同步中…")`；在线 `btn_primary("立即同步")`；离线不渲染（`None`）。
- body 仅保留一行紧凑 hint：`生产同步 · <状态> · run <id> · <条数> 条 · 上次成功 <时间>[ · 原因：<失败分类>]`。

### 4.2 同步编排（只读 → staging → 校验 → 发布）
源码：`desktop/src/shadow_sync_action.rs`
1. `ssh`（BatchMode、ConnectTimeout=10、ServerAliveInterval=20）在远端 `ls -1 /var/lib/deep-prediction-shadow/runs`，按 run_id 字典序选最新合法 id（`YYYYMMDD-HHMMSS-<12hex>` 校验，拒绝 `.bak`、`manifest.json` 等垃圾条目）。
2. `scp -r <user@host:remote/run> <本地 landing>` 拉到临时目录 `%TEMP%\deep-prediction-shadow-pull\runs\`；拉取前清理上一次中断的残留副本。landing 与已发布镜像隔离，中断/被拒的副本不会看起来像完整 run。
3. 调 core `shadow_sync::sync_run(本地 landing, &MirrorLayout, None)` 做三哈希校验与原子发布；任何校验失败都保留上一份已发布 run，未通过校验的候选不进入当前统计。
4. 成功后在 `poll_jobs` 分支自动 `refresh_shadow_ledger()` 重解析镜像，cohort 无需手动刷新即更新；失败记错误日志并保留 last-good。

### 4.3 安全与隔离
- 复用系统 `ssh`/`scp`（`C:\Windows\System32\OpenSSH\`）与既有 SSH 配置/密钥；**不嵌入密码或私钥**，日志不打印凭据。
- 源端只读：发现与拉取均为读操作；远端不执行写、不重启、不部署。
- 不连 Live 交易路径；同步失败保留 last-good；新 run 校验失败时不展示旧 run 收益冒充最新。
- 无后台常驻服务、无自动轮询；同步由用户单次点击触发。

### 4.4 状态机与失败分类
运行阶段标签：`正在连接生产 VPS` → `正在获取运行记录` → `正在校验三哈希并发布`。
失败分类（`classify_process_failure`）：
- 认证失败：`permission denied` / `publickey` / `authentication failed` / `no authentication method` → 「认证失败：SSH 拒绝了本机密钥/凭据…」
- 源端不可达：`timed out` / `connection refused` / `could not resolve` / `no route to host` / `network is unreachable` → 「源端不可达：连接生产 VPS 超时或被拒绝」
- 退出码 127：「远端命令不可用…」
- 其余：stderr 原文或退出码。

### 4.5 单飞与离线闸
- 单飞：`Job<T>::can_start()` 防双击并发第二个 pull；运行中按钮置灰。
- 离线闸：`refresh_shadow_sync()` 先过 `production_probe_allowed()`（与既有 `refresh_vps` 同口径）；离线模式拒绝一切生产网络动作并记 Warn。
- 镜像根：`state::resolve_shadow_mirror()`，未设 `DEEP_PREDICTION_SHADOW_MIRROR` 时取 `<已解析数据根>/local-shadow`，与启动 CWD 无关。

### 4.6 零成交兼容
`validate_run` 仅对 `status=="running"` 且缺 trades 文件的 run 放行（记 0 条、`trades_file_present=false`）；`finished`/`crashed` 无记录仍 fail-closed。离线单测 `a_zero_trade_running_run_publishes_without_fabricated_records` 覆盖。

---

## 5. C. 离线测试覆盖矩阵 `[已实测]`

### 5.1 本轮新增/相关离线测试
`desktop/src/shadow_sync_action.rs::tests`（6 个）：
| 测试 | 覆盖场景 |
|---|---|
| `pick_latest_run_orders_by_timestamp_id` | 最新 run 按时间戳排序选择 |
| `pick_latest_run_rejects_garbage_entries` | 拒绝垃圾目录名，只认合法 run_id |
| `classify_auth_failure_is_distinct_from_unreachable` | 认证失败与不可达分类可区分、不混淆 |
| `a_validated_run_publishes_with_record_count` | 有成交 run 校验通过并发布，计数正确 |
| `a_zero_trade_running_run_publishes_without_fabricated_records` | 零成交 running run 放行，不伪造记录 |
| `an_incomplete_run_fails_closed_and_keeps_last_good` | 远端文件不完整 fail-closed，保留旧 good run，候选不落地 |

既有相关测试（仍通过）：`shadow_ledger::newer_failed_run_blocks_old_run_from_current_stats`（新 run 失败阻断旧统计进入当前视图）；`state::shadow_mirror_is_anchored_to_the_resolved_data_root`（镜像锚定数据根、不依赖 CWD）。

### 5.2 工单九类场景映射
| 工单场景 | 证据 |
|---|---|
| 新 run 成功同步 | 单测 `a_validated_run_publishes_with_record_count` + 实测 `sync-success.png` |
| 零成交 run | 单测 `a_zero_trade_running_run_publishes_without_fabricated_records` |
| 有成交 run | 单测 `a_validated_run_publishes_with_record_count` + 实测成功态 cohort |
| 源端不可达 | 单测分类 `classify_auth_failure_is_distinct_from_unreachable` + 实测 `sync-failure-unreachable.png`（受控目标 `root@127.0.0.1:1`，未触生产） |
| 认证失败 | 单测分类断言（`Permission denied (publickey,password)` → 认证失败前缀） |
| 远端文件不完整 | 单测 `an_incomplete_run_fails_closed_and_keeps_last_good` |
| 新 run 同步失败阻断旧统计 | 既有 `newer_failed_run_blocks_old_run_from_current_stats` + 失败保留 last-good 单测 |
| 连续点击保护 | `Job::can_start()` 单飞 + 运行中置灰（实测成功态按钮恢复可点；并发第二个 pull 由单飞拦截） |
| 成功后自动刷新 | 实测成功态 cohort 从 8 刷新到 9；`poll_jobs` 成功分支调 `refresh_shadow_ledger()` |

### 5.3 测试运行结果 `[已实测]`
| 套件 | 结果 | 日志 |
|---|---|---|
| Desktop `cargo test --bin deep-prediction-desktop` | **170 passed / 0 failed / 1 ignored**（0.93s） | `logs/desktop-test.log` |
| Core `cargo test --lib` | **842 passed / 0 failed / 7 ignored**（37.95s） | `logs/core-test.log` |

> 认证失败、远端文件不完整两类未在本轮 GUI 实测；由离线单测在分类与校验/发布边界覆盖。标记 `[未验证]`：真实生产 SSH 拒绝（密钥未授权）现场。

---

## 6. Release 二进制指纹 `[已实测]`

- 路径：`D:\dev\projects\deep-prediction\desktop\target\release\deep-prediction-desktop.exe`
- Size：`28,183,552` 字节
- SHA256（小写）：
  `18fb199ce5f242ba4f67da5e85e594f892a795f9be4fd679c68c2d47e44f64c9`
- PE 头：PE 签名 `0x4550`；Machine `0x8664`（x64）；Optional Magic `0x20B`（PE32+）。

> 本指纹对应本轮最终 Release；任何源码改动后必须重算，不得沿用本值。

---

## 7. 源码清单与哈希 `[已实测]`

| 文件 | 角色 | 字节 | SHA256 |
|---|---|---:|---|
| `desktop/src/shadow_sync_action.rs` | 本轮新增：同步编排、SSH/SCP 构造、失败分类、单测 | 13,927 | `33666b6211f8bddf6530e069a5f02abbf7ed8666812eed4d1214d7b8a4772da2` |
| `desktop/src/main.rs` | 改动：`shadow_sync: Job<SyncOutcome>` 字段、`Job::idle()` 构造、`refresh_shadow_sync()`、`poll_jobs` 成功/失败分支、header 三态按钮 | 89,199 | `1b1003ec08dc938159594df2ba951410c6350bfc81740fd9db9d0befa6487306` |
| `desktop/src/views_shadow.rs` | 改动：Shadow 页紧凑同步 hint 行（状态/run/条数/上次成功/原因） | 40,402 | `4e733d0a0d0b787df961e2e8007419fb7e4e984f46b2c17484bf4b8b94c21c16` |
| `crates/core/src/shadow_sync.rs` | 既有复用：`MirrorLayout`/`SyncRecord`/`sync_run` 三哈希校验与原子发布（本轮未改） | 34,604 | `e58b9c3fff379f14592f3d7ca078ba978eeec07f26eb3a402e8c7e384217ea9d` |
| `crates/core/src/vps_monitor.rs` | 既有复用：`SshTarget::from_env()`（本轮未改） | 111,270 | `3f9045a0a1cf86f683b2dddb16ed82101dbac41e58b6ec898e8b3c44cfddfc7b` |

---

## 8. Git 工作区状态 `[已实测]`

- HEAD：`af7eaa08c3b99247fe9927ec971bd3ed86daee04`；branch `main`；`origin/main...main` = `0  34`（远端落后 34，本地无落后）。
- 工作区存在**大量既有未提交改动**（多轮累积），本轮改动须与之区分，不混入既有脏改动一并提交。
- 本轮相关路径短状态：
  ```
   M crates/core/src/vps_monitor.rs
   M desktop/src/main.rs
  ?? crates/core/src/shadow_sync.rs
  ?? desktop/src/shadow_sync_action.rs
  ?? desktop/src/views_shadow.rs
  ```
- 本轮**未**执行 `git add` / `commit` / `push` 主项目仓库；证据仅进入本证据仓库。

---

## 9. 数据来源与真实性声明 `[已实测]`

- **真实生产脱敏镜像**：本地 `data/local-shadow/runs/20261214-144804-082badaa045b/` 来自生产 VPS 只读拉取；run_id、manifest、state、status、trades 均为生产记录（脱敏：无交易密钥/凭据/账户私钥）。
- **合成测试数据**：离线单测使用临时目录内手工构造的 manifest/state/status/trades fixture，仅用于校验发布、零成交与 fail-closed 边界；**未**冒充真实生产数据进入 GUI 统计。
- 失败态截图使用受控不可达目标 `root@127.0.0.1:1`（仅该测试实例环境变量生效），不触生产；界面上保留的 cohort 是上一份已发布 good run（last-good），不是失败候选。
- 三张截图均为真实 GPUI 窗口 PrintWindow 捕获（2182×1406，DPI 144 / scale 1.5），非 HTML 模拟、非拼图替代关键页面。

---

## 10. 范围限制遵守核对 `[已实测]`

| 禁令 | 本轮是否触碰 |
|---|---|
| 重启 / 停止 `dp-shadow` | 否 |
| 修改生产配置 | 否 |
| 部署新二进制到生产 | 否 |
| 启动 Live / 连接交易路径 | 否 |
| 修改 Kill Switch | 否 |
| 加载交易凭据 / 下单 | 否 |
| 改策略、信号、成交价、手续费、PnL 公式 | 否 |
| 删除 / 覆盖旧账本 | 否 |
| 建后台常驻同步服务 / 加 MCP | 否 |
| add/commit/push 主项目 | 否（仅提交证据仓库） |

---

## 11. 未验证 / 遗留事项

- `[未验证]` 真实 SSH 认证拒绝（密钥未授权）现场；分类由单测断言。
- `[未验证]` 12h 内每条 WS 重连的起止时刻与最长断连时长；本轮只取了聚合计数。
- `[未验证]` 更早快照的准入拒绝聚合原因（price_band/book_health/…）在 fresh 窗口是否仍成立。
- 既有展示层遗留（本轮未授权修）：阻断页「重新读取账本」按钮与「来源:」行文字重叠；阻断长句右侧尾部裁切、无横向滚动；A 页 binary 哈希前缀截断。
- 本任务完成后停止，等待主控验收。
