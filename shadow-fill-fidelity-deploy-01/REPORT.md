# DP-SHADOW-FILL-FIDELITY-DEPLOY-01 — 生产部署报告

- 工单：DP-SHADOW-FILL-FIDELITY-DEPLOY-01（主控授权正式生产部署）
- 结论：**Shadow 观察功能已部署上线，服务 active/running，未启用 Live，Kill Switch 仍 engaged。**
- 真实成交后五时点观察：**尚待首笔真实 Filled 样本验证**（新 run 仍在 warmup，截止报告时 0 成交、0 观察记录，未伪造任何样本）。
- 报告时间：2026-12-15T07:05:49+08:00
- 已核验快照 commit：`128977cb450ae4b4234bd7129cb274dd928f8022`（全部文件 HTTP 200，产物哈希与 SHA256SUMS 一致）
- 注意：Raw / CDN **不支持目录列表**，直接打开目录基址会 404；必须打开下面的**完整文件链接**。
- 完整文件链接（三通道，任选其一，内容一致）：

  | 文件 | GitHub Raw | jsDelivr 镜像 | GitHub 页面 |
  |---|---|---|---|
  | REPORT.md | https://raw.githubusercontent.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/main/shadow-fill-fidelity-deploy-01/REPORT.md | https://cdn.jsdelivr.net/gh/linx2568/dp-desktop-vm-visual-acceptance-01-evidence@main/shadow-fill-fidelity-deploy-01/REPORT.md | https://github.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/blob/main/shadow-fill-fidelity-deploy-01/REPORT.md |
  | MANIFEST.json | https://raw.githubusercontent.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/main/shadow-fill-fidelity-deploy-01/MANIFEST.json | https://cdn.jsdelivr.net/gh/linx2568/dp-desktop-vm-visual-acceptance-01-evidence@main/shadow-fill-fidelity-deploy-01/MANIFEST.json | https://github.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/blob/main/shadow-fill-fidelity-deploy-01/MANIFEST.json |
  | SHA256SUMS | https://raw.githubusercontent.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/main/shadow-fill-fidelity-deploy-01/SHA256SUMS | https://cdn.jsdelivr.net/gh/linx2568/dp-desktop-vm-visual-acceptance-01-evidence@main/shadow-fill-fidelity-deploy-01/SHA256SUMS | https://github.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/blob/main/shadow-fill-fidelity-deploy-01/SHA256SUMS |

- 说明：文档在 docs commit 上，仅含产物的 commit `688b9db` 不含 REPORT/MANIFEST/SHA256SUMS，取该 commit 会 404；不可作为文档基准。产物文件以本报告 SHA256SUMS 中的哈希为准，不依赖 commit 指针。

标记约定：`[已实测]` 本轮在生产/构建机上实际读数或命令验证；`[未验证]` 本轮未能验证、需后续样本或另行批准。

---

## A. 工单范围与执行摘要

| 项 | 结果 |
| --- | --- |
| Linux musl Shadow Release 构建 | `[已实测]` WSL2 Alpine 原生 musl 构建，静态 ELF64 x86-64 |
| Windows Desktop Release 构建 | `[已实测]` 原生 MSVC release，PE32+ x64 |
| 生产 Shadow 部署与重启 | `[已实测]` 二进制替换 + 一次 `restart dp-shadow.service`；unit 未改，未 `daemon-reload` |
| 上线健康验证 | `[已实测]` active/running、NRestarts=0、无 panic/OOM、内存 <128M |
| 本地镜像同步 + Desktop 核对 | `[已实测]` 一键同步拉取新 run，manifest 本地与 VPS 哈希一致 |
| 首笔真实 Filled 五时点观察 | `[未验证]` 新 run 尚无成交，sidecar 待首笔 Filled 后产生 |
| Live / 凭据 / 下单 / Kill Switch | `[已实测]` 全程未触碰，状态保持基线 |

## B. 部署前冻结

`[已实测]` 主仓库 `D:\dev\projects\deep-prediction`：

- HEAD `af7eaa08c3b99247fe9927ec971bd3ed86daee04`，branch `main`，tracking `origin/main`，behind 0 / ahead 34。
- 工作区 porcelain 共 178 行（57 modified tracked + 121 untracked），均为本会话之前已存在的脏改动；本轮**未清理、未覆盖、未提交**主项目。
- 观察/金额/策略关键源文件大小与 SHA256 本轮重新复核，与冻结清单一致：

