# DP-DESKTOP-NORMAL-LAUNCH-01 验收报告

## A. 任务与结论

目标：解决用户双击 / 快捷方式正常打开 Desktop 时，与此前截图验收展示不一致的问题；不新增架构、不重设计 UI。

**结论 [已实测]**：普通启动读不到 Shadow run 的根因是——本地镜像默认根解析为相对进程工作目录（CWD）的 `data/local-shadow`，没有从已解析的数据根派生。双击 EXE 时 CWD = EXE 目录，镜像被解析到 `desktop\target\release\data\local-shadow`（不存在），于是 Shadow 空态；而上一轮验收是显式注入 `DEEP_PREDICTION_SHADOW_MIRROR` 指向 session 内合成镜像，所以显示正常。

最小修正后，双击与快捷方式两种方式都无需任何环境变量、无需手填 run_id、不依赖任意工作目录，即可自动读到正式本地镜像 `data/local-shadow/`，自动选择最新有效 run，失败仍 fail-closed，不回退旧扁平账本，测试专用 OFFLINE/fixture 设置不污染正常启动。

## B. 根因（代码证据）

- `crates/core/src/shadow_sync.rs:39` `default_mirror_root()`：有 `DEEP_PREDICTION_SHADOW_MIRROR` 且非空则用之；否则返回裸相对路径 `PathBuf::from("data").join("local-shadow")`，由进程 CWD 解析。CLI 路径（`crates/cli/src/main.rs`）继续使用 `MirrorLayout::from_env_or_default()`，本轮**未改**。
- `desktop/src/state.rs:34` `resolve_data_root()`：env `DEEP_PREDICTION_DATA_ROOT` 优先；否则硬编码仓库候选 `D:\dev\projects\deep-prediction\data`，其下存在 `book/` 即采用；否则回退 `recording_api::resolve_data_root(None)`。
- 断点：数据根能正确解析到仓库 `data`，但旧 Desktop 镜像根（`shadow_ledger::shadow_bases()` → `shadow_sync::default_mirror_root()`）并不从数据根派生，仍是裸 CWD 相对路径。
- 复现实测（修正前，PID 20128 之前的实例）：总览数据根正确显示 `D:\dev\projects\deep-prediction\data（仓库归档 data/ 未设环境变量）`，book 402 / ref 465；最近活动「Shadow 账本读取失败：未发现任何 runs/ 运行目录」；Shadow 页阻断空态「没有可用的本地 Shadow run / 未发现任何 runs/ 运行目录」。截图：`before-normal-launch-shadow-empty.png`。

## C. 最小修正（改动范围）

仅 Desktop 侧路径解析；未触碰选择器、同步、成交、手续费、PnL、策略语义。

1. `desktop/src/state.rs`
   - 新增 `pub fn resolve_shadow_mirror() -> PathBuf`：env `DEEP_PREDICTION_SHADOW_MIRROR` 非空优先；否则取 `resolve_data_root().path.join("local-shadow")`。
   - 新增 `pub fn shadow_mirror_bases() -> Vec<PathBuf>`：返回单元素镜像根。
   - 新增 inline 测试 `shadow_mirror_is_anchored_to_the_resolved_data_root`：env 覆盖优先；无覆盖时锚定到已解析数据根的 `local-shadow`。
2. `desktop/src/main.rs`
   - 两处镜像根来源由 `shadow_ledger::shadow_bases()` 改为 `state::shadow_mirror_bases()`（`resolve_shadow_selection()` 与 `refresh_shadow_ledger()`）。
3. `desktop/src/shadow_ledger.rs`
   - 移除不再被引用的 `shadow_bases()`（旧 CWD 相对默认）。core 的 `default_mirror_root()` 保留供 CLI 使用。

保留的既有语义：显式 `DEEP_PREDICTION_SHADOW_RUN_ID` 仍可指定；镜像不存在 / 无有效 run 时 fail-closed 空态；不回退旧扁平账本；`DEEP_PREDICTION_DESKTOP_OFFLINE` 与 fixture DATA_ROOT/MIRROR 只在被显式设置时生效，正常启动默认在线、不读 fixture。

## D. 构建与回归测试

- `cargo check`（desktop crate）[已实测]：编译通过；仅既有 dead-code 警告，无新增错误。
- `cargo test --bin deep-prediction-desktop`（desktop crate）[已实测]：**164 passed, 0 failed, 1 ignored, 0 filtered out**；新增 `state::tests::shadow_mirror_is_anchored_to_the_resolved_data_root ... ok`。
- `cargo build --release`（desktop crate）[已实测]：构建成功。
- core crate 的 `cargo test --lib` / `cargo run -- gate` 本轮**未重跑** [未验证]：本轮未改动任何 core 文件（读/写/压缩/校验路径均未触及）。
- 构建产物指纹（本机现盘）[已实测]：
  - 路径：`D:\dev\projects\deep-prediction\desktop\target\release\deep-prediction-desktop.exe`
  - 大小：27,985,920 B
  - SHA256：`941c2a4c399fe4e9590e7521721be7665b0e00110c7af45b94acc054265210f5`
  - PE：Machine `0x8664`，OptionalMagic `0x20B`（PE32+ x64）
  - 修正前旧 EXE（上一轮记录，已被本次构建覆盖）：`dfac05ca000ef546dee67c30c96b8478746caec5331579a47c3676621c3b9438`

## E. 双方式实测（路径 / 环境 / 读取目录 / run_id / 成交 / PnL）

