import AppKit
import Combine
import ServiceManagement
import SwiftUI

enum ControlCenterTheme: String, CaseIterable, Identifiable {
    case dark
    case light
    case followFloating = "follow"

    var id: String { rawValue }

    var title: String {
        title(language: .zhHans)
    }

    func title(language: AppLanguage) -> String {
        switch self {
        case .dark: return HaloI18n.text("暗版", en: "Dark", language: language)
        case .light: return HaloI18n.text("亮版", en: "Light", language: language)
        case .followFloating: return HaloI18n.text("跟随浮窗", en: "Follow Rail", language: language)
        }
    }

    var symbol: String {
        switch self {
        case .dark: return "moon.stars.fill"
        case .light: return "sun.max.fill"
        case .followFloating: return "paintpalette.fill"
        }
    }

    var nextTheme: ControlCenterTheme {
        switch self {
        case .dark: return .light
        case .light: return .followFloating
        case .followFloating: return .dark
        }
    }

    var toggleButtonTitle: String {
        nextTheme.title
    }

    var toggleSymbol: String {
        nextTheme.symbol
    }

    func resolvedIsLight(floatingHex: String = "#000000") -> Bool {
        switch self {
        case .dark: return false
        case .light: return true
        case .followFloating:
            return (FloatingRGBColor(hex: floatingHex) ?? .defaultBlack).isLightSurface
        }
    }

    func colorScheme(floatingHex: String = "#000000") -> ColorScheme {
        resolvedIsLight(floatingHex: floatingHex) ? .light : .dark
    }

    func nsAppearanceName(floatingHex: String = "#000000") -> NSAppearance.Name {
        resolvedIsLight(floatingHex: floatingHex) ? .aqua : .darkAqua
    }

    func nsWindowBackground(floatingHex: String = "#000000") -> NSColor {
        switch self {
        case .dark:
            return NSColor(red: 11.0 / 255.0, green: 13.0 / 255.0, blue: 17.0 / 255.0, alpha: 1)
        case .light:
            return NSColor(red: 244.0 / 255.0, green: 246.0 / 255.0, blue: 249.0 / 255.0, alpha: 1)
        case .followFloating:
            let adaptive = AdaptiveControlCenterColors(baseSurface: FloatingRGBColor(hex: floatingHex) ?? .defaultBlack)
            return NSColor(red: adaptive.windowBg.red, green: adaptive.windowBg.green, blue: adaptive.windowBg.blue, alpha: 1)
        }
    }

    var colorScheme: ColorScheme { colorScheme(floatingHex: "#000000") }
    var nsAppearanceName: NSAppearance.Name { nsAppearanceName(floatingHex: "#000000") }
    var nsWindowBackground: NSColor { nsWindowBackground(floatingHex: "#000000") }
}

enum ControlCenterSection: String, CaseIterable, Identifiable {
    case overview
    case usage
    case tasks
    case diagnostics
    case apps
    case preferences

    var id: String { rawValue }

    var title: String {
        title(language: .zhHans)
    }

    func title(language: AppLanguage) -> String {
        switch self {
        case .overview: return HaloI18n.text("总览", en: "Overview", language: language)
        case .usage: return HaloI18n.text("额度与账单", en: "Quota & Billing", language: language)
        case .tasks: return HaloI18n.text("任务与关注", en: "Tasks & Watchlist", language: language)
        case .diagnostics: return HaloI18n.text("网络与遥测", en: "Network & Telemetry", language: language)
        case .apps: return HaloI18n.text("应用与授权", en: "Apps & Auth", language: language)
        case .preferences: return HaloI18n.text("浮窗与偏好", en: "Preferences", language: language)
        }
    }

    var subtitle: String {
        subtitle(language: .zhHans)
    }

    func subtitle(language: AppLanguage) -> String {
        switch self {
        case .overview: return HaloI18n.text("待处理任务与剩余额度", en: "Pending tasks and quotas", language: language)
        case .usage: return HaloI18n.text("多 AI 统一额度窗口、本地只读 Token 账单与事件明细", en: "Unified AI quota windows, local read-only token billing & events", language: language)
        case .tasks: return HaloI18n.text("Codex 对话状态、关注清单与一键跳转", en: "Codex conversation states, watchlist & instant jump", language: language)
        case .diagnostics: return HaloI18n.text("双链路网络监测、事件时间线与 tok/s 遥测", en: "Dual-path network health, incident timeline & tok/s telemetry", language: language)
        case .apps: return HaloI18n.text("9 款 AI 应用只读来源、授权管理与浮窗排序", en: "Read-only quota sources, opt-in authorization & rail order", language: language)
        case .preferences: return HaloI18n.text("外观、快捷键与更新", en: "Appearance, keys & updates", language: language)
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .usage: return "chart.bar.doc.horizontal"
        case .tasks: return "checklist"
        case .diagnostics: return "waveform.path.ecg"
        case .apps: return "app.badge.checkmark"
        case .preferences: return "slider.horizontal.3"
        }
    }
}

enum ControlCenterTaskFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case attention = "需处理"
    case running = "执行中"
    case favorites = "已关注"
    case completed = "已完成"

    var id: String { rawValue }
}

enum ControlCenterPreferencesTab: String, CaseIterable, Identifiable {
    case appearance
    case behavior
    case system

    var id: String { rawValue }

    func title(language: AppLanguage) -> String {
        switch self {
        case .appearance:
            return HaloI18n.text("外观与浮窗", en: "Appearance", language: language)
        case .behavior:
            return HaloI18n.text("窗口、热键与专注", en: "Window & Keys", language: language)
        case .system:
            return HaloI18n.text("启动、备份与更新", en: "Backup & Updates", language: language)
        }
    }

    var symbol: String {
        switch self {
        case .appearance: return "paintbrush"
        case .behavior: return "macwindow.on.rectangle"
        case .system: return "arrow.triangle.2.circlepath"
        }
    }
}

struct ControlCenterPalette {
    let isLight: Bool
    let windowBg: Color
    let sidebarBg: Color
    let cardBg: Color
    let cardElevatedBg: Color
    let subtleFill: Color
    let ghostFill: Color
    let ghostPressedFill: Color
    let border: Color
    let borderStrong: Color
    let cardShadow: Color
    let accentBlue: Color
    let green: Color
    let amber: Color
    let red: Color
    let cyan: Color
    let accentButtonBg: Color
    let accentButtonFg: Color
    let inkPrimary: Color
    let inkSecondary: Color
    let inkMuted: Color
    let ringTrack: Color
    let ringInnerTrack: Color
    let brandInk: Color
    let claudeBrand: Color
    let planBadgeBg: Color
    let planBadgeFg: Color
    let brandBackingFill: Color
    let brandBackingStroke: Color
    let adaptiveColors: AdaptiveControlCenterColors?

    func needsBrandBacking(for appID: PulseAppID) -> Bool {
        adaptiveColors?.needsBrandBacking(for: appID) ?? false
    }

    var networkRingTheme: FloatingSurfaceTheme {
        if let adaptiveColors {
            return FloatingSurfaceTheme(rgb: adaptiveColors.cardBg)
        }
        return isLight ? FloatingSurfaceTheme(hex: "#FFFFFF") : FloatingSurfaceTheme(hex: "#14181F")
    }

    func quotaColor(_ remaining: Int) -> Color {
        if remaining <= 5 { return red }
        if remaining <= 20 { return amber }
        return green
    }

    func taskStateColor(_ state: ThreadState) -> Color {
        switch state {
        case .attention: return amber
        case .running: return green
        case .completed: return accentBlue
        case .stopped: return red
        default: return inkMuted
        }
    }

    func layerColor(for status: LayerHealthStatus) -> Color {
        switch status {
        case .healthy: return green
        case .degraded: return amber
        case .failed: return red
        case .filtered: return isLight ? Color(red: 13.0 / 255.0, green: 148.0 / 255.0, blue: 136.0 / 255.0) : NetworkHealthPalette.filteredTeal
        case .inactive, .probing: return inkMuted
        }
    }

    func severityColor(for severity: NetworkIncidentSeverity) -> Color {
        switch severity {
        case .critical: return red
        case .warning: return amber
        case .recovered: return green
        case .info: return cyan
        }
    }

    static let dark = ControlCenterPalette(
        isLight: false,
        windowBg: Color(red: 11.0 / 255.0, green: 13.0 / 255.0, blue: 17.0 / 255.0),
        sidebarBg: Color(red: 15.0 / 255.0, green: 18.0 / 255.0, blue: 24.0 / 255.0),
        cardBg: Color(red: 20.0 / 255.0, green: 24.0 / 255.0, blue: 31.0 / 255.0),
        cardElevatedBg: Color(red: 26.0 / 255.0, green: 31.0 / 255.0, blue: 40.0 / 255.0),
        subtleFill: Color.white.opacity(0.07),
        ghostFill: Color.white.opacity(0.07),
        ghostPressedFill: Color.white.opacity(0.14),
        border: Color.white.opacity(0.08),
        borderStrong: Color.white.opacity(0.14),
        cardShadow: Color.clear,
        accentBlue: Color(red: 59.0 / 255.0, green: 130.0 / 255.0, blue: 246.0 / 255.0),
        green: PulseTokens.green,
        amber: PulseTokens.amber,
        red: PulseTokens.red,
        cyan: NetworkHealthPalette.proxyCyan,
        accentButtonBg: PulseTokens.green,
        accentButtonFg: Color.black,
        inkPrimary: Color.white.opacity(0.95),
        inkSecondary: Color.white.opacity(0.78),
        inkMuted: Color.white.opacity(0.65),
        ringTrack: Color.white.opacity(0.10),
        ringInnerTrack: Color.white.opacity(0.08),
        brandInk: PulseTokens.ink,
        claudeBrand: PulseTokens.claude,
        planBadgeBg: Color.white.opacity(0.14),
        planBadgeFg: Color.white.opacity(0.95),
        brandBackingFill: Color.white.opacity(0.90),
        brandBackingStroke: Color.white.opacity(0.24),
        adaptiveColors: nil
    )

    static let light = ControlCenterPalette(
        isLight: true,
        windowBg: Color(red: 244.0 / 255.0, green: 246.0 / 255.0, blue: 249.0 / 255.0),
        sidebarBg: Color(red: 235.0 / 255.0, green: 239.0 / 255.0, blue: 245.0 / 255.0),
        cardBg: Color.white,
        cardElevatedBg: Color(red: 241.0 / 255.0, green: 244.0 / 255.0, blue: 249.0 / 255.0),
        subtleFill: Color.black.opacity(0.055),
        ghostFill: Color.black.opacity(0.045),
        ghostPressedFill: Color.black.opacity(0.095),
        border: Color.black.opacity(0.08),
        borderStrong: Color.black.opacity(0.15),
        cardShadow: Color.black.opacity(0.045),
        accentBlue: Color(red: 37.0 / 255.0, green: 99.0 / 255.0, blue: 235.0 / 255.0),
        green: Color(red: 4.0 / 255.0, green: 113.0 / 255.0, blue: 83.0 / 255.0),
        amber: Color(red: 159.0 / 255.0, green: 79.0 / 255.0, blue: 7.0 / 255.0),
        red: Color(red: 192.0 / 255.0, green: 34.0 / 255.0, blue: 34.0 / 255.0),
        cyan: Color(red: 3.0 / 255.0, green: 100.0 / 255.0, blue: 153.0 / 255.0),
        accentButtonBg: Color(red: 4.0 / 255.0, green: 113.0 / 255.0, blue: 83.0 / 255.0),
        accentButtonFg: Color.white,
        inkPrimary: Color(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0),
        inkSecondary: Color(red: 75.0 / 255.0, green: 85.0 / 255.0, blue: 99.0 / 255.0),
        inkMuted: Color(red: 86.0 / 255.0, green: 96.0 / 255.0, blue: 112.0 / 255.0),
        ringTrack: Color.black.opacity(0.09),
        ringInnerTrack: Color.black.opacity(0.06),
        brandInk: Color(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0),
        claudeBrand: Color(red: 200.0 / 255.0, green: 90.0 / 255.0, blue: 63.0 / 255.0),
        planBadgeBg: Color(red: 24.0 / 255.0, green: 28.0 / 255.0, blue: 36.0 / 255.0),
        planBadgeFg: Color.white,
        brandBackingFill: Color(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0).opacity(0.88),
        brandBackingStroke: Color.black.opacity(0.18),
        adaptiveColors: nil
    )

