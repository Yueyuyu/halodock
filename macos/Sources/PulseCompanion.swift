import AppKit
import Carbon.HIToolbox
import Darwin
import UserNotifications

@MainActor
final class CompanionDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private let dashboard = Dashboard()
    private var item: NSStatusItem?
    private var panel: NSPopover?
    private var floatingWindow: FloatingWindowController?
    private var controlCenter: ControlCenterWindowController?
    private var onboarding: HaloOnboardingWindowController?
    private var hotKeyManager: HaloGlobalHotKeyManager?
    private var reopenObserver: NSObjectProtocol?
    private var sigtermSource: DispatchSourceSignal?
    private let isSilentCLIArg: Bool

    init(isSilentCLIArg: Bool = false) {
        self.isSilentCLIArg = isSilentCLIArg
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        item.button?.image = CompanionPanel.statusIcon()
        item.button?.imagePosition = .imageLeading
        item.button?.toolTip = "HaloDock AI 额度与任务"
        item.button?.setAccessibilityLabel("HaloDock")
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        panel = CompanionPanel.make(dashboard)
        let floating = FloatingWindowController(dashboard: dashboard)
        self.floatingWindow = floating
        let center = ControlCenterWindowController(dashboard: dashboard)
        self.controlCenter = center
        let onboardingController = HaloOnboardingWindowController(dashboard: dashboard)
        self.onboarding = onboardingController
        let hotKeys = HaloGlobalHotKeyManager()
        hotKeys.onToggleControlCenter = { [weak self] in
            self?.panel?.performClose(nil)
            self?.controlCenter?.toggleVisibility()
        }
        hotKeys.onToggleFloating = { [weak self] in
            self?.dashboard.toggleFloatingVisible()
        }
        hotKeys.onJumpToAttention = { [weak self] in
            self?.dashboard.jumpToPriorityTaskOrOpenTasks()
        }
        hotKeys.onStatus = { [weak self] status in self?.dashboard.registrationStatus = status }
        hotKeys.apply(dashboard.hotKeyConfig)
        self.hotKeyManager = hotKeys
        installCleanShutdownSignalHandler()
        dashboard.onBadgeChange = { [weak self] percent in self?.item?.button?.title = percent.map { " " + String($0) + "%" } ?? "" }
        dashboard.onFloatingSettingsChange = { [weak floating] in floating?.applyVisibilityAndLevel() }
        dashboard.onResetFloatingPosition = { [weak floating] in floating?.resetPosition() }
        dashboard.onHotKeysChange = { [weak self] in
            guard let self else { return }
            self.hotKeyManager?.apply(self.dashboard.hotKeyConfig)
        }
        dashboard.onOpenControlCenter = { [weak self] section in
            self?.panel?.performClose(nil)
            self?.controlCenter?.show(section: section)
        }
        dashboard.onOpenUsageForApp = { [weak self] appID in
            self?.panel?.performClose(nil)
            self?.controlCenter?.showUsage(for: appID)
        }
        dashboard.onOpenOnboarding = { [weak self] in
            self?.panel?.performClose(nil)
            self?.onboarding?.show(onComplete: nil)
        }
        reopenObserver = DistributedNotificationCenter.default().addObserver(
            forName: ControlCenterWindowController.reopenNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.controlCenter?.show()
            }
        }
        floating.start()
        dashboard.start()
        let launchedAsLoginItem = Self.wasLaunchedAsLoginItem()
        if dashboard.shouldPresentOnboardingOnLaunch(isSelfTest: false) && !isSilentCLIArg && !launchedAsLoginItem {
            onboardingController.show { [weak center] in
                center?.show()
            }
        } else if HaloLaunchPolicy.shouldOpenControlCenterAtLaunch(
            openOnManualLaunch: dashboard.openControlCenterOnLaunch,
            silentLoginLaunch: dashboard.silentLoginLaunch,
            isLoginItemLaunch: launchedAsLoginItem,
            isSilentCLIArg: isSilentCLIArg
        ) {
            center.show()
        }
    }

    private static func wasLaunchedAsLoginItem() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication),
              let prop = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData)) else {
            return false
        }
        return prop.enumCodeValue == DescType(keyAELaunchedAsLogInItem)
    }

    private func installCleanShutdownSignalHandler() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            NSApp.terminate(nil)
        }
        source.resume()
        sigtermSource = source
    }

    @objc private func togglePanel() {
        guard let panel, let button = item?.button else { return }
        if panel.isShown { panel.performClose(nil) }
        else {
            dashboard.checkSettings()
            panel.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            panel.contentViewController?.view.window?.makeKey()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controlCenter?.show()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        sigtermSource?.cancel()
        sigtermSource = nil
        hotKeyManager?.stop()
        hotKeyManager = nil
        if let reopenObserver {
            DistributedNotificationCenter.default().removeObserver(reopenObserver)
            self.reopenObserver = nil
        }
        controlCenter?.closeForShutdown()
        floatingWindow?.stop()
        dashboard.stop()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                              withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
        completion([.banner, .list])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                             withCompletionHandler completion: @escaping () -> Void) {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let id = ThreadIdentity.parse(response.notification.request.content.userInfo["threadID"]) else { completion(); return }
        DispatchQueue.main.async { [weak self] in self?.dashboard.open(id); completion() }
    }
}

