import Foundation

// MARK: - 1. 浮窗样式、可见性、全屏避让与多显示器策略

enum FloatingRailStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case berth = "berth"
    case capsule = "capsule"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .berth: return "sidebar.right"
        case .capsule: return "capsule.portrait"
        }
    }

    func title(language: AppLanguage = .system) -> String {
        switch self {
        case .berth:
            return HaloI18n.text("贴边弧翼", en: "Edge Berth", language: language)
        case .capsule:
            return HaloI18n.text("悬浮胶囊", en: "Floating Capsule", language: language)
        }
    }

    func shortTitle(language: AppLanguage = .system) -> String {
        switch self {
        case .berth:
            return HaloI18n.text("贴边弧翼", en: "Berth", language: language)
        case .capsule:
            return HaloI18n.text("悬浮胶囊", en: "Capsule", language: language)
        }
    }

    func subtitle(language: AppLanguage = .system) -> String {
        switch self {
        case .berth:
            return HaloI18n.text("紧贴屏幕边缘并以弧翼融入边框，可选是否自动收回窄条", en: "Flush against the screen edge with curved flares; optional auto-retract", language: language)
        case .capsule:
            return HaloI18n.text("独立圆角胶囊，可在桌面任意位置自由停放", en: "Standalone rounded capsule that floats anywhere on screen", language: language)
        }
    }
}

enum FloatingVisibilityMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case alwaysShow = "alwaysShow"
    case autoHideOnFullscreen = "autoHideOnFullscreen"
    case autoHideAlways = "autoHideAlways"

    var id: String { rawValue }

    func title(language: AppLanguage = .system) -> String {
        switch self {
        case .alwaysShow:
            return HaloI18n.text("始终显示", en: "Always Show", language: language)
        case .autoHideOnFullscreen:
            return HaloI18n.text("全屏自动避让", en: "Hide in Fullscreen", language: language)
        case .autoHideAlways:
            return HaloI18n.text("智能自动隐藏", en: "Smart Auto-Hide", language: language)
        }
    }

    func subtitle(language: AppLanguage = .system) -> String {
        switch self {
        case .alwaysShow:
            return HaloI18n.text("全屏或普通桌面均保持悬浮轨可见", en: "Keep the floating rail visible across all spaces", language: language)
        case .autoHideOnFullscreen:
            return HaloI18n.text("识别原生全屏（含刘海屏）与无边框全屏自动隐身，触碰屏幕边缘平滑呼出", en: "Automatically hide over fullscreen apps (including notched displays); touch screen edge to reveal", language: language)
        case .autoHideAlways:
            return HaloI18n.text("平时自动隐身不打扰，光标贴近浮窗所在屏幕边缘时平滑浮现", en: "Stay hidden until the pointer approaches the rail's screen edge", language: language)
        }
    }
}

enum FloatingDisplayMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case primaryScreen = "primaryScreen"
    case followMouse = "followMouse"
    case specificScreen = "specificScreen"

    var id: String { rawValue }

    func title(language: AppLanguage = .system) -> String {
        switch self {
        case .primaryScreen:
            return HaloI18n.text("固定主屏", en: "Primary Display", language: language)
        case .followMouse:
            return HaloI18n.text("跟随鼠标所在屏", en: "Follow Mouse", language: language)
        case .specificScreen:
            return HaloI18n.text("指定显示器", en: "Specific Display", language: language)
        }
    }
}

struct HaloDisplayDescriptor: Identifiable, Equatable, Sendable {
    let id: UInt32
    let name: String
    let frame: FloatingRect
    let visibleFrame: FloatingRect
    let isPrimary: Bool
}

extension FloatingRect {
    func intersects(_ other: FloatingRect) -> Bool {
        minX < other.maxX && maxX > other.minX && minY < other.maxY && maxY > other.minY
    }
}

enum HaloDisplayPolicy {
    static func resolveTargetDisplay(
        mode: FloatingDisplayMode,
        preferredDisplayID: UInt32?,
        mouseLocation: FloatingPoint,
        displays: [HaloDisplayDescriptor]
    ) -> HaloDisplayDescriptor? {
        guard !displays.isEmpty else { return nil }
        let primary = displays.first(where: { $0.isPrimary }) ?? displays[0]
        switch mode {
        case .primaryScreen:
            return primary
        case .followMouse:
            return displays.first(where: { $0.frame.contains(mouseLocation) }) ?? primary
        case .specificScreen:
            if let preferred = preferredDisplayID,
               let match = displays.first(where: { $0.id == preferred }) {
                return match
            }
            return primary
        }
    }

