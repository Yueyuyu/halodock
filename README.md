<div align="center">

<img src="assets/icons/upstream/pulse-icon.svg" width="84" height="84" alt="Pulse Companion">

# Pulse Companion

**为桌面端 AI 编程助手打造的轻量级、只读桌面悬浮伴侣**

实时监控多款 AI 应用剩余额度、单步输出速率（`tok/s`）、上下文占用与缓存命中率，并在 Codex 任务完成或需要处理时第一时间提醒、一键跳回原对话。

**简体中文** | [English](README_EN.md)

[![Release](https://img.shields.io/badge/release-v1.2.2-00E68C?style=flat-square)](https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.2)
[![Windows](https://img.shields.io/badge/Windows-10%2F11%20x64-0078D6?style=flat-square&logo=windows&logoColor=white)](#下载与安装)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal-000000?style=flat-square&logo=apple&logoColor=white)](#下载与安装)
[![Read-Only](https://img.shields.io/badge/data%20access-100%25%20read--only-2ea44f?style=flat-square)](#只读边界与隐私安全)
[![License](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)

[下载与安装](#下载与安装) | [核心亮点](#核心亮点) | [支持的应用矩阵](#支持的应用矩阵) | [快速上手](#快速上手) | [开发与构建](#从源码构建与开发)

<br>

<img src="docs/images/pulse-desktop-showcase-v1.2.1.png" width="820" alt="Pulse Companion 桌面悬浮轨、双同心环额度与 tok/s 遥测展开详情">

*左：Codex 展开态（Plus 自动识别 `5h + 周` 双环与双栏进度、单步 `tok/s` 折线、上下文占用与缓存命中）；右：Antigravity 展开态（蓝底品牌图标、`Gemini` / `Claude and GPT` 多模型组自动追踪或固定外轨、紧凑 `166 tok/s` 与顶部排序按钮）。*

</div>

---

## 核心亮点

- **原创活体品牌图腾与 6 态物理动效（Windows + macOS 双端同步，100% 原创 MIT）**
  完整保留 9 家服务商的真实品牌矢量与一眼辨识度（Claude 升级为暖陶土 `#E07A5F`，Antigravity 保留蓝底多径向渐变），按各家几何特征定制专属动态语言：**Codex 六瓣随 `tok/s` 惯性旋转加速、Antigravity 反重力悬浮与蓝绿星屑、Grok 斜环轨道彗星、Claude 星芒旋放**。完整支持 **待机、工作中（30s 遥测鲜活联动）、思考中（纯白三点）、需处理（macOS Dock 式克制轻跃 + 外环 2 点钟暖黄呼吸点 `#FFC226`）、完成庆祝（2.6s 瞬态彩星）、额度耗尽** 6 种状态，兼容系统「减弱动态效果」，并可在气泡与菜单中一键开关「图标动效」（离线或贴边时零后台占用）。
- **Pulse Desktop 纯黑实体浮条与自定义拖拽排序（Windows + macOS 双端统一）**
  64px 极简纯黑竖向悬浮轨，悬停展开一体式气泡详情，支持左/右屏边缘贴边收起（自动贴边默认关闭，手动贴边随时可用）、点击图钉固定面板、超过 3 个已打开应用自动 3 项分页，透明预留区完全穿透桌面点击；**长按任意应用图标 `0.35s` 即可上下拖拽重排顺序**（普通拖动仍照常移动整个浮窗，气泡右上角也提供 `↑ / ↓` 按钮兜底），排序偏好双端持久保存。
- **双同心环多周期额度（5 小时 + 周）与多模型组自动追踪**
  对同时具备短周期与长周期的应用（如 Antigravity 的 `5h + 周`、Codex Plus 的 `5h + 周`、Claude 的 `5h + 周`、Cursor 的 `Auto + API`）自动渲染**外环 + 内环双同心进度环**与两行清晰数值（如 `5h 78%` / `周 89%`），单窗口账号（如 Codex Pro、Grok Bot）保持简洁单环不变。Antigravity 默认自动聚焦当前剩余比例最低的模型组，也可在展开气泡中一键「固定到外轨」或恢复「外轨自动」。
- **外轨直出完整 `tok/s` 输出速率 + 气泡内完整上下文遥测**
  在悬浮轨下方紧贴一行完整单位的脉冲绿速率（`<100` 保留 1 位小数如 `66.2 tok/s`，`>=100` 自动取整如 `166 tok/s` 避免贴边；详情气泡保留完整小数），即使当前没有运行中的对话，也会保留显示**最近一次对话**的速率。点开气泡可进一步查看本步输出与耗时、均值、峰值、近期趋势折线、上下文窗口占比与缓存命中率。
- **9 款主流 AI 桌面应用双端对齐**
  按实际打开的桌面窗口动态显隐，全面对齐 **Codex、Cursor、Claude、Grok Bot、Antigravity、ZCode、Kimi、豆包工作、WorkBuddy**；应用关闭自动隐藏对应条并暂停查询，不干扰桌面。
- **100% 只读、零注入、免密安全存储**
  不修改或注入任何宿主应用，不读取对话正文、提示词或第三方密码，所有查询本身不消耗模型额度；Windows 使用当前用户 DPAPI，macOS 使用当前用户 `0700`/`0600` 私有目录 + `CryptoKit` AES-GCM 密封存储，更新或重装后不再反复弹出系统钥匙串密码窗。

---

## 下载与安装

前往 **[v1.2.2 正式版发布页](https://github.com/Yueyuyu/pulse-companion/releases/tag/v1.2.2)** 下载对应系统的安装包（历史版本 `v1.2.1`、`v1.2.0`、`v1.2.0-rc.1` 与 `v1.1.0` 仍保留在 Releases）。GitHub 自动生成的 `Source code (zip)` 是源码归档，不是安装程序。

| 平台 | 推荐下载 | 架构与系统要求 | 安装后入口 |
| :--- | :--- | :--- | :--- |
| **Windows** | [Pulse-Companion-1.2.2-Windows-x64-Setup.exe](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/Pulse-Companion-1.2.2-Windows-x64-Setup.exe) | Windows 10 / 11 x64（需系统 WebView2） | 桌面浮条与系统托盘 |
| **macOS** | [Pulse-Companion-1.2.2-macOS-universal.dmg](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/Pulse-Companion-1.2.2-macOS-universal.dmg) | macOS 13+（Apple Silicon 与 Intel 通用原生） | 桌面悬浮轨与顶部菜单栏 |
| **校验清单** | [SHA256SUMS.txt](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/SHA256SUMS.txt) | Windows 与 macOS 通用 | 同一 CI 构建产出的 SHA-256 |

<details>
<summary><strong>安装说明与首次打开前的签名提示（展开查看）</strong></summary>

- **Windows**：双击 `Setup.exe` 按当前用户安装，无需管理员权限、Git 或 Node.js。公开安装包采用官方品牌图标，不包含本机专用机器人资源。
- **macOS**：打开 DMG 将 **Pulse Companion.app** 拖入「应用程序」，弹出镜像后从「应用程序」启动。它是独立原生 Swift/AppKit 宿主，并非上游 Pulse 的重新打包。
- **关于签名**：当前公开构建的 Windows 安装程序暂无 Authenticode 发行签名，macOS 应用仅含 ad-hoc 临时签名（无 Apple Developer ID 签名与公证）。系统可能弹出 SmartScreen 或 Gatekeeper 提示；下载后请务必对照 [SHA256SUMS.txt](https://github.com/Yueyuyu/pulse-companion/releases/download/v1.2.2/SHA256SUMS.txt) 核对 64 位哈希，详细校验步骤见 [安装、校验、升级与卸载指南](docs/install.md)。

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

1. **打开常用 AI 桌面端**：启动已登录的 Codex、Antigravity、Cursor、Claude 或 Grok Bot，Pulse Companion 会自动在屏幕边缘展示对应的品牌环。
2. **一眼查看双周期额度与完整速率**：双周期应用（如 Antigravity、Codex Plus、Claude、Cursor）自动以双同心环 + 两行标签（`5h 78%` / `周 89%`）展示，单窗口应用保持单环；支持速率遥测的应用紧贴显示完整单位的绿色 `tok/s`（`>=100` 自动取整如 `166 tok/s`，`<100` 保留小数如 `66.2 tok/s`）。
3. **拖拽调序与悬停展开**：**长按任意应用图标 `0.35s`** 后上下拖动即可重排展示顺序（普通拖动仍移动整个浮窗）；悬停展开气泡后可点击「固定到外轨」切换 Antigravity 模型组、点击顶部 `↑ / ↓` 调序、点击图钉「固定面板」或在 Codex 中星标关注最多 5 项任务。
4. **按需授权第三方额度**：公开版不会偷读其他桌面应用的登录态；对 Cursor / Claude / Grok Bot 可随时按需点击「使用官方网页登录」授权，对 Antigravity 使用已安装的官方 `agy CLI`，随时可点击「停止读取」并清除本机保存的凭据。

<details>
<summary><strong>查看 Windows 任务完成通知示例</strong></summary>

![Windows 任务完成后显示的通知示例](docs/images/task-notification-completed-v1.1.0.png)

</details>

---

## 只读边界与隐私安全

- **零侵入**：不修改、不替换、不注入 Codex 或任何第三方应用安装目录与运行进程。
- **不读对话内容**：`tok/s`、上下文窗口与缓存命中仅解析本地只读事件与 `gen_metadata` 中的纯数值计数字段，绝不读取聊天正文、代码片段或工具输出。
- **安全凭据隔离**：公开版仅保存你主动通过官方网页授权给 Pulse Companion 的令牌（Windows 走当前用户 DPAPI，macOS 走当前用户 `0700`/`0600` 私有目录 AES-GCM 密封存储，无需反复输入钥匙串密码），禁止重定向泄露 Cookie/Bearer，不上传任何遥测或账户数据到第三方服务器。
- **不消耗模型额度**：所有额度轮询与本地遥测均为只读查询，不会发起任何模型推理请求。

---

## 从源码构建与开发

```bash
# macOS：运行核心业务与只读遥测单元测试
bash macos/test.sh

# macOS：构建并挂载验证通用 DMG（需完整 Xcode）
bash macos/build-dmg.sh ./dist
```

```powershell
# Windows：编译共享业务与离线验证
.\build.ps1
.\verify.ps1 -Development -Offline

# Windows：编译并自测 Pulse 宿主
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

Pulse Companion（原 Codex Desktop Companion）是独立社区项目，基于 [MIT License](LICENSE) 开源，不是 OpenAI、Anthropic、Cursor、Google 或 [上游 Pulse](https://github.com/qunqin24/Pulse) 的官方发行版。界面视觉体系来自配套的 [UI Design Lab](https://github.com/Yueyuyu/ui-design-lab/tree/051ff68cabfd52b3757429b0dd13d5aa7e8e0a9e/systems/pulse-desktop)，第三方品牌图标与组件许可详见 `docs/licenses/` 及 [UPSTREAM.md](https://github.com/Yueyuyu/ui-design-lab/blob/051ff68cabfd52b3757429b0dd13d5aa7e8e0a9e/systems/pulse-desktop/UPSTREAM.md)。