环境变量 [已实测]：进程、用户、机器三层均无 `DEEP_PREDICTION_*` / `PM_*`（`logs/launch-env.txt`）；未设置 `DEEP_PREDICTION_SHADOW_RUN_ID`、未设 `DEEP_PREDICTION_DESKTOP_OFFLINE`、未注入 fixture DATA_ROOT/MIRROR。

正式本地镜像（非 fixture、非合成）[已实测]：
- 数据根 `D:\dev\projects\deep-prediction\data`；镜像根 `D:\dev\projects\deep-prediction\data\local-shadow`
- run `20261214-144804-082badaa045b`：started_at `2026-12-14T14:48:04.706+00:00`，status running，strategy `twap-fair-d37198606cb5`，config `1417bdb18b60`，synced；0 成交，两轨道 filled/wins/losses = 0，net_pnl `0.000000`。

| 方式 | PID | 启动时间 | 工作目录 | 读到的镜像 | run_id | 成交 | PnL |
|---|---|---|---|---|---|---|---|
| 双击模拟（无 env，CWD=EXE 目录） | 20128 | 03:28:31 CST | `…\desktop\target\release` | 正式镜像 `…\data\local-shadow` | `20261214-144804-082badaa045b` | 0 笔（两轨道 Filled 0） | 两轨道占位「暂无已结算成交」 |
| 快捷方式（无 env，StartIn=中性目录） | 30880 | 03:29:48 CST | `…\normal-launch-evidence\launch-cwd` | 同一份正式镜像 | `20261214-144804-082badaa045b` | 0 笔（两轨道 Filled 0） | 两轨道占位「暂无已结算成交」 |

一致性 [已实测]：同一份正式镜像；同一最新有效 run；成交数一致（0）；PnL 一致（占位，net_pnl 0.000000）；未使用测试 fixture；未回退旧扁平账本。

快捷方式说明 [已实测]：本机桌面 / 开始菜单不存在指向该 EXE 的既有快捷方式（实测 0 个）。为验证「不依赖启动工作目录」，在隔离 staging 目录创建测试 `.lnk`，StartIn 指向中性目录（非 EXE 目录）；该 `.lnk` 未放入桌面或开始菜单。

## F. 数据来源与隔离

- 本轮验收读取的是仓库内正式本地镜像 `data/local-shadow/`，对应上一轮 A 场景的生产脱敏 run `20261214-144804-082badaa045b`；**不是**上一轮合成 fixture `mirror-A…E`（打包在 `vm-staging\www\mirror-*.zip`）。
- 运行时为在线模式（未设 OFFLINE），但启动不自动探测 VPS（`startup_should_probe()` 恒 false）；在线模式只暴露显式「探测生产 VPS」按钮，启动 / 刷新不产生网络副作用。
- 未加载任何交易凭据、未读取 Live 账本、未下单。

## G. 边界与未做事项

- 未访问生产 VPS；未重启生产 Shadow；未启用 Live；未改 Kill Switch；未改策略 / 成交 / 手续费 / PnL 口径。
- 未覆盖用户既有改动；未 add/commit/push 主仓库。
- 未改 UI 布局、未重设计页面；未处理上一轮遗留的纯展示层问题（按钮与来源行重叠、长句右侧裁切、哈希前缀截断），留待主控决定。

## H. 证据清单与哈希

截图（真实 Release 窗口，PrintWindow 抓取，2182×1406，144 DPI / 1.5 缩放）：

| 文件 | 大小 B | SHA256 |
|---|---|---|
| screenshots/before-normal-launch-shadow-empty.png | 110,645 | `615721065404bea411326f96e08a4e97fa18d62f5383e4b6981c711a9292319e` |
| screenshots/after-doubleclick-overview.png | 140,229 | `990af1b021fde4f439483a31329e2ba1a29fbd922f1bd489d5b3dcedd46a2e27` |
| screenshots/after-doubleclick-shadow-formal-run.png | 175,306 | `8cb629e5cb490b6154737ce90f907ceb9c73232449fc5491fa302c7be69b03ad` |
| screenshots/after-shortcut-overview.png | 140,896 | `cb38917823cc702a8689abeaa64366b92e6657bbbb5e9950a49a2b8e9cd31a21` |
| screenshots/after-shortcut-shadow-formal-run.png | 175,496 | `def4b955c19939edea0357516a2a7f316605f30454cf58f47cec18c992adc7fb` |

日志：`logs/launch-env.txt`（三层环境变量快照）、`logs/acceptance-run.txt`（双方式实测记录）。

本轮改动源码（工作区在本轮之前已有既有未提交改动，以下为本轮自身触碰的文件与符号）：

| 文件 | 大小 B | SHA256 |
|---|---|---|
| desktop/src/state.rs | 18,434 | `94244fec162d058a63b0481b80c731c0763437973b9c8b58ad6d1b9341af47bf` |
| desktop/src/main.rs | 85,579 | `0dfc4f8d8104693f4ff26bce0a7d2414ba03962525cb1b4a88f7f5efd3dbc941` |
| desktop/src/shadow_ledger.rs | 70,765 | `dd5a897999d952a832332a682913a87fe11b8fb6c714a1b831e8efeef52e68a9` |

## I. 未验证 / 遗留项

- core `cargo test --lib` 与 `cargo run -- gate` 未在本轮重跑 [未验证]（无 core 改动）。
- 既有快捷方式不存在；本轮测试 `.lnk` 为隔离 staging 产物，未写入桌面 / 开始菜单 [已实测]。
- 展示层遗留缺陷（C/E 阻断页按钮与「来源:」行重叠、阻断长句右侧裁切、A 页 binary 哈希前缀截断）本轮未修 [未验证是否在后续版本复现]。
- 生产 VPS、生产 Shadow、Live、Kill Switch 全程未触碰 [已实测]。