    static func shouldAutoHide(
        mode: FloatingVisibilityMode,
        isFrontmostFullscreenOnTargetScreen: Bool,
        isPointerAtRevealEdge: Bool,
        isPointerInsideRail: Bool,
        isExpandedOrPinned: Bool,
        isDragging: Bool
    ) -> Bool {
        if isExpandedOrPinned || isDragging {
            return false
        }
        switch mode {
        case .alwaysShow:
            return false
        case .autoHideOnFullscreen:
            return isFrontmostFullscreenOnTargetScreen && !isPointerAtRevealEdge && !isPointerInsideRail
        case .autoHideAlways:
            return !isPointerAtRevealEdge && !isPointerInsideRail
        }
    }

    /// 兼容刘海屏 MacBook（原生全屏空间位于刘海下方 Y=33）及无边框全屏游戏/视频窗口的全屏判定。
    static func isFullscreenWindowMatch(
        axFullScreen: Bool?,
        windowRect: FloatingRect,
        targetScreenCGFrame: FloatingRect
    ) -> Bool {
        let onTargetScreen = windowRect.intersects(targetScreenCGFrame)
            && abs(windowRect.midX - targetScreenCGFrame.midX) < targetScreenCGFrame.width * 0.5
        guard onTargetScreen else { return false }

        if axFullScreen == true {
            return true
        }
        return abs(windowRect.minX - targetScreenCGFrame.minX) <= 4.0
            && abs(windowRect.minY - targetScreenCGFrame.minY) <= 4.0
            && abs(windowRect.width - targetScreenCGFrame.width) <= 4.0
            && abs(windowRect.height - targetScreenCGFrame.height) <= 4.0
    }
}

// MARK: - 2. 全局快捷键配置（免额外权限 Carbon / Windows RegisterHotKey）

struct GlobalHotKeyShortcut: Codable, Equatable, Sendable {
    var enabled: Bool
    var keyCode: UInt32
    var modifiers: UInt32
    var displayLabel: String

    // Carbon keycodes & optionKey (0x0800)
    static let defaultToggleControlCenter = GlobalHotKeyShortcut(
        enabled: true, keyCode: 4, modifiers: 0x0800, displayLabel: "⌥H"
    )
    static let defaultToggleFloating = GlobalHotKeyShortcut(
        enabled: true, keyCode: 35, modifiers: 0x0800, displayLabel: "⌥P"
    )
    static let defaultJumpToAttention = GlobalHotKeyShortcut(
        enabled: true, keyCode: 45, modifiers: 0x0800, displayLabel: "⌥N"
    )

    init(enabled: Bool, keyCode: UInt32, modifiers: UInt32, displayLabel: String) {
        self.enabled = enabled
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.displayLabel = displayLabel
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
        keyCode = (try? c.decode(UInt32.self, forKey: .keyCode)) ?? 4
        modifiers = (try? c.decode(UInt32.self, forKey: .modifiers)) ?? 0x0800
        displayLabel = (try? c.decode(String.self, forKey: .displayLabel)) ?? "⌥H"
    }
}

struct HaloHotKeyConfig: Codable, Equatable, Sendable {
    var enabled: Bool
    var toggleControlCenter: GlobalHotKeyShortcut
    var toggleFloating: GlobalHotKeyShortcut
    var jumpToAttention: GlobalHotKeyShortcut

    static let `default` = HaloHotKeyConfig(
        enabled: true,
        toggleControlCenter: .defaultToggleControlCenter,
        toggleFloating: .defaultToggleFloating,
        jumpToAttention: .defaultJumpToAttention
    )

    init(
        enabled: Bool = true,
        toggleControlCenter: GlobalHotKeyShortcut = .defaultToggleControlCenter,
        toggleFloating: GlobalHotKeyShortcut = .defaultToggleFloating,
        jumpToAttention: GlobalHotKeyShortcut = .defaultJumpToAttention
    ) {
        self.enabled = enabled
        self.toggleControlCenter = toggleControlCenter
        self.toggleFloating = toggleFloating
        self.jumpToAttention = jumpToAttention
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decode(Bool.self, forKey: .enabled)) ?? true
        toggleControlCenter = (try? c.decode(GlobalHotKeyShortcut.self, forKey: .toggleControlCenter)) ?? .defaultToggleControlCenter
        toggleFloating = (try? c.decode(GlobalHotKeyShortcut.self, forKey: .toggleFloating)) ?? .defaultToggleFloating
        jumpToAttention = (try? c.decode(GlobalHotKeyShortcut.self, forKey: .jumpToAttention)) ?? .defaultJumpToAttention
    }
}

