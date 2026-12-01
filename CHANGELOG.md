# 变更记录

本文件记录 **HaloDock**（曾用名 Pulse Companion / Codex Desktop Companion）的开发与公开版本变化。版本遵循 [Semantic Versioning](https://semver.org/lang/zh-CN/)，内容格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。

## [Unreleased]

暂无其他变更。

## [1.3.0] - 2026-12-01

独立开源品牌里程碑版：正式更名为 **HaloDock**（仓库迁移至 `Yueyuyu/halodock`），全面启用 100% 原创 MIT「双环光晕」应用图标，同时保持老版本用户配置与已授权凭据平滑无痛迁移。

### 品牌与图标独立化

- **全新独立品牌名 `HaloDock`**：统一更新 macOS 应用（`HaloDock.app`、`io.github.yueyuyu.halodock`、`HaloDock-1.3.0-macOS-universal.dmg`）、Windows 安装程序（`HaloDock-1.3.0-Windows-x64-Setup.exe`、开始菜单、系统托盘与程序集信息）、CI 流水线与中英文文档。
- **100% 原创 MIT「双环光晕」全套图标**：移除上游心电图旧图标，全新原创设计 `assets/icons/halodock-icon.svg`、Windows 9 帧多尺寸 `halodock-app.ico`（32 位 BGRA DIB + 256px PNG）与 8 帧高清晰托盘 `halodock-tray.ico`，并同步更新 Windows `--live-self-test` 原生图标像素与抗锯齿校验。
- **老版本无痛平滑兼容**：
  - macOS `HaloDock.app` 首次启动自动从旧版 `io.github.yueyuyu.pulse-companion` 迁移偏好、排序、固定模型组以及 `~/Library/Application Support/PulseCompanion/accounts/` 密封凭据，无需重新登录；
  - Windows 保留 `AppId` 与部署兼容标识，运行新版 `HaloDock-1.3.0-Windows-x64-Setup.exe` 即可原位升级，自动保留个人设置与已授权账户。

## [1.2.2] - 2026-11-30

双端新增 100% 原创 MIT 活体品牌图腾动效引擎：在保持 9 家服务商真实品牌矢量一眼辨识度的前提下，为每家定制契合几何特征的动态语言与 6 态实时反馈。

### 新增

- **双端原创活体品牌图腾（方案 1，覆盖全部 9 应用 6 态）**：
  - **品牌专属物理与 `tok/s` 速率联动**：Codex（OpenAI 六瓣）按实际输出速率惯性旋转加速并释放微星；Antigravity 蓝绿红拱门失重悬浮并浮起推进光点；Grok Bot 黑洞斜切星环伴随高能轨道彗星；Claude 切换至暖陶土标志色 `#E07A5F` 并随呼吸舒张旋放；Cursor、Kimi、ZCode、豆包工作、WorkBuddy 同步具备专属律动；
  - **「需处理」A 原生轻跃 + 外环暖黄点 (`#FFC226`)**：保留品牌原色不染色，以 macOS Dock 式克制轻跃配外环 2 点钟带纯黑隔离环的暖黄呼吸点，停顿间歇期亦可 0.1 秒识别且与气泡内琥珀语义统一；
  - **完整 6 态实时联动**：支持待机、工作中（Codex 活跃任务或 Codex / Antigravity 30s 鲜活遥测自动触发）、思考中（右上纯白三点）、需处理、完成庆祝（2.6s 瞬态彩星绽放）、额度耗尽与离线静态；
  - **「图标动效」持久化开关与低功耗休眠**：macOS（气泡详情、浮窗右键与状态栏菜单）与 Windows（气泡详情）均支持一键开关并持久化，全面遵守系统「减弱动态效果」，贴边收起、关闭动效或离线时停止帧驱动保持零后台占用（减弱动态下仍保留静态外环暖黄提示点）。
- **Windows 遥测时间戳透传**：`TokenTelemetry` DTO 新增 `updatedAtMs`（纯 C# 5 / .NET 4.x 兼容），使 Windows 端 Antigravity 与 Codex 拥有与 macOS 一致的 30s 实时工作态判断。

### 验证

- macOS `CoreTests` 新增 11 项活体图腾状态优先级、遥测鲜活边界、减动效保留外环提示点与速率缩放断言；
- Windows 公开版 `build-renderer.mjs` 新增 6 态渲染、外环暖黄点、速率联动、耗尽与思考态 SSR 校验，并继续严格通过零第三方私密资源与禁词断言。

## [1.2.1] - 2026-11-29

双端视觉精修与多周期交互升级：彻底消除 macOS 钥匙串密码连环弹窗、修复双端 Antigravity 品牌图标色偏、引入 `5h + 周` 双同心环与多模型组切换，以及支持 `0.35s` 长按拖拽调整应用顺序。

### 新增

- **双端双同心环多周期额度（5 小时 + 周）**：
  - Codex 不再丢弃 5 小时窗口，按服务端实际返回自适应呈现（Plus 自动展示 `5h + 周` 外环/内环与气泡双栏进度，Pro 单窗口保持简洁单环不变）；
  - Antigravity、Claude 与 Cursor 等多周期应用自动渲染双同心环与两行清晰占比（`5h xx%` / `周 xx%`），自动高亮更紧缺的瓶颈周期；
  - Antigravity 外轨默认自动聚焦当前剩余比例最低的模型组（`Gemini` 或 `Claude and GPT`），并在展开气泡中提供一键「固定到外轨 / 外轨自动」切换（跨重启持久化）。
- **双端应用顺序自由重排**：
  - 长按外轨任意应用图标 `0.35s`（带高亮微缩放与触觉反馈）即可上下实时拖拽换位，采用越过相邻槽位中线防回弹算法，普通拖动仍照常移动整个浮窗互不冲突；
  - 展开气泡标题栏同步提供 `↑ / ↓` 排序微按钮兜底，排序偏好双端持久保存。

### 修复与优化

- **彻底移除 macOS 登录钥匙串连环密码弹窗**：将 macOS 官方网页授权凭据库从旧版登录钥匙串 `SecItem*` 迁至当前用户私有目录（`0700`/`0600` 权限 + `CryptoKit` AES-GCM 密封存储），避免临时签名应用在启动或升级后反复弹窗索要系统密码。
- **双端修复 Antigravity 图标偏红失真**：统一替换为蓝底主调纯径向渐变 SVG（下身与双腿高亮 Google 蓝，左上柔绿、顶峰暖黄、右上点缀珊瑚红，无滤镜偏移）。
- **外轨完整 `tok/s` 单位与防贴边留白**：外轨统一完整展示 `tok/s` 单位，并在 `>= 100` 时自动取整（如 `166 tok/s`，详情气泡保留 `165.8 tok/s`），同步微收字号并在末项带速率时增加 `4pt` 底部圆弧留白，消除贴边感。

## [1.2.0] - 2026-11-29

Windows x64 与 macOS Universal 双端正式对齐版本：统一 Pulse Desktop 悬浮交互、9 款 AI 应用清单以及 Codex / Antigravity 只读 `tok/s` 与上下文遥测。

### 新增

- **macOS 原生 Pulse Desktop 桌面悬浮轨**：新增原生无焦点 `NSPanel` 悬浮浮窗，1:1 复刻 64px 纯黑竖向胶囊、一体式气泡尖角、自动贴边（默认关闭）与手动贴边收起、320ms 离开宽限、斜向防误切、透明区穿透以及 4 至 9 款应用自动 3 项分页。
- **双端只读 `tok/s` 输出速率与上下文遥测（Codex + Antigravity）**：
  - 外轨百分比下方紧贴一行脉冲绿速率（如 `63.0/s`、`148.2/s`），空闲时保留展示最近一次对话速率；
  - 气泡内新增可展开遥测区，展示本步输出与耗时、均值、峰值、近期趋势折线、上下文窗口占比与缓存命中率；
  - Codex 仅解析本地会话尾部数值事件；Antigravity 在 macOS 使用只读 SQLite3、在 Windows 使用零外部 DLL 的纯 C# 只读 SQLite3+WAL 页扫描器（并支持 `usage-history-cache.json` 兜底），均只读 `gen_metadata` 纯数值字段，不读取聊天内容或凭据。
- **macOS 端 9 应用全量对齐**：在 macOS 端补齐 Cursor（PKCE 官方网页只读授权）、Claude（本机回环 OAuth 仅 `user:profile` + 刷新令牌）、Grok Bot、Antigravity（官方 `agy CLI` 自动透传 macOS 系统代理），以及 ZCode、Kimi、豆包工作、WorkBuddy 窗口识别与品牌图标。
- **文档与工程门禁**：重构中英双语 `README.md` / `README_EN.md` 并配高清展示图；`preflight` 支持 macOS 平台原生程序检查（`bash macos/test.sh`）。

### 修复

- **Antigravity 满额未计时窗口（`1970-01-01T00:00:00Z`）**：双端统一兼容官方 `agy CLI` 对满额（100%）尚未开始计时模型组返回的 Unix epoch 0 占位时间，展示为「满额，开始使用后计时」，同时继续严格过滤真正过期的历史读数。
- **macOS 浮窗底部按钮命中与悬停收起**：改用 AppKit 实测真实气泡几何矩形并让短气泡紧凑贴合内容，彻底修复鼠标移向底部「刷新」按钮时提前收起和点击穿透问题，并通过 `FirstMouseHostingView` 实现非激活首击响应。

## [1.2.0-rc.1] - 2026-11-26

首个同时提供 Windows Setup EXE 和本项目原生 macOS 通用 DMG 的公开预览。应用内显示的产品版本为 `1.2.0`。Windows 未做发行签名，Mac 未做 Developer ID 签名和苹果公证；本次不是稳定版。

- **Windows x64**：当前 Pulse 浮条、Codex 任务、提醒及各应用额度以品牌图标版发行；不公开打包本机机器人资源。提供按用户安装的 Setup EXE。
- **macOS 13+**：新增 Companion 自身的原生菜单栏应用，提供包含 Apple Silicon 与 Intel 两个架构的 DMG；首版支持 Codex 周额度、任务、重点关注、提醒与对话跳转。
- 新增两端干净构建、安装包验收及 SHA-256 校验清单；[安装指南](docs/install.md)分别说明平台能力和签名限制。

### Pulse Companion 后台版

- 修复 Antigravity 额度轮询偶尔唤起 Windows Terminal 并抢焦点：只对 Companion 的查询进程关闭 CLI 后台自更新。额度仍按原频率刷新，每次查询仍检查 CLI 版本，不影响用户正常更新 Antigravity。

- 新增 Antigravity 独立条目与 Pulse 同源彩色品牌图标：打开显示、关闭隐藏；优先本机额度服务，官方 agy `/usage` 作备用，来源明确标注。CLI 最低版本检查、无窗口运行、超时/输出上限与取消保护；不读 Google OAuth 凭据。按模型/周期显示真实剩余，支持停止/恢复持久化；其任务、关注、通知和跳转仍未接入。

- 修复多应用额度颜色串扰：耗尽或未知应用不再把其他应用的数字染红/染灰；同一应用各额度周期的进度条独立判色，切换详情不改变其他项。正常数字仍为白色，真实 0% 不改写。共享 renderer 修复见 [ui-design-lab 341936f](https://github.com/Yueyuyu/ui-design-lab/commit/341936f9887b84874b881cdc93050cfcc5eab2d3)，更新已有安装需重新运行 `install.ps1` / `repair.ps1`。

- 整个胶囊共享 6px 拖动阈值，图标/圆环/数字均可抓取，轻点与拖后点击隔离。新增默认关闭、可持久化的「自动贴边」开关（详情 + 托盘），手动贴边保留；改为仅保护侧轨的可抓取区域，允许部分离屏，展开详情不再强制挪动窗口。

- 托盘与 EXE 改用 Pulse 原版标志的 Windows 多尺寸图标，替换系统占位图标。小尺寸去掉投影和多余留白、补偿细线并保留透明抗锯齿；托盘按主任务栏 DPI 选帧、显示设置变化时刷新，不增加状态闪动。图标内嵌 EXE，不依赖源码或外部图片路径。

- 应用显隐改为逐项判断：只显示已打开桌面窗口的应用，最小化保留、后台残留不显示；关闭后暂停新查询但保留授权和偏好，重开刷新，全部关闭隐藏整个浮条。修复所选应用关闭后再次打开会抢回详情选择的问题。

- Cursor / Claude / Grok Bot 改为本机有效来源优先，再只读复用各自桌面登录；借用令牌不落盘、不进 WebView、不刷新、不修改原应用。Claude 校验当前组织和缓存时效，Grok Bot 使用自身当前账户。独立 PKCE/profile-only OAuth 仅作手动备用，支持停止读取（跨重启）/恢复及来源标记。本机来源解析已验证，服务端额度仍需打开对应应用验收；不发送模型请求。
- 九项应用独立条目、三项分页、按产品展示额度周期；ZCode / Kimi / 豆包工作 / WorkBuddy 额度与所有新应用任务能力明确标为未接入。原 Codex 任务、关注、通知、跳转保持不变。

- 修复后台退出后无法自行恢复：当前用户 Windows 计划任务负责登录启动与每分钟恢复，运行中忽略重复触发、不限制运行时长；不再依赖 Codex 子进程链直接托管。
- 托盘退出/`stop.ps1` 显式暂停自动恢复，`start.ps1` 清除暂停；安装、旧版回退与卸载管理自有任务，迁移后移除重复 Startup 入口，保留旧备份与设置。
- 无参数 EXE 默认真实后台；示例需 `--demo`，可见验收需显式参数，非法混合参数拒绝启动。增加无窗口启动/暂停自测和 Windows 任务定义校验，修复相关脚本的 PowerShell 5.1 中文编码兼容。
- 产品对外名称改为 **Pulse Companion**，同步 README、安装/换机/架构/排障说明、程序集产品信息、窗口与托盘文案；仓库及本地目录改名为 `pulse-companion`，EXE、启动项文件名、Mutex 与设置路径保留兼容。
- 默认安装切换为 Pulse WebView2 后台浮条，沿用上游图标、造型、配色与动作；旧 Quiet Workspace 胶囊/任务灯保留为回退入口。
- 接入真实周额度、任务、最多 5 个关注任务的持久化、完成/待处理通知与 UUID 任务跳转；Lab 页面继续固定示例。
- Windows 登录后台驻留，Codex 运行时显示、退出时隐藏并停止只读客户端，无独立任务栏按钮。
- 每个应用独立状态与品牌/机器人偏好；接入能力逐项标记，不把 Lab 示例或未支持状态当真实数据。
- 支持紧凑、展开和贴边，未固定时离开自动收起、重入取消；透明宿主补充本窗口范围的指针检测，不安装全局输入钩子。
- 修复透明窗口边缘锯齿：关闭 WebView 布局取整，避免系统 Region 裁掉抗锯齿像素。
- 修复移入移出闪动：紧凑/展开使用固定透明画布与稳定侧轨坐标，透明预留区不吞桌面点击；增加 24 组宿主状态检查及 Lab 悬停回归。
- 安装备份旧启动项，部署后不依赖 Vite/源码目录；保留 `rollback-pulse.ps1`，不清空原关注与窗口设置。
- 明确构建需配套 Lab、Node.js、WebView2 和合法本机机器人资源。当前含机器人部署产物仅限本机，不能公开上传或作为 Release 分发；当前 CI 仍仅覆盖共享业务/旧 WinForms 版。
- 仓库迁移为 `Yueyuyu/pulse-companion`，构建默认按同级目录发现 Lab；预览与自测改用固定示例 UUID，公开源码不保留本机对话标识，增加本机资源/个人设置的 Git 忽略规则。

以下为同一开发版本保留的 Quiet Workspace / 共享业务变化：

### 新增

- 可在任务详情中为任意最近任务点亮星标，并在桌面右上角常驻显示最多 5 个“重点关注”任务。
- 重点关注卡片同时显示待处理、进行中、已完成和暂不可用状态；点击任务可直接打开对应 Codex 对话，点击星标可取消关注。
- 新增 `--watch-self-test` 关注生命周期自测与 `--watch-ui-preview` 独立视觉预览入口。

### 优化

- 重点关注顺序只由用户选择顺序决定，任务状态变化不会引起列表自动重排。
- Codex 暂时离线、任务超出最近列表或读取失败时保留关注记录，以灰色“暂不可用”呈现，不自动删除。
- 重点关注使用 Quiet Workspace 白色紧凑卡片、自绘星标和低饱和状态标签；列表不加入装饰性循环动效。

### 兼容

- 仅在原有 `task-light.json` 中保存任务 UUID、标题和最后状态；不修改 Codex 安装目录、不写入 Codex 会话，也不发送模型请求。
- 开发预览改用临时设置对象，不会读取或覆盖用户真实的任务灯位置、置顶和重点关注配置。

## [1.1.0] - 2026-08-20

### 新增

- 提供不抢焦点的右下角桌面通知，分别提示任务完成和需要处理；点击通知可直接打开对应 Codex 任务。
- 任务详情中的每一行现在都可点击，并通过经过 UUID 校验的 `codex://threads/<thread-id>` 深链跳转到对应任务。
- 增加任务灯、通知与任务跳转的开发预览和自动验证入口。

### 优化

- 按 Quiet Workspace 视觉基准重新还原任务灯与详情：使用白色紧凑表面、细状态轨、分组计数、低饱和状态标签和更清晰的层级。
- 任务灯、详情和通知集中共用颜色、字体、图标、圆角与动效令牌，避免真实组件与 UI Design Lab 再次产生视觉漂移。
- 中文字体统一为 `Microsoft YaHei UI`，功能图标优先使用 `Segoe Fluent Icons`，辅助文字与状态色达到至少 `4.5:1` 的对比度。
- 通知进入、退出、悬停和按下反馈使用短促可中断的动效，并遵循 Windows“显示动画”设置。

### 兼容

- 自绘右下角通知不可用时，仍会回退到系统托盘气泡，不影响任务状态读取。
- 保持既有安装目录、可执行文件名、单实例锁和任务灯设置目录兼容。

## [1.0.0] - 2026-08-20

### 新增

- 提供跟随 Codex 窗口的周额度胶囊，收起时只显示剩余百分比。
- 提供白色额度详情面板，可查看重置时间、立即刷新或退出额度显示。
- 提供可跨显示器拖动并保存位置的桌面任务完成状态灯。
- 汇总需处理、执行中、空闲和离线状态，并可展开查看多个任务详情。
- 提供置顶开关、每 2 秒只读刷新和任务完成/需处理 Windows 通知。
- 提供一次安装、开机自启、幂等修复、卸载和严格实时验证脚本。
- 保持与 Codex 的外置只读边界，不修改 Codex、不创建任务、不发送模型请求。

[Unreleased]: https://github.com/Yueyuyu/pulse-companion/compare/v1.2.1...HEAD
[1.2.1]: https://github.com/Yueyuyu/pulse-companion/compare/v1.2.0...v1.2.1
[1.2.0]: https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.0
[1.2.0-rc.1]: https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.0-rc.1
[1.1.0]: https://github.com/Yueyuyu/pulse-companion/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.0.0