    static func forTheme(_ theme: ControlCenterTheme, floatingHex: String = "#000000") -> ControlCenterPalette {
        switch theme {
        case .dark:
            return .dark
        case .light:
            return .light
        case .followFloating:
            let base = FloatingRGBColor(hex: floatingHex) ?? .defaultBlack
            let c = AdaptiveControlCenterColors(baseSurface: base)
            return ControlCenterPalette(
                isLight: c.isLight,
                windowBg: c.windowBg.swiftUIColor,
                sidebarBg: c.sidebarBg.swiftUIColor,
                cardBg: c.cardBg.swiftUIColor,
                cardElevatedBg: c.cardElevatedBg.swiftUIColor,
                subtleFill: c.subtleFill.swiftUIColor,
                ghostFill: c.ghostFill.swiftUIColor,
                ghostPressedFill: c.ghostPressedFill.swiftUIColor,
                border: c.border.swiftUIColor,
                borderStrong: c.borderStrong.swiftUIColor,
                cardShadow: c.isLight ? Color.black.opacity(0.045) : Color.clear,
                accentBlue: c.accentBlue.swiftUIColor,
                green: c.green.swiftUIColor,
                amber: c.amber.swiftUIColor,
                red: c.red.swiftUIColor,
                cyan: c.cyan.swiftUIColor,
                accentButtonBg: c.accentButtonBg.swiftUIColor,
                accentButtonFg: c.accentButtonFg.swiftUIColor,
                inkPrimary: c.inkPrimary.swiftUIColor,
                inkSecondary: c.inkSecondary.swiftUIColor,
                inkMuted: c.inkMuted.swiftUIColor,
                ringTrack: c.ringTrack.swiftUIColor,
                ringInnerTrack: c.ringInnerTrack.swiftUIColor,
                brandInk: c.brandInk.swiftUIColor,
                claudeBrand: c.claudeBrand.swiftUIColor,
                planBadgeBg: c.planBadgeBg.swiftUIColor,
                planBadgeFg: c.planBadgeFg.swiftUIColor,
                brandBackingFill: c.brandBackingFill.swiftUIColor,
                brandBackingStroke: c.brandBackingStroke.swiftUIColor,
                adaptiveColors: c
            )
        }
    }
}

struct ControlCenterPaletteKey: EnvironmentKey {
    static let defaultValue = ControlCenterPalette.dark
}

struct ControlCenterContentWidthKey: EnvironmentKey {
    static let defaultValue: CGFloat = 780
}

extension EnvironmentValues {
    var controlCenterPalette: ControlCenterPalette {
        get { self[ControlCenterPaletteKey.self] }
        set { self[ControlCenterPaletteKey.self] = newValue }
    }

    var controlCenterContentWidth: CGFloat {
        get { self[ControlCenterContentWidthKey.self] }
        set { self[ControlCenterContentWidthKey.self] = newValue }
    }
}

@MainActor
final class ControlCenterUIState: ObservableObject {
    @Published var section: ControlCenterSection
    @Published var preferencesTab: ControlCenterPreferencesTab = .appearance
    @Published var taskFilter: ControlCenterTaskFilter = .all
    @Published var taskQuery: String = ""
    @Published var showAllAppsInOverview: Bool = false
    @Published var usageAppFilter: PulseAppID? = nil
    @Published var usageSubTab: ControlCenterUsageTab = .quota
    @Published var usageTimeRange: UsageTimeRange = .sevenDays
    @Published var usageRequestQuery: String = ""
    @Published var usageRequestStatusFilter: String = "all"
    @Published var usageRequestLimit: Int = 60
    @Published var usageErrorSeverityFilter: String = "all"
    @Published var usagePricingSearch: String = ""
    @Published var usageEditingRuleID: String? = nil
    @Published var usageEditInputText: String = ""
    @Published var usageEditCachedText: String = ""
    @Published var usageEditCacheWriteText: String = ""
    @Published var usageEditOutputText: String = ""
    @Published var usageShowAddPriceForm: Bool = false
    @Published var usageNewModelID: String = ""
    @Published var usageNewDisplayName: String = ""
    @Published var usageNewProvider: String = "OpenAI"
    @Published var usageNewInputText: String = "2.0"
    @Published var usageNewCachedText: String = "0.2"
    @Published var usageNewCacheWriteText: String = "0"
    @Published var usageNewOutputText: String = "10.0"
    @Published var usageWeeklyQuotaMetric: String = "cost" // "cost" | "tokens"
    @Published var usageSelectedWeeklySeries: [PulseAppID: String] = [:]
    @Published var usageSelectedReferenceModels: [String: String] = [:]
    @Published var usageExpandedWeeklyHistoryApps: Set<PulseAppID> = []

    init(section: ControlCenterSection = .overview) {
        self.section = section
    }
}

@MainActor
final class ControlCenterWindowController: NSObject, NSWindowDelegate {
    static let defaultSize = NSSize(width: 1000, height: 680)
    static let minSize = NSSize(width: 760, height: 540)
    static let reopenNotificationName = Notification.Name("io.github.yueyuyu.halodock.reopenControlCenter")

    private let dashboard: Dashboard
    private let uiState = ControlCenterUIState()
    private var window: NSWindow?
    private var themeCancellable: AnyCancellable?

    init(dashboard: Dashboard) {
        self.dashboard = dashboard
        super.init()
    }

    var isVisible: Bool {
        window?.isVisible == true
    }

    func toggleVisibility() {
        if let win = window, win.isVisible && NSApp.isActive {
            dashboard.controlCenterVisible = false
            win.orderOut(nil)
            NSApp.setActivationPolicy(.accessory)
        } else {
            show()
        }
    }

    func show(section: ControlCenterSection? = nil) {
        if let section {
            uiState.section = section
        }
        dashboard.checkSettings()
        if uiState.section == .usage {
            dashboard.refreshUsageBilling(force: false)
        }
        let win = ensureWindow()
        applyWindowAppearance(for: dashboard.controlCenterTheme, floatingHex: dashboard.floatingSurfaceHex, to: win)
        NSApp.setActivationPolicy(.regular)
        if !win.isVisible {
            win.center()
        }
        dashboard.controlCenterVisible = true
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showUsage(for appID: PulseAppID?) {
        uiState.usageAppFilter = appID
        if appID != nil {
            uiState.usageSubTab = .quota
        }
        show(section: .usage)
    }

    func closeForShutdown() {
        themeCancellable?.cancel()
        themeCancellable = nil
        window?.delegate = nil
        window?.close()
        window = nil
    }

    private func applyWindowAppearance(for theme: ControlCenterTheme, floatingHex: String, to win: NSWindow) {
        win.appearance = NSAppearance(named: theme.nsAppearanceName(floatingHex: floatingHex))
        win.backgroundColor = theme.nsWindowBackground(floatingHex: floatingHex)
    }

    private func ensureWindow() -> NSWindow {
        if let window { return window }
        let rootView = ControlCenterRootView(model: dashboard, ui: uiState)
        let host = NSHostingController(rootView: rootView)
        let win = NSWindow(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "HaloDock 控制中心"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.minSize = Self.minSize
        applyWindowAppearance(for: dashboard.controlCenterTheme, floatingHex: dashboard.floatingSurfaceHex, to: win)
        win.isReleasedWhenClosed = false
        win.contentViewController = host
        win.delegate = self
        win.center()
        self.window = win
        themeCancellable = Publishers.CombineLatest(dashboard.$controlCenterTheme, dashboard.$floatingSurfaceHex)
            .receive(on: RunLoop.main)
            .sink { [weak self] theme, hex in
                guard let self, let win = self.window else { return }
                self.applyWindowAppearance(for: theme, floatingHex: hex, to: win)
            }
        return win
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        dashboard.controlCenterVisible = window?.occlusionState.contains(.visible) == true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        dashboard.controlCenterVisible = false
        sender.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
        return false
    }

    static func offscreenBitmap(
        _ model: Dashboard,
        section: ControlCenterSection = .overview,
        theme: ControlCenterTheme? = nil,
        preferencesTab: ControlCenterPreferencesTab = .appearance,
        size: NSSize = NSSize(width: 1000, height: 680)
    ) -> NSBitmapImageRep? {
        let resolvedTheme = theme ?? model.controlCenterTheme
        let ui = ControlCenterUIState(section: section)
        ui.preferencesTab = preferencesTab
        let renderer = ImageRenderer(
            content: ControlCenterRootView(model: model, ui: ui, overrideTheme: resolvedTheme)
                .frame(width: size.width, height: size.height)
                .preferredColorScheme(resolvedTheme.colorScheme(floatingHex: model.floatingSurfaceHex))
        )
        renderer.proposedSize = ProposedViewSize(width: size.width, height: size.height)
        renderer.scale = 1
        guard let cg = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cg)
    }

    static func windowPreviewBitmap(
        _ model: Dashboard,
        section: ControlCenterSection = .overview,
        theme: ControlCenterTheme? = nil,
        preferencesTab: ControlCenterPreferencesTab = .appearance,
        size: NSSize = NSSize(width: 1000, height: 680)
    ) -> NSBitmapImageRep? {
        let resolvedTheme = theme ?? model.controlCenterTheme
        let ui = ControlCenterUIState(section: section)
        ui.preferencesTab = preferencesTab
        let host = NSHostingView(
            rootView: ControlCenterRootView(model: model, ui: ui, overrideTheme: resolvedTheme)
                .frame(width: size.width, height: size.height)
        )
        let rect = NSRect(origin: .zero, size: size)
        host.frame = rect
        let win = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.appearance = NSAppearance(named: resolvedTheme.nsAppearanceName(floatingHex: model.floatingSurfaceHex))
        win.backgroundColor = resolvedTheme.nsWindowBackground(floatingHex: model.floatingSurfaceHex)
        win.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        host.layoutSubtreeIfNeeded()
        guard let bmp = host.bitmapImageRepForCachingDisplay(in: rect) else { return nil }
        host.cacheDisplay(in: rect, to: bmp)
        return bmp
    }
}

private struct ControlCenterRootView: View {
    @ObservedObject var model: Dashboard
    @ObservedObject var ui: ControlCenterUIState
    var overrideTheme: ControlCenterTheme? = nil

    private var activeTheme: ControlCenterTheme {
        overrideTheme ?? model.controlCenterTheme
    }

    private var palette: ControlCenterPalette {
        ControlCenterPalette.forTheme(activeTheme, floatingHex: model.floatingSurfaceHex)
    }