// MARK: - 3. 专注 / 演示隐私模式（Focus Profiles）

enum FocusProfile: String, CaseIterable, Identifiable, Codable, Sendable {
    case standard = "standard"
    case minimal = "minimal"
    case presentationPrivacy = "presentationPrivacy"

    var id: String { rawValue }

    var hidesBillingAmounts: Bool { self == .presentationPrivacy }
    var hidesAccountIdentifiers: Bool { self == .presentationPrivacy }
    var hidesTaskTitles: Bool { self == .presentationPrivacy }
    var isMinimalFocus: Bool { self == .minimal }

    var symbol: String {
        switch self {
        case .standard: return "sparkles.rectangle.stack"
        case .minimal: return "moon.circle"
        case .presentationPrivacy: return "eye.slash.circle"
        }
    }

    func title(language: AppLanguage = .system) -> String {
        switch self {
        case .standard:
            return HaloI18n.text("标准视图", en: "Standard", language: language)
        case .minimal:
            return HaloI18n.text("极简专注", en: "Minimal Focus", language: language)
        case .presentationPrivacy:
            return HaloI18n.text("演示隐私", en: "Presentation Privacy", language: language)
        }
    }

    func subtitle(language: AppLanguage = .system) -> String {
        switch self {
        case .standard:
            return HaloI18n.text("完整展示全部 AI 额度、速率、账单金额与任务动态", en: "Show full AI quotas, speed, billing costs, and task updates", language: language)
        case .minimal:
            return HaloI18n.text("减少浮窗干扰，仅保留核心瓶颈状态并暂停非紧急完成庆祝动效", en: "Reduce visual noise and pause non-urgent completion celebrations", language: language)
        case .presentationPrivacy:
            return HaloI18n.text("录屏/投屏脱敏：自动隐藏账单金额、账号标识与对话标题", en: "Mask billing amounts, account IDs, and thread titles for demos or screen sharing", language: language)
        }
    }

    func maskedCurrency(_ raw: String) -> String {
        hidesBillingAmounts ? "$••••" : raw
    }

    func maskedTokens(_ raw: String) -> String {
        hidesBillingAmounts ? "••• tok" : raw
    }

    func maskedTaskTitle(_ raw: String, language: AppLanguage = .system) -> String {
        hidesTaskTitles ? HaloI18n.text("隐私模式 · 已隐藏任务标题", en: "Privacy Mode · Title Hidden", language: language) : raw
    }

    func maskedAccount(_ raw: String, language: AppLanguage = .system) -> String {
        hidesAccountIdentifiers ? HaloI18n.text("隐私模式 · 已脱敏", en: "Privacy Mode · Masked", language: language) : raw
    }
}

// MARK: - 4. 内置多语言（跟随系统 / 简体中文 / English）

enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case en = "en"

    var id: String { rawValue }

    func title(current: AppLanguage = .system) -> String {
        switch self {
        case .system:
            return HaloI18n.text("跟随系统", en: "Follow System", language: current)
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        }
    }
}

enum HaloI18n {
    static func resolved(_ language: AppLanguage, preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        switch language {
        case .zhHans: return .zhHans
        case .en: return .en
        case .system:
            let first = (preferredLanguages.first ?? "zh").lowercased()
            return first.hasPrefix("zh") ? .zhHans : .en
        }
    }

    static func text(_ zh: String, en: String, language: AppLanguage = .system, preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        resolved(language, preferredLanguages: preferredLanguages) == .en ? en : zh
    }
}

// MARK: - 5. 启动与首次引导策略

enum HaloLaunchPolicy {
    static let currentOnboardingVersion = 1

    static func shouldOpenControlCenterAtLaunch(
        openOnManualLaunch: Bool,
        silentLoginLaunch: Bool,
        isLoginItemLaunch: Bool,
        isSilentCLIArg: Bool
    ) -> Bool {
        if isSilentCLIArg { return false }
        if isLoginItemLaunch && silentLoginLaunch { return false }
        return openOnManualLaunch
    }

