# HaloDock 架构与维护边界

以下架构图和运行路径描述 **Windows 本机专用版**。Windows 公开品牌版共用 Codex 业务，不包含原版的第三方应用会话读取组件；其他产品只保留单独授权和官方 CLI 等来源。`install.ps1` 仍是本机机器人版入口，不能把其输出拿来发布。Mac 是 [macos/](../macos/) 中单独的原生应用，不依赖 WPF、WebView2 或 Windows 计划任务。[平台支持和安装说明](install.md)列出了差异。

## 桌面开发版

macOS 保留浮条与气泡共用的画布。画布边界与鼠标响应范围分开计算。`FloatingInputRegion` 使用和绘制一致的 SwiftUI 路径，`FloatingWindowController` 在窗口级切换 `ignoresMouseEvents`。悬停宽限不扩大点击区域。窗口隐藏或几何变化时重新判定，拖动和应用排序期间保持捕获。全屏状态按屏幕短时复用，应用和空间切换时失效。

`FloatingWindowController` 保存 `pulseRailOriginX`、`pulseRailOriginY` 和当时的 `pulseRailHeight`。`FloatingPlacement.resolveRailOrigin` 先按旧尺寸选屏，启动时按顶边对齐，贴边窄条与完整侧轨切换时保持中心。旧配置缺少高度时沿用原坐标。重新应用同屏策略保留位置，跨屏按可移动高度换算。

`Dashboard.snapshot` 通过 `AppQuotaSnapshot.current(at:)` 从缓存中排除已过重置点的额度窗口。其他周期继续参与计算，全部过期时显示待确认。`refreshAction` 根据读取状态和 `retryAt` 返回单个应用的按钮文字和可用状态。全局“全部刷新”保留各来源的冷却限制。

`Dashboard` 统一选择有效额度窗口、活跃速率、专注模式和提醒队列。`CompanionInsights.swift` 定义同周期预测与恢复判断，`InsightViews.swift` 提供浮条与控制中心共用的入口。Windows 公开渲染器对速率进行时效检查，`PulseLiveRuntime.Publish` 在演示隐私模式下隐藏发往页面的任务详情和用量数据。平台差异见[桌面开发版](desktop-preview.md)。

## Windows 后台版入口与职责

`install.ps1` 默认部署 Pulse WebView2 后台版。表现层来自同级 `ui-design-lab/systems/pulse-desktop`；Windows 宿主与真实业务在本仓库。旧 WinForms 胶囊/任务灯保留为回退路径，不是当前默认界面。

```text
Codex Desktop 存在检测 ──> 后台宿主显示 / 隐藏
                              │ 运行时建立只读连接
独立 codex.exe app-server <────┘
        │
        ├─ account/rateLimits/read ──> 周额度与重置时间
        └─ thread/list + 只读 JSONL ─> 任务 / 关注 / 状态变化通知
                                       │
                              PulseLiveModel / PulseLiveRuntime
                                       │ schema v2 按应用快照
                              WebView2 + Lab Pulse renderer
                                       │ 用户主动点击任务
                              UUID 校验 → codex://threads/<UUID>
```

- `PulseLiveRuntime` 协调连接、后台显隐、托盘、发布快照和命令；任务每 2 秒刷新，额度每 60 秒主动刷新。
- `PulseLiveModel` 复用 `QuotaParser`、`TaskParser`、`WatchedTaskCollection` 与原持久化；不把估计进度当真实完成百分比。
- 外层 schema v2 包含 `source: companion-live`、`sequence`、`applications`；每项包含 `id`、`iconMode` 和原 schema v1 状态快照。
- 宿主和 renderer 接受九项固定应用白名单；Codex 保留完整任务适配。账户模块负责 Cursor / Claude / Grok Bot 的自动桌面额度发现与手动备用网页登录；Antigravity 由 `PulseAntigravity` 发现自身语言服务，只查询固定回环额度路径，不改 TLS 校验；服务不返回数据时由 `PulseAntigravityCli` 委托官方 agy `/usage`，先验证版本，限时/限量/隐藏运行，来源单独标记。其余四项明确 unsupported，所有新应用的任务能力仍未接通。`PulseDesktopAccounts` 的临时凭据只服务本次请求，`PulseDesktopStorage` 用系统只读 SQLite / DPAPI / CNG，不依赖 Node 运行时；`PulseAccountService` 拥有来源选择、停止/恢复与白名单 DTO。读取能力 `CanRead` 与备用授权能力 `CanAuthorize` 分开。详情见 [账户授权](account-authorization.md)。
- `--live --background` 使用 `Local\CodexQuotaOverlay.SingleInstance`，与旧实时版互斥，避免重复通知和设置竞争。示例/隔离验证不占用该实时锁。