    var body: some View {
        GeometryReader { geo in
            let totalWidth = geo.size.width
            let sidebarWidth: CGFloat = totalWidth < 860 ? 196 : 216
            let rightPaneWidth = max(480, totalWidth - sidebarWidth - 1)
            let mainPadding: CGFloat = totalWidth < 860 ? 16 : 22
            let contentWidth = max(440, rightPaneWidth - mainPadding * 2)

            HStack(spacing: 0) {
                sidebar(width: sidebarWidth)
                Rectangle()
                    .fill(palette.border)
                    .frame(width: 1)
                VStack(spacing: 0) {
                    topBar(compact: totalWidth < 860, horizontalPadding: mainPadding)
                    Rectangle()
                        .fill(palette.border)
                        .frame(height: 1)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            switch ui.section {
                            case .overview:
                                OverviewSectionView(model: model, ui: ui)
                            case .usage:
                                UsageBillingSectionView(model: model, ui: ui)
                            case .tasks:
                                TasksSectionView(model: model, ui: ui)
                            case .diagnostics:
                                DiagnosticsSectionView(model: model)
                            case .apps:
                                AppsManagementSectionView(model: model)
                            case .preferences:
                                PreferencesSectionView(model: model, ui: ui)
                            }
                        }
                        .frame(width: contentWidth, alignment: .leading)
                        .padding(.horizontal, mainPadding)
                        .padding(.vertical, 16)
                    }
                    .frame(width: rightPaneWidth)
                }
                .frame(width: rightPaneWidth, height: geo.size.height, alignment: .topLeading)
                .clipped()
                .background(palette.windowBg)
            }
            .environment(\.controlCenterContentWidth, contentWidth)
        }
        .background(palette.windowBg)
        .foregroundStyle(palette.inkPrimary)
        .environment(\.controlCenterPalette, palette)
        .preferredColorScheme(palette.isLight ? .light : .dark)
    }

    private func sidebar(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // 留出窗口红绿灯空间
            HStack(spacing: 10) {
                if let icon = CompanionPanel.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 32, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("HaloDock")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                    Text(verbatim: appVersionLabel)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer()
            }
            .padding(.top, 36)
            .padding(.horizontal, 16)
            .padding(.bottom, 18)

            VStack(spacing: 4) {
                ForEach(ControlCenterSection.allCases) { section in
                    sidebarItem(section)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // 底部实时运行摘要胶囊
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.paused ? palette.amber : (model.connected ? palette.green : palette.inkMuted))
                        .frame(width: 7, height: 7)
                    Text(verbatim: model.paused ? "已暂停只读轮询" : model.safeStatus(model.status))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.floatingVisible ? palette.accentBlue : palette.inkMuted)
                        .frame(width: 7, height: 7)
                    Text(verbatim: model.floatingVisible ? "桌面浮窗运行中" : "桌面浮窗已隐藏")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
            .padding(12)
        }
        .frame(width: width)
        .background(palette.sidebarBg)
    }

    private func sidebarItem(_ section: ControlCenterSection) -> some View {
        let selected = ui.section == section
        let badge = badgeCount(for: section)
        let selectedFill = palette.isLight ? palette.cardBg : palette.cardElevatedBg
        return Button {
            ui.section = section
        } label: {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                    .foregroundStyle(selected ? palette.green : palette.inkSecondary)
                Text(verbatim: section.title(language: model.appLanguage))
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                Spacer()
                if let badge, badge > 0 {
                    Text(verbatim: "\(badge)")
                        .font(.system(size: 10, weight: .semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (section == .tasks ? palette.amber : palette.red).opacity(palette.isLight ? 0.16 : 0.22),
                            in: Capsule()
                        )
                        .foregroundStyle(section == .tasks ? palette.amber : palette.red)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                selected ? selectedFill : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(selected ? palette.borderStrong : Color.clear, lineWidth: 1)
            )
            .shadow(color: selected ? palette.cardShadow : Color.clear, radius: 3, x: 0, y: 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func badgeCount(for section: ControlCenterSection) -> Int? {
        switch section {
        case .tasks:
            let attention = (model.feed.rows ?? []).filter { $0.state == .attention }.count
            return attention > 0 ? attention : nil
        case .diagnostics:
            return model.floatingNetworkMonitor && model.networkHealth.needsAttention ? 1 : nil
        default:
            return nil
        }
    }

    private func topBar(compact: Bool, horizontalPadding: CGFloat) -> some View {
        HStack(spacing: compact ? 8 : 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: ui.section.title(language: model.appLanguage))
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                Text(verbatim: ui.section.subtitle(language: model.appLanguage))
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            .layoutPriority(0)
            Spacer(minLength: 8)
            if model.focusProfile != .standard {
                Button {
                    model.setFocusProfile(.standard)
                } label: {
                    Label(model.focusProfile.title(language: model.appLanguage), systemImage: model.focusProfile.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.amber)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(palette.amber.opacity(0.14), in: Capsule())
                        .fixedSize()
                }
                .buttonStyle(.plain)
                .help(HaloI18n.text("当前处于「\(model.focusProfile.title(language: model.appLanguage))」，点击恢复标准视图", en: "Active focus profile: \(model.focusProfile.title(language: model.appLanguage)). Click to return to Standard.", language: model.appLanguage))
            }
            if let note = model.note, !note.isEmpty {
                Text(verbatim: model.safeStatus(note))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.amber)
                    .lineLimit(1)
                    .layoutPriority(-1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(palette.amber.opacity(0.12), in: Capsule())
            }
            Button {
                model.toggleControlCenterTheme()
            } label: {
                Label(activeTheme.nextTheme.title(language: model.appLanguage), systemImage: activeTheme.toggleSymbol)
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()
            }
            .buttonStyle(ControlCenterGhostButtonStyle())
            .help(HaloI18n.text("当前：\(activeTheme.title(language: model.appLanguage))，点击切换为「\(activeTheme.nextTheme.title(language: model.appLanguage))」", en: "Current: \(activeTheme.title(language: model.appLanguage)). Click to switch.", language: model.appLanguage))

            Button {
                model.toggleFloatingVisible()
            } label: {
                Label(
                    model.floatingVisible
                        ? HaloI18n.text("隐藏浮窗", en: "Hide Rail", language: model.appLanguage)
                        : HaloI18n.text("显示浮窗", en: "Show Rail", language: model.appLanguage),
                    systemImage: model.floatingVisible ? "dock.rectangle" : "rectangle.dashed"
                )
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()
            }
            .buttonStyle(ControlCenterGhostButtonStyle())

            Button {
                model.tick(force: true)
                model.refreshUsageBilling(force: true)
                if model.floatingNetworkMonitor {
                    model.refreshNetworkHealth()
                }
            } label: {
                Label(HaloI18n.text("全部刷新", en: "Refresh All", language: model.appLanguage), systemImage: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()
            }
            .buttonStyle(ControlCenterAccentButtonStyle())
            .disabled(model.paused)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, 14)
        .background(palette.windowBg)
    }

    private var appVersionLabel: String {
        let ver = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return HaloI18n.text("v\(ver) · 只读控制中心", en: "v\(ver) · Read-Only Hub", language: model.appLanguage) + " · " + (Bundle.main.object(forInfoDictionaryKey: "BuildRevision") as? String ?? "local")
    }
}

// MARK: - 1. 总览模块

private struct OverviewSectionView: View {
    @ObservedObject var model: Dashboard
    @ObservedObject var ui: ControlCenterUIState
    @Environment(\.controlCenterPalette) private var palette
    @Environment(\.controlCenterContentWidth) private var contentWidth

    private var displayApps: [PulseAppID] {
        if ui.showAllAppsInOverview { return model.appOrder }
        return model.visibleApps.filter { model.snapshot(for: $0).isOpen }
    }

    var body: some View {
        let apps = displayApps
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
                            count: contentWidth >= 600 && apps.count > 1 ? 2 : 1)
        let week = model.usageOverviewMetrics(appFilter: nil, range: .sevenDays)
        let today = model.usageOverviewMetrics(appFilter: nil, range: .today)
        let tasks = (model.feed.rows ?? []).filter { $0.state != .attention }

        VStack(alignment: .leading, spacing: 16) {
            if !model.queue.isEmpty || !model.attention.snoozed.isEmpty {
                AttentionList(model: model, compact: true)
                    .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 4)
                    .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.border))
            }
            overviewMetrics
            HStack {
                Text("应用额度").font(.system(size: 14, weight: .semibold))
                Spacer()
                Toggle("显示全部应用", isOn: $ui.showAllAppsInOverview)
                    .toggleStyle(.switch).controlSize(.small).tint(palette.green)
                    .font(.system(size: 12)).foregroundStyle(palette.inkSecondary)
            }
            if apps.isEmpty {
                ControlCenterEmptyCard(symbol: "square.stack.3d.up", title: "暂无运行中的应用",
                                       detail: "打开常用应用后，这里会显示额度和运行状态。")
                Button("查看支持的应用") { ui.section = .apps }
                    .buttonStyle(ControlCenterGhostButtonStyle())
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(apps) { appID in
                        OverviewAppCard(model: model, appID: appID, onOpenUsage: {
                            ui.usageAppFilter = appID
                            ui.usageSubTab = .quota
                            ui.section = .usage
                        })
                    }
                }
            }
            if !tasks.isEmpty {
                HStack {
                    Text("近期任务").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Button("查看全部任务 →") { ui.section = .tasks }
                        .buttonStyle(.plain).foregroundStyle(palette.green)
                }
                ForEach(tasks.prefix(4)) { task in ControlCenterTaskRow(model: model, task: task) }
            }
            if !model.focusProfile.hidesBillingAmounts {
                if week.requestCount > 0 || week.errorCount > 0 { usageBillingOverviewStrip }
                if today.requestCount > 0 || today.errorCount > 0 { DailyUsageView(model: model) }
            }
        }
    }

    @ViewBuilder private var overviewMetrics: some View {
        let lowest = model.lowest
        let speed = model.latestSpeed.flatMap { model.snapshot(for: $0.app).isOpen ? $0 : nil }
        let network = model.floatingNetworkMonitor && model.networkHealth.updatedAt != nil
        let count = (lowest == nil ? 0 : 1) + (speed == nil ? 0 : 1) + (network ? 1 : 0)
        if count > 0 {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
                                count: min(count, contentWidth >= 600 ? 3 : 2))
            LazyVGrid(columns: columns, spacing: 12) {
                if let (app, window) = lowest {
                    let spent = window.remainingPercent == 0
                    let context = [app.displayName, window.group, window.quotaTitle].compactMap { $0 }.joined(separator: " · ")
                    kpiCard(title: context, value: spent ? "额度已用完" : "剩余 " + window.percentText,
                            detail: window.resetDescription(now: model.now),
                            accent: palette.quotaColor(window.statusPercent),
                            symbol: spent ? "exclamationmark.circle.fill" : "gauge.with.dots.needle.67percent")
                }
                if let (app, telemetry) = speed {
                    let live = model.isLive(app)
                    kpiCard(title: live ? "实时输出速率" : "上次输出速率",
                            value: String(format: "%.1f tok/s", telemetry.tokensPerSecond),
                            detail: "\(app.displayName) · \(model.age(telemetry.updatedAt))",
                            accent: live ? palette.green : palette.inkMuted, symbol: "bolt.fill")
                }
                if network {
                    Button { ui.section = .diagnostics } label: {
                        kpiCard(title: "网络", value: model.networkHealth.railPhysicalReadout,
                                detail: model.networkHealth.verdictHeadline,
                                accent: palette.layerColor(for: model.networkHealth.physicalStatus), symbol: "network")
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private var usageBillingOverviewStrip: some View {
        let m = model.usageOverviewMetrics(appFilter: nil, range: .sevenDays)

        return Button {
            ui.usageAppFilter = nil
            ui.usageSubTab = .quota
            ui.section = .usage
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.green)
                    .frame(width: 32, height: 32)
                    .background(palette.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("近 7 天用量与账单")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                    let costStr = model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(m.estimatedCostUSD))
                    let saveStr = model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(m.cacheSavingsUSD))
                    let tokStr = model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(m.totalTokens) + " tok")
                    Text(verbatim: model.focusProfile.hidesBillingAmounts ? "演示隐私已隐藏用量和金额" : "共 \(m.requestCount) 步本地请求 · 消耗 \(tokStr) · 折合估算 \(costStr)\(m.cacheSavingsUSD > 0.01 ? "（缓存省 \(saveStr)）" : "") · 异常 \(m.errorCount) 条")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 10)
                Text("进入账单中心 →")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.green)
                    .fixedSize()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(palette.border, lineWidth: 1))
            .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func kpiCard(title: String, value: String, detail: String, accent: Color, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Image(systemName: symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(accent)
            }
            Text(verbatim: value)
                .font(.system(size: 20, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: detail)
                .font(.system(size: 11))
                .foregroundStyle(palette.inkMuted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 5, x: 0, y: 2)
    }
}

