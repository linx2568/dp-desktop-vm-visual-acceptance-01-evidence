# DP-DESKTOP-VM-VISUAL-ACCEPTANCE-01 — 阻塞性报告（未能进入 Guest 验收）

- 工单：`DP-DESKTOP-VM-VISUAL-ACCEPTANCE-01`
- 日期（本地 CST / UTC+8）：2026-12-15
- 结论：**阻塞，未完成五状态 GUI 验收；未启动 GPUI，未生成任何截图，未伪造界面图片。**
- 标注：`[已实测]` 本轮本地命令采集；`[未验证]` 因环境阻塞未能执行；`[推断]` 由配置/源码推导。

## 0. 一句话结论

任务要求在**现有 Hyper-V Guest 的图形桌面**内实际运行指定 EXE 并对 Shadow 页面做五状态截图验收。但当前执行会话为**非管理员、非交互**环境：无法枚举/启动任何 Hyper-V Guest，没有 Guest 登录会话或凭据，也没有可用的 Guest 连接通道；可用 GUI 自动化只驱动宿主机桌面，而任务明确禁止在宿主机启动 GPUI、禁止用 Windows 虚拟桌面冒充虚拟机隔离。因此本轮**停止在只读盘点阶段**，未做任何 Guest 内运行或截图。

## 1. 已实测通过的前置校验（[已实测]）

### 1.1 指定 EXE 身份与格式（[已实测]，见 `logs/exe-verification.txt`）

| 项 | 值 |
|---|---|
| 路径 | `D:\dev\projects\deep-prediction\desktop\target\release\deep-prediction-desktop.exe` |
| 大小 | 28,006,912 bytes |
| SHA256 | `dfac05ca000ef546dee67c30c96b8478746caec5331579a47c3676621c3b9438` |
| 与预期哈希 | **一致**（预期 `dfac05ca…21c3b9438`） |
| PE 签名 | `PE\0\0`（0x00004550） |
| Machine | `0x8664` = x64，Windows PE32+ |
| 身份 | Desktop GPUI（bin `desktop/src/main.rs`，GPUI 类型），非 CLI |

### 1.2 本地脱敏镜像（[已实测]，见 `logs/mirror-listing.txt`）

仅有零成交 run `20261214-144804-082badaa045b`（manifest/state/status，无成交文件），对应场景 A 的数据来源；B/C/D/E 所需 fixture 本轮未构造。

### 1.3 Git 与工作区（[已实测]）

- HEAD `af7eaa08c3b99247fe9927ec971bd3ed86daee04`，ahead 34 / behind 0，staged 0，tracked modified 57，untracked 176，与上一轮一致。
- 本轮**未修改任何业务源码**，未 add/commit/push，既有未提交改动原样保留。

## 2. 环境盘点事实（[已实测]，见 `logs/env-inventory.txt`、`logs/access-denied.txt`）

| 项 | 实测值 |
|---|---|
| 计算机 | `WIN-NDRD70GD2QJ`，Windows 11 专业版 build 26300 |
| 会话身份 | `WIN-NDRD70GD2QJ\Linx`，**is_admin=False**（Administrators 为 deny-only 拆分令牌） |
| Hypervisor | `HypervisorPresent=True`；`vmms` Running/Automatic |
| CPU/内存 | 1 vCPU / 42,326,388,736 B（本机自身已处于 hypervisor 之上，疑似嵌套环境） |
| Hyper-V 管理器 / RDP 客户端 | 已安装，但均未运行；无现存 Guest 窗口 |

### 2.1 阻塞点（逐项）

1. **枚举 VM 被拒**：`Get-VM` 返回“你没有完成此任务所需的权限……联系管理员”。
2. **VM 配置目录不可读**：`C:\ProgramData\Microsoft\Windows\Hyper-V` 访问被拒，无法确认是否存在已注册 VM、磁盘及其状态。
3. **提权不可用**：`Start-Process -Verb RunAs` 退出码 `-196608`，本非交互会话未能获得 UAC 同意；提权后仍缺 Guest 凭据与 Guest 桌面会话。
4. **无任何 Guest 连接凭据或历史**：无 `*.rdp`、无 RDP 服务器历史、无 Hyper-V 已保存连接；`listWindows(RDP)` 为空，无运行中的 VMConnect/mstsc/Desktop 窗口。
5. **GUI 工具边界**：`omni_device_use`/gcu 只能驱动宿主机桌面；任务禁止宿主机前台启动 GPUI、禁止用 Windows 虚拟桌面/最小化窗口冒充 Guest 隔离。
6. **另一执行环境为 Linux**（云主机 `vm`），无法运行该 Windows PE32+ EXE。

