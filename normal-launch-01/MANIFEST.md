# MANIFEST — DP-DESKTOP-NORMAL-LAUNCH-01

## 运行上下文

- 工单：DP-DESKTOP-NORMAL-LAUNCH-01（普通双击 / 快捷方式正常启动一致性验收）
- 主仓库 HEAD：`af7eaa08c3b99247fe9927ec971bd3ed86daee04`（branch `main`；本轮未 add/commit/push 主仓库）
- 构建 profile：desktop crate Release（`cargo build --release`）
- 运行二进制：`desktop\target\release\deep-prediction-desktop.exe`
- 二进制 SHA256：`941c2a4c399fe4e9590e7521721be7665b0e00110c7af45b94acc054265210f5`（PE32+ x64，Machine 0x8664，Magic 0x20B）
- 运行模式：在线（未设 `DEEP_PREDICTION_DESKTOP_OFFLINE`）；启动不自动探测 VPS，仅显式按钮可探测
- 数据来源：仓库正式本地镜像 `D:\dev\projects\deep-prediction\data\local-shadow`（生产脱敏 run，非上一轮合成 fixture）
- 选中 run：`20261214-144804-082badaa045b`（0 成交，两轨道 net_pnl `0.000000`，PnL 占位「暂无已结算成交」）
- 环境变量：进程 / 用户 / 机器三层均无 `DEEP_PREDICTION_*` / `PM_*`；未设 `DEEP_PREDICTION_SHADOW_RUN_ID`
- 实测机器：Windows 11 专业版 build 26300，会话 `WIN-NDRD70GD2QJ\Linx`，DPI 144（缩放 1.5），窗口 2182×1406 物理像素
- 测试结果：desktop `cargo test --bin deep-prediction-desktop` 164 passed / 0 failed / 1 ignored；core 测试与 gate 本轮未重跑（无 core 改动）

## 文件清单

| filename | file_size (B) | mime_type | sha256 | description | evidence_level |
|---|---:|---|---|---|---|
| REPORT.md | 9,421 | text/markdown | `f218a20724868d35a4c66535d922949250cd27efa8edb3033d5c3c20814f102b` | 双方式验收报告（根因/修正/实测/边界/遗留） | UNIT |
| logs/launch-env.txt | 162 | text/plain | `cd153b97155b2ef9ff8043636c74fc181b92c4347405781416608d1c154d6be8` | 三层环境变量快照（无 DEEP_PREDICTION_*/PM_*） | UIA_LIVE |
| logs/acceptance-run.txt | 3,870 | text/plain | `9ae9c11086c90d8d69ca74f1473c345c127bbfe16cedf2b7e3a06b7601f194e0` | 双击 / 快捷方式双方式实测记录（PID/CWD/目录/run_id/成交/PnL） | UIA_LIVE |
| screenshots/before-normal-launch-shadow-empty.png | 110,645 | image/png | `615721065404bea411326f96e08a4e97fa18d62f5383e4b6981c711a9292319e` | 修正前普通启动 Shadow 空态（未发现任何 runs/ 运行目录） | SCREENSHOT |
| screenshots/after-doubleclick-overview.png | 140,229 | image/png | `990af1b021fde4f439483a31329e2ba1a29fbd922f1bd489d5b3dcedd46a2e27` | 修正后双击方式总览（Shadow 账本已解析，数据根正确） | SCREENSHOT |
| screenshots/after-doubleclick-shadow-formal-run.png | 175,306 | image/png | `8cb629e5cb490b6154737ce90f907ceb9c73232449fc5491fa302c7be69b03ad` | 修正后双击方式 Shadow 页（正式镜像，run 0 成交，PnL 占位） | SCREENSHOT |
| screenshots/after-shortcut-overview.png | 140,896 | image/png | `cb38917823cc702a8689abeaa64366b92e6657bbbb5e9950a49a2b8e9cd31a21` | 修正后快捷方式总览（中性 StartIn，Shadow 账本已解析） | SCREENSHOT |
| screenshots/after-shortcut-shadow-formal-run.png | 175,496 | image/png | `def4b955c19939edea0357516a2a7f316605f30454cf58f47cec18c992adc7fb` | 修正后快捷方式 Shadow 页（同一份正式镜像，同一 run，0 成交） | SCREENSHOT |

## 本轮改动源码（工作区本轮之前已有既有未提交改动；以下为本轮自身触碰文件）

| file | size (B) | sha256 |
|---|---:|---|
| desktop/src/state.rs | 18,434 | `94244fec162d058a63b0481b80c731c0763437973b9c8b58ad6d1b9341af47bf` |
| desktop/src/main.rs | 85,579 | `0dfc4f8d8104693f4ff26bce0a7d2414ba03962525cb1b4a88f7f5efd3dbc941` |
| desktop/src/shadow_ledger.rs | 70,765 | `dd5a897999d952a832332a682913a87fe11b8fb6c714a1b831e8efeef52e68a9` |

## 边界

- 未访问生产 VPS；未重启生产 Shadow；未启用 Live；未改 Kill Switch；未加载交易凭据；未下单。
- 未改策略 / 成交 / 手续费 / PnL 口径；未覆盖用户既有改动；未提交主仓库。
- 未使用上一轮合成 fixture（mirror-A…E）；测试 `.lnk` 仅位于隔离 staging 目录，未写入桌面 / 开始菜单。