private struct OverviewAppCard: View {
    @ObservedObject var model: Dashboard
    let appID: PulseAppID
    var onOpenUsage: (() -> Void)? = nil
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        let snap = model.snapshot(for: appID)
        let display = model.railDisplay(for: appID)
        let telemetry = snap.isOpen ? model.telemetry(for: appID) : nil
        let mood = model.brandMood(for: appID)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    DualQuotaRingBadge(outer: display.outer?.statusPercent, inner: display.inner?.statusPercent, size: 46)
                    PulseLivingBrandMarkView(
                        appID: appID,
                        glyphSize: 20,
                        containerSize: 32,
                        mood: mood,
                        speedTps: model.isLive(appID) ? telemetry?.tokensPerSecond : nil,
                        motionEnabled: model.floatingLivingMotion,
                        isWindowActive: model.controlCenterVisible && !model.focusProfile.isMinimalFocus,
                        inkColor: palette.brandInk,
                        mutedColor: palette.inkMuted,
                        claudeTint: palette.claudeBrand,
                        showBacking: palette.needsBrandBacking(for: appID),
                        backingFill: palette.brandBackingFill,
                        backingStroke: palette.brandBackingStroke,
                        accentGreen: palette.green,
                        accentAmber: palette.amber,
                        accentCyan: palette.cyan,
                        isLightSurface: palette.isLight
                    )
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: appID.displayName)
                            .font(.system(size: 14, weight: .semibold))
                        StatusPill(
                            text: snap.isOpen ? "运行中" : "未打开",
                            color: snap.isOpen ? palette.green : palette.inkMuted
                        )
                    }
                    Text(verbatim: model.safeStatus(snap.sourceLabel))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer()
                if snap.windows.isEmpty && snap.resetting.isEmpty {
                    Text(verbatim: quotaStateLabel(snap.quotaState))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkMuted)
                }
            }

            if !snap.windows.isEmpty {
                VStack(spacing: 6) {
                    ForEach(snap.prioritizedWindows(pinnedGroup: display.activeGroup).prefix(3)) { win in
                        HStack(spacing: 8) {
                            Text(verbatim: win.label)
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            Spacer()
                            if let reset = win.reset {
                                Text(verbatim: formatResetDate(reset))
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.inkMuted)
                            }
                            Text(verbatim: win.percentText)
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(palette.quotaColor(win.statusPercent))
                                .frame(width: 36, alignment: .trailing)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.subtleFill)
                                Capsule()
                                    .fill(palette.quotaColor(win.statusPercent))
                                    .frame(width: geo.size.width * CGFloat(win.remainingPercent) / 100.0)
                            }
                        }
                        .frame(height: 4)
                    }
                }
            } else if let notice = snap.notice, !notice.isEmpty {
                Text(verbatim: model.safeStatus(notice))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
                    .lineLimit(2)
            }

            if display.availableGroups.count > 1 {
                HStack(spacing: 6) {
                    Text("模型组")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkMuted)
                    ForEach(display.availableGroups, id: \.self) { group in
                        let pinned = model.pinnedQuotaGroup(for: appID) == group
                        Button {
                            model.togglePinnedQuotaGroup(for: appID, group: group)
                        } label: {
                            Text(verbatim: pinned ? "📌 \(group)" : group)
                                .font(.system(size: 10, weight: pinned ? .semibold : .regular))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    pinned ? palette.accentBlue.opacity(palette.isLight ? 0.16 : 0.24) : palette.subtleFill,
                                    in: Capsule()
                                )
                                .foregroundStyle(pinned ? (palette.isLight ? palette.accentBlue : Color.white) : palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            QuotaActions(model: model, app: appID, showRefresh: true)
            Spacer(minLength: 0)

            if let telemetry {
                HStack(spacing: 12) {
                    Label(model.speedLabel(appID, telemetry), systemImage: "bolt.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(model.isLive(appID) ? palette.green : palette.inkMuted)
                    if let ratio = telemetry.contextUsageRatio {
                        Text(verbatim: "上下文 \(Int((ratio * 100).rounded()))%")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    if let cache = telemetry.cacheHitRatio {
                        Text(verbatim: "缓存命中 \(Int((cache * 100).rounded()))%")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                }
                .monospacedDigit()
            }

            if let onOpenUsage {
                let usageSum = model.appUsageSummary(for: appID, range: .sevenDays)
                HStack(spacing: 8) {
                    if !model.focusProfile.hidesBillingAmounts && usageSum.hasLocalEvents && usageSum.totalTokens > 0 {
                        let tokStr = model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(usageSum.totalTokens) + " tok")
                        let usdStr = model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(usageSum.estimatedCostUSD))
                        Text(verbatim: "近 7 天 \(tokStr) · 约 \(usdStr)")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    } else {
                        Text(verbatim: appID.usageCapability.badgeText)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                    Button("账单与额度 →") {
                        onOpenUsage()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.green)
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 5, x: 0, y: 2)
    }
}

// MARK: - 2. 任务与关注模块

private struct TasksSectionView: View {
    @ObservedObject var model: Dashboard
    @ObservedObject var ui: ControlCenterUIState
    @Environment(\.controlCenterPalette) private var palette

    private var allRows: [CompanionThread] {
        model.feed.rows ?? []
    }

    private var filteredRows: [CompanionThread] {
        let query = ui.taskQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allRows.filter { row in
            switch ui.taskFilter {
            case .all: break
            case .attention: if row.state != .attention { return false }
            case .running: if row.state != .running { return false }
            case .favorites: if !model.favorites.ids.contains(row.id) { return false }
            case .completed: if row.state != .completed { return false }
            }
            if !model.focusProfile.hidesTaskTitles && !query.isEmpty {
                return row.title.lowercased().contains(query)
            }
            return true
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AttentionList(model: model)
            HStack(spacing: 8) {
                ForEach(ControlCenterTaskFilter.allCases) { filter in
                    let active = ui.taskFilter == filter
                    Button {
                        ui.taskFilter = filter
                    } label: {
                        Text(verbatim: "\(filter.rawValue) (\(count(for: filter)))")
                            .font(.system(size: 12, weight: active ? .semibold : .regular))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                active ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : palette.subtleFill,
                                in: Capsule()
                            )
                            .overlay(
                                Capsule().stroke(active ? palette.green.opacity(0.65) : palette.border, lineWidth: 1)
                            )
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkMuted)
                    TextField("搜索对话标题…", text: model.focusProfile.hidesTaskTitles ? .constant("") : $ui.taskQuery)
                        .disabled(model.focusProfile.hidesTaskTitles)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 170)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(palette.border, lineWidth: 1)
                )
            }

            if filteredRows.isEmpty {
                ControlCenterEmptyCard(
                    symbol: "checklist",
                    title: allRows.isEmpty ? (model.connected ? "暂无 Codex 对话记录" : "尚未连接到 Codex 桌面端") : "没有匹配的任务",
                    detail: allRows.isEmpty ? model.safeStatus(model.status) : "切换筛选条件或清空搜索关键词试试。"
                )
            } else {
                VStack(spacing: 8) {
                    ForEach(filteredRows) { task in
                        ControlCenterTaskRow(model: model, task: task)
                    }
                }
            }
        }
    }

    private func count(for filter: ControlCenterTaskFilter) -> Int {
        switch filter {
        case .all: return allRows.count
        case .attention: return allRows.filter { $0.state == .attention }.count
        case .running: return allRows.filter { $0.state == .running }.count
        case .favorites: return allRows.filter { model.favorites.ids.contains($0.id) }.count
        case .completed: return allRows.filter { $0.state == .completed }.count
        }
    }
}

private struct ControlCenterTaskRow: View {
    @ObservedObject var model: Dashboard
    let task: CompanionThread
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        let saved = model.favorites.ids.contains(task.id)
        HStack(spacing: 12) {
            Circle()
                .fill(palette.taskStateColor(task.state))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: model.focusProfile.maskedTaskTitle(task.title, language: model.appLanguage))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(verbatim: task.state.rawValue)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.taskStateColor(task.state))
                    Text(verbatim: formatRelativeTime(task.activity))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                    if !model.focusProfile.hidesBillingAmounts, let telemetry = task.telemetry, telemetry.isLive(running: task.state == .running, now: model.now) {
                        Text(verbatim: String(format: "%.1f tok/s", telemetry.tokensPerSecond))
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(palette.green)
                        if let ratio = telemetry.contextUsageRatio {
                            Text(verbatim: "上下文 \(Int((ratio * 100).rounded()))%")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkSecondary)
                        }
                    }
                }
            }
            Spacer()

            Button {
                model.toggleFavorite(task.id)
            } label: {
                Image(systemName: saved ? "star.fill" : "star")
                    .font(.system(size: 13))
                    .foregroundStyle(saved ? palette.amber : palette.inkMuted)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .help(saved ? "取消关注" : "加入重点关注")

            Button("打开对话") {
                model.open(task.id)
            }
            .buttonStyle(ControlCenterGhostButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
    }
}

// MARK: - 3. 网络与遥测诊断模块

private struct DiagnosticsSectionView: View {
    @ObservedObject var model: Dashboard
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        let net = model.networkHealth