| 源文件 | 大小(B) | SHA256 |
| --- | --- | --- |
| crates/core/src/shadow_fill_observation.rs | 22964 | e6886527fbddb02bfba3b792c6ed302c4d078d35fac97ec68868505b3655b9b7 |
| crates/core/src/shadow.rs | 642392 | 2869f2dfa58c127e78b8c03f8ccdf90fbed732c2134792a341af30016fa78ee1 |
| crates/core/src/shadow_sync.rs | 34604 | e58b9c3fff379f14592f3d7ca078ba978eeec07f26eb3a402e8c7e384217ea9d |
| crates/core/src/shadow_evidence.rs | 120639 | 5803f7f4117b237ca4f68d57a3ea1533bb5b8ccc97797036378ba6fbcea1552b |
| desktop/src/shadow_ledger.rs | 80705 | b2e9593df4a19b3a8838615426b5f7a7c11f871e007c7f42c334b621555a0238 |
| desktop/src/views_shadow.rs | 50469 | ff367e56d9276f2bc006b338e3f89f4d83313dc0f6fb4b70449157881edd0bb1 |
| crates/core/src/fees.rs | 17662 | fb4f08fc4f7c685f4a8fe75b2c453093820b57bcd8ec23f45d342fa973f52621 |
| crates/core/src/strategy_late.rs | 225661 | 66aa43a8a5f10a9944c7628f11374f0e395c7b523d48b75496426218e3b41145 |
| crates/core/src/strategy.rs | 76443 | 029bd1625e5d88128db8fe71ef9fe0fd435bf1d66323c675be9e88a3c44ea5cc |
| crates/core/src/settlement.rs | 24408 | 32a1d8d2f106e70b124d7b802e886baa5bb402e1994aad450b2258a2620dd75f |
| crates/core/src/wallet.rs | 11808 | e070f76d40b2cbad4a288772fb795d54eaaa1b1f5ce3e7572a7c75c1edde47bb |

`[已实测]` 默认 feature 为空：`execution` 模块在 `#[cfg(feature="execution-ledger")]` 下，default features=[]，默认 Shadow 构建不携带 SDK / ledger / signer / 下单路径。

## C. 构建指纹

### C.1 Linux x86_64-unknown-linux-musl Shadow Release

`[已实测]` 构建链路：WSL2 仅 `Alpine` 发行版；rustup 默认 `stable-x86_64-unknown-linux-musl`（rustc 1.100.1）。`rust-toolchain.toml` 钉 Windows MSVC，在 Alpine 内以 `cargo +stable` 覆盖（优先级高于 toolchain 文件）。

- 构建命令：`cd /root/dp-deploy-src && cargo +stable build --release --locked --bin deep-prediction`
- 耗时 11m36s，exit 0；唯一警告为 feature-gated `SessionKeyArgs` 字段 dead_code（默认构建不编译该路径）。
- 产物：`/root/dp-deploy-src/target/release/deep-prediction`
- 大小：31,983,232 B
- SHA256：`91ac0ee31a84e82354ab1a10293742977c8f8ffe33a0f7ad87f6114465782dcc`
- ELF：ELF64 LSB pie executable, x86-64, static-pie linked, BuildID `57028ff36075963bb1321ed55ebefd2a42513964`, not stripped；`readelf -l | grep INTERP` 与 `readelf -d | grep NEEDED` 均为空（静态链接）。
- 二进制标记：`shadow_fill_observations.jsonl`、`fill_observations` 存在；`polymarket_client_sdk` / `submit_order` / `SessionEnvelope` / `sdk_submitter` 均为 0。
- 构建日志：`artifacts/build-shadow.log`。

### C.2 Windows GPUI Desktop Release

`[已实测]` 原生 Windows MSVC，release profile，`--locked`，default features=[]（未启用 `desktop-devtools`）。

- 产物：`D:\dev\projects\deep-prediction\desktop\target\release\deep-prediction-desktop.exe`
- 大小：28,410,880 B
- SHA256：`c8f892a5837de78a1ae097cc3b192a47492e38e6c629833ff8b50c2cb55197ac`
- PE：MZ / PE32+ machine `0x8664`（x64）。
- 重新链接 26.58s；5 条警告（deprecated rustls provider、unused mut、dead_code 字段），无错误。
- 保留能力（界面实测）：一键同步按钮、最新 run 选择、零成交 PnL 占位（“暂无已结算成交”）。
- 被替换的旧 EXE 已先备份：`09888f7f2373c9d9190d166a06508ed5d41b5f3ae73a61eaa68148bc57d7fe5f`，28,410,880 B（本地证据 `backups/deep-prediction-desktop.prev.exe`，按 .gitignore 不入库）。

