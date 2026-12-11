import AppKit
import SwiftUI

struct DetectedAIAppInfo: Identifiable, Equatable {
    let id: PulseAppID
    let installed: Bool
    let running: Bool
    let detail: String
}

enum HaloEnvironmentScanner {
    static func scanInstalledApps(runningApps: Set<PulseAppID> = [], language: AppLanguage = .system) -> [DetectedAIAppInfo] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let appSearchRoots = ["/Applications", "\(home)/Applications"]

        func hasBundle(_ names: [String]) -> Bool {
            for root in appSearchRoots {
                for name in names {
                    if fm.fileExists(atPath: "\(root)/\(name)") { return true }
                }
            }
            return false
        }

        func hasExecutable(_ paths: [String]) -> Bool {
            paths.contains(where: { fm.isExecutableFile(atPath: $0) })
        }

        let codexInstalled = hasBundle(["Codex.app"]) || fm.fileExists(atPath: "\(home)/.codex")
        let agyInstalled = hasBundle(["Antigravity.app"])
            || hasExecutable(["/usr/local/bin/agy", "/opt/homebrew/bin/agy", "\(home)/.local/bin/agy", "\(home)/.antigravity/antigravity/bin/agy"])
            || fm.fileExists(atPath: "\(home)/.gemini/antigravity")
        let cursorInstalled = hasBundle(["Cursor.app"]) || fm.fileExists(atPath: "\(home)/.cursor")
        let claudeInstalled = hasBundle(["Claude.app"]) || fm.fileExists(atPath: "\(home)/.claude")
        let grokInstalled = hasBundle(["Grok.app", "Grok Bot.app"])

        let candidates: [(PulseAppID, Bool, String, String)] = [
            (.codex, codexInstalled, "本地只读 App Server", "Local read-only App Server"),
            (.antigravity, agyInstalled, "官方 agy CLI + 本地数值日志", "Official agy CLI + local numeric logs"),
            (.cursor, cursorInstalled, "按需官方只读授权", "Opt-in official read-only auth"),
            (.claude, claudeInstalled, "按需官方 OAuth 只读", "Opt-in official OAuth read-only"),
            (.grokBot, grokInstalled, "按需官方只读授权", "Opt-in official read-only auth")
        ]

        return candidates.map { id, installed, zhDetail, enDetail in
            let isRunning = runningApps.contains(id)
            return DetectedAIAppInfo(
                id: id,
                installed: installed || isRunning,
                running: isRunning,
                detail: HaloI18n.text(zhDetail, en: enDetail, language: language)
            )
        }
    }
}

@MainActor
private final class OnboardingUIState: ObservableObject {
    @Published var step: Int = 0
    @Published var scanned: [DetectedAIAppInfo] = []
}

@MainActor
final class HaloOnboardingWindowController: NSObject, NSWindowDelegate {
    private let dashboard: Dashboard
    private let uiState = OnboardingUIState()
    private var window: NSWindow?
    private var onComplete: (() -> Void)?

    init(dashboard: Dashboard) {
        self.dashboard = dashboard
        super.init()
    }

    func show(onComplete: (() -> Void)? = nil) {
        self.onComplete = onComplete
        uiState.step = 0
        uiState.scanned = HaloEnvironmentScanner.scanInstalledApps(runningApps: Set(dashboard.visibleApps), language: dashboard.appLanguage)
        if window == nil {
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 660, height: 500),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            win.title = HaloI18n.text("欢迎使用 HaloDock", en: "Welcome to HaloDock", language: dashboard.appLanguage)
            win.titlebarAppearsTransparent = true
            win.isReleasedWhenClosed = false
            win.isRestorable = false
            win.minSize = NSSize(width: 640, height: 480)
            win.maxSize = NSSize(width: 720, height: 540)
            win.delegate = self

            let root = HaloOnboardingView(
                model: dashboard,
                ui: uiState,
                onFinish: { [weak self] in
                    self?.completeAndClose()
                },
                onSkip: { [weak self] in
                    self?.completeAndClose()
                }
            )
            win.contentViewController = NSHostingController(rootView: root)
            win.center()
            window = win
        }
        window?.appearance = NSAppearance(named: dashboard.controlCenterTheme.nsAppearanceName(floatingHex: dashboard.floatingSurfaceHex))
        window?.backgroundColor = dashboard.controlCenterTheme.nsWindowBackground(floatingHex: dashboard.floatingSurfaceHex)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func completeAndClose() {
        dashboard.markOnboardingCompleted()
        let cb = onComplete
        onComplete = nil
        window?.orderOut(nil)
        cb?()
    }

    func windowWillClose(_ notification: Notification) {
        dashboard.markOnboardingCompleted()
        let cb = onComplete
        onComplete = nil
        cb?()
    }
}