    static func shouldPresentOnboarding(
        completedVersion: Int,
        hasExistingUserPreferences: Bool,
        isSelfTest: Bool
    ) -> Bool {
        if isSelfTest { return false }
        if completedVersion >= currentOnboardingVersion { return false }
        if hasExistingUserPreferences { return false }
        return true
    }
}

// MARK: - 6. 版本化配置 JSON 备份与容错迁移（严格排除敏感凭据）

struct HaloConfigBackup: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int
    var exportedAt: String
    var appVersion: String

    // 外观与主题
    var controlCenterTheme: String
    var floatingSurfaceHex: String
    var appLanguage: String

    // 浮窗行为、可见性与多屏
    var floatingVisible: Bool
    var floatingAlwaysOnTop: Bool
    var floatingRailStyle: String
    var floatingAutoDock: Bool
    var floatingDockAutoRetract: Bool
    var floatingLivingMotion: Bool
    var floatingNetworkMonitor: Bool
    var floatingAppsPerPage: Int
    var floatingRailScale: Double
    var floatingVisibilityMode: String
    var floatingDisplayMode: String
    var preferredDisplayID: UInt32?

    // 启动、通知、专注场景与热键
    var openControlCenterOnLaunch: Bool
    var silentLoginLaunch: Bool
    var alerts: Bool
    var focusProfile: String
    var rail: RailPreferences
    var hotKeys: HaloHotKeyConfig

    // 排序与模型组固定（零凭据）
    var appOrder: [String]
    var pinnedQuotaGroups: [String: String]

    /// 严禁进入配置导出包的敏感键名黑名单
    static let forbiddenSecretKeyFragments = [
        "token", "secret", "cookie", "password", "credential", "auth", "apikey", "api_key", "sessionkey"
    ]

    init(
        schemaVersion: Int = HaloConfigBackup.currentSchemaVersion,
        exportedAt: String = ISO8601DateFormatter().string(from: Date()),
        appVersion: String = "1.3.1",
        controlCenterTheme: String = "dark",
        floatingSurfaceHex: String = "#000000",
        appLanguage: String = AppLanguage.system.rawValue,
        floatingVisible: Bool = true,
        floatingAlwaysOnTop: Bool = true,
        floatingRailStyle: String = FloatingRailStyle.berth.rawValue,
        floatingAutoDock: Bool = false,
        floatingDockAutoRetract: Bool = false,
        floatingLivingMotion: Bool = true,
        floatingNetworkMonitor: Bool = true,
        floatingAppsPerPage: Int = FloatingPlacement.defaultAppsPerPage,
        floatingRailScale: Double = FloatingPlacement.defaultRailScale,
        floatingVisibilityMode: String = FloatingVisibilityMode.alwaysShow.rawValue,
        floatingDisplayMode: String = FloatingDisplayMode.primaryScreen.rawValue,
        preferredDisplayID: UInt32? = nil,
        openControlCenterOnLaunch: Bool = true,
        silentLoginLaunch: Bool = true,
        alerts: Bool = false,
        focusProfile: String = FocusProfile.standard.rawValue,
        rail: RailPreferences = RailPreferences(),
        hotKeys: HaloHotKeyConfig = .default,
        appOrder: [String] = PulseAppID.allCases.map(\.rawValue),
        pinnedQuotaGroups: [String: String] = [:]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.controlCenterTheme = controlCenterTheme
        self.floatingSurfaceHex = FloatingRGBColor.normalizedHex(floatingSurfaceHex)
        self.appLanguage = appLanguage
        self.floatingVisible = floatingVisible
        self.floatingAlwaysOnTop = floatingAlwaysOnTop
        self.floatingRailStyle = FloatingRailStyle(rawValue: floatingRailStyle)?.rawValue ?? FloatingRailStyle.berth.rawValue
        self.floatingAutoDock = floatingAutoDock
        self.floatingDockAutoRetract = floatingDockAutoRetract
        self.floatingLivingMotion = floatingLivingMotion
        self.floatingNetworkMonitor = floatingNetworkMonitor
        self.floatingAppsPerPage = FloatingPlacement.clampAppsPerPage(floatingAppsPerPage)
        self.floatingRailScale = FloatingPlacement.clampRailScale(floatingRailScale)
        self.floatingVisibilityMode = floatingVisibilityMode
        self.floatingDisplayMode = floatingDisplayMode
        self.preferredDisplayID = preferredDisplayID
        self.openControlCenterOnLaunch = openControlCenterOnLaunch
        self.silentLoginLaunch = silentLoginLaunch
        self.alerts = alerts
        self.focusProfile = focusProfile
        self.rail = rail
        self.hotKeys = hotKeys
        self.appOrder = appOrder
        self.pinnedQuotaGroups = pinnedQuotaGroups
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = (try? c.decode(Int.self, forKey: .schemaVersion)) ?? 1
        exportedAt = (try? c.decode(String.self, forKey: .exportedAt)) ?? ""
        appVersion = (try? c.decode(String.self, forKey: .appVersion)) ?? "1.3.1"
        controlCenterTheme = (try? c.decode(String.self, forKey: .controlCenterTheme)) ?? "dark"
        floatingSurfaceHex = FloatingRGBColor.normalizedHex(try? c.decode(String.self, forKey: .floatingSurfaceHex))
        appLanguage = (try? c.decode(String.self, forKey: .appLanguage)) ?? AppLanguage.system.rawValue
        floatingVisible = (try? c.decode(Bool.self, forKey: .floatingVisible)) ?? true
        floatingAlwaysOnTop = (try? c.decode(Bool.self, forKey: .floatingAlwaysOnTop)) ?? true
        let rawStyle = (try? c.decode(String.self, forKey: .floatingRailStyle)) ?? FloatingRailStyle.berth.rawValue
        floatingRailStyle = FloatingRailStyle(rawValue: rawStyle)?.rawValue ?? FloatingRailStyle.berth.rawValue
        floatingAutoDock = (try? c.decode(Bool.self, forKey: .floatingAutoDock)) ?? false
        floatingDockAutoRetract = (try? c.decode(Bool.self, forKey: .floatingDockAutoRetract)) ?? false
        floatingLivingMotion = (try? c.decode(Bool.self, forKey: .floatingLivingMotion)) ?? true
        floatingNetworkMonitor = (try? c.decode(Bool.self, forKey: .floatingNetworkMonitor)) ?? true
        floatingAppsPerPage = FloatingPlacement.clampAppsPerPage((try? c.decode(Int.self, forKey: .floatingAppsPerPage)) ?? FloatingPlacement.defaultAppsPerPage)
        floatingRailScale = FloatingPlacement.clampRailScale((try? c.decode(Double.self, forKey: .floatingRailScale)) ?? FloatingPlacement.defaultRailScale)
        floatingVisibilityMode = (try? c.decode(String.self, forKey: .floatingVisibilityMode)) ?? FloatingVisibilityMode.alwaysShow.rawValue
        floatingDisplayMode = (try? c.decode(String.self, forKey: .floatingDisplayMode)) ?? FloatingDisplayMode.primaryScreen.rawValue
        preferredDisplayID = try? c.decodeIfPresent(UInt32.self, forKey: .preferredDisplayID)
        openControlCenterOnLaunch = (try? c.decode(Bool.self, forKey: .openControlCenterOnLaunch)) ?? true
        silentLoginLaunch = (try? c.decode(Bool.self, forKey: .silentLoginLaunch)) ?? true
        alerts = (try? c.decode(Bool.self, forKey: .alerts)) ?? false
        focusProfile = (try? c.decode(String.self, forKey: .focusProfile)) ?? FocusProfile.standard.rawValue
        rail = (try? c.decode(RailPreferences.self, forKey: .rail)) ?? RailPreferences()
        hotKeys = (try? c.decode(HaloHotKeyConfig.self, forKey: .hotKeys)) ?? .default
        appOrder = (try? c.decode([String].self, forKey: .appOrder)) ?? PulseAppID.allCases.map(\.rawValue)
        pinnedQuotaGroups = (try? c.decode([String: String].self, forKey: .pinnedQuotaGroups)) ?? [:]
    }

    func encodedJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decode(from data: Data) throws -> HaloConfigBackup {
        let obj = try JSONSerialization.jsonObject(with: data)
        guard obj is [String: Any] else {
            throw NSError(domain: "HaloDock.ConfigBackup", code: 1, userInfo: [NSLocalizedDescriptionKey: "配置文件格式无效（需要 JSON 对象）"])
        }
        return try JSONDecoder().decode(HaloConfigBackup.self, from: data)
    }

    static func containsForbiddenSecretKeys(in data: Data) -> Bool {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return false }
        return hasSecretKey(obj)
    }

    private static func hasSecretKey(_ value: Any) -> Bool {
        if let dict = value as? [String: Any] {
            for (k, v) in dict {
                let lower = k.lowercased()
                if forbiddenSecretKeyFragments.contains(where: { lower.contains($0) }) {
                    return true
                }
                if hasSecretKey(v) { return true }
            }
        } else if let arr = value as? [Any] {
            return arr.contains(where: { hasSecretKey($0) })
        }
        return false
    }
}

