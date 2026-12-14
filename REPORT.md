# DP-DESKTOP-VM-VISUAL-ACCEPTANCE-01 — 本机默认环境五状态 GUI 验收报告

- 工单：`DP-DESKTOP-VM-VISUAL-ACCEPTANCE-01`
- 日期（本地 CST / UTC+8）：2026-12-15
- 结论：**五状态 A–E 已在本机真实 Release GPUI Desktop 上实际运行并截图验收，全部通过；截图均来自真实运行窗口，未使用 HTML/静态页/字符串推断，未伪造界面图片。**
- 标注：`[已实测]` 本轮本地命令/真实窗口采集；`[未验证]` 受环境限制未能执行；`[推断]` 由源码/配置推导。

> 环境口径（主控改判，必须先读）：主控决定取消 Hyper-V / Windows Sandbox / HyperHand / 新增 MCP 自动化工具等特殊 GUI 环境探索；不修改 Hyper-V/VM/网络/Guest/宿主机配置；不装新软件、不调权限；保留已编译 EXE 与现有代码；恢复默认工具与本机执行环境。因此本轮验收在**本机默认 Windows 工作环境**用真实 EXE + 离线 fixture 完成，**未在 Hyper-V Guest 内运行**。原工单要求的 Guest 隔离运行环境未成立；本轮的离线 fixture、未加载凭据、未连生产 VPS 等隔离要求在本机侧已满足。

## 0. 一句话结论

指定 Release EXE（SHA256 `dfac05ca…21c3b9438`）在本机离线启动，Shadow 页面依次覆盖：A 零成交脱敏 run、B 有成交合成 fixture、C 新 run 同步失败阻断、D 双有效 run 自动选较新、E 无有效 run；五种状态的选择、阻断、占位、聚合与归属行为均与预期一致，6 张固定命名截图 + 3 张补充 provenance/占位截图已归档。

## 1. 运行二进制身份（[已实测]，见 `logs/exe-verification.txt`）

| 项 | 值 |
|---|---|
| 路径 | `D:\dev\projects\deep-prediction\desktop\target\release\deep-prediction-desktop.exe` |
| 大小 | 28,006,912 bytes |
| SHA256 | `dfac05ca000ef546dee67c30c96b8478746caec5331579a47c3676621c3b9438` |
| 与预期哈希 | **一致** |
| PE | 签名 `0x00004550`，Machine `0x8664`，Opt Magic `0x020B` → Windows x64 PE32+ |
| 身份 | GPUI Desktop（desktop crate），非 CLI |
| 本轮是否重编译 | 否；未改源码，EXE 为编译轮既有 Release 产物 |

## 2. 运行环境与隔离边界（[已实测]）

| 项 | 实测 |
|---|---|
| 主机名 | `WIN-NDRD70GD2QJ`，Windows 11 专业版 build 26300 |
| 会话身份 | `WIN-NDRD70GD2QJ\Linx`，DPI 144（缩放 1.5） |
| Hyper-V | 本轮未枚举/启动/连接任何 Guest；未改 Hyper-V 交换机或主机虚拟化设置 |
| 网络 | `DEEP_PREDICTION_DESKTOP_OFFLINE=1`；未探测生产 VPS；未连真实交易服务 |
| 凭据/实盘 | 未加载 API key / session key / 交易凭据；未启动 Live；未提交订单；未改 Kill Switch |
| 数据 | A 为既有本地脱敏零成交镜像；B/C/D/E 为离线合成 fixture（slug `TESTDATA-`、run_id `testfixture-`），合成 PnL 不得当作生产盈利 |

## 3. 五种界面状态验收结果

| 场景 | 验收要点 | 结果 | 真实窗口证据 |
|---|---|---|---|
| A 零成交脱敏 run | run_id 正确、synced、最后同步时间可见、Settled 0、两轨道 PnL「暂无已结算成交」、无旧收益、未显示已验证的 0.000000 | **通过** | `screenshots/A-zero-trade-run.png`、`screenshots/A-zero-trade-pnl-placeholder.png` |
| B 有成交正常 run | 决策/成交表格正常、成交数准确、PnL 与 fixture 一致、记录归属当前 run、标注测试数据 | **通过** | `screenshots/B-nonzero-test-run.png`、`screenshots/B-run-provenance.png` |
| C 新 run 同步失败 | 显示失败 run 的 run_id/启动时间/失败原因；旧 run 仅历史缓存；不展示旧 PnL；当前统计阻断 | **通过** | `screenshots/C-newer-run-sync-failed.png` |
| D 最新 run 自动选择 | 不指定 run_id；自动选 started_at 较晚的 run；汇总/胜率/PnL/记录全属新选 run | **通过** | `screenshots/D-latest-run-selected.png`、`screenshots/D-run-provenance.png` |
| E 无有效 run | 明确数据不可用；不回退扁平旧账本；不显示旧版本 PnL | **通过** | `screenshots/E-no-valid-run.png` |