@main
enum PulseCompanion {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments == ["--self-test"] { exit(OfflineBundleSmoke.run() ? 0 : 1) }
        let isSilentArg = arguments.contains("--silent")
        let filteredArgs = arguments.filter { $0 != "--silent" }
        guard filteredArgs.isEmpty || (filteredArgs.count == 1 && filteredArgs[0].hasPrefix("-psn_")) else { exit(64) }
        if NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.yueyuyu.halodock")
            .contains(where: { $0.processIdentifier != getpid() && !$0.isTerminated }) {
            if !isSilentArg {
                DistributedNotificationCenter.default().postNotificationName(
                    ControlCenterWindowController.reopenNotificationName,
                    object: nil,
                    userInfo: nil,
                    deliverImmediately: true
                )
            }
            return
        }
        // 只影响本进程；Codex 在写入期间退出时由连接层处理 EPIPE，不使菜单栏一起退出。
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = CompanionDelegate(isSilentCLIArg: isSilentArg)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

enum OfflineBundleSmoke {
    /// 从打包后的可执行文件调用：不启动监视器、不创建菜单栏项、不请求通知、不开对话、
    /// 不读真实偏好。真实面板布局在未展示的窗口渲染，不能替代真机交互或真实账户验收。
    @MainActor static func run() -> Bool {
        guard Bundle.main.bundleIdentifier == "io.github.yueyuyu.halodock",
              let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !version.isEmpty, let icon = CompanionPanel.icon,
              let settings = UserDefaults(suiteName: "io.github.yueyuyu.halodock.smoke." + UUID().uuidString) else {
            print("FAIL bundle metadata/icon"); return false
        }
        let originalSize = icon.size
        guard let badge = CompanionPanel.statusIcon(), badge !== icon, icon.size == originalSize,
              badge.size == NSSize(width: 23, height: 23) else { print("FAIL menu icon copy"); return false }
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let model = Dashboard(defaults: settings)
        model.apply(.unavailable("未检测到 Codex 桌面端"))
        let panel = CompanionPanel.make(model)
        guard !panel.isShown, panel.behavior == .transient, let host = panel.contentViewController else {
            print("FAIL native popover"); return false
        }
        let rect = NSRect(origin: .zero, size: CompanionPanel.size)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host.view
        host.view.frame = rect
        host.view.layoutSubtreeIfNeeded()
        guard !window.isVisible, model.feed.rows == nil, model.quota == nil, !model.connected,
              model.status == "未检测到 Codex 桌面端", host.view.bounds.size == CompanionPanel.size,
              let bitmap = host.view.bitmapImageRepForCachingDisplay(in: rect) else {
            print("FAIL offline native surface"); return false
        }
        host.view.cacheDisplay(in: rect, to: bitmap)
        // 无前台 WindowServer 合成的 CI 会话可能只返回空的 layer 缓存；仍须在该
        // 可执行文件内栅格化同一份真实面板，并检查有色像素，而不能只接受尺寸。
        if !hasInk(bitmap, minWidth: Int(CompanionPanel.size.width), minHeight: Int(CompanionPanel.size.height)) {
            guard let alternate = CompanionPanel.offscreenBitmap(model),
                  hasInk(alternate, minWidth: Int(CompanionPanel.size.width), minHeight: Int(CompanionPanel.size.height)) else {
                print("FAIL blank native surface"); return false
            }
        }
        guard let floatingCompact = FloatingWindowController.offscreenBitmap(model, mode: .compact),
              hasInk(floatingCompact, minWidth: Int(FloatingPlacement.canvasWidth), minHeight: Int(FloatingPlacement.canvasHeight)),
              let floatingBerthCompact = FloatingWindowController.offscreenBitmap(model, mode: .compact, attached: true),
              hasInk(floatingBerthCompact, minWidth: Int(FloatingPlacement.canvasWidth), minHeight: Int(FloatingPlacement.canvasHeight)),
              let floatingExpanded = FloatingWindowController.offscreenBitmap(model, mode: .expanded),
              hasInk(floatingExpanded, minWidth: Int(FloatingPlacement.canvasWidth), minHeight: Int(FloatingPlacement.canvasHeight)),
              let floatingBerthExpanded = FloatingWindowController.offscreenBitmap(model, mode: .expanded, attached: true),
              hasInk(floatingBerthExpanded, minWidth: Int(FloatingPlacement.canvasWidth), minHeight: Int(FloatingPlacement.canvasHeight)),
              let networkExpanded = FloatingWindowController.offscreenBitmap(model, mode: .expanded, selectedNetwork: true),
              hasInk(networkExpanded, minWidth: Int(FloatingPlacement.canvasWidth), minHeight: Int(FloatingPlacement.canvasHeight)) else {
            print("FAIL blank floating dock"); return false
        }
        model.setFloatingSurfaceHex("#F8FAFC")
        guard let floatingLightExpanded = FloatingWindowController.offscreenBitmap(model, mode: .expanded),
              hasInk(floatingLightExpanded, minWidth: Int(FloatingPlacement.canvasWidth), minHeight: Int(FloatingPlacement.canvasHeight)),
              let networkLightExpanded = FloatingWindowController.offscreenBitmap(model, mode: .expanded, selectedNetwork: true),
              hasInk(networkLightExpanded, minWidth: Int(FloatingPlacement.canvasWidth), minHeight: Int(FloatingPlacement.canvasHeight)) else {
            print("FAIL blank light floating dock"); return false
        }
        model.resetFloatingSurfaceColor()
        for scale in [0.80, 1.30] {
            model.setFloatingRailScale(scale)
            let expW = Int(FloatingPlacement.scaledCanvasWidth(scale: scale))
            let expH = Int(FloatingPlacement.scaledCanvasHeight(logicalHeight: FloatingPlacement.canvasHeight, scale: scale))
            guard let scaledExpanded = FloatingWindowController.offscreenBitmap(model, mode: .expanded, attached: true),
                  hasInk(scaledExpanded, minWidth: expW, minHeight: expH) else {
                print("FAIL blank scaled floating dock scale=\(scale)")
                return false
            }
        }
        model.resetFloatingRailScale()
        let qaDir = ProcessInfo.processInfo.environment["HALODOCK_DUMP_QA_DIR"]
        for theme in ControlCenterTheme.allCases {
            for section in ControlCenterSection.allCases {
                let tabs: [ControlCenterPreferencesTab] = (section == .preferences) ? ControlCenterPreferencesTab.allCases : [.appearance]
                for prefTab in tabs {
                    guard let controlCenterBitmap = ControlCenterWindowController.offscreenBitmap(model, section: section, theme: theme, preferencesTab: prefTab),
                          hasInk(controlCenterBitmap, minWidth: 960, minHeight: 640) else {
                        print("FAIL blank control center theme=\(theme.rawValue) section=\(section.rawValue) tab=\(prefTab.rawValue)")
                        return false
                    }
                    if let qaDir, !qaDir.isEmpty, theme == .light,
                       (section == .overview || section == .preferences) {
                        let outDir = URL(fileURLWithPath: qaDir, isDirectory: true)
                        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
                        if let fullBmp = ControlCenterWindowController.windowPreviewBitmap(model, section: section, theme: theme, preferencesTab: prefTab, size: NSSize(width: 1000, height: 680)),
                           let png = fullBmp.representation(using: .png, properties: [:]) {
                            let fileName = section == .preferences ? "cc-1000x680-prefs-\(prefTab.rawValue).png" : "cc-1000x680-\(section.rawValue).png"
                            try? png.write(to: outDir.appendingPathComponent(fileName))
                        }
                        if section == .preferences,
                           let narrowBmp = ControlCenterWindowController.windowPreviewBitmap(model, section: section, theme: theme, preferencesTab: prefTab, size: NSSize(width: 760, height: 540)),
                           let narrowPng = narrowBmp.representation(using: .png, properties: [:]) {
                            try? narrowPng.write(to: outDir.appendingPathComponent("cc-760x540-prefs-\(prefTab.rawValue).png"))
                        }
                    }
                }
            }
        }
        guard verifyPopulatedUsageLayoutSmoke(qaDir: qaDir) else {
            print("FAIL populated usage narrow/wide layout smoke")
            return false
        }
        print("PASS mounted native bundle: version=" + version + " icon=ok popover=ok floating=ok control-center=ok offscreen-render=ok account=not-tested")
        return true
    }