private struct HaloOnboardingView: View {
    @ObservedObject var model: Dashboard
    @ObservedObject var ui: OnboardingUIState
    let onFinish: () -> Void
    let onSkip: () -> Void

    private var palette: ControlCenterPalette {
        ControlCenterPalette.forTheme(model.controlCenterTheme, floatingHex: model.floatingSurfaceHex)
    }

    private func t(_ zh: String, _ en: String) -> String {
        HaloI18n.text(zh, en: en, language: model.appLanguage)
    }

    var body: some View {
        VStack(spacing: 0) {
            // 顶部步骤条
            HStack(spacing: 12) {
                if let icon = CompanionPanel.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("欢迎使用 HaloDock", "Welcome to HaloDock"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("3 步完成只读额度监测与桌面悬浮轨配置（可随时跳过）", "3 quick steps to configure read-only quota monitoring & floating rail"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer()
                stepDots
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 16)

            Divider().overlay(palette.border)

            // 固定高度主体区，确保切换步骤 0px 跳动
            Group {
                if ui.step == 0 {
                    stepOneScanView
                } else if ui.step == 1 {
                    stepTwoSourcesView
                } else {
                    stepThreePreferencesView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)

            Divider().overlay(palette.border)

            // 底部按钮栏
            HStack {
                Button(t("跳过引导", "Skip")) {
                    onSkip()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.inkMuted)

                Spacer()

                if ui.step > 0 {
                    Button(t("上一步", "Back")) {
                        withAnimation(.easeInOut(duration: 0.16)) { ui.step -= 1 }
                    }
                    .buttonStyle(.bordered)
                }

                if ui.step < 2 {
                    Button(t("下一步", "Next")) {
                        withAnimation(.easeInOut(duration: 0.16)) { ui.step += 1 }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.green)
                } else {
                    Button(t("完成并进入控制中心", "Finish & Open Control Center")) {
                        onFinish()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(palette.green)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .background(palette.windowBg)
        .foregroundStyle(palette.inkPrimary)
        .preferredColorScheme(palette.isLight ? .light : .dark)
        .onAppear {
            if ui.scanned.isEmpty {
                let running = Set(model.visibleApps)
                ui.scanned = HaloEnvironmentScanner.scanInstalledApps(runningApps: running, language: model.appLanguage)
            }
        }
    }

    private var stepDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { idx in
                Capsule()
                    .fill(idx == ui.step ? palette.green : palette.borderStrong)
                    .frame(width: idx == ui.step ? 20 : 7, height: 7)
            }
        }
    }

    private var stepOneScanView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(t("1. 自动扫描本机 AI 助手", "1. Detected AI Apps on This Mac"))
                .font(.system(size: 14, weight: .semibold))

            Text(t("HaloDock 严格遵守 100% 只读与零侵入原则：不读聊天正文、不改宿主应用、不消耗任何模型额度。",
                   "HaloDock is 100% read-only & non-invasive: never reads chat prompts, modifies host apps, or consumes quota."))
                .font(.system(size: 12))
                .foregroundStyle(palette.inkSecondary)

            VStack(spacing: 8) {
                ForEach(ui.scanned) { item in
                    HStack(spacing: 12) {
                        Circle()
                            .fill(item.installed ? palette.green : palette.inkMuted.opacity(0.35))
                            .frame(width: 8, height: 8)
                        Text(item.id.displayName)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 110, alignment: .leading)
                        Text(item.detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkMuted)
                        Spacer()
                        Text(item.running
                             ? t("运行中", "Running")
                             : (item.installed ? t("已安装", "Installed") : t("未检测到", "Not Found")))
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                (item.installed ? palette.green.opacity(0.15) : palette.subtleFill),
                                in: Capsule()
                            )
                            .foregroundStyle(item.installed ? palette.green : palette.inkMuted)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.border, lineWidth: 1))
                }
            }
        }
    }

    private var stepTwoSourcesView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(t("2. 按需启用只读额度来源", "2. Opt-In Read-Only Quota Sources"))
                .font(.system(size: 14, weight: .semibold))
            Text(t("Codex 会自动通过本地只读通道连接；Antigravity、Cursor 与 Claude 均需你主动点击授权，随时可清除凭据。",
                   "Codex connects automatically via local read-only channel. Antigravity, Cursor, and Claude require explicit opt-in."))
                .font(.system(size: 12))
                .foregroundStyle(palette.inkSecondary)

