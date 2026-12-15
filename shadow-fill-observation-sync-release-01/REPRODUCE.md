# REPRODUCE.md — Release 提升与验收复现说明

## 范围

本地 Windows Desktop EXE 的正式提升：把 FIX-01 已验收 RC 逐字节替换为正式 EXE，
并在真实本地生产 mirror 上做只读 GUI 验收。不涉及生产 VPS、Shadow 服务、交易凭据或下单。

## 版本基线

- 主仓库 HEAD：`af7eaa08c3b99247fe9927ec971bd3ed86daee04`（branch `main`，ahead 34 / behind 0）。
- FIX-01 源码改动（未提交主仓库，工作树保留）：
  - `crates/core/src/shadow_sync.rs`：sidecar 三哈希夹逼复制、manifest sidecar 元数据、向后兼容读取。
  - `desktop/src/shadow_ledger.rs`：观察 feed 分级状态与纯函数分类。
  - `desktop/src/views_shadow.rs`：分级空态文案，降级状态不隐藏整组。
  - `desktop/src/main.rs`：观测文件存在/可读/哈希判定与挂载行数写入。
- RC 二进制由 FIX-01 独立临时 target 目录 release 构建；本轮正式提升未重新编译。

## 提升步骤（只读核对 + 原子替换）

1. 盘点：确认无运行中的 Desktop 进程；记录旧正式 EXE 哈希、大小、mtime；确认无快捷方式指向。
2. 备份：复制旧正式 EXE 到 `release/backup/`，单独计算备份 SHA256 并与旧正式一致。
3. 复制：RC 复制到正式目录临时文件 `deep-prediction-desktop.exe.new`，重算临时文件哈希与大小，
   与 RC 源一致才继续；不一致则停止、保留 last-good。
4. 原子替换：`Move-Item -Force` 覆盖正式 EXE；替换后复核正式 EXE 哈希与大小。
5. 启动：从正式 EXE 路径启动（不从 RC 临时目录），读取进程路径与进程内文件哈希。

## GUI 验收步骤（真实 mirror，非 fixture）

1. Shadow 页确认最新 run `20261214-225644-48cd59c652e4`。
2. 核对 sidecar：本地 `shadow_fill_observations.jsonl` 字节数、行数、SHA256 与 sync manifest
   （`observations_record_count` / `observations_size_bytes` / `observations_sha256` /
   `observations_sync_status`）一致。
3. 打开两条抽样成交：`btc-updown-5m-1797322200`（UP）、`btc-updown-5m-1797321900`（DOWN）。
4. 分别核对 250ms / 1000ms 轨道 T0、+250ms、+1s、+3s、+10s 五时点；降级状态（Blind 盘口过期、
   代次变化）原样展示，不断言缺失盘口价格，不插值、不伪造。
5. 核对成交价、手续费、净 PnL 与账本一致；旧无 sidecar run 归入“源端无观察文件”。

## 测试与既有证据

- FIX-01 回归：core `shadow_sync` 21 passed、core 全量 858 passed / 7 ignored；
  desktop 177 passed / 1 ignored；release gate 通过（1,187,018 行、7 窗、parity 1,183,794 桶一致）。
- 本轮为字节级提升，未重跑编译与单测；单元/集成测试证据见 FIX-01 本地交付包
  `TEST_RESULTS.md`（未在本归档重复提交全量生产账本或 sidecar 原始文件）。

## 边界与禁止项

- 未修改生产 VPS；未重启/替换 Shadow 服务；未启用 dp-live；未解除 Kill Switch；
  未加载交易凭据；未下单/撤单；未改策略、价格、手续费、PnL、结算逻辑。
- 未提交或推送主项目；未删除 mirror、缓存、旧 EXE 或历史数据；未清理缓存掩盖问题。
- 本归档不含完整生产账本与完整 observations sidecar；仅保留两条抽样成交的最小对照样本。