伴侣与 Codex 分属独立进程和目录，不挂钩或注入 Codex，不写其安装、账户、配置与会话，不创建任务或发送模型请求。`PulseApplicationPresence` 每 2 秒按应用检测当前会话中的桌面窗口：最小化仍显示，仅后台/托盘进程不显示；Codex 保留桌面身份检查，排除 CLI。只向 WebView 发送已打开应用，全部关闭后隐藏整个浮条。关闭应用停止新额度查询，保留授权/偏好；重开刷新但保持 429 冷却。已发出的授权/令牌轮换允许完成，不丢弃服务端已经轮换的凭据。应用打开不代表任务执行。

`scripts/pulse-background-task.ps1` 管理当前用户的 `\Pulse Companion` 计划任务：登录触发、每分钟恢复触发、运行中忽略重复触发、无限运行时长，不保存密码、不提权。通过 Task Scheduler 启动独立于 Codex 子进程链；正常参数固定为 `--live --background`。按 Source 标记、当前用户 SID、安装目录和参数验证归属，拒绝覆盖未知同名任务。Windows 会改写任务 URI，并将 SID 规范化为账户名，校验不得直接依赖它们的原始文本。

托盘“退出并暂停自动恢复”或 `stop.ps1` 先写暂停标记；后台在创建窗口前检查标记，暂停期间的登录/周期触发均直接退出。`start.ps1` 或重新安装清除标记；不会因重新打开 Codex 擅自取消用户暂停。卸载和旧版回退先移除自有任务。

## 本机路径与兼容标识

| 路径 / 标识 | 职责 |
| --- | --- |
| `prototypes/pulse-desktop/webview/` | 当前 WebView2 宿主源码，目录名为历史遗留 |
| `bin/pulse-webview-preview/` | 本机 Pulse 构建输出，Git 忽略，不可公开打包 |
| `%LOCALAPPDATA%\CodexDesktopCompanion\pulse\<部署 ID>` | 已部署 Pulse 运行副本，EXE 仍叫 `PulseWebPreview.exe` |
| `%LOCALAPPDATA%\CodexDesktopCompanion\pulse-install.json` | 活动 Pulse 部署记录；目录 ID 不是产品版本 |
| `%LOCALAPPDATA%\CodexDesktopCompanion\app` | 保留的 `CodexQuotaOverlay.exe` / `CodexQuotaProbe.exe` 旧版 |
| `%LOCALAPPDATA%\CodexDesktopCompanion\install.json` | 旧版安装元数据 |
| `%LOCALAPPDATA%\CodexDesktopCompanion\startup-before-pulse.lnk` | 首次迁移时备份的启动项，回退前校验目标 |
| 当前用户计划任务 `\Pulse Companion` | 当前唯一后台启动/恢复入口，指向活动部署，参数 `--live --background` |
| Startup 中的 `Codex Desktop Companion.lnk` | 新安装迁移后移除，文件名仅用于旧版兼容/回退 |
| `%LOCALAPPDATA%\CodexQuotaOverlay\task-light.json` | 关注任务与置顶；保留旧版位置兼容 |
| 同目录 `pulse-window.json` | Pulse 位置、固定、贴边和缩放 |
| 同目录 `pulse-applications.json` | 按应用图标偏好；原子写入，损坏不覆盖，失败回滚 |
| 同目录 `pulse-runtime.json` | PID、连接和显隐等运维心跳，不含任务标题或凭据 |
| 同目录 `pulse-background.pause` | 主动暂停标记；跨登录保留，显式 `start.ps1` 清除 |
| `%LOCALAPPDATA%\CodexCompanionPulsePreview\WebView2` | 独立 WebView profile，不复用 Codex 的浏览器 profile |

