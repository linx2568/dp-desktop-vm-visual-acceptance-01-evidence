# REPRODUCE.md — DP-SHADOW-FILL-FIDELITY-ACCEPT-01 复算方法

## 1. 代码与数据版本

| 项 | 值 |
|---|---|
| 仓库 | `D:\dev\projects\deep-prediction`（`main`，HEAD `af7eaa08c3b99247fe9927ec971bd3ed86daee04`） |
| 工作树 | 审计前即存在既有未提交改动（`M AGENTS.md`、`crates/cli/src/exec_cmd.rs`、`crates/cli/src/main.rs`、`crates/core/src/admission.rs` 等）；本审计未修改、未提交 |
| 生产 run | `20261214-225644-48cd59c652e4` |
| 生产二进制 SHA256 | `91ac0ee31a84e82354ab1a10293742977c8f8ffe33a0f7ad87f6114465782dcc`（manifest 记录） |
| 审计脚本 | PowerShell 7（pwsh 7.6.4），`[decimal]` 复算，HalfEven 6dp；不依赖 Python |

## 2. 源码口径（阈值与公式，审计前先读码确认）

| 口径 | 源码位置 |
|---|---|
| 成交后观察偏移 `[250,1000,3000,10000]` ms | `crates/core/src/shadow_fill_observation.rs:26` `OBSERVATION_OFFSETS_MS` |
| LATE 阈值 `>50ms` | `shadow_fill_observation.rs:31` `LATE_THRESHOLD_MS`；判定 `:270` |
| Stale 判定 `book_age > max_book_stale_ms`（默认 5000ms） | `shadow_fill_observation.rs:269`；默认值 `crates/core/src/shadow.rs:2464` |
| 状态优先级 Blind/Stale → GenMismatch → Late → Captured | `shadow_fill_observation.rs:272–280` |
| Generation mismatch 判定 | `shadow_fill_observation.rs:264–267` |
| Spread = ask − bid（Decimal） | `shadow_fill_observation.rs:257–260` |
| T0 构造（offset 0，target=t0_sample_ms） | `shadow_fill_observation.rs:389–426` |
| 金额公式 | `shadow.rs:2803–2831`；费用 `fees.rs:159–165` `taker_fee` |
| Observation 注册于成交判定之后；sidecar 独立文件 | `shadow.rs:5519` 起；文件名 `shadow.rs:60` |

金额复算公式（stake=1.00，rate=0.05，share 6dp HalfEven）：

```
gross      = Round6(stake / entry)
fee_shares = gross · rate · (1 − p)
net        = Round6(gross − fee_shares)
notional   = min(Round6(gross · p), stake)
fee_usdc   = gross · rate · p · (1 − p)
PnL(win)   = net − notional
PnL(lose)  = 0 − notional
```

## 3. 输入获取（只读）

生产目录：`/var/lib/deep-prediction-shadow/runs/20261214-225644-48cd59c652e4/`

```powershell
# 主机/账号/端口按内部运维记录填写，不在本公开证据包中记录敏感连接信息
$env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
$run = '20261214-225644-48cd59c652e4'
$dst = '<audit_dir>\inputs'
$remote = '<vps-ssh-user>@<vps-ssh-host>'   # 内部记录，公开包已脱敏
$remoteDir = "/var/lib/deep-prediction-shadow/runs/$run"
foreach ($f in 'manifest.json','shadow_trades.jsonl','shadow_fill_observations.jsonl','shadow_state.json','shadow_status.json') {
  scp -o BatchMode=yes -P <vps-ssh-port> "${remote}:${remoteDir}/$f" "$dst\"
}
```

双端哈希核对（VPS 端 `sha256sum`，本地 `Get-FileHash -Algorithm SHA256`）。审计快照哈希见 `REPORT.md` B.2。`shadow_state.json` / `shadow_status.json` 为实时可变快照，哈希漂移正常；账本类文件必须逐字节一致。

> 若 observations 已继续追加，先比对 VPS 与本地行数/哈希；不一致则重新拉取后再复跑，避免审计旧快照。

## 4. 复算命令

```powershell
$aud = '<audit_dir>'
pwsh -NoProfile -File "$aud\scripts\audit.ps1"            # 解析、证据对照、金额复算、分级 -> audit_raw.json / SUMMARY.json
pwsh -NoProfile -File "$aud\scripts\generate-deliverables.ps1"  # -> TRACK_AUDIT.csv / ANOMALIES.md
```

- `audit.ps1`：按 `slug|window_start_ms|track_id` 关联 trade track 与 observation 链；T0 对照 evidence；成交后点逐字段核对身份、价格、尺寸、spread、generation、延迟与状态标记；金额复算；输出 `audit_raw.json` 与 `SUMMARY.json`。
- `generate-deliverables.ps1`：从 `audit_raw.json` 生成 `TRACK_AUDIT.csv`（含 PENDING 行）与 `ANOMALIES.md`。
- 未落入账本的 observation 链（PENDING）单独分组，不计入 A/B/C/D。

## 5. 分级口径（工单第七节）

- **A**：T0 可追溯（采样时刻/ask/generation/token 前缀一致）、身份一致、双侧价格有效、同源同时钟、无关键字段缺失、金额复算通过。
- **B**：T0 可信；后续点因 STALE/Blind、GENERATION_MISMATCH、单边盘口等明确原因降级。
- **C**：交叉盘口/不可能值、身份错配、generation 处理错误、时间错误、spread 或金额计算错误、关联冲突。
- **D**：数据不足以证明 T0 采样、盘口身份、行情质量或成交价可信。
- **PENDING**：sidecar 已写但账本行/evidence 尚未写入；T0 暂不可对照。

## 6. 复算结果快照（本审计）

- trades 27；filled tracks 54（250ms 27 / 1000ms 27）；observations 280；T0 56。
- 分级：A 43 / B 10 / C 1 / D 0；PENDING 2 track（1 链）。
- 金额复算 54/54 通过；evidence E2 54/54；T0 evidence 对照 54/54 一致。
- 成交后点（已结算 216）：CAPTURED 181、LATE 18、STALE 6、GENMISMATCH 11。
- 延迟：p50=3ms、p90=111ms、p99=499ms、max=789ms。

## 7. 环境注意事项

- Windows 下 pwsh 每次新 shell 可能缺 `git`/`ssh` PATH，需先重置 Machine+User PATH（见第 3 节命令）。
- 审计全程只读生产；未执行任何 `systemctl restart`、`enable`、凭据加载或下单动作。
- 本工单未授权公开上传证据；产物保留在本地审计目录，是否归档证据仓库由主控另行批准。
