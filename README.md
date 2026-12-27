<div align="center">

<img src="assets/icons/halodock-icon.svg" width="84" height="84" alt="HaloDock">

# HaloDock

**为桌面端 AI 编程助手打造的轻量级、只读双环悬浮轨**

实时查看多款 AI 应用剩余额度、单步输出速率（`tok/s`）、上下文占用与缓存命中率，并在 Codex 任务完成或需要处理时第一时间提醒、一键跳回原对话。

**简体中文** | [English](README_EN.md)

[![Release](https://img.shields.io/badge/release-v1.3.1-00E68C?style=flat-square)](https://github.com/Yueyuyu/halodock/releases/tag/v1.3.1)
[![Windows](https://img.shields.io/badge/Windows-10%2F11%20x64-0078D6?style=flat-square&logo=windows&logoColor=white)](#下载与安装)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal-000000?style=flat-square&logo=apple&logoColor=white)](#下载与安装)
[![Read-Only](https://img.shields.io/badge/data%20access-100%25%20read--only-2ea44f?style=flat-square)](#只读边界与隐私安全)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](#致谢与许可)

[下载与安装](#下载与安装) | [核心亮点](#核心亮点) | [支持的应用矩阵](#支持的应用矩阵) | [快速上手](#快速上手) | [开发与构建](#从源码构建与开发)

<br>

<img src="docs/images/pulse-desktop-showcase-v1.2.1.png" width="820" alt="HaloDock 桌面悬浮轨、双同心环额度与 tok/s 遥测展开详情">

*左：Codex 展开态（双环进度、速率趋势、上下文与缓存命中）；右：Antigravity 展开态（多模型组切换、外轨速率与排序按钮）。*

<br>

<img src="docs/images/pulse-living-states-zh-v1.2.2.svg" width="820" alt="HaloDock 活体品牌图腾 6 种实时状态动效展示">

*活体品牌图腾 6 种实时状态：待机、工作中（速率联动）、思考中、需处理（轻跃 + 外环暖黄点）、完成庆祝与额度耗尽。*

</div>

---

## 核心亮点

> **开发中，尚未发布。** macOS 浮窗的透明区域允许点击下方窗口，贴边收起后只保留可见窄条。按 `⌥N` 逐条打开等待确认的 Codex 任务。到重置时间的额度显示“待确认”，其他有效额度继续显示。限流时显示倒计时或“稍后再试”。支持额度恢复提醒、自动专注、用量日报和网络速率时间线。macOS 与 Windows 公开渲染器均区分实时和历史速率。双端安装包已通过 CI，Windows 真实桌面交互待实测。请参阅[使用与验证范围](docs/desktop-preview.md)。

| 特性 | 说明 |
| :--- | :--- |
| **活体品牌图腾** | 保留 9 家真实品牌标志，随 `tok/s` 与任务状态动态响应，需处理时轻跃配外环黄点，可一键开关。 |
| **纯黑浮条与拖拽调序** | 64px 极简悬浮轨（macOS 默认「贴边弧翼」形态并保留原「悬浮胶囊」可选，支持 75%–150% 浮窗大小缩放与贴边后是否自动收回窄条），悬停展开详情；长按图标可跨页上下拖拽排位，支持手动/自动贴边与 1–9 自定义每页应用数量。 |
| **双环多周期额度** | 自动区分 `5h + 周` 双同心环与单环账号；Antigravity 自动聚焦瓶颈模型组，也支持手动固定。 |
| **外轨 `tok/s` 与遥测** | 外轨直出完整速率单位，展开气泡可查看均值、峰值、趋势折线、上下文占比与缓存命中率。 |
| **9 应用双端对齐** | Windows 与 macOS 同步对齐 Codex、Antigravity、Cursor、Claude、Grok Bot 等 9 款应用，关闭即隐藏。 |
| **多 AI 统一额度与账单** | 内置只读控制中心（浮窗底部 1-Click 直达），提供 `额度 / 概览 / 请求事件 / 错误事件 / 价格` 5 子页，纯本地离线聚合日志并区分满周期预估与实耗，按日归档预估周额度（保留 365 天）以观察官方额度调整与削减（不新增私有云端请求；macOS 已实测，Windows 待实机验证）。 |
| **外观** | 控制中心可选暗版、亮版或跟随浮窗。浮窗有 6 种预设色，也可自定义。macOS 用勾选标明当前颜色，文字和图标随底色调整。 |
| **全屏避让、热键与隐私** | 支持全屏自动避让（macOS 兼容刘海屏 `AXFullScreen`）、多显示器策略、免权限全局快捷键（`⌥H / ⌥P / ⌥N`，Windows `Alt+H/P/N` 待实机验证）、专注/演示隐私脱敏、中/英双语、登录静默自启、3 步首次引导、配置 JSON 迁移与 GitHub SHA-256 更新器。 |
| **100% 只读免密** | 零注入、不读对话正文、不耗额度；本机隔离加密存储凭据，macOS 升级不再弹出钥匙串密码窗。 |

---

## 下载与安装

前往 **[v1.3.1 正式版发布页](https://github.com/Yueyuyu/halodock/releases/tag/v1.3.1)** 下载对应系统的安装包（历史版本 `v1.3.0` 至 `v1.1.0` 仍保留在 Releases）。GitHub 自动生成的 `Source code (zip)` 是源码归档，不是安装程序。

| 平台 | 推荐下载 | 架构与系统要求 | 安装后入口 |
| :--- | :--- | :--- | :--- |
| **Windows** | [HaloDock-1.3.1-Windows-x64-Setup.exe](https://github.com/Yueyuyu/halodock/releases/download/v1.3.1/HaloDock-1.3.1-Windows-x64-Setup.exe) | Windows 10 / 11 x64（需系统 WebView2） | 桌面浮条与系统托盘 |
| **macOS** | [HaloDock-1.3.1-macOS-universal.dmg](https://github.com/Yueyuyu/halodock/releases/download/v1.3.1/HaloDock-1.3.1-macOS-universal.dmg) | macOS 13+（Apple Silicon 与 Intel 通用原生） | 桌面悬浮轨与顶部菜单栏 |
| **校验清单** | [SHA256SUMS.txt](https://github.com/Yueyuyu/halodock/releases/download/v1.3.1/SHA256SUMS.txt) | Windows 与 macOS 通用 | 同一 CI 构建产出的 SHA-256 |

<details>
<summary><strong>安装说明、老版本迁移与首次打开签名提示（展开查看）</strong></summary>

- **Windows**：双击 `Setup.exe` 按当前用户安装，无需管理员权限、Git 或 Node.js。从旧版 `Pulse Companion` 升级时会自动平滑接管并保留个人偏好与已授权凭据。
- **macOS**：打开 DMG 将 **HaloDock.app** 拖入「应用程序」，弹出镜像后从「应用程序」启动。首次启动时自动从旧版 `Pulse Companion` 迁移浮窗偏好、排序与已保存凭据，无需重新授权（随后可删掉旧的 `Pulse Companion.app`）。
- **关于签名**：当前公开构建的 Windows 安装程序暂无 Authenticode 发行签名，macOS 应用仅含 ad-hoc 临时签名（无 Apple Developer ID 签名与公证）。系统可能弹出 SmartScreen 或 Gatekeeper 提示；下载后请务必对照 [SHA256SUMS.txt](https://github.com/Yueyuyu/halodock/releases/download/v1.3.1/SHA256SUMS.txt) 核对 64 位哈希，详细步骤见 [安装、校验、升级与卸载指南](docs/install.md)。

</details>

---

## 支持的应用矩阵

Windows 与 macOS 公开版现已实现 9 款应用全量对齐，并严格如实标明每项能力的真实边界：

| 应用 | Windows 公开版 | macOS 原生版 | 额度来源 | `tok/s` 与上下文遥测 | 任务、关注与提醒 |
| :--- | :---: | :---: | :--- | :---: | :---: |
| **Codex** | 完整支持 | 完整支持 | 本地只读 App Server 接口 | 支持（实时 + 最近一次） | 完整支持 + 跳转对话 |
| **Antigravity** | 完整支持 | 完整支持 | 官方 `agy CLI`（`>= 1.1.11`）`/usage` | 支持（本地纯数值 `gen_metadata`） | 未接入 |
| **Cursor** | 额度支持 | 额度支持 | 用户主动授权的官方网页只读账户 | 无数据源 | 未接入 |
| **Claude** | 额度支持 | 额度支持 | 用户主动授权的官方 OAuth（仅 `user:profile`） | 无数据源 | 未接入 |
| **Grok Bot** | 额度支持 | 额度支持 | 用户主动授权的 Cursor 官方网页账户 | 无数据源 | 未接入 |
| **ZCode / Kimi / 豆包工作 / WorkBuddy** | 窗口识别 | 窗口识别 | 暂未接入额度（仅识别打开状态） | 无数据源 | 未接入 |

> **说明**：当某应用未打开时，对应浮条项自动隐藏；当账户未返回额度或未授权时如实显示 `—` / 不可用，绝不用示例百分比或虚构速率填充。详见 [额度来源、账户选择与能力边界](docs/account-authorization.md)。

---

## 快速上手

1. **打开常用 AI 应用**：启动已登录的 Codex、Antigravity、Cursor、Claude 或 Grok Bot，桌面边缘自动浮出对应品牌环。
2. **悬停查看详情**：展开气泡查看多周期额度、模型组固定、速率折线、上下文占用，以及「自动贴边 / 图标动效」开关。
3. **拖拽自由排位**：长按图标 `0.35s` 上下拖动排序（普通拖动仍移动整个浮窗），也可用气泡右上角 `↑ / ↓` 调整。
4. **按需授权额度**：第三方额度均需你主动点击官方授权或启用 `agy CLI`，随时可停止读取并清除本地凭据。

<details>
<summary><strong>查看 Windows 任务完成通知示例</strong></summary>

![Windows 任务完成后显示的通知示例](docs/images/task-notification-completed-v1.1.0.png)

</details>

---

## 只读边界与隐私安全

- **零侵入**：不修改、不注入任何宿主应用或运行进程。
- **不读正文**：遥测仅解析纯数值计数器与时间戳，绝不读取聊天、代码或提示词。
- **不耗额度**：全部查询均为只读，不会发起任何模型推理请求。
- **本机隔离存储**：仅保存你主动授权的令牌（Windows DPAPI / macOS 私有目录 AES-GCM），不上传任何第三方服务器。

---

## 从源码构建与开发

```bash
# macOS：运行核心业务与只读遥测单元测试
bash macos/test.sh

# macOS 开发版，在已登录的图形会话检查浮窗与下层窗口命中
bash macos/test-window.sh

# 离线检查 Windows 控制中心的额度、速率和隐私切换，使用 Node.js 24
node scripts/test-control-center.mjs

# macOS（可选）：生成一次本地自签开发证书，避免重编丢失 AXFullScreen 辅助权限
bash macos/setup-dev-cert.sh

# macOS：构建并挂载验证通用 DMG（需 Xcode 或 Command Line Tools）
bash macos/build-dmg.sh ./dist

# macOS（可选）：按 VERSION 与 DMG 哈希生成 Homebrew Cask 配方
bash macos/generate-homebrew-cask.sh
```

```powershell
# Windows：编译共享业务与离线验证
.\build.ps1
.\verify.ps1 -Development -Offline

# Windows：编译并自测 WebView2 宿主
.\scripts\test-pulse-host.ps1

# Windows：构建干净的公开品牌版 Setup EXE
.\release\windows\build-installer.ps1 -OutputDirectory .\dist
```

### 更多文档

- [安装、校验、升级与卸载](docs/install.md) | [额度来源与授权边界](docs/account-authorization.md) | [更新记录](CHANGELOG.md)
- [Windows 后台运行与计划任务](docs/pulse-background.md) | [故障排查](docs/troubleshooting.md) | [架构与维护边界](docs/architecture.md)
- [从源码构建本机专用版](docs/new-computer-setup.md) | [CI 验收与发布流程](.github/CI.md) | [提交门禁规范](.github/PREFLIGHT.md)
- [旧版 Quiet Workspace 回退说明](docs/legacy-quiet-workspace.md)

---

## 致谢与许可

**HaloDock**（曾用名 Pulse Companion）是独立开源项目，基于 MIT License 发布，应用图标与活体品牌图腾动效引擎均为 100% 原创 MIT 作品。项目不是 OpenAI、Anthropic、Cursor、Google 或其他厂商的官方产品。部分悬浮轨与气泡几何路径基于 [UI Design Lab](https://github.com/Yueyuyu/ui-design-lab/tree/051ff68cabfd52b3757429b0dd13d5aa7e8e0a9e/systems/pulse-desktop) 及 Apache-2.0 许可的早期布局算法适配，许可及第三方标志说明见 [macOS 声明](macos/NOTICE.txt)、[Windows 声明](release/windows/NOTICE.txt) 和 [Pulse 许可](docs/licenses/Pulse-Apache-2.0.txt)。