对外产品名称为 **HaloDock**，Windows 本机专用版仍可见 Pulse Companion 旧名。EXE、namespace、虚拟资源域名、Mutex、安装/设置目录和启动快捷方式文件名保留兼容标识，不做全局替换。改这些标识需要单独迁移方案和回退验证。GitHub 仓库为 [Yueyuyu/halodock](https://github.com/Yueyuyu/halodock)，已有本地源码目录可沿用 `pulse-companion`。

构建部署与源码分离，移动仓库不会影响已运行副本。`repair.ps1` 默认重新部署 Pulse；非同级 Lab 用 `install-pulse.ps1 -UiLabPath ...`。失败恢复先前记录和启动项，不修改 Codex 更新器。

## 重点关注、通知与跳转

- 最多 5 个关注任务，按选择顺序保存；状态刷新不自动重排，完成不自动移除。
- Codex 离线、任务已归档或未包含在最近 80 条结果中时保留记录并显示暂不可用。
- 只保存 UUID、短标题、最后状态和时间，不保存消息正文、凭据或完整 App Server 响应。设置仍有个人信息，不提交公开仓库。
- `TaskLightNotifier` 比较快照：首次连接只建基线，新进入需处理或执行中变完成才提醒；断线重置基线。
- `TaskToastForm` 在鼠标所在屏幕工作区右下角显示自绘、透明、置顶且不抢焦点的通知；8 秒后收起，悬停暂停计时。失败时回退托盘气泡，不宣称写入 Windows 通知中心。
- 任务行和通知共用 `CodexThreadNavigator`；只接受有效 UUID，通过注册的 `codex://threads/<UUID>` 协议跳转，不创建/写入任务。

## 窗口与动效

Pulse 原图标、64px 黑色侧轨、配色和动作由 Lab 共享 renderer 提供。Windows 仅负责透明合成、可见区域命中、拖动、贴边和缩放。

紧凑/展开共用固定透明画布，侧轨不在网页内横移后由原生窗口反向补偿；Region 仅接收可见侧轨/面板，透明预留区不挡桌面点击。`UseLayoutRounding=false` 保留抗锯齿，不能用贴边二值 Region 剪掉半透明软边缘。位置、拖动、吸附和显示器选择按可见侧轨定位。

未固定时移出约 320ms 自动收起，重入取消；点击不隐式固定。透明 WebView2 的离开检测由本窗口范围的只读指针检测补足，不安装全局输入钩子。固定展开与始终置顶独立。

整个胶囊（包括图标、环和数字）共享 6px 拖动阈值；低于阈值保留点击，跨过阈值仅调用一次原生移动，隔离拖后 click。renderer 先提交解除贴边后的布局，再进入系统移动循环，结束由宿主回传 `drag-ended`，期间暂停悬停/失焦收起。快速松手时不再进入迟到的原生移动循环。

`PulseWindowPlacement` 按侧轨所在显示器工作区保留至少 16×24 CSS px 抓取范围，不把详情面板强制塞回屏内。允许部分越界，开合不改侧轨位置。`AutoDock` 兼容旧 Version 1 设置，缺失时默认 false；详情及托盘开关写入 `pulse-window.json`，失败回滚，重启保持。关闭只取消拖到边缘后的自动吸附，显式「贴边收起」仍可用。

## 验证与分发边界

- Lab 和宿主显式 `--demo` 模式只用示例；无参数 EXE 默认真实后台，非法/混合参数拒绝启动。
- `--verify` 检查 24 个示例窗口状态、抗锯齿可见像素与 OS Region、固定画布；不是全部物理 DPI/壁纸验收。
- `--live-self-test` 使用隔离设置；`--verify-live` 只读真实 RPC→DOM，禁止通知、跳转和真实设置修改。
- `verify-pulse.ps1 -StrictLive` 检查已安装副本、唯一实例、计划任务恢复策略、暂停状态、心跳和额度/任务就绪，不替代视觉检查。
- `scripts/test-pulse-background.ps1` 只构造任务定义，不注册、不启动窗口；`--live-self-test` 包含启动参数和暂停标记的隔离测试。视觉验收会移动/切换测试窗口，执行前告知用户，不用于普通后台恢复检查。
- 当前 CI 构建共享业务、旧 WinForms 回退版，并用 `scripts/test-pulse-host.ps1` 编译 Pulse 宿主、执行无窗口隔离业务自测；不包含需本机素材的 renderer、真实账户或桌面视觉验收。仅手动入口和标签推送上传旧版二进制产物，日常推送不上传。
- 机器人许可未解决，带 `LOCAL-ONLY.json` 的 renderer/部署输出不能公开分发。上游及品牌许可见 Lab `systems/pulse-desktop/UPSTREAM.md`。

## 更新影响

| 变化 | 对 Codex 的影响 | 对 Pulse Companion 的影响 |
| --- | --- | --- |
| Companion 安装/升级/改展示名 | 不改 Codex、不改变额度 | 更新独立运行副本，保留设置 |
| Codex 常规更新 | 不被 Companion 阻止 | 通常无影响，仍应验证只读接口兼容 |
| Codex 左下角布局变化 | 无 | 默认 Pulse 不依赖该布局；旧胶囊可能需适配 |
| App Server 协议变化 | 无 | 状态离线并重试，需要兼容修复 |
| 移动/删除源码目录 | 无 | 已部署副本继续运行；更新需重新取得源码与依赖 |

旧 WinForms 的 Quiet Workspace 视觉记录见 [旧版说明](legacy-quiet-workspace.md) 和 [design-qa.md](../design-qa.md)，不作为 Pulse 当前呈现的验收证明。

## 控制中心、账单聚合与 macOS 原生模块补充（Unreleased）

在不改变上述只读与进程隔离边界的前提下，控制中心与平台体验新增如下模块（macOS 端已编译并通过单测、离屏审图与后台 GUI 验收；Windows 端对应扩展已同步写入 `prototypes/pulse-desktop/webview/` 与 `src/UsageBillingEngine.cs` 并通过 C# 5.0 / JS 静态校验，**待 Windows 真机编译与实机运行验证**）：

- **只读账单、每日预估周额度与 WAL 容错**：macOS 位于 `macos/Sources/UsageBillingModel.swift`、`macos/Sources/UsageBillingCollector.swift`（对无 `-shm` 的 WAL SQLite 优先 `?mode=ro&immutable=1`，含 `-wal` 时走临时只读副本兜底，零写侧边文件；通过 `DailyWeeklyQuotaStore` 持久化 365 天 `daily-weekly-quota.json` 并按 38 天本地日志视野自动回填历史日）；Windows 对应 `src/UsageBillingEngine.cs`。
- **三层模型定价与新模型防复发机制**：内置默认价目（对齐 `assets/pricing-catalog.json`）→ 远端公开目录缓存（`usage-pricing-remote.json`，仅在发现本地未收录新模型且超过 24 小时冷却或用户手动点击「同步公开价目」时，向 HaloDock 仓内公开目录与 OpenRouter 公开 `/api/v1/models` 发起纯只读 GET，不上传任何本地日志或账号信息；带默认开启的偏好开关）→ 用户手改/自定义覆盖（`usage-pricing.json` 仅持久化覆盖项并兼容迁移旧版全量文件）。离线/未收录时按「厂商 + 能力档位」匹配规则库内最新版本，叠加 >272K 长上下文与 Fast/priority 倍率，并在额度卡、模型明细与价格页显式标注估算提示与一键补录入口。
- macOS 的 `macos/Sources/FloatingTheme.swift` 选择对比度更高的黑色或白色前景，保留语义色避让与图标圆托。`macos/Sources/ControlCenterWindow.swift` 和 `macos/Sources/ControlCenterUsageView.swift` 负责控制中心的主题、偏好和账单布局。Windows 对应 `prototypes/pulse-desktop/webview/ControlCenterWindow.cs`、`ControlCenterHtml.cs` 与 `release/windows/renderer/public-telemetry.jsx`。
- **平台策略、热键、引导与原生更新**：macOS 位于 `macos/Sources/HaloPlatformModel.swift`（纳入 `macos/test.sh` 隔离单测）、`macos/Sources/HaloGlobalHotKeys.swift`（Carbon `RegisterEventHotKey`）、`macos/Sources/HaloOnboardingWindow.swift`、`macos/Sources/HaloUpdateService.swift`；Windows 对应扩展在 `PulseWindowSettings.cs` 与 `PulseLiveRuntime.cs`（Win32 `RegisterHotKey` 与前台全屏边界检测）。