            VStack(spacing: 10) {
                let agySnap = model.extraApps[.antigravity]
                let agyActive = agySnap?.quotaState == .ready || agySnap?.readMode == .auto
                onboardingActionRow(
                    title: "Antigravity (agy CLI)",
                    subtitle: t("调用官方只读 `agy /usage` 获取 Gemini 与 Claude/GPT 5h + 周额度",
                                "Query official read-only `agy /usage` for Gemini & Claude/GPT quotas"),
                    buttonTitle: agyActive ? t("已启用", "Enabled") : t("启用 agy CLI", "Enable agy CLI"),
                    active: agyActive
                ) {
                    model.enableAntigravityCLI()
                }

                let cursorSnap = model.extraApps[.cursor]
                let cursorActive = cursorSnap?.quotaState == .ready || cursorSnap?.hasStoredCredential == true
                onboardingActionRow(
                    title: "Cursor",
                    subtitle: t("通过官方网页只读账户读取剩余额度", "Read remaining quota via official Cursor account"),
                    buttonTitle: cursorActive ? t("已授权", "Authorized") : t("官方只读授权", "Authorize"),
                    active: cursorActive
                ) {
                    model.authorizeApp(.cursor)
                }

                let claudeSnap = model.extraApps[.claude]
                let claudeActive = claudeSnap?.quotaState == .ready || claudeSnap?.hasStoredCredential == true
                onboardingActionRow(
                    title: "Claude",
                    subtitle: t("通过官方 OAuth（仅 `user:profile` 只读范围）获取额度", "Official OAuth (`user:profile` read-only scope)"),
                    buttonTitle: claudeActive ? t("已授权", "Authorized") : t("官方只读授权", "Authorize"),
                    active: claudeActive
                ) {
                    model.authorizeApp(.claude)
                }
            }
        }
    }

    private var stepThreePreferencesView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(t("3. 主题外观、全屏避让与启动习惯", "3. Appearance, Fullscreen & Startup"))
                .font(.system(size: 14, weight: .semibold))

            HStack(spacing: 8) {
                Text(t("主面板主题", "Panel Theme"))
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                ForEach(ControlCenterTheme.allCases) { theme in
                    let selected = model.controlCenterTheme == theme
                    Button(theme.title(language: model.appLanguage)) {
                        model.setControlCenterTheme(theme)
                    }
                    .buttonStyle(.bordered)
                    .tint(selected ? palette.green : palette.inkSecondary)
                }
            }

            HStack(spacing: 6) {
                Text(t("浮窗底色", "Rail Color"))
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                ForEach(FloatingColorPreset.all.prefix(5)) { preset in
                    let selected = model.floatingSurfaceHex == preset.hex
                    Button {
                        model.setFloatingSurfaceHex(preset.hex)
                    } label: {
                        Circle()
                            .fill(Color(red: preset.rgb.red, green: preset.rgb.green, blue: preset.rgb.blue))
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(selected ? palette.green : palette.borderStrong, lineWidth: selected ? 2.5 : 1))
                    }
                    .buttonStyle(.plain)
                    .help(preset.name)
                }
            }

            Toggle(
                t("全屏应用自动避让浮窗（含 MacBook 刘海屏）", "Hide floating rail automatically in fullscreen apps"),
                isOn: Binding(
                    get: { model.floatingVisibilityMode == .autoHideOnFullscreen },
                    set: { model.setFloatingVisibilityMode($0 ? .autoHideOnFullscreen : .alwaysShow) }
                )
            )
            .font(.system(size: 12.5))

            Toggle(
                t("启用全局快捷键（⌥H 面板 · ⌥P 浮窗 · ⌥N 待处理任务）", "Enable global hotkeys (⌥H Panel · ⌥P Rail · ⌥N Attention)"),
                isOn: Binding(
                    get: { model.hotKeyConfig.enabled },
                    set: { model.setHotKeysEnabled($0) }
                )
            )
            .font(.system(size: 12.5))

            Toggle(
                t("登录自启时静默常驻后台（不弹出控制中心大窗）", "Start silently in background when launched at login"),
                isOn: Binding(
                    get: { model.silentLoginLaunch },
                    set: { model.setSilentLoginLaunch($0) }
                )
            )
            .font(.system(size: 12.5))

            HStack {
                Text(t("开机自动启动 HaloDock", "Launch HaloDock at login"))
                    .font(.system(size: 12.5))
                Spacer()
                Button(model.loginStatus == .enabled ? t("已开启（点击关闭）", "Enabled (Disable)") : t("开启开机自启", "Enable Launch at Login")) {
                    model.toggleLogin()
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func onboardingActionRow(title: String, subtitle: String, buttonTitle: String, active: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(subtitle).font(.system(size: 11.5)).foregroundStyle(palette.inkMuted)
            }
            Spacer()
            Button(buttonTitle, action: action)
                .buttonStyle(.bordered)
                .tint(active ? palette.green : palette.accentBlue)
        }
        .padding(12)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.border, lineWidth: 1))
    }
}