        VStack(alignment: .leading, spacing: 18) {
            // 双链路网络总诊断卡
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    PulseNetworkRingView(
                        snapshot: net,
                        motionEnabled: model.floatingLivingMotion,
                        isWindowActive: model.controlCenterVisible && !model.focusProfile.isMinimalFocus,
                        lightSurface: palette.isLight,
                        cutoutColor: palette.cardBg,
                        adaptiveTheme: palette.networkRingTheme
                    )
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(verbatim: net.verdictHeadline)
                                .font(.system(size: 15, weight: .semibold))
                            StatusPill(
                                text: net.isFastCadence ? "高频抓拍 3s" : "常规轮询 12s",
                                color: net.isFastCadence ? palette.amber : palette.accentBlue
                            )
                        }
                        Text(verbatim: net.verdictDetail)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Button {
                        model.refreshNetworkHealth()
                    } label: {
                        Label("立即探测", systemImage: "waveform.path.ecg")
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .disabled(!model.floatingNetworkMonitor)

                    Button {
                        model.triggerOfflineNetworkReset()
                    } label: {
                        Label(model.networkResetInProgress ? "复位中…" : "离线复位", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .disabled(model.networkResetInProgress)

                    Button {
                        model.openNetworkHistoryFolder()
                    } label: {
                        Label("历史目录", systemImage: "folder")
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                }

                if let resetNotice = model.networkResetNotice, !resetNotice.isEmpty {
                    Text(verbatim: resetNotice)
                        .font(.system(size: 12))
                        .foregroundStyle(palette.amber)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(palette.amber.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                // 四层探针网格
                HStack(spacing: 10) {
                    probeCard(title: "本地网关", metrics: net.gateway)
                    probeCard(title: "物理直连公网", metrics: net.directPublic)
                    probeCard(title: "本地 DNS", metrics: net.localDNS)
                    probeCard(title: "代理 / VPN 通道", metrics: net.proxyChannel)
                }

                // 物理接口 + 代理通道详情
                HStack(spacing: 10) {
                    infoTile(
                        title: "物理接口",
                        primary: net.interface.interfaceSubtitle,
                        secondary: [
                            net.interface.localIP.map { "本机 \($0)" },
                            net.interface.gatewayIP.map { "网关 \($0)" },
                            net.interface.wifi?.summaryText
                        ].compactMap { $0 }.joined(separator: " · ")
                    )
                    infoTile(
                        title: "代理配置",
                        primary: net.proxyConfig.endpointSummary,
                        secondary: net.interface.dnsServers.isEmpty ? "未读取到 DNS" : "DNS: \(net.interface.dnsServers.prefix(2).joined(separator: ", "))"
                    )
                }

                // 延迟趋势折线
                HStack(spacing: 12) {
                    SparklineCard(
                        title: "物理直连延迟趋势 (ms)",
                        values: net.directHistoryMs,
                        color: palette.green,
                        unit: "ms"
                    )
                    SparklineCard(
                        title: "代理通道延迟趋势 (ms)",
                        values: net.proxyHistoryMs,
                        color: palette.cyan,
                        unit: "ms"
                    )
                }
            }
            .padding(16)
            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .shadow(color: palette.cardShadow, radius: 5, x: 0, y: 2)

            NetworkSpeedView(model: model)
            // AI 输出速率与上下文遥测
            VStack(alignment: .leading, spacing: 10) {
                Text("AI 输出速率与上下文遥测")
                    .font(.system(size: 14, weight: .semibold))
                HStack(spacing: 12) {
                    telemetryCard(appID: .codex, telemetry: model.telemetry(for: .codex))
                    telemetryCard(appID: .antigravity, telemetry: model.telemetry(for: .antigravity))
                }
            }

            // 近期网络事件时间线
            VStack(alignment: .leading, spacing: 10) {
                Text("近期网络异常与恢复记录")
                    .font(.system(size: 14, weight: .semibold))
                if net.incidents.isEmpty {
                    ControlCenterEmptyCard(
                        symbol: "checkmark.shield",
                        title: "暂无异常波动事件",
                        detail: "监测到断网、高丢包、DNS 异常或代理通道超时时，会在此按时间线记录。"
                    )
                } else {
                    VStack(spacing: 6) {
                        ForEach(net.incidents.prefix(10)) { event in
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(palette.severityColor(for: event.severity))
                                    .frame(width: 7, height: 7)
                                Text(verbatim: formatClockTime(event.timestamp))
                                    .font(.system(size: 11))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkMuted)
                                Text(verbatim: event.title)
                                    .font(.system(size: 12, weight: .medium))
                                Text(verbatim: event.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
    }

    private func probeCard(title: String, metrics: ProbeLayerMetrics) -> some View {
        let color = palette.layerColor(for: metrics.status)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                StatusPill(text: metrics.status.label, color: color)
            }
            Text(verbatim: metrics.latencyMs.map { NetworkHealthSnapshot.formatShortLatency($0) } ?? "—")
                .font(.system(size: 17, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
            Text(verbatim: "丢包 \(metrics.lossPercent)% · \(metrics.targetLabel)")
                .font(.system(size: 10))
                .foregroundStyle(palette.inkMuted)
                .lineLimit(1)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: palette.isLight ? 1 : 0)
        )
    }

    private func infoTile(title: String, primary: String, secondary: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title)
                .font(.system(size: 11))
                .foregroundStyle(palette.inkMuted)
            Text(verbatim: primary)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            Text(verbatim: secondary.isEmpty ? "—" : secondary)
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: palette.isLight ? 1 : 0)
        )
    }

    private func telemetryCard(appID: PulseAppID, telemetry: ThreadTelemetry?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(verbatim: appID.displayName)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if let telemetry {
                    Text(verbatim: model.speedLabel(appID, telemetry))
                        .font(.system(size: 14, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(model.isLive(appID) ? palette.green : palette.inkMuted)
                } else {
                    Text("暂无采样")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                }
            }
            if let telemetry {
                HStack(spacing: 14) {
                    miniStat("均值", telemetry.averageTokensPerSecond.map { String(format: "%.1f", $0) } ?? "—")
                    miniStat("峰值", telemetry.peakTokensPerSecond.map { String(format: "%.1f", $0) } ?? "—")
                    miniStat("上下文", telemetry.contextUsageRatio.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                    miniStat("缓存命中", telemetry.cacheHitRatio.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                }
                SimpleSparkline(values: telemetry.recentSpeeds, color: palette.green)
                    .frame(height: 36)
            } else {
                Text("仅只读解析纯数值计数器与时间戳，待有新输出后自动展示趋势。")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 5, x: 0, y: 2)
    }

    private func miniStat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: label)
                .font(.system(size: 10))
                .foregroundStyle(palette.inkMuted)
            Text(verbatim: value)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
        }
    }
}

// MARK: - 4. 应用与授权管理模块

private struct AppsManagementSectionView: View {
    @ObservedObject var model: Dashboard
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("按浮窗展示顺序排列；点击右侧 ↑ / ↓ 可直接调整桌面悬浮轨中的排位。")
                .font(.system(size: 12))
                .foregroundStyle(palette.inkSecondary)

            VStack(spacing: 8) {
                ForEach(Array(model.appOrder.enumerated()), id: \.element.id) { index, appID in
                    appRow(appID: appID, index: index)
                }
            }
        }
    }

    private func appRow(appID: PulseAppID, index: Int) -> some View {
        let snap = model.snapshot(for: appID)
        return HStack(spacing: 12) {
            Text(verbatim: "\(index + 1)")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(palette.inkMuted)
                .frame(width: 18)

            PulseLivingBrandMarkView(
                appID: appID,
                glyphSize: 20,
                containerSize: 32,
                // 管理列表始终展示品牌原色，未打开状态由右侧「未打开」标签表达，不再置灰图标。
                mood: model.brandMood(for: appID) == .offline ? .idle : model.brandMood(for: appID),
                speedTps: model.telemetry(for: appID)?.tokensPerSecond,
                motionEnabled: false,
                isWindowActive: false,
                inkColor: palette.brandInk,
                mutedColor: palette.inkMuted,
                claudeTint: palette.claudeBrand,
                showBacking: palette.needsBrandBacking(for: appID),
                backingFill: palette.brandBackingFill,
                backingStroke: palette.brandBackingStroke,
                accentGreen: palette.green,
                accentAmber: palette.amber,
                accentCyan: palette.cyan,
                isLightSurface: palette.isLight
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: appID.displayName)
                        .font(.system(size: 13, weight: .semibold))
                    StatusPill(
                        text: snap.isOpen ? "已打开" : "未打开",
                        color: snap.isOpen ? palette.green : palette.inkMuted
                    )
                    if let outer = model.bottleneck(appID) {
                        StatusPill(text: "剩余 \(outer.percentText)", color: palette.quotaColor(outer.statusPercent))
                    } else if !appID.canReadQuota {
                        StatusPill(text: "仅窗口识别", color: palette.inkMuted)
                    }
                }
                Text(verbatim: model.safeStatus("\(snap.sourceLabel)\(snap.notice.map { " · \($0)" } ?? "")"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
                    .lineLimit(1)
            }

            Spacer()

            // 授权/读取操作
            if appID == .codex {
                Button(model.paused ? "恢复读取" : "暂停读取") {
                    model.togglePause()
                }
                .buttonStyle(ControlCenterGhostButtonStyle())
            } else if appID == .antigravity {
                if snap.readMode == .off {
                    Button("启用 agy CLI") {
                        model.enableAntigravityCLI()
                    }
                    .buttonStyle(ControlCenterAccentButtonStyle())
                } else {
                    QuotaRefreshButton(model: model, app: appID)
                        .buttonStyle(ControlCenterGhostButtonStyle())
                    Button("停止读取") { model.disconnectApp(appID) }
                        .buttonStyle(ControlCenterGhostButtonStyle())
                }
            } else if appID.canAuthorize {
                if snap.quotaState == .authorizing {
                    Button("取消授权") { model.cancelAppAuthorization(appID) }
                        .buttonStyle(ControlCenterGhostButtonStyle())
                } else if snap.hasStoredCredential || snap.readMode != .off {
                    QuotaRefreshButton(model: model, app: appID)
                        .buttonStyle(ControlCenterGhostButtonStyle())
                    Button("清除凭据") { model.disconnectApp(appID) }
                        .buttonStyle(ControlCenterGhostButtonStyle())
                } else {
                    Button("官方只读授权") { model.authorizeApp(appID) }
                        .buttonStyle(ControlCenterAccentButtonStyle())
                }
            }

            // 排序按钮
            HStack(spacing: 4) {
                Button {
                    model.moveAppOrder(appID, by: -1)
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(ControlCenterGhostButtonStyle())
                .disabled(index == 0)

                Button {
                    model.moveAppOrder(appID, by: 1)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(ControlCenterGhostButtonStyle())
                .disabled(index == model.appOrder.count - 1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
    }
}

// MARK: - 5. 浮窗与偏好设置模块

private struct PreferencesSectionView: View {
    @ObservedObject var model: Dashboard
    @ObservedObject var ui: ControlCenterUIState
    @Environment(\.controlCenterPalette) private var palette
    @Environment(\.controlCenterContentWidth) private var contentWidth

    private func t(_ zh: String, _ en: String) -> String {
        HaloI18n.text(zh, en: en, language: model.appLanguage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 顶部三子页签：让默认窗口尺寸下每一页都能一屏完整呈现，零裁切、零长滚
            HStack(spacing: 4) {
                ForEach(ControlCenterPreferencesTab.allCases) { tab in
                    let selected = ui.preferencesTab == tab
                    Button {
                        ui.preferencesTab = tab
                    } label: {
                        Label(tab.title(language: model.appLanguage), systemImage: tab.symbol)
                            .font(.system(size: 12, weight: selected ? .semibold : .regular))
                            .fixedSize()
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                selected ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(selected ? palette.green.opacity(0.6) : Color.clear, lineWidth: 1)
                            )
                            .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            switch ui.preferencesTab {
            case .appearance:
                appearanceAndRailTab
            case .behavior:
                windowHotkeysAndFocusTab
            case .system:
                startupBackupAndUpdatesTab
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 子页签 1：外观与浮窗（一屏完整展示）

    private var appearanceAndRailTab: some View {
        let twoCols = contentWidth >= 560
            ? [GridItem(.flexible(), spacing: 12, alignment: .top), GridItem(.flexible(), spacing: 12, alignment: .top)]
            : [GridItem(.flexible(), spacing: 10, alignment: .top)]

        return VStack(alignment: .leading, spacing: 14) {
            settingsGroup(title: t("外观", "Appearance")) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("界面主题", "Panel Theme"))
                            .font(.system(size: 13, weight: .medium))
                        Text(t("选择控制中心的配色", "Control Center colors"))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        ForEach(ControlCenterTheme.allCases) { theme in
                            let selected = model.controlCenterTheme == theme
                            Button {
                                model.setControlCenterTheme(theme)
                            } label: {
                                Label(theme.title(language: model.appLanguage), systemImage: theme.symbol)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .fixedSize()
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(
                                        selected ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(selected ? palette.green.opacity(0.6) : Color.clear, lineWidth: 1)
                                    )
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                Divider().overlay(palette.border)

                floatingSurfaceColorRow
            }

            settingsGroup(title: t("浮窗", "Rail")) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("浮窗样式", "Rail Style"))
                            .font(.system(size: 13, weight: .medium))
                        Text(model.floatingRailStyle.subtitle(language: model.appLanguage))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        ForEach(FloatingRailStyle.allCases) { style in
                            let selected = model.floatingRailStyle == style
                            Button {
                                model.setFloatingRailStyle(style)
                            } label: {
                                Label(style.title(language: model.appLanguage), systemImage: style.symbol)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .fixedSize()
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(
                                        selected ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(selected ? palette.green.opacity(0.6) : Color.clear, lineWidth: 1)
                                    )
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                Divider().overlay(palette.border)

                floatingRailScaleRow

                Divider().overlay(palette.border)

                LazyVGrid(columns: twoCols, alignment: .leading, spacing: 10) {
                    compactToggleTile(
                        title: t("显示浮窗", "Show Rail"),
                        subtitle: t("关闭后仍可从菜单栏打开", "Reopen from the menu bar"),
                        isOn: Binding(get: { model.floatingVisible }, set: { _ in model.toggleFloatingVisible() })
                    )
                    compactToggleTile(
                        title: t("浮窗始终置顶", "Always On Top"),
                        subtitle: t("保持在普通窗口上方", "Above other windows"),
                        isOn: Binding(get: { model.floatingAlwaysOnTop }, set: { _ in model.toggleFloatingAlwaysOnTop() })
                    )
                    compactToggleTile(
                        title: t("贴边后自动收回", "Auto-Retract on Edge"),
                        subtitle: t("离开后收为窄条，关闭则保持弧翼常驻", "Retract to sliver when idle; off keeps berth open"),
                        isOn: Binding(get: { model.floatingDockAutoRetract }, set: { model.setFloatingDockAutoRetract($0) })
                    )
                    compactToggleTile(
                        title: t("拖边自动吸附", "Auto-Dock Capsule"),
                        subtitle: model.floatingRailStyle == .berth
                            ? t("弧翼样式默认贴边，切至胶囊时生效", "Applies to Floating Capsule style")
                            : t("悬浮胶囊拖到边缘松手自动贴边", "Snap floating capsule to edge when dropped"),
                        isOn: Binding(get: { model.floatingAutoDock }, set: { _ in model.toggleFloatingAutoDock() })
                    )
                    .opacity(model.floatingRailStyle == .berth ? 0.62 : 1.0)
                    compactToggleTile(
                        title: t("图标动效", "Icon Motion"),
                        subtitle: t("任务需处理时轻跃一次", "Bounce once for attention"),
                        isOn: Binding(get: { model.floatingLivingMotion }, set: { _ in model.toggleFloatingLivingMotion() })
                    )
                    compactToggleTile(
                        title: t("网络监测", "Network Monitor"),
                        subtitle: t("显示直连和代理状态", "Direct and proxy status"),
                        isOn: Binding(get: { model.floatingNetworkMonitor }, set: { _ in model.toggleFloatingNetworkMonitor() })
                    )
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t("每页应用数（1–9）", "Apps Per Page (1–9)"))
                                .font(.system(size: 12.5, weight: .medium))
                            Text(t("超出数量时自动分页", "Auto-paginate when exceeded"))
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkMuted)
                        }
                        Spacer(minLength: 4)
                        Stepper(
                            "\(model.floatingAppsPerPage)",
                            value: Binding(
                                get: { model.floatingAppsPerPage },
                                set: { model.setFloatingAppsPerPage($0) }
                            ),
                            in: FloatingPlacement.minAppsPerPage...FloatingPlacement.maxAppsPerPage
                        )
                        .monospacedDigit()
                        .fixedSize()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(palette.subtleFill.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t("重置浮窗位置", "Reset Rail Position"))
                                .font(.system(size: 12.5, weight: .medium))
                            Text(t("恢复到当前屏幕右侧默认位置", "Restore default right-edge position"))
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkMuted)
                        }
                        Spacer(minLength: 4)
                        Button(t("立即重置", "Reset")) {
                            model.requestResetFloatingPosition()
                        }
                        .buttonStyle(ControlCenterGhostButtonStyle())
                        .fixedSize()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(palette.subtleFill.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }

    // MARK: - 子页签 2：窗口、热键与专注（一屏完整展示）

    private var windowHotkeysAndFocusTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            settingsGroup(title: t("全屏避让与多显示器", "Fullscreen Avoidance & Multi-Display")) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(t("浮窗可见性与全屏避让", "Visibility & Fullscreen Avoidance"))
                        .font(.system(size: 13, weight: .medium))
                    Text(model.floatingVisibilityMode.subtitle(language: model.appLanguage))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                    HStack(spacing: 6) {
                        ForEach(FloatingVisibilityMode.allCases) { mode in
                            let selected = model.floatingVisibilityMode == mode
                            Button {
                                model.setFloatingVisibilityMode(mode)
                            } label: {
                                Text(mode.title(language: model.appLanguage))
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .fixedSize()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(selected ? palette.cardElevatedBg : palette.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(selected ? palette.green.opacity(0.7) : palette.border, lineWidth: 1))
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider().overlay(palette.border)

                VStack(alignment: .leading, spacing: 7) {
                    Text(t("多显示器策略", "Multi-Display Placement"))
                        .font(.system(size: 13, weight: .medium))
                    HStack(spacing: 6) {
                        ForEach(FloatingDisplayMode.allCases) { mode in
                            let selected = model.floatingDisplayMode == mode
                            Button {
                                model.setFloatingDisplayMode(mode)
                            } label: {
                                Text(mode.title(language: model.appLanguage))
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .fixedSize()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(selected ? palette.cardElevatedBg : palette.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(selected ? palette.green.opacity(0.7) : palette.border, lineWidth: 1))
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if model.floatingDisplayMode == .specificScreen {
                        let displays = FloatingWindowController.connectedDisplays()
                        HStack(spacing: 6) {
                            ForEach(displays) { disp in
                                let selected = (model.preferredDisplayID ?? displays.first?.id) == disp.id
                                Button {
                                    model.setPreferredDisplayID(disp.id)
                                } label: {
                                    Text(verbatim: disp.isPrimary ? "\(disp.name)（主屏）" : disp.name)
                                        .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(selected ? palette.green.opacity(0.16) : palette.subtleFill, in: Capsule())
                                        .foregroundStyle(selected ? palette.green : palette.inkSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            settingsGroup(title: t("专注隐私、语言与全局快捷键", "Focus Profiles, Language & Global Hotkeys")) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(t("专注与演示隐私模式（Focus Profiles）", "Focus & Privacy Profiles"))
                        .font(.system(size: 13, weight: .medium))
                    Text(model.focusProfile.subtitle(language: model.appLanguage))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                    HStack(spacing: 6) {
                        ForEach(FocusProfile.allCases) { profile in
                            let selected = model.focusProfile == profile
                            Button {
                                model.setFocusProfile(profile)
                            } label: {
                                Label(profile.title(language: model.appLanguage), systemImage: profile.symbol)
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .fixedSize()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        selected ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : palette.subtleFill,
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(selected ? palette.green.opacity(0.7) : palette.border, lineWidth: 1)
                                    )
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider().overlay(palette.border)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("界面语言", "Interface Language"))
                            .font(.system(size: 13, weight: .medium))
                        Text(t("支持跟随系统或手动切换简体中文 / English", "Follow system locale or switch Chinese / English"))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 4) {
                        ForEach(AppLanguage.allCases) { lang in
                            let selected = model.appLanguage == lang
                            Button {
                                model.setAppLanguage(lang)
                            } label: {
                                Text(lang.title(current: model.appLanguage))
                                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                    .fixedSize()
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(
                                        selected ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(selected ? palette.green.opacity(0.6) : Color.clear, lineWidth: 1)
                                    )
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                Divider().overlay(palette.border)

                settingToggleRow(
                    title: t("全局快捷键（免额外权限）", "Global Hotkeys (Zero Extra Permissions)"),
                    subtitle: t("⌥H 开关控制中心 · ⌥P 显隐浮窗 · ⌥N 直达待处理/最新完成任务", "⌥H Toggle Control Center · ⌥P Toggle Rail · ⌥N Jump to Priority Task"),
                    isOn: Binding(get: { model.hotKeyConfig.enabled }, set: { model.setHotKeysEnabled($0) })
                )
                Text(model.registrationStatus).font(.caption)
                HStack {
                    Button("改用 ⌃⌥H · ⌃⌥P · ⌃⌥N") {
                        var next = model.hotKeyConfig
                        next.toggleControlCenter.modifiers = 0x1800
                        next.toggleFloating.modifiers = 0x1800
                        next.jumpToAttention.modifiers = 0x1800
                        next.toggleControlCenter.displayLabel = "⌃⌥H"
                        next.toggleFloating.displayLabel = "⌃⌥P"
                        next.jumpToAttention.displayLabel = "⌃⌥N"
                        model.updateHotKeyConfig(next)
                    }
                    Button("恢复默认快捷键") { model.updateHotKeyConfig(.default) }
                }.controlSize(.small)
                Divider()
                RailPreferencesView(model: model)
            }
        }
    }

    // MARK: - 子页签 3：启动、备份与更新（一屏完整展示）

    private var startupBackupAndUpdatesTab: some View {
        let twoCols = contentWidth >= 560
            ? [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), spacing: 10, alignment: .top)]
            : [GridItem(.flexible(), spacing: 8, alignment: .top)]

        return VStack(alignment: .leading, spacing: 14) {
            settingsGroup(title: t("启动行为、通知与引导", "Startup, Alerts & Onboarding")) {
                settingToggleRow(
                    title: t("手动打开软件时显示控制中心", "Show Control Center on Manual Launch"),
                    subtitle: t("点击「应用程序」图标启动时弹出主界面（关闭主窗自动回落后台）", "Open Control Center when launched manually from Applications"),
                    isOn: Binding(get: { model.openControlCenterOnLaunch }, set: { _ in model.toggleOpenControlCenterOnLaunch() })
                )
                settingToggleRow(
                    title: t("登录自启时静默常驻后台", "Silent Background Launch at Login"),
                    subtitle: t("开机自启仅加载桌面浮窗与菜单栏，不弹出控制中心大窗口", "Stay quiet in menu bar and floating rail when started at login"),
                    isOn: Binding(get: { model.silentLoginLaunch }, set: { model.setSilentLoginLaunch($0) })
                )
                settingToggleRow(
                    title: t("系统任务完成与需处理通知", "Task Completion & Attention Alerts"),
                    subtitle: t("Codex 任务完成或等待确认时发送通知（隐私模式下自动脱敏）", "Send macOS notifications for Codex tasks (masked in Privacy mode)"),
                    isOn: Binding(get: { model.alerts }, set: { _ in model.toggleAlerts() })
                )

                Divider().overlay(palette.border)

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("登录时自动启动", "Launch at Login"))
                            .font(.system(size: 13, weight: .medium))
                        Text(verbatim: loginStatusDescription)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                    Button(t("重新查看引导", "Open Guide")) {
                        model.onOpenOnboarding?()
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .fixedSize()
                    Button(model.loginStatus == .enabled ? t("关闭自启", "Disable") : t("开启自启", "Enable")) {
                        model.toggleLogin()
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .fixedSize()
                }
            }

            settingsGroup(title: t("配置备份迁移与软件更新", "Config Backup & Native Updates")) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("配置 JSON 导出 / 导入迁移", "Config JSON Export & Import"))
                            .font(.system(size: 13, weight: .medium))
                        Text(t("自动剔除敏感令牌，导入前自动备份旧设置到本机 backups 目录", "Exports safe preferences only (credentials excluded); auto-backs up before import"))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer(minLength: 8)
                    Button(t("导出 JSON", "Export JSON")) {
                        model.exportConfigBackupWithPanel()
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .fixedSize()
                    Button(t("导入迁移", "Import JSON")) {
                        model.importConfigBackupWithPanel()
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .fixedSize()
                }

                if let transferNotice = model.configTransferNotice {
                    Text(verbatim: transferNotice)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.green)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                Divider().overlay(palette.border)

                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("检查更新（当前 v\(HaloUpdateService.currentAppVersion)）", "Check for Updates (v\(HaloUpdateService.currentAppVersion))"))
                            .font(.system(size: 13, weight: .medium))
                        Text(verbatim: updateStatusSubtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer(minLength: 8)
                    switch model.updateOutcome {
                    case .available(let info):
                        Button(t("下载 v\(info.version)（SHA-256）", "Download v\(info.version)")) {
                            model.downloadAvailableUpdate()
                        }
                        .buttonStyle(ControlCenterAccentButtonStyle())
                        .fixedSize()
                    case .downloadedAndVerified(let url, _):
                        Button(t("打开安装包", "Open DMG")) {
                            NSWorkspace.shared.open(url)
                        }
                        .buttonStyle(ControlCenterAccentButtonStyle())
                        .fixedSize()
                    default:
                        Button(t("检查 GitHub 新版本", "Check Updates")) {
                            model.checkForUpdates()
                        }
                        .buttonStyle(ControlCenterGhostButtonStyle())
                        .fixedSize()
                        .disabled({
                            if case .checking = model.updateOutcome { return true }
                            if case .downloading = model.updateOutcome { return true }
                            return false
                        }())
                    }
                }
            }

            settingsGroup(title: t("100% 只读与隐私边界", "100% Read-Only & Privacy Guarantee")) {
                LazyVGrid(columns: twoCols, alignment: .leading, spacing: 6) {
                    privacyBullet(t("零注入、零侵入：不修改任何宿主 AI 应用或其运行进程。", "Zero injection: never modifies host AI apps or processes."))
                    privacyBullet(t("不读正文：遥测仅解析纯数值与时间戳，绝不读聊天或代码。", "No prompt reading: numeric counters & timestamps only."))
                    privacyBullet(t("不耗额度：所有查询均为只读，不触发任何模型推理请求。", "Zero quota usage: strictly read-only queries."))
                    privacyBullet(t("本机隔离加密：仅保存主动授权凭据，不上传第三方服务器。", "Local encrypted storage: credentials never leave this Mac."))
                }
            }
        }
    }

    private func compactToggleTile(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Text(verbatim: subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Text(isOn.wrappedValue ? t("开", "On") : t("关", "Off"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isOn.wrappedValue ? palette.green : palette.inkMuted)
                .fixedSize().accessibilityHidden(true)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(palette.green)
                .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(palette.subtleFill.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var floatingColorBinding: Binding<Color> {
        Binding(
            get: { model.floatingTheme.surface },
            set: { newColor in
                if let hex = FloatingSurfaceTheme.hexFromSwiftUIColor(newColor) {
                    model.setFloatingSurfaceHex(hex)
                }
            }
        )
    }

    private var floatingRailScaleRow: some View {
        let currentScale = FloatingPlacement.clampRailScale(model.floatingRailScale)
        let currentPct = FloatingPlacement.railScalePercent(currentScale)
        let railWidthPt = Int((FloatingPlacement.railWidth * currentScale).rounded())
        let isDefault = (currentPct == 100)
        let presets: [(scale: Double, zh: String, en: String)] = [
            (0.80, "小巧 80%", "Small 80%"),
            (0.90, "紧凑 90%", "Compact 90%"),
            (1.00, "标准 100%", "Default 100%"),
            (1.15, "偏大 115%", "Large 115%"),
            (1.30, "大号 130%", "XL 130%")
        ]

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("浮窗大小", "Rail Size"))
                        .font(.system(size: 13, weight: .medium))
                    Text(t("调节桌面悬浮轨与展开气泡的整体缩放（75%–150%，实时生效）", "Scale the floating rail and detail bubble (75%–150%, live preview)"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                HStack(spacing: 7) {
                    Text(verbatim: "\(currentPct)% · \(railWidthPt)pt")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .fixedSize()
                    Button(t("恢复默认", "Reset")) {
                        model.resetFloatingRailScale()
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .fixedSize()
                    .disabled(isDefault)
                    .opacity(isDefault ? 0.45 : 1)
                }
            }

            HStack(spacing: 8) {
                Text("75%")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.inkMuted)
                    .fixedSize()
                Slider(
                    value: Binding(
                        get: { FloatingPlacement.clampRailScale(model.floatingRailScale) },
                        set: { model.setFloatingRailScale($0) }
                    ),
                    in: FloatingPlacement.minRailScale...FloatingPlacement.maxRailScale,
                    step: FloatingPlacement.railScaleStep
                )
                .tint(palette.green)
                .accessibilityLabel(t("浮窗大小", "Rail Size"))
                .accessibilityValue("\(currentPct)%")
                Text("150%")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.inkMuted)
                    .fixedSize()
            }

            HStack(spacing: 6) {
                ForEach(presets, id: \.scale) { item in
                    let itemPct = FloatingPlacement.railScalePercent(item.scale)
                    let selected = (itemPct == currentPct)
                    Button {
                        model.setFloatingRailScale(item.scale)
                    } label: {
                        Text(t(item.zh, item.en))
                            .font(.system(size: 11, weight: selected ? .semibold : .regular))
                            .monospacedDigit()
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(selected ? palette.cardElevatedBg : palette.subtleFill, in: Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(selected ? palette.green.opacity(0.75) : palette.border, lineWidth: 1)
                            )
                            .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var floatingSurfaceColorRow: some View {
        let currentHex = model.floatingSurfaceHex
        let isDefaultBlack = (currentHex == FloatingRGBColor.defaultBlack.hexString)
        let custom = !FloatingColorPreset.all.contains { $0.hex == currentHex }
        let swatchCols = contentWidth >= 650
            ? Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)
            : Array(repeating: GridItem(.flexible(), spacing: 6), count: 3)

        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("浮窗底色", "Rail Surface Color"))
                        .font(.system(size: 13, weight: .medium))
                    Text(t("文字和图标会自动适应底色", "Text and icons adapt to the color"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                HStack(spacing: 7) {
                    if custom {
                        Label(t("自定义", "Custom"), systemImage: "checkmark")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.green).fixedSize()
                    }
                    Text(verbatim: currentHex)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .fixedSize()

                    ColorPicker("", selection: floatingColorBinding, supportsOpacity: false)
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityLabel(t("自定义浮窗底色", "Custom rail color"))
                        .accessibilityValue(currentHex)
                        .help(t("选择自定义底色", "Pick a custom rail color"))

                    Button(t("恢复纯黑", "Reset")) {
                        model.resetFloatingSurfaceColor()
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .fixedSize()
                    .disabled(isDefaultBlack)
                    .opacity(isDefaultBlack ? 0.45 : 1)
                }
            }

            LazyVGrid(columns: swatchCols, alignment: .leading, spacing: 6) {
                ForEach(FloatingColorPreset.all) { preset in
                    let selected = (preset.hex == currentHex)
                    let title = t(preset.name, preset.id.capitalized)
                    let swatchColor = Color(red: preset.rgb.red, green: preset.rgb.green, blue: preset.rgb.blue)
                    Button {
                        model.setFloatingSurfaceHex(preset.hex)
                    } label: {
                        HStack(spacing: 5) {
                            ZStack {
                                Circle()
                                    .fill(swatchColor)
                                    .frame(width: 19, height: 19)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(palette.inkPrimary.opacity(0.48), lineWidth: 1)
                                    )
                                if selected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(preset.rgb.isLightSurface ? Color.black : Color.white)
                                }
                            }
                            Text(verbatim: title)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            selected ? palette.cardElevatedBg : palette.subtleFill,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .stroke(selected ? palette.green.opacity(0.75) : palette.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help("\(title)（\(preset.hex)）")
                }
            }

            floatingThemePreviewStrip
        }
    }

    private var floatingThemePreviewStrip: some View {
        let previewTheme = model.floatingTheme
        return HStack(spacing: 12) {
            // 实时渲染横向迷你浮窗样本（网络双环 + Codex 绿环 + Antigravity 双环告警 + Claude 暖橙）
            HStack(spacing: 14) {
                // 迷你网络双环
                VStack(spacing: 3) {
                    ZStack {
                        Circle().stroke(previewTheme.track, lineWidth: 2.4).frame(width: 30, height: 30)
                        Circle().trim(from: 0, to: 0.92).stroke(previewTheme.green, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 30, height: 30)
                        Circle().stroke(previewTheme.innerTrack, lineWidth: 1.9).frame(width: 22, height: 22)
                        Circle().trim(from: 0, to: 0.72).stroke(previewTheme.amber, style: StrokeStyle(lineWidth: 1.9, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 22, height: 22)
                        Image(systemName: "wifi").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(previewTheme.ink)
                    }
                    Text(t("直 45ms", "45ms"))
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(previewTheme.ink)
                }

                Rectangle().fill(previewTheme.divider).frame(width: 1, height: 34)

                // 迷你 Codex（单色标 + 健康绿环 + tok/s）
                VStack(spacing: 3) {
                    ZStack {
                        Circle().stroke(previewTheme.track, lineWidth: 2.8).frame(width: 30, height: 30)
                        Circle().trim(from: 0, to: 0.96).stroke(previewTheme.green, style: StrokeStyle(lineWidth: 2.8, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 30, height: 30)
                        PulseAppBrandGlyph(
                            appID: .codex, size: 13, muted: false,
                            inkColor: previewTheme.ink, mutedColor: previewTheme.muted, claudeTint: previewTheme.claudeBrand
                        )
                    }
                    Text("56.7 tok/s")
                        .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(previewTheme.green)
                }

                // 迷你 Antigravity（彩色标 + 双同心环：5h 绿 / 周红）
                VStack(spacing: 3) {
                    ZStack {
                        Circle().stroke(previewTheme.track, lineWidth: 2.4).frame(width: 30, height: 30)
                        Circle().trim(from: 0, to: 0.98).stroke(previewTheme.green, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 30, height: 30)
                        Circle().stroke(previewTheme.innerTrack, lineWidth: 1.9).frame(width: 22, height: 22)
                        Circle().trim(from: 0, to: 0.14).stroke(previewTheme.red, style: StrokeStyle(lineWidth: 1.9, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 22, height: 22)
                        PulseAppBrandGlyph(
                            appID: .antigravity, size: 11, muted: false,
                            inkColor: previewTheme.ink, mutedColor: previewTheme.muted, claudeTint: previewTheme.claudeBrand,
                            showBacking: previewTheme.needsBrandBacking(for: .antigravity),
                            backingFill: previewTheme.brandBackingFill, backingStroke: previewTheme.brandBackingStroke
                        )
                    }
                    Text(t("周 1%", "W 1%"))
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(previewTheme.red)
                }

                // 迷你 Claude（暖陶土标 + 警告琥珀环）
                VStack(spacing: 3) {
                    ZStack {
                        Circle().stroke(previewTheme.track, lineWidth: 2.8).frame(width: 30, height: 30)
                        Circle().trim(from: 0, to: 0.42).stroke(previewTheme.amber, style: StrokeStyle(lineWidth: 2.8, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 30, height: 30)
                        PulseAppBrandGlyph(
                            appID: .claude, size: 13, muted: false,
                            inkColor: previewTheme.ink, mutedColor: previewTheme.muted, claudeTint: previewTheme.claudeBrand,
                            showBacking: previewTheme.needsBrandBacking(for: .claude),
                            backingFill: previewTheme.brandBackingFill, backingStroke: previewTheme.brandBackingStroke
                        )
                    }
                    Text("42%")
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(previewTheme.ink)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule(style: .continuous)
                    .fill(previewTheme.surface)
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(previewTheme.needsOutline ? previewTheme.outline : palette.border, lineWidth: 1)
                    )
            )
            .scaleEffect(CGFloat(min(max(0.86 + (FloatingPlacement.clampRailScale(model.floatingRailScale) - 1.0) * 0.28, 0.80), 1.12)), anchor: .leading)
            .animation(.easeOut(duration: 0.14), value: model.floatingRailScale)

            Text(verbatim: "\(t("浮窗预览", "Rail preview")) · \(FloatingPlacement.railScalePercent(model.floatingRailScale))%")
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private var loginStatusDescription: String {
        switch model.loginStatus {
        case .enabled: return HaloI18n.text("已开启登录自启", en: "Launch at login is enabled", language: model.appLanguage)
        case .requiresApproval: return HaloI18n.text("需要在系统设置 → 登录项中批准", en: "Requires approval in System Settings → Login Items", language: model.appLanguage)
        default: return HaloI18n.text("未开启登录自启", en: "Launch at login is disabled", language: model.appLanguage)
        }
    }

    private var updateStatusSubtitle: String {
        let lang = model.appLanguage
        switch model.updateOutcome {
        case .idle:
            return HaloI18n.text("按需访问 GitHub Releases 检查更新，默认不主动联网", en: "On-demand GitHub Releases check (never polls automatically)", language: lang)
        case .checking:
            return HaloI18n.text("正在连接 GitHub Releases 检查最新版本…", en: "Checking GitHub Releases…", language: lang)
        case .upToDate(let current):
            return HaloI18n.text("当前 v\(current) 已是最新版本", en: "v\(current) is up to date", language: lang)
        case .available(let info):
            let shaTag = info.expectedSHA256 != nil
                ? HaloI18n.text("（含 SHA-256 校验）", en: " (SHA-256 verified)", language: lang)
                : ""
            return HaloI18n.text("发现新版本 v\(info.version)\(shaTag)", en: "New version v\(info.version) available\(shaTag)", language: lang)
        case .downloading(let ver):
            return HaloI18n.text("正在下载并校验 v\(ver) 安装包…", en: "Downloading & verifying v\(ver)…", language: lang)
        case .downloadedAndVerified(let url, let ver):
            return HaloI18n.text("v\(ver) 已下载并通过 SHA-256 校验：\(url.lastPathComponent)", en: "v\(ver) verified & saved: \(url.lastPathComponent)", language: lang)
        case .failed(let msg):
            return HaloI18n.text("检查或下载失败：\(msg)", en: "Update failed: \(msg)", language: lang)
        }
    }

    private func settingsGroup<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.inkSecondary)
            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .shadow(color: palette.cardShadow, radius: 5, x: 0, y: 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func settingToggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.system(size: 13, weight: .medium))
                Text(verbatim: subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(palette.green)
        }
        .padding(.vertical, 2)
    }

    private func privacyBullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.green)
                .padding(.top, 2)
            Text(verbatim: text)
                .font(.system(size: 12))
                .foregroundStyle(palette.inkSecondary)
        }
    }
}

// MARK: - 公共组件与样式

private struct DualQuotaRingBadge: View {
    let outer: Int?
    let inner: Int?
    let size: CGFloat
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        ZStack {
            Circle()
                .stroke(outer == 0 ? palette.red : palette.ringTrack,
                        style: StrokeStyle(lineWidth: 3, dash: outer == 0 ? [3, 2] : []))
                .frame(width: size, height: size)
            if let outer {
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(100, outer))) / 100.0)
                    .stroke(inner == 0 ? palette.inkMuted : palette.quotaColor(outer), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: size, height: size)
            }
            if let inner {
                Circle()
                    .stroke(inner == 0 ? palette.red : palette.ringInnerTrack,
                            style: StrokeStyle(lineWidth: 2.5, dash: inner == 0 ? [3, 2] : []))
                    .frame(width: size - 10, height: size - 10)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(100, inner))) / 100.0)
                    .stroke(outer == 0 ? palette.inkMuted : palette.quotaColor(inner), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: size - 10, height: size - 10)
            }
        }
    }
}

private struct SparklineCard: View {
    let title: String
    let values: [Double]
    let color: Color
    let unit: String
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: title)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if let last = values.last {
                    Text(verbatim: String(format: "%.0f %@", last, unit))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(color)
                }
            }
            SimpleSparkline(values: values, color: color)
                .frame(height: 44)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: palette.isLight ? 1 : 0)
        )
    }
}

struct SimpleSparkline: View {
    let values: [Double]
    let color: Color
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        GeometryReader { geo in
            if values.count < 2 {
                HStack {
                    Spacer()
                    Text("等待更多采样…")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkMuted)
                    Spacer()
                }
                .frame(maxHeight: .infinity)
            } else {
                let minVal = values.min() ?? 0
                let maxVal = max(minVal + 1, values.max() ?? 1)
                let range = maxVal - minVal
                let stepX = geo.size.width / CGFloat(values.count - 1)
                Path { path in
                    for (idx, val) in values.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let norm = (val - minVal) / range
                        let y = geo.size.height - CGFloat(norm) * (geo.size.height - 6) - 3
                        if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct FlowHStack: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 5

    private struct PlacedItem {
        let index: Int
        let size: CGSize
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> (rows: [(items: [PlacedItem], height: CGFloat)], maxRowWidth: CGFloat, totalHeight: CGFloat) {
        var rows: [(items: [PlacedItem], height: CGFloat)] = []
        var currentItems: [PlacedItem] = []
        var currentX: CGFloat = 0
        var currentRowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for (index, subview) in subviews.enumerated() {
            let ideal = subview.sizeThatFits(.unspecified)
            let fittedWidth = maxWidth.isFinite ? min(ideal.width, max(0, maxWidth)) : ideal.width
            let size = ideal.width > fittedWidth
                ? subview.sizeThatFits(ProposedViewSize(width: fittedWidth, height: nil))
                : ideal
            if !currentItems.isEmpty && currentX + horizontalSpacing + size.width > maxWidth {
                maxRowWidth = max(maxRowWidth, currentX)
                rows.append((currentItems, currentRowHeight))
                currentItems = [PlacedItem(index: index, size: size)]
                currentX = size.width
                currentRowHeight = size.height
            } else {
                currentX = currentItems.isEmpty ? size.width : (currentX + horizontalSpacing + size.width)
                currentItems.append(PlacedItem(index: index, size: size))
                currentRowHeight = max(currentRowHeight, size.height)
            }
        }
        if !currentItems.isEmpty {
            maxRowWidth = max(maxRowWidth, currentX)
            rows.append((currentItems, currentRowHeight))
        }
        let totalHeight = rows.reduce(CGFloat(0)) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * verticalSpacing
        return (rows, maxRowWidth, totalHeight)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let layout = computeRows(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: layout.maxRowWidth, height: layout.totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let maxWidth = bounds.width > 0 ? bounds.width : (proposal.width ?? .infinity)
        let layout = computeRows(maxWidth: maxWidth, subviews: subviews)
        var y = bounds.minY
        for row in layout.rows {
            var x = bounds.minX
            for item in row.items {
                let yOffset = (row.height - item.size.height) * 0.5
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + yOffset),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: item.size.width, height: item.size.height)
                )
                x += item.size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }
}

struct StatusPill: View {
    let text: String
    let color: Color
    var allowsTruncation: Bool = false
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(palette.isLight ? 0.13 : 0.16), in: Capsule())
            .foregroundStyle(color)
            .fixedSize(horizontal: !allowsTruncation, vertical: false)
    }
}

struct ControlCenterEmptyCard: View {
    let symbol: String
    let title: String
    let detail: String
    @Environment(\.controlCenterPalette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(palette.inkMuted)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title)
                    .font(.system(size: 13, weight: .medium))
                Text(verbatim: detail)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
            }
            Spacer()
        }
        .padding(16)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
    }
}

struct ControlCenterGhostButtonStyle: ButtonStyle {
    @Environment(\.controlCenterPalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                configuration.isPressed ? palette.ghostPressedFill : palette.ghostFill,
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(palette.borderStrong, lineWidth: 1)
            )
            .foregroundStyle(palette.inkPrimary)
    }
}

struct ControlCenterAccentButtonStyle: ButtonStyle {
    @Environment(\.controlCenterPalette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                palette.accentButtonBg.opacity(configuration.isPressed ? 0.78 : 0.94),
                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
            )
            .foregroundStyle(palette.accentButtonFg)
    }
}

private func quotaStateLabel(_ state: AppQuotaState) -> String {
    switch state {
    case .ready: return "已就绪"
    case .loading: return "读取中"
    case .signedOut: return "未登录"
    case .authorizing: return "授权中"
    case .unavailable: return "暂不可用"
    case .unsupported: return "未接入额度"
    case .rateLimited: return "冷却中"
    case .error: return "读取失败"
    }
}

private let sharedResetDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "zh_CN")
    formatter.dateFormat = "M/d HH:mm 重置"
    return formatter
}()

private let sharedResetCompactFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "MM/dd HH:mm"
    return formatter
}()

private let sharedClockTimeFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss"
    return formatter
}()

func formatResetDate(_ date: Date) -> String {
    sharedResetDateFormatter.string(from: date)
}

func formatResetCompact(_ date: Date) -> String {
    sharedResetCompactFormatter.string(from: date)
}

private func formatClockTime(_ date: Date) -> String {
    sharedClockTimeFormatter.string(from: date)
}

private func formatRelativeTime(_ date: Date) -> String {
    let seconds = max(0, Int(Date().timeIntervalSince(date)))
    if seconds < 60 { return "刚刚" }
    if seconds < 3600 { return "\(seconds / 60) 分钟前" }
    if seconds < 86400 { return "\(seconds / 3600) 小时前" }
    return "\(seconds / 86400) 天前"
}