## D. 生产部署前备份

`[已实测]` 备份在任何替换动作之前完成；逐项哈希与 VPS 端 `SHA256SUMS` 一致，本地解压复核通过。任一备份失败即中止部署（本轮未触发中止）。

| 备份对象 | 哈希 / 说明 |
| --- | --- |
| 旧 Shadow 二进制 `/usr/local/bin/deep-prediction-shadow` | SHA256 `483d38f27c00f6755b57b186ca4c3f0c061bfa883cb28e88aad7f323fa22dd4f`，31,965,792 B |
| unit `/etc/systemd/system/dp-shadow.service` | SHA256 `029278a716eeec6bcfc14ecbd458505333c4278874d70836b84d1da7cd625a23`，1096 B |
| drop-in 目录 | 不存在（`drop-in/NONE` 记录） |
| Shadow 环境 `/etc/deep-prediction.env` | SHA256 `e7576ca9965a88a649d74f665d877becf0040b21c5cdec5b73c5449e53633941`，295 B；未收集含密钥的 `deep-prediction-live.env` |
| 备份包 tar.gz | SHA256 `371e510cdef3eb05af396b90ea705817ed17b4152d1eef921f5e3f8550695465`，10,547,055 B（不入库） |
| 探针：旧 run 账本 | `20261214-144804-082badaa045b/shadow_trades.jsonl` 21 行，SHA256 `a59fe88f351e2fb404056431e83f4e7e44fff113f5dc6d0906b40cc8531d869e` |

## E. 部署与上线验证

### E.1 部署动作

`[已实测]` 仅替换 Shadow 二进制；unit / env / runs 目录均未改动。

- 上传 RC 至 `/tmp/deep-prediction-shadow.new`，哈希门控：远端实测 `91ac0ee3…782dcc` 与预期一致后才继续。
- 服务器端回滚副本：`/usr/local/bin/deep-prediction-shadow.prev` = 旧二进制 `483d38f2…2dd4f`。
- `install -m 0755 -o root -g root` 安装到 `/usr/local/bin/deep-prediction-shadow`。
- unit 无变化，**未执行** `daemon-reload`；执行一次 `systemctl restart dp-shadow.service`。

### E.2 服务与资源

| 指标 | 部署前 | 部署后 |
| --- | --- | --- |
| MainPID | 2210016 | 2215542 |
| NRestarts | 0 | 0 |
| ActiveState / SubState | active / running | active / running |
| ExecMainStatus | — | 0 |
| MemoryCurrent | 37,470,208 B（约 35.7M） | 34,648,064 B（约 33.1M）；shadow RSS 42,604 KB |
| 内存上限 | MemoryHigh 96M / MemoryMax 128M / SwapMax 64M | 保持不变 |

`[已实测]` 近 10 分钟 journal 无 panic / fatal / OOM-kill / 段错误 / core dumped。

### E.3 新 run 与 Manifest

`[已实测]` 新 run：`20261214-225644-48cd59c652e4`，目录 `/var/lib/deep-prediction-shadow/runs/20261214-225644-48cd59c652e4/`。

Manifest 关键字段：

- `binary_sha256` = `91ac0ee3…782dcc`（与部署 RC 一致）
- `git_commit` = `af7eaa08c3b99247fe9927ec971bd3ed86daee04`
- `source_dirty` = true
- `strategy_version` = `twap-fair-d37198606cb5`，`config_hash` = `1417bdb18b60`（与基线一致）
- `schema_version` = 1，`status` = running，`started_at` = `2026-12-14T22:56:44.529+00:00`

### E.4 配置与旧账本完整性

`[已实测]` unit `ExecStart` 13 项参数原样保留：

```
shadow --out-dir /var/lib/deep-prediction-shadow --stake-usdc 1.00 --t-start 240 --t-end 294
  --min-edge 0.12 --pl 0.55 --ph 0.88 --min-sigma-1s 0.00007 --max-book-stale-ms 5000
  --vol-lookback 12 --delays-ms 250,1000 --virtual-max-loss-usdc 2.00
  --ref-source synthetic-usd --settlement-mode gamma
```

环境保留 `PM_LOG=info`、`RUST_BACKTRACE=1`、`PM_SHADOW_DIAG=1`、`DP_GIT_COMMIT=af7eaa08…`、`DP_SOURCE_DIRTY=true`。

`[已实测]` 旧 run 目录与旧账本原样保留：`shadow_trades.jsonl` 仍为 21 行，SHA256 `a59fe88f…1d869e`，未被改写。