## 3. 五种界面状态验收结果（全部 [未验证]）

| 场景 | 要求 | 本轮状态 | 阻塞原因 |
|---|---|---|---|
| A 零成交 run | run_id/Started At/Binary SHA/Strategy/Config/同步状态 synced/最后同步时间/成交 0/PnL「暂无已结算成交」/无旧收益 | **未验证** | 未进入 Guest 运行界面；本地仅有零成交镜像数据 |
| B 有成交正常 run | 决策/成交表格/成交数/PnL 与 fixture 一致/归属当前 run/标注测试数据 | **未验证** | 未构造 fixture；未进入 Guest |
| C 新 run 同步失败 | 显示 run-B 失败原因/run-A 仅历史缓存/当前统计阻断 | **未验证** | 未构造失败候选 fixture；未进入 Guest |
| D 最新 run 自动选择 | 不指定 run_id，自动选较晚 run-B，汇总/胜率/PnL 全属 run-B | **未验证** | 未构造双 run fixture；未进入 Guest |
| E 无有效 run | 明确数据不可用，不回退扁平账本，不显示旧 PnL | **未验证** | 未构造空/全无效目录；未进入 Guest |

> 本轮**没有**任何来自真实 Guest 窗口的截图；`screenshots/` 目录不放置图片，以免把占位/合成图冒充实测。

## 4. 未观察到的事项（如实标注）

- `[未验证]` 未在运行界面观察到标题遮挡、表格错位、截断、横向溢出、字号过小、滚动异常等展示层问题——因为没有运行界面。
- `[未验证]` 未做窗口最大化/普通尺寸布局对比。
- `[未验证]` 未触发任何 UI 修正；本轮无源码 diff。

## 5. 解除阻塞所需条件（交主控/用户决策）

1. 在**具备管理员权限**的会话中确认现有 Hyper-V VM 的名称、状态、网络与 Guest OS 版本；或提供一台满足隔离要求的可用 Windows Guest。
2. 提供 Guest 内可登录的账户凭据（或已登录的 Guest 桌面会话），以及 VMConnect / PowerShell Direct / RDP 中任一可用通道。
3. 明确 Guest 的隔离网络（不连生产 VPS、不连真实交易服务、不加载凭据），并确认 Guest 内测试镜像根目录环境变量 `DEEP_PREDICTION_SHADOW_MIRROR` 的落点。
4. 由用户在本机授权前台交互/提权（UAC），或改在可直接管理该 Guest 的受控会话中执行本验收。
5. 具备上述条件后，再按工单 §5 的 A–E 顺序在 Guest 图形桌面内实际运行指定 EXE、采集原始截图与运行日志，并用 fixture 区分脱敏镜像与合成测试数据。

## 6. 边界遵守

本轮未访问生产 VPS；未重启生产 dp-shadow；未部署二进制；未启动 dp-live；未改 Kill Switch；未加载交易凭据；无真实订单；未清理历史 run；未覆盖宿主机用户文件；未 add/commit/push 主项目；未在宿主机前台启动占用用户桌面的 GUI；未做架构研究。

## 7. 证据清单

| 路径 | 角色 | 等级 |
|---|---|---|
| `REPORT.md` | 本阻塞报告 | CODE_REVIEW |
| `MANIFEST.json` | 结构化清单与指纹 | UNIT |
| `SHA256SUMS` | 证据包逐文件 SHA256 | UNIT |
| `logs/exe-verification.txt` | EXE 哈希/PE/x64 身份校验 | UNIT |
| `logs/env-inventory.txt` | 主机/会话/服务/hypervisor 事实 | UNIT |
| `logs/mirror-listing.txt` | 本地脱敏镜像文件清单 | UNIT |
| `logs/access-denied.txt` | 枚举/提权/连接通道被拒证据 | UNIT |
