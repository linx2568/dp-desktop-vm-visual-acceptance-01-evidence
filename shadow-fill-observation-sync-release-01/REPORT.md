# DP-DESKTOP-FILL-OBSERVATION-SYNC-RELEASE-01 — 正式 EXE 更新报告

## 结论

已将 FIX-01 验收通过的 RC 逐字节提升为正式 Windows Desktop EXE。替换前 RC 与正式 EXE
哈希/大小双复核，旧版本完整备份；替换后正式 EXE 哈希与 RC 一致，并从正式路径启动真实生产
mirror 数据完成 GUI 验收。本轮仅本地 Windows Desktop，未触碰生产 VPS。

## 更新前后指纹

| 项 | 路径（公开归档已脱敏） | 大小 (bytes) | SHA256 | mtime |
| --- | --- | --- | --- | --- |
| 更新前正式 EXE | `<repo>\desktop\target\release\deep-prediction-desktop.exe` | 28,410,880 | `c8f892a5837de78a1ae097cc3b192a47492e38e6c629833ff8b50c2cb55197ac` | 2026-12-15 06:54:22 |
| 旧 EXE 备份 | `<repo>\desktop\target\release\backup\deep-prediction-desktop.exe.bak-20261215-065422` | 28,410,880 | `c8f892a5837de78a1ae097cc3b192a47492e38e6c629833ff8b50c2cb55197ac` | 2026-12-15 06:54:22 |
| 候选 RC 源 | `<local-temp>\dp-fix01-rc-target\release\deep-prediction-desktop.exe` | 28,433,920 | `00c10ce95ec4fbf42418178395797ef4a64cfe6e9bfe61b888f8045c23c39dd3` | 2026-12-15 18:00:07 |
| 更新后正式 EXE | `<repo>\desktop\target\release\deep-prediction-desktop.exe` | 28,433,920 | `00c10ce95ec4fbf42418178395797ef4a64cfe6e9bfe61b888f8045c23c39dd3` | 2026-12-15 18:00:07 |

运行进程：PID 26672，路径为正式 EXE 目录，进程内文件哈希 `00c10ce9…39dd3`、大小 28,433,920，
启动时间 2026-12-15 18:19:15，从正式路径启动（非 RC 临时目录）。

## 替换流程（三哈希夹逼 + 原子发布）

1. 更新前盘点：无运行中 Desktop 进程；无快捷方式指向该 EXE；记录旧 EXE 哈希/大小/mtime。
2. 复制旧 EXE 到备份目录，备份哈希复核为 `c8f892a5…197ac`，与旧正式一致。
3. RC 复制到正式目录临时文件 `deep-prediction-desktop.exe.new`，临时文件哈希复核与 RC 一致。
4. 原子替换正式 EXE；替换后复核正式 EXE 哈希 `00c10ce9…39dd3`、大小 28,433,920；临时文件已消费。
5. 未修改 Desktop 配置、local mirror、SSH 配置及任何历史数据。

## GUI 验收结果（正式 EXE + 真实生产 mirror）

- 当前 run：`20261214-225644-48cd59c652e4`（本地 mirror 最新；无更新的合法 run）。
- Sidecar 与 manifest 一致：340,838 B / 385 行 / `f7ddf98f92e1e19f59e5faf9c490d45c1220043ba7e56c9282e1e13e08e507f7`。
- 两条抽样成交的 250ms / 1000ms 轨道均显示 T0、+250ms、+1s、+3s、+10s 五时点。
- Blind 盘口过期、代次变化（GENERATION_MISMATCH）原样展示；未隐藏整组、未插值、未伪造。
- 成交价、手续费、PnL 与账本及 FIX-01 trace 一致，未发生变化。
- 旧 run（无 sidecar）manifest 标 `absent`，读侧“源端无观察文件”，未误判为同步失败。
- 明细与逐时点对照见 `GUI_TRACE_VERIFY.md`；截图见 `GUI_EVIDENCE/`。

## 失败与回滚

本轮未触发回滚条件（哈希匹配、正常启动、生产 run 数据正常显示、无发布异常、数据/配置未变）。
如需回滚：以备份 `…\backup\deep-prediction-desktop.exe.bak-20261215-065422` 覆盖正式 EXE，
复核哈希回到 `c8f892a5837de78a1ae097cc3b192a47492e38e6c629833ff8b50c2cb55197ac`。

## 红线遵守

- 未修改生产 VPS；未重启或替换 Shadow 服务；未启用 dp-live；未解除 Kill Switch；未加载交易凭据；未下单/撤单。
- 未修改策略、PnL、手续费、结算逻辑；未提交或推送主项目。
- 未删除 mirror、缓存、旧 EXE 或历史数据；未清理缓存掩盖问题。
- debug 构建产物未触碰（见 `DESKTOP_RUNTIME.txt`）。

## 交付物

- `REPORT.md`（本报告）
- `DESKTOP_RUNTIME.txt`（EXE / 备份 / 进程指纹）
- `SYNC_AUDIT.csv`（run 文件大小、行数、哈希、manifest 状态）
- `GUI_TRACE_VERIFY.md`（两轨五时点对照与未改动项核对）
- `REPRODUCE.md`（提升与验收复现步骤、源码指针、边界）
- `GUI_EVIDENCE/`（5 张正式 EXE 真实 GUI 截图）
- `SHA256SUMS`（以上交付物哈希清单）