补充布局截图：`screenshots/F-main-window-layout.png`（普通尺寸，侧栏 + cohort + 双轨道表 + 成交表完整可见，列无横向溢出）。

### 3.1 各场景实测明细（[已实测]，数据源见 `logs/fixture-verification.json`）

**A — 真实脱敏零成交镜像**
- run_id `20261214-144804-082badaa045b`；started_at `2026-12-14T14:48:04.706+00:00`；策略 `twap-fair-d37198606cb5`；配置 `1417bdb18b60`；状态 running；synced；最后同步 `2026-12-14T17:02:24.115996600+00:00`。
- Settled 0；0 胜 0 负；两条轨道 PnL 均为「暂无已结算成交」；页面未出现旧 run 历史收益。

**B — 合成有成交 fixture（测试数据）**
- run `testfixture-b-20261215`；策略 `twap-fair-fixture-b`；配置 `cfgfixtureb`；completed；synced。
- 2 笔已结算，1 胜 1 负；250ms 净 `+0.130000`（`+0.250000` 与 `-0.120000` 合成），1000ms `0.000000`；记录分属同一 testfixture run，无其他 run 混入。

**C — 合成失败候选阻断**
- 失败候选 `testfixture-b-newer-failed`（started 02:20，错误「首次同步失败：trades 文件截断（测试 fixture，非生产）」，未发布到 runs/）；历史缓存 `testfixture-a-old`（01:00，synced 01:30，1 记录）。
- 阻断页不展示旧 run PnL，无 cohort 聚合表；旧 run 仅作历史缓存标注。

**D — 合成双有效 run，自动选新**
- 选中 `testfixture-newer-1rec`（02:10，`twap-fair-newer`，`cfgnew`，DOWN/DOWN，`+0.200000`，1 胜 0 负）；被排除 `testfixture-old-5rec`（00:30，5 记录）。汇总/胜率/PnL/记录全部属于新选 run。

**E — 合成空目录**
- `runs/` 为空，`sync-manifest.json` 的 `runs` 为 `{}`；提示「未发现任何 runs/ 运行目录」，无旧账本回退。

## 4. 数据来源区分（真实脱敏 vs 合成）

| 场景 | 类别 | 说明 |
|---|---|---|
| A | 真实脱敏镜像 | 既有本地 `data/local-shadow` 中的零成交 run 副本；未读取生产账本、未访问 VPS |
| B | 合成测试 fixture | `TESTDATA-up-win` / `TESTDATA-down-loss`；PnL 为脚本合成，仅供界面验收 |
| C | 合成测试 fixture | 失败候选与历史缓存均为脚本构造，错误信息标注「测试 fixture，非生产」 |
| D | 合成测试 fixture | 新旧两个 run 均为脚本构造；`TESTDATA-newer` 等 slug 前缀标识 |
| E | 合成测试 fixture | 空目录 + 空 sync-manifest |

## 5. 实际 GUI 检查记录

- 导航：总览 → Shadow 页；逐场景进入 Shadow，必要时滚动到 cohort/轨道/成交表。
- 布局：最大化与普通尺寸均检查；普通尺寸下 cohort 10 列、双轨道两列、成交表 8 列可见，未见横向溢出。
- 可读性：长 run_id、策略/配置哈希、同步时间在界面可读；A 页 binary_sha256 为前缀截断显示（完整 64 位见 manifest / `logs/fixture-verification.json`）。
- 占位：零成交 PnL 占位文案明确；阻断/空态错误原因清楚。

## 6. 发现的展示层问题（未改源码，交主控决策）

1. **按钮与来源行重叠**：C/E 阻断与空态页，左侧「重新读取账本」按钮压住下方「来源: …」一行开头（截图 C、E 可见）。
2. **长句右侧截断**：C 阻断长句在最大化宽度下右侧尾部仍被裁切，未见横向滚动条；来源行右侧同样截断。
3. **哈希前缀截断**：A 页 binary_sha256 仅显示前缀；属展示取舍，完整值在 manifest。

本轮**未修改任何 Desktop 源码**；未改动策略、成交、手续费、PnL 计算、run 选择或同步语义；未改生产配置。是否做最小展示层修正并重新 Release 编译，需主控拍板；若改代码，须重算 EXE SHA256 并用新 EXE 重跑相关截图。