// MARK: - 7. 原生 GitHub Releases 更新检查与 SHA-256 解析

struct HaloReleaseUpdateInfo: Equatable, Sendable {
    let version: String
    let tagName: String
    let releasePageURL: URL
    let dmgAssetName: String?
    let dmgDownloadURL: URL?
    let checksumsDownloadURL: URL?
    let expectedSHA256: String?
    let releaseNotesSummary: String
}

enum HaloUpdateCheckOutcome: Equatable, Sendable {
    case idle
    case checking
    case upToDate(currentVersion: String)
    case available(HaloReleaseUpdateInfo)
    case downloading(version: String)
    case downloadedAndVerified(fileURL: URL, version: String)
    case failed(String)
}

enum HaloUpdateLogic {
    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/Yueyuyu/halodock/releases/latest")!
    static let releasesPageURL = URL(string: "https://github.com/Yueyuyu/halodock/releases")!

    static func parseVersion(_ raw: String) -> [Int] {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "v", with: "", options: [.anchored, .caseInsensitive])
        let mainPart = cleaned.split(separator: "-", maxSplits: 1).first.map(String.init) ?? cleaned
        return mainPart.split(separator: ".").map { Int($0) ?? 0 }
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let lhs = parseVersion(candidate)
        let rhs = parseVersion(current)
        let count = max(lhs.count, rhs.count)
        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    static func extractExpectedSHA256(from text: String, assetName: String?) -> String? {
        let lines = text.components(separatedBy: .newlines)
        var fallbackHex: String?
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
            guard let first = parts.first, first.count == 64,
                  first.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) || ("A"..."F").contains($0) }) else {
                continue
            }
            let hex = String(first).lowercased()
            if let assetName, parts.count >= 2 {
                let candidateName = String(parts[1]).trimmingCharacters(in: CharacterSet(charactersIn: "*./"))
                if candidateName == assetName || candidateName.hasSuffix("/" + assetName) || candidateName.hasSuffix(assetName) {
                    return hex
                }
            }
            if fallbackHex == nil {
                fallbackHex = hex
            }
        }
        return fallbackHex
    }

    static func parseReleaseJSON(_ data: Data, hostArch: String = "universal") throws -> HaloReleaseUpdateInfo {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String else {
            throw NSError(domain: "HaloDock.Updater", code: 1, userInfo: [NSLocalizedDescriptionKey: "GitHub Release 响应格式无效"])
        }
        let version = tag
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "v", with: "", options: [.anchored, .caseInsensitive])
        let pageURL = (obj["html_url"] as? String).flatMap(URL.init(string:)) ?? releasesPageURL
        let body = (obj["body"] as? String) ?? ""

        let assets = (obj["assets"] as? [[String: Any]]) ?? []
        let dmgAssets: [(name: String, url: URL)] = assets.compactMap { item in
            guard let name = item["name"] as? String,
                  name.lowercased().hasSuffix(".dmg"),
                  let urlStr = item["browser_download_url"] as? String,
                  let url = URL(string: urlStr) else { return nil }
            return (name, url)
        }
        let checksumsURL: URL? = assets.compactMap { item -> URL? in
            guard let name = item["name"] as? String,
                  name.lowercased().contains("sha256"),
                  let urlStr = item["browser_download_url"] as? String else { return nil }
            return URL(string: urlStr)
        }.first

        let chosen = dmgAssets.first(where: { $0.name.lowercased().contains("universal") })
            ?? dmgAssets.first(where: { $0.name.lowercased().contains(hostArch.lowercased()) })
            ?? dmgAssets.first

        let inlineSHA = extractExpectedSHA256(from: body, assetName: chosen?.name)
        let summary = body
            .components(separatedBy: "---")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        return HaloReleaseUpdateInfo(
            version: version,
            tagName: tag,
            releasePageURL: pageURL,
            dmgAssetName: chosen?.name,
            dmgDownloadURL: chosen?.url,
            checksumsDownloadURL: checksumsURL,
            expectedSHA256: inlineSHA,
            releaseNotesSummary: summary
        )
    }
}
