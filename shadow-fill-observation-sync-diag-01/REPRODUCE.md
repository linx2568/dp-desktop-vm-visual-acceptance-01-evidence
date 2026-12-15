# REPRODUCE.md — DP-DESKTOP-FILL-OBSERVATION-DIAG-01 复算方法

## 1. 代码与构建身份

- 主仓库 HEAD（只读 `git rev-parse HEAD`）: `af7eaa08c3b99247fe9927ec971bd3ed86daee04`，分支 `main`， ahead 34 / behind 0。工作树存在既有改动，本轮未 add / commit / push。
- 生产 Shadow 二进制 SHA256: `91ac0ee31a84e82354ab1a10293742977c8f8ffe33a0f7ad87f6114465782dcc`（来自 mirror `manifest.json`，与生产部署指纹核对一致）。
- 复现用 Desktop Release EXE:
  `<repo>\desktop\target\release\deep-prediction-desktop.exe`
  SHA256 `c8f892a5837de78a1ae097cc3b192a47492e38e6c629833ff8b50c2cb55197ac`，28,410,880 B。
- 运行环境: Windows 11, pwsh 7.6.4, DPI 144 (scale 1.5)。

## 2. 数据位置（本地）

- mirror: `<repo>\data\local-shadow\runs\20261214-225644-48cd59c652e4\`
- SCP 暂存（landing）: `<local-temp>\deep-prediction-shadow-pull\runs\20261214-225644-48cd59c652e4\`
- 同步清单: `<repo>\data\local-shadow\sync-manifest.json`
- VPS 侧为只读 SSH 探测（ls / sha256sum / wc -l），端点身份不在本证据包内。

## 3. 复算步骤（只读）

1. 核对 EXE 身份:
   - 枚举运行进程路径与 PID；对磁盘 EXE 计算 SHA256（见 `DESKTOP_RUNTIME.txt`）。
2. 三侧文件比对:
   - 对 VPS（只读探测）、landing、mirror 各文件记录 bytes / lines / SHA256，结果写入 `RUN_SYNC_AUDIT.csv`。
   - 可重跑: `pwsh -NoProfile -File scripts\build-artifacts.ps1`（只读 mirror + landing，不触达 VPS）。
3. 关联键跟踪:
   - 解析 mirror 账本 `shadow_trades.jsonl` 最新两条；在 landing sidecar 按 `(slug, track_id)` 检索五时点记录，逐条落 `SELECTED_TRACK_TRACE.csv`。
4. 代码链路核对（源码只读）:
   - 写入端: `crates/core/src/shadow_fill_observation.rs`（slug / run_id / track_id 字段与填充位置）。
   - 同步发布: `crates/core/src/shadow_sync.rs`（REQUIRED_FILES、trades 可选复制、原子发布；无 observations 分支）。
   - 同步编排: `desktop/src/shadow_sync_action.rs`（scp -r 递归拉取 landing → sync_run 发布）。
   - 读取端: `desktop/src/shadow_ledger.rs`（observations_path、attach_observations、分组键）、`desktop/src/main.rs`（文件存在性判断）、`desktop/src/views_shadow.rs`（空集合渲染文案）。
5. GUI 复现:
   - 启动 Release EXE（本地真实 mirror，未指 fixture），在 Shadow 页选中目标 run，打开最新成交详情。
   - 窗口捕获: `scripts\capture-window.ps1 -ProcId <pid> -Out <png>`（PrintWindow flag 3 + DPI 缩放；独立 helper 进程，调用方控制超时）。
   - 截图见 `GUI_EVIDENCE\`。

## 4. 复算口径与边界

- 行数以 `wc -l` 口径（JSONL 每行一条记录）；空文件不计行。
- 哈希为 SHA256，十六进制小写；`MISSING` 表示该侧文件不存在。
- landing 是 16:29 拉取快照，晚于该时点的 VPS 写入不在 landing 中；两文件哈希不同属正常，损坏判定以三侧结构与已复制文件哈希一致性为准。
- 本复现不重算生产观察完整率 / 分级；该口径见前轮 ACCEPT-01 与 ERRATA-01 报告。
- 未使用 MOCK fixture；未清理缓存或 mirror；未重启生产服务。