## 7. 源码与 Git 状态（[已实测]，见 `logs/git-status.txt`）

- 主仓库 HEAD `af7eaa08c3b99247fe9927ec971bd3ed86daee04`，branch `main`，ahead 34 / behind 0。
- tracked modified 57，untracked 176（历史工作区状态，本轮未 stage/清理/回退）。
- 本轮未 add/commit/push 主仓库；业务源码本轮零改动；证据仓独立提交。

## 8. 证据清单与哈希

| 路径 | 角色 | 等级 |
|---|---|---|
| `REPORT.md` | 本报告 | CODE_REVIEW |
| `MANIFEST.json` | 结构化清单与指纹 | UNIT |
| `SHA256SUMS` | 证据包逐文件 SHA256 | UNIT |
| `screenshots/*.png` | 真实窗口截图（9 张） | UI_TEST / SCREENSHOT |
| `fixtures/mirror-*.zip` | 可复现离线 fixture（5 个） | UNIT |
| `logs/exe-verification.txt` | EXE 哈希/PE/x64 身份 | UNIT |
| `logs/fixture-verification.json` | 五场景 fixture 字段、记录、预期 PnL 与实测对照 | UNIT |
| `logs/git-status.txt` | 主仓库 Git 状态与改动声明 | UNIT |
| `logs/launch-runtime.log` | 分场景进程 PID、环境变量、观察与截图对应 | UNIT |
| `logs/access-denied.txt` / `env-inventory.txt` / `mirror-listing.txt` | 上一轮阻塞期保留的环境事实（历史证据） | UNIT |

## 9. 交付核对（工单 §9）

- 实际启动 EXE 路径 / SHA256 / 大小：见 §1。
- Hyper-V VM / Guest 环境：**未使用**；按主控改判在本机默认环境验收（见开头口径说明）。
- 五状态通过情况：A–E 全部通过（§3）。
- 截图对应场景：§3、`logs/fixture-verification.json`。
- 真实脱敏 / 合成区分：§4。
- 实际视觉问题：§6。
- 是否改 Desktop 源码：**否**；无 diff。
- 构建前后 Git 状态：§7。
- 最新二进制 SHA256：`dfac05ca000ef546dee67c30c96b8478746caec5331579a47c3676621c3b9438`。
- 固定 GitHub commit 与 Raw 链接：见 §10。

## 10. 提交与 Raw 链接

- 证据仓：`https://github.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence`
- 证据提交（fixed commit）：`cc2fe0a54d86d13eb8b19aefaf5f17609ccfa301`
- Raw 根：`https://raw.githubusercontent.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/cc2fe0a54d86d13eb8b19aefaf5f17609ccfa301/`
- 逐文件 Raw 链接与哈希见 `MANIFEST.json` 的 `evidence[].raw_url` / `evidence[].sha256`；9 张截图、5 个 fixture 与全部日志在该提交上已逐文件复核 Raw 200 且 SHA256 一致。

### 10.1 固定截图 Raw 链接

| 截图 | Raw URL |
|---|---|
| A 零成交（汇总） | `…/cc2fe0a…/screenshots/A-zero-trade-run.png` |
| A 零成交（PnL 占位） | `…/cc2fe0a…/screenshots/A-zero-trade-pnl-placeholder.png` |
| B 有成交（表格/PnL） | `…/cc2fe0a…/screenshots/B-nonzero-test-run.png` |
| B provenance | `…/cc2fe0a…/screenshots/B-run-provenance.png` |
| C 同步失败阻断 | `…/cc2fe0a…/screenshots/C-newer-run-sync-failed.png` |
| D 自动选新 | `…/cc2fe0a…/screenshots/D-latest-run-selected.png` |
| D provenance | `…/cc2fe0a…/screenshots/D-run-provenance.png` |
| E 无有效 run | `…/cc2fe0a…/screenshots/E-no-valid-run.png` |
| F 普通尺寸布局 | `…/cc2fe0a…/screenshots/F-main-window-layout.png` |

完整前缀：`https://raw.githubusercontent.com/linx2568/dp-desktop-vm-visual-acceptance-01-evidence/cc2fe0a54d86d13eb8b19aefaf5f17609ccfa301/`。

## 11. 边界遵守（本轮）

未访问生产 VPS；未重启生产 dp-shadow；未部署二进制；未启动 dp-live；未改 Kill Switch；未加载交易凭据；无真实订单；未清理历史 run；未覆盖宿主机用户文件；未 add/commit/push 主仓库；未在宿主机前台常驻占用 GUI；未做无关架构研究。