### E.5 其他服务与 Kill Switch

`[已实测]`

- `dp-live.service` = failed（未运行）。
- `deep-prediction-book.service` = active；`deep-prediction-ref.service` = failed（上游 RTDS topic 退役，已知非本轮故障）；`dp-sync.timer` = active。
- Kill Switch `/var/lib/deep-prediction-live/kill.json`：`engaged=true`，`sequence=1`，`actor=main-brain`，未改动。
- 进程列表仅见 book recorder（PID 24752）与新 shadow（PID 2215542），无 live runner。

## F. 本地镜像同步与 Desktop 验收

`[已实测]`

- Desktop Release 启动，窗口标题“deep-prediction · 只读监控”，总览/Shadow 页面正常渲染。
- 点击“立即同步”：经现有 BatchMode SSH/SCP 只读拉取生产最新 run，三哈希校验后原子发布；界面提示“同步成功 · run 20261214-225644-48cd59c652e4 · 0 条”。
- 本地镜像新 run manifest SHA256 `857ae3065125ccc041a86c01f103e2ef77434dd040a360cf0aa949661c48cac1`，与 VPS 端 manifest 哈希一致。
- 新 run 0 成交；两条轨道净 PnL 占位显示“暂无已结算成交”，未编造历史快照。
- 截图：`screenshots/shadow-new-run-zero-filled-synced.png`（2182×1406，DPI 144，scale 1.5，PrintWindow 捕获）。

## G. 真实观察验收状态

`[未验证]` 截止报告时，新 run 仍在 warmup（末次轮询 `windows_observed=3`，`warmed_up=false`，`warmup_windows=0`），尚无 Filled，`shadow_fill_observations.jsonl` 尚未产生。

- 旧历史 Filled **不补造**历史盘口观察。
- 观察 sidecar 将写入该 run 独立目录：`<out-dir>/runs/<run_id>/shadow_fill_observations.jsonl`；写入带 `run_id` 身份守卫，拒绝追加到其他 run 的文件（源码 `crates/core/src/shadow.rs`）。
- 观察偏移 `[0, 250, 1000, 3000, 10000]` ms；250ms / 1000ms 两条轨道独立计时。
- **待首笔真实 Filled 到达后**，需复核 T0 + 四个后续时点的实际采样时间、Bid/Ask/Spread/Book Age/Quality/Generation；若届时仍无样本，不得在报告中填入任何观察数值。

## H. 测试结果

`[已实测]` 本轮在冻结源码上串行复跑：

| 测试 | 结果 | 日志 |
| --- | --- | --- |
| Core `cargo test --lib --locked` | 851 passed / 0 failed / 7 ignored | `logs/core-test.log` |
| Desktop `cargo test --locked` | 175 passed / 0 failed / 1 ignored | `logs/desktop-test.log` |

本轮未重做 60 例历史成交对拍（工单明确无需重做）；策略、信号、cap、模拟成交价、手续费、PnL、Settlement、Gate 均未改动。

## I. 边界、未验证项与红线遵守

### I.1 本轮未做 / 未验证

- `[未验证]` 首笔真实 Filled 的五时点盘口观察序列（待生产 warmup 后自然产生）。
- `[未验证]` 真实成交记录在 Desktop 成交详情中的五时点表格与 Bid/Ask 折线图（需上述真实样本；离线 MOCK fixture 的全量/部分缺失/代次变化/历史无观察矩阵已在上一阶段验收）。
- `[未验证]` 125% / 150% / 200% 高 DPI 下观察图表的布局与命中区复核。

### I.2 红线遵守核对

`[已实测]` 本轮：未启用 dp-live；未解除 Kill Switch；未加载交易凭据；未提交/取消真实订单；未改策略/信号/cap/成交价/手续费/PnL 公式；未新增 WebSocket、常驻服务或数据库；未清理历史数据；未提交主项目 git；未修改其他生产服务；未触碰 `deep-prediction-live.env`。

### I.3 回滚路径

- 服务器端旧二进制副本：`/usr/local/bin/deep-prediction-shadow.prev`（`483d38f2…2dd4f`）。
- 本地证据备份包与 unit/env 哈希见 D 节；若出现哈希不符、启动异常、OOM、Manifest 错误、旧账本被改或观察文件写入失败，应停止验收，恢复 `.prev` 与原 unit 后重启原 Shadow，保留失败 run 与诊断日志。
- 本次部署不授予任何 Live 交易权限；观察功能在生产的真实样本验收需主控另行复核。