    @MainActor private static func verifyPopulatedUsageLayoutSmoke(qaDir: String?) -> Bool {
        guard let settings = UserDefaults(suiteName: "io.github.yueyuyu.halodock.smoke.usage." + UUID().uuidString) else {
            return false
        }
        settings.set(["codex", "antigravity"], forKey: "pulseAppOrder")
        let usageModel = Dashboard(defaults: settings)
        let now = Date()
        let c1Rst = Int64(now.addingTimeInterval(-2 * 86_400).timeIntervalSince1970 * 1000.0)
        let c2RstDate = now.addingTimeInterval(4 * 86_400)
        let c2Rst = Int64(c2RstDate.timeIntervalSince1970 * 1000.0)

        let agySnap = AppQuotaSnapshot(
            id: .antigravity,
            isOpen: true,
            quotaState: .ready,
            readMode: .auto,
            windows: [
                QuotaWindow(id: "gemini-5h", label: "Gemini 模型 · 5 小时限额", remaining: 74, remainingPercent: 74.0, reset: now.addingTimeInterval(3 * 3600), group: "Gemini 模型"),
                QuotaWindow(id: "gemini-weekly", label: "Gemini 模型 · 周限额", remaining: 67, remainingPercent: 67.5, reset: c2RstDate, group: "Gemini 模型")
            ],
            sourceLabel: "agy CLI 本地只读",
            notice: nil,
            hasStoredCredential: false,
            updatedAt: now
        )
        usageModel.applyExtraSnapshots([.antigravity: agySnap], codexOpen: true)

        let records: [DailyWeeklyQuotaRecord] = [
            // Codex: reproduces exact user screenshot scenario ("GPT-6.3 Astra 100%" + 新周期 + 低样本 + 回填, and 4-digit requestCount)
            DailyWeeklyQuotaRecord(
                dateKey: "2026-12-25", appID: "codex", seriesKey: "codex::weekly",
                windowLabel: "周限额", modelGroupLabel: nil,
                estimatedFullTokens: 813_230_000, estimatedFullCostUSD: 554.10,
                usedTokens: 496_070_000, usedCostUSD: 338.00, usedPercent: 61.0, remainingPercent: 39.0,
                requestCount: 3726, resetsAtMs: c1Rst, planLabel: "ChatGPT Pro", hasFallbackPricing: false, sampleSource: "backfill",
                recordedAtMs: Int64(now.addingTimeInterval(-3 * 86_400).timeIntervalSince1970 * 1000.0),
                dominantModel: "GPT-6.3 Astra", dominantModelKey: "gpt-6.3-astra", dominantModelShare: 1.0,
                modelSlices: [
                    QuotaModelUsageSlice(modelKey: "gpt-6.3-astra", modelName: "GPT-6.3 Astra", usedTokens: 496_070_000, usedCostUSD: 338.00, requestCount: 3726, share: 1.0)
                ]
            ),
            DailyWeeklyQuotaRecord(
                dateKey: "2026-12-27", appID: "codex", seriesKey: "codex::weekly",
                windowLabel: "周限额", modelGroupLabel: nil,
                estimatedFullTokens: 851_380_000, estimatedFullCostUSD: 530.25,
                usedTokens: 68_110_000, usedCostUSD: 42.42, usedPercent: 8.0, remainingPercent: 92.0,
                requestCount: 587, resetsAtMs: c2Rst, planLabel: "ChatGPT Pro", hasFallbackPricing: false, sampleSource: "backfill",
                recordedAtMs: Int64(now.addingTimeInterval(-86_400).timeIntervalSince1970 * 1000.0),
                dominantModel: "GPT-6.3 Astra", dominantModelKey: "gpt-6.3-astra", dominantModelShare: 1.0,
                modelSlices: [
                    QuotaModelUsageSlice(modelKey: "gpt-6.3-astra", modelName: "GPT-6.3 Astra", usedTokens: 68_110_000, usedCostUSD: 42.42, requestCount: 587, share: 1.0)
                ]
            ),
            DailyWeeklyQuotaRecord(
                dateKey: "2026-12-28", appID: "codex", seriesKey: "codex::weekly",
                windowLabel: "周限额", modelGroupLabel: nil,
                estimatedFullTokens: 842_000_000, estimatedFullCostUSD: 548.80,
                usedTokens: 210_500_000, usedCostUSD: 137.20, usedPercent: 25.0, remainingPercent: 75.0,
                requestCount: 1842, resetsAtMs: c2Rst, planLabel: "ChatGPT Pro", hasFallbackPricing: false, sampleSource: "live",
                recordedAtMs: Int64(now.timeIntervalSince1970 * 1000.0),
                dominantModel: "GPT-6.3 Astra", dominantModelKey: "gpt-6.3-astra", dominantModelShare: 1.0,
                modelSlices: [
                    QuotaModelUsageSlice(modelKey: "gpt-6.3-astra", modelName: "GPT-6.3 Astra", usedTokens: 210_500_000, usedCostUSD: 137.20, requestCount: 1842, share: 1.0)
                ]
            ),
            // Antigravity: multi-model shared pool with model capacity ruler + intra-cycle marginal shift + raw mix hint
            DailyWeeklyQuotaRecord(
                dateKey: "2026-12-24", appID: "antigravity", seriesKey: "antigravity::gemini",
                windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
                estimatedFullTokens: 1_300_000_000, estimatedFullCostUSD: 750.0,
                usedTokens: 520_000_000, usedCostUSD: 300.0, usedPercent: 40.0, remainingPercent: 60.0,
                requestCount: 612, resetsAtMs: c1Rst, planLabel: "Google AI Ultra", hasFallbackPricing: false, sampleSource: "backfill",
                recordedAtMs: Int64(now.addingTimeInterval(-4 * 86_400).timeIntervalSince1970 * 1000.0),
                dominantModel: "Gemini Carbon", dominantModelKey: "gemini-carbon", dominantModelShare: 1.0,
                modelSlices: [
                    QuotaModelUsageSlice(modelKey: "gemini-carbon", modelName: "Gemini Carbon", usedTokens: 520_000_000, usedCostUSD: 300.0, requestCount: 612, share: 1.0)
                ]
            ),
            DailyWeeklyQuotaRecord(
                dateKey: "2026-12-27", appID: "antigravity", seriesKey: "antigravity::gemini",
                windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
                estimatedFullTokens: 5_560_000_000, estimatedFullCostUSD: 1941.5,
                usedTokens: 722_800_000, usedCostUSD: 252.4, usedPercent: 13.0, remainingPercent: 87.0,
                requestCount: 2933, resetsAtMs: c2Rst, planLabel: "Google AI Ultra", hasFallbackPricing: false, sampleSource: "live",
                recordedAtMs: Int64(now.addingTimeInterval(-86_400).timeIntervalSince1970 * 1000.0),
                dominantModel: "Gemini Neon", dominantModelKey: "gemini-neon", dominantModelShare: 0.91,
                modelSlices: [
                    QuotaModelUsageSlice(modelKey: "gemini-neon", modelName: "Gemini Neon", usedTokens: 677_000_000, usedCostUSD: 229.0, requestCount: 2680, share: 0.9073),
                    QuotaModelUsageSlice(modelKey: "gemini-carbon", modelName: "Gemini Carbon", usedTokens: 45_800_000, usedCostUSD: 23.4, requestCount: 253, share: 0.0927)
                ]
            ),
            DailyWeeklyQuotaRecord(
                dateKey: "2026-12-28", appID: "antigravity", seriesKey: "antigravity::gemini",
                windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
                estimatedFullTokens: 3_180_000_000, estimatedFullCostUSD: 1303.1,
                usedTokens: 1_033_500_000, usedCostUSD: 423.5, usedPercent: 32.5, remainingPercent: 67.5,
                requestCount: 4197, resetsAtMs: c2Rst, planLabel: "Google AI Ultra", hasFallbackPricing: false, sampleSource: "live",
                recordedAtMs: Int64(now.timeIntervalSince1970 * 1000.0),
                dominantModel: "Gemini Neon", dominantModelKey: "gemini-neon", dominantModelShare: 0.63,
                modelSlices: [
                    QuotaModelUsageSlice(modelKey: "gemini-neon", modelName: "Gemini Neon", usedTokens: 786_000_000, usedCostUSD: 266.0, requestCount: 3010, share: 0.6281),
                    QuotaModelUsageSlice(modelKey: "gemini-carbon", modelName: "Gemini Carbon", usedTokens: 247_500_000, usedCostUSD: 157.5, requestCount: 1187, share: 0.3719)
                ]
            )
        ]

        usageModel.applyUsageBilling(UsageBillingSnapshot(
            updatedAt: now,
            isScanning: false,
            requests: [],
            errors: [],
            quotaHistory: [],
            dailyWeeklyRecords: records,
            detectedPlans: [.codex: "ChatGPT Pro", .antigravity: "Google AI Ultra"],
            pricingRules: ModelPriceRule.defaultRules
        ))

        for theme in [ControlCenterTheme.light, ControlCenterTheme.dark] {
            guard let narrowBmp = ControlCenterWindowController.offscreenBitmap(
                usageModel,
                section: .usage,
                theme: theme,
                size: ControlCenterWindowController.minSize
            ),
            hasInk(narrowBmp, minWidth: 740, minHeight: 520) else {
                return false
            }
        }

        if let qaDir, !qaDir.isEmpty {
            let outDir = URL(fileURLWithPath: qaDir, isDirectory: true)
            try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
            let dumps: [(String, ControlCenterTheme, NSSize)] = [
                ("cc-760x540-usage-light.png", .light, NSSize(width: 760, height: 540)),
                ("cc-760x1680-usage-light.png", .light, NSSize(width: 760, height: 1680)),
                ("cc-760x1680-usage-dark.png", .dark, NSSize(width: 760, height: 1680)),
                ("cc-1000x1480-usage-light.png", .light, NSSize(width: 1000, height: 1480))
            ]
            for (name, theme, sz) in dumps {
                if let bmp = ControlCenterWindowController.windowPreviewBitmap(usageModel, section: .usage, theme: theme, size: sz),
                   let png = bmp.representation(using: .png, properties: [:]) {
                    try? png.write(to: outDir.appendingPathComponent(name))
                }
            }
        }
        return true
    }

    @MainActor private static func hasInk(_ bitmap: NSBitmapImageRep, minWidth: Int, minHeight: Int) -> Bool {
        guard bitmap.pixelsWide >= minWidth,
              bitmap.pixelsHigh >= minHeight else { return false }
        var colors = Set<Int>()
        for y in stride(from: 2, to: bitmap.pixelsHigh, by: 5) {
            for x in stride(from: 2, to: bitmap.pixelsWide, by: 5) {
                guard let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), c.alphaComponent > 0.15 else { continue }
                colors.insert(Int(c.redComponent * 15) * 256 + Int(c.greenComponent * 15) * 16 + Int(c.blueComponent * 15))
                if colors.count >= 4 { break }
            }
            if colors.count >= 4 { break }
        }
        return colors.count >= 4
    }
}
