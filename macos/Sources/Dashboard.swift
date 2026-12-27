import AppKit
import Combine
import ServiceManagement
import UniformTypeIdentifiers
import UserNotifications

@MainActor
final class Dashboard: ObservableObject {
    @Published private(set) var status = "正在检测 Codex…"
    @Published private(set) var connected = false
    @Published private(set) var quota: WeeklyQuota?
    @Published private(set) var feed = ThreadFeed()
    @Published private(set) var favorites: Favorites
    @Published private(set) var extraApps: [PulseAppID: AppQuotaSnapshot] = [:]
    @Published private(set) var extraTelemetry: [PulseAppID: ThreadTelemetry] = [:]
    @Published private(set) var pinnedQuotaGroups: [PulseAppID: String] = [:]
    @Published private(set) var appOrder: [PulseAppID] = PulseAppID.allCases
    @Published private(set) var codexRunning = false
    @Published private(set) var paused: Bool
    @Published private(set) var alerts: Bool
    @Published private(set) var floatingVisible: Bool
    @Published private(set) var floatingAlwaysOnTop: Bool
    @Published private(set) var floatingRailStyle: FloatingRailStyle
    @Published private(set) var floatingAutoDock: Bool
    @Published private(set) var floatingDockAutoRetract: Bool
    @Published private(set) var floatingLivingMotion: Bool
    @Published private(set) var floatingNetworkMonitor: Bool
    @Published private(set) var floatingAppsPerPage: Int
    @Published private(set) var floatingRailScale: Double
    @Published private(set) var floatingSurfaceHex: String
    @Published private(set) var openControlCenterOnLaunch: Bool
    @Published private(set) var silentLoginLaunch: Bool
    @Published private(set) var controlCenterTheme: ControlCenterTheme
    @Published private(set) var floatingVisibilityMode: FloatingVisibilityMode
    @Published private(set) var floatingDisplayMode: FloatingDisplayMode
    @Published private(set) var preferredDisplayID: UInt32?
    @Published private(set) var hotKeyConfig: HaloHotKeyConfig
    @Published private(set) var focusProfile: FocusProfile
    @Published private(set) var appLanguage: AppLanguage
    @Published private(set) var onboardingCompletedVersion: Int
    @Published private(set) var updateOutcome: HaloUpdateCheckOutcome = .idle
    @Published private(set) var configTransferNotice: String?
    @Published private(set) var networkHealth: NetworkHealthSnapshot = .initial
    @Published private(set) var networkResetInProgress = false
    @Published private(set) var networkResetNotice: String?
    @Published private(set) var usageBilling: UsageBillingSnapshot = .empty
    @Published private(set) var pricingAutoSyncEnabled: Bool
    @Published private(set) var pricingSyncState: PricingSyncState = .idle
    @Published private(set) var celebratingApps: Set<PulseAppID> = []
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var note: String?
    @Published var controlCenterVisible = false
    @Published var registrationStatus = ""
    @Published private(set) var rail = RailPreferences()
    @Published private(set) var attention = AttentionQueue()
    @Published private(set) var watches: [RecoveryWatch] = []
    @Published private(set) var linkReadings: [LinkReading] = []
    @Published private(set) var lastSuccess: [PulseAppID: Date] = [:]
    @Published private(set) var now = Date()
    private var manualFocus: FocusProfile = .standard
    private let defaults: UserDefaults
    private lazy var center = UNUserNotificationCenter.current()
    private var timer: Timer?
    private var lastUsageRefreshAt = Date.distantPast
    private var lastAutoPricingSyncAttemptAt: Date = .distantPast
    private let autoPricingSyncCooldown: TimeInterval = 24 * 3_600
    private var celebrationWorkItems: [PulseAppID: DispatchWorkItem] = [:]
    private var networkResetNoticeClearWorkItem: DispatchWorkItem?
    private lazy var monitor = ReadOnlyMonitor { [weak self] event in self?.apply(event) }
    private lazy var multiApp = MultiAppQuotaCoordinator(
        defaults: defaults,
        onUpdate: { [weak self] updated in
            guard let self, self.extraApps != updated else { return }
            let windowsChanged = self.extraApps.mapValues(\.windows) != updated.mapValues(\.windows)
            self.extraApps = updated
            for (id, snap) in updated where snap.quotaState == .ready {
                self.lastSuccess[id] = snap.updatedAt
                self.confirmRecovery(snap.current(at: Date()))
            }
            self.recordQuotaHistoryNow()
            if windowsChanged {
                self.refreshUsageBilling(force: false)
            }
        },
        onTelemetryUpdate: { [weak self] updated in
            guard let self, self.extraTelemetry != updated else { return }
            self.extraTelemetry = updated
        }
    )
    private lazy var networkMonitor = NetworkHealthMonitor { [weak self] snapshot in
        guard let self, self.networkHealth != snapshot else { return }
        self.networkHealth = snapshot
        self.recordLink(snapshot)
    }
    private lazy var usageCollector = UsageBillingCollector { [weak self] snapshot in
        DispatchQueue.main.async {
            guard let self else { return }
            if self.usageBilling != snapshot {
                self.usageBilling = snapshot
            }
            self.maybeAutoSyncPricingCatalogIfNeeded(for: snapshot)
        }
    }
    var onBadgeChange: ((Int?) -> Void)?
    var onFloatingSettingsChange: (() -> Void)?
    var onResetFloatingPosition: (() -> Void)?
    var onOpenControlCenter: ((ControlCenterSection?) -> Void)?
    var onOpenUsageForApp: ((PulseAppID?) -> Void)?
    var onHotKeysChange: (() -> Void)?
    var onOpenOnboarding: (() -> Void)?
    private var configTransferNoticeClearWorkItem: DispatchWorkItem?

    /// 侧轨按用户自定义顺序（默认 9 应用顺序）展示当前已打开的受支持应用；若都未打开，保留 Codex 作为离线入口。
    var visibleApps: [PulseAppID] {
        var list: [PulseAppID] = []
        for id in appOrder {
            if id == .codex {
                if codexRunning || connected || quota != nil { list.append(.codex) }
            } else if extraApps[id]?.isOpen == true {
                list.append(id)
            }
        }
        return list.isEmpty ? [.codex] : list
    }

    func canMoveVisibleApp(_ id: PulseAppID, by offset: Int) -> Bool {
        let visible = visibleApps
        guard visible.count > 1, let idx = visible.firstIndex(of: id) else { return false }
        let target = idx + offset
        return target >= 0 && target < visible.count
    }

    @discardableResult
    func moveVisibleApp(_ id: PulseAppID, toVisibleIndex targetIndex: Int) -> Bool {
        let visible = visibleApps
        let updated = PulseAppOrdering.reorder(order: appOrder, visible: visible, moving: id, toVisibleIndex: targetIndex)
        guard updated != appOrder else { return false }
        appOrder = updated
        defaults.set(updated.map(\.rawValue), forKey: "pulseAppOrder")
        return true
    }

    @discardableResult
    func moveVisibleApp(_ id: PulseAppID, by offset: Int) -> Bool {
        let visible = visibleApps
        guard let idx = visible.firstIndex(of: id) else { return false }
        return moveVisibleApp(id, toVisibleIndex: idx + offset)
    }

    @discardableResult
    func moveAppOrder(_ id: PulseAppID, by offset: Int) -> Bool {
        guard let idx = appOrder.firstIndex(of: id) else { return false }
        let target = idx + offset
        guard target >= 0 && target < appOrder.count && target != idx else { return false }
        var updated = appOrder
        let moved = updated.remove(at: idx)
        updated.insert(moved, at: target)
        appOrder = updated
        defaults.set(updated.map(\.rawValue), forKey: "pulseAppOrder")
        return true
    }

    func openControlCenter(section: ControlCenterSection? = nil) {
        onOpenControlCenter?(section)
    }

    func openUsageBilling(for appID: PulseAppID? = nil) {
        if let onOpenUsageForApp {
            onOpenUsageForApp(appID)
        } else {
            onOpenControlCenter?(.usage)
        }
    }

    func allQuotaSnapshots() -> [PulseAppID: AppQuotaSnapshot] {
        var map: [PulseAppID: AppQuotaSnapshot] = [:]
        for id in PulseAppID.allCases {
            map[id] = snapshot(for: id)
        }
        return map
    }

    func refreshUsageBilling(force: Bool = true) {
        lastUsageRefreshAt = Date()
        usageCollector.refreshAsync(quotaSnapshots: allQuotaSnapshots(), force: force)
    }

    func recordQuotaHistoryNow() {
        usageCollector.recordQuotaSnapshots(allQuotaSnapshots())
    }

    func setPricingAutoSyncEnabled(_ enabled: Bool) {
        guard pricingAutoSyncEnabled != enabled else { return }
        pricingAutoSyncEnabled = enabled
        defaults.set(enabled, forKey: "usagePricingAutoSync")
        if enabled {
            maybeAutoSyncPricingCatalogIfNeeded(for: usageBilling)
        }
    }

    func syncPublicPricingCatalog(manual: Bool = true) {
        if !manual {
            lastAutoPricingSyncAttemptAt = Date()
            defaults.set(lastAutoPricingSyncAttemptAt.timeIntervalSince1970, forKey: "usagePricingAutoSyncLastAttempt")
        }
        usageCollector.syncPublicPricingCatalog(quotaSnapshots: allQuotaSnapshots()) { [weak self] state in
            DispatchQueue.main.async {
                guard let self else { return }
                self.pricingSyncState = state
            }
        }
    }

    private func maybeAutoSyncPricingCatalogIfNeeded(for snapshot: UsageBillingSnapshot) {
        guard pricingAutoSyncEnabled,
              !snapshot.uncataloguedModels.isEmpty,
              pricingSyncState != .syncing,
              !ProcessInfo.processInfo.arguments.contains("--self-test") else {
            return
        }
        let now = Date()
        guard now.timeIntervalSince(lastAutoPricingSyncAttemptAt) >= autoPricingSyncCooldown else {
            return
        }
        syncPublicPricingCatalog(manual: false)
    }

    func updatePricingRule(_ rule: ModelPriceRule) {
        var edited = rule
        if !edited.isCustom {
            edited.isUserOverride = true
        }
        var next = usageCollector.currentRules()
        if let idx = next.firstIndex(where: { $0.id.lowercased() == edited.id.lowercased() }) {
            next[idx] = edited
        } else {
            next.append(edited)
        }
        usageCollector.updatePricingRules(next, quotaSnapshots: allQuotaSnapshots())
    }

    func revertPricingRuleOverride(id: String) {
        usageCollector.revertPricingRuleOverride(id: id, quotaSnapshots: allQuotaSnapshots())
    }

    func addCustomPricingRule(
        id rawID: String,
        displayName: String,
        provider: String,
        input: Double,
        cached: Double,
        cacheWrite: Double,
        output: Double
    ) {
        let normalized = ModelPricingEngine.normalizeKey(rawID)
        guard !normalized.isEmpty else { return }
        let rule = ModelPriceRule(
            id: normalized,
            displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? normalized : displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            provider: provider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "自定义" : provider.trimmingCharacters(in: .whitespacesAndNewlines),
            inputPerMillion: max(0, input),
            cachedInputPerMillion: max(0, cached),
            cacheWritePerMillion: max(0, cacheWrite),
            outputPerMillion: max(0, output),
            isCustom: true,
            isUserOverride: false,
            source: .custom
        )
        updatePricingRule(rule)
    }

    func deleteCustomPricingRule(id: String) {
        guard id != "default" else { return }
        let next = usageCollector.currentRules().filter { !($0.id.lowercased() == id.lowercased() && $0.isCustom) }
        usageCollector.updatePricingRules(next, quotaSnapshots: allQuotaSnapshots())
    }

    func resetPricingRules() {
        usageCollector.resetPricingRules(quotaSnapshots: allQuotaSnapshots())
    }

    func allAppUsageSummaries(range: UsageTimeRange = .sevenDays) -> [AppUsageSummary] {
        if let cached = usageBilling.precomputedAppSummaries[range], !cached.isEmpty {
            return appOrder.compactMap { cached[$0] }
        }
        return UsageBillingAggregator.buildAppSummaries(
            snapshot: usageBilling,
            quotaSnapshots: allQuotaSnapshots(),
            appOrder: appOrder,
            timeRange: range
        )
    }

    func appUsageSummary(for id: PulseAppID, range: UsageTimeRange = .sevenDays) -> AppUsageSummary {
        if let cached = usageBilling.precomputedAppSummaries[range]?[id] {
            return cached
        }
        return AppUsageSummary(
            id: id,
            capability: id.usageCapability,
            planLabel: usageBilling.detectedPlans[id],
            hasLocalEvents: false,
            requestCount: 0,
            errorCount: 0,
            uncachedInputTokens: 0,
            cachedInputTokens: 0,
            cacheWriteTokens: 0,
            outputTokens: 0,
            reasoningTokens: 0,
            estimatedCostUSD: 0,
            cacheSavingsUSD: 0,
            averageSpeedTps: nil,
            windowAttributions: [],
            quotaTrend: []
        )
    }

    func usageOverviewMetrics(appFilter: PulseAppID?, range: UsageTimeRange) -> UsageOverviewMetrics {
        let key = UsageBillingSnapshot.overviewCacheKey(appFilter: appFilter, range: range)
        if let cached = usageBilling.precomputedOverview[key] {
            return cached
        }
        return .empty
    }

    func snapshot(for id: PulseAppID, at now: Date = Date()) -> AppQuotaSnapshot {
        if id == .codex {
            let state: AppQuotaState
            if paused { state = .unavailable }
            else if quota != nil { state = .ready }
            else if connected { state = .unavailable }
            else { state = .signedOut }
            let windows: [QuotaWindow] = quota?.windows.map { w in
                return QuotaWindow(id: w.id, label: w.label, remaining: w.remaining, remainingPercent: w.remainingPercent, reset: w.reset, shortTag: w.shortTag)
            } ?? []
            return AppQuotaSnapshot(
                id: .codex,
                isOpen: codexRunning || connected,
                quotaState: windows.isEmpty ? (paused ? .unavailable : (connected ? .unavailable : .signedOut)) : state,
                readMode: paused ? .off : .auto,
                windows: windows,
                sourceLabel: paused ? "已暂停" : (connected ? "Codex 只读" : "离线"),
                notice: windows.isEmpty ? (connected ? "未取得有效的额度窗口；请确认 Codex 已登录。" : status) : nil,
                hasStoredCredential: false,
                updatedAt: lastSuccess[.codex]
            ).current(at: now)
        }
        return extraApps[id]?.current(at: now) ?? AppQuotaSnapshot(
            id: id, isOpen: false, quotaState: id.canReadQuota ? .unavailable : .unsupported, readMode: .off,
            windows: [], sourceLabel: id == .antigravity ? "官方 agy CLI" : (id.canAuthorize ? "官方网页 只读" : "适配待完成"),
            notice: id.canReadQuota ? nil : "此应用的只读额度与实时任务接口尚未接通；不会使用其他产品的额度替代。",
            hasStoredCredential: false, updatedAt: nil
        )
    }

    func telemetry(for id: PulseAppID) -> ThreadTelemetry? {
        guard !paused && !focusProfile.hidesBillingAmounts else { return nil }
        if id == .codex { return feed.highlightedTelemetryThread?.telemetry }
        return extraTelemetry[id]
    }

    func pinnedQuotaGroup(for id: PulseAppID) -> String? {
        pinnedQuotaGroups[id]
    }

    func togglePinnedQuotaGroup(for id: PulseAppID, group: String) {
        let key = "pulsePinnedQuotaGroup.\(id.rawValue)"
        if pinnedQuotaGroups[id] == group {
            pinnedQuotaGroups.removeValue(forKey: id)
            defaults.removeObject(forKey: key)
        } else {
            pinnedQuotaGroups[id] = group
            defaults.set(group, forKey: key)
        }
    }

    func railDisplay(for id: PulseAppID) -> RailQuotaDisplay {
        snapshot(for: id).railDisplay(pinnedGroup: pinnedQuotaGroups[id])
    }

    func brandMood(for id: PulseAppID, now: Date = Date()) -> PulseBrandMood {
        let snap = snapshot(for: id)
        let limiting = bottleneck(id)
        let muted = (id == .codex && (!connected || paused)) || (id != .codex && snap.readMode == .off)
        let rows = (id == .codex) ? (feed.rows ?? []) : []
        let hasAttention = id == .codex && !queue.isEmpty
        let hasRunning = rows.contains(where: { $0.state == .running })
        return PulseBrandMotionKinematics.resolveMood(
            muted: muted,
            quotaState: snap.quotaState,
            outerRemaining: limiting?.statusPercent,
            hasAttentionTask: hasAttention,
            hasRunningTask: hasRunning,
            isCelebrating: celebratingApps.contains(id),
            telemetry: isLive(id, at: now) ? telemetry(for: id) : nil,
            now: now
        )
    }

    private func triggerCelebration(for id: PulseAppID) {
        celebrationWorkItems[id]?.cancel()
        celebratingApps.insert(id)
        let item = DispatchWorkItem { [weak self] in
            self?.celebratingApps.remove(id)
            self?.celebrationWorkItems.removeValue(forKey: id)
        }
        celebrationWorkItems[id] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + PulseBrandMotionKinematics.celebrationDuration, execute: item)
    }

    private func cancelCelebration(for id: PulseAppID) {
        celebrationWorkItems[id]?.cancel()
        celebrationWorkItems.removeValue(forKey: id)
        celebratingApps.remove(id)
    }

    func applyExtraSnapshots(_ updated: [PulseAppID: AppQuotaSnapshot], codexOpen: Bool? = nil, telemetry: [PulseAppID: ThreadTelemetry]? = nil) {
        extraApps = updated
        if let codexOpen { codexRunning = codexOpen }
        if let telemetry { extraTelemetry = telemetry }
    }

    func applyNetworkHealth(_ snapshot: NetworkHealthSnapshot) {
        networkHealth = snapshot
    }

    func applyUsageBilling(_ snapshot: UsageBillingSnapshot) {
        usageBilling = snapshot
    }

    private static func migrateLegacyPulseDefaultsIfNeeded(_ defaults: UserDefaults) {
        guard defaults === UserDefaults.standard,
              !defaults.bool(forKey: "halodockMigratedFromPulseV1"),
              let legacy = UserDefaults(suiteName: "io.github.yueyuyu.pulse-companion") else { return }
        let legacyDict = legacy.persistentDomain(forName: "io.github.yueyuyu.pulse-companion") ?? [:]
        if !legacyDict.isEmpty {
            let keysToCopy = [
                "favoriteThreadIDs", "paused", "taskAlerts",
                "floatingWindowVisible", "floatingAlwaysOnTop", "floatingAutoDock", "floatingLivingMotion",
                "pulseAppOrder", "floatingRailX", "floatingRailY",
                "floatingDockSide", "floatingDockAttached", "floatingDockPinned"
            ]
            for key in keysToCopy where defaults.object(forKey: key) == nil {
                if let value = legacyDict[key] { defaults.set(value, forKey: key) }
            }
            for (key, value) in legacyDict where (key.hasPrefix("pulsePinnedQuotaGroup.") || key.hasPrefix("pulseReadMode.")) && defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }
        defaults.set(true, forKey: "halodockMigratedFromPulseV1")
    }

    init(defaults: UserDefaults = .standard) {
        Self.migrateLegacyPulseDefaultsIfNeeded(defaults)
        self.defaults = defaults
        favorites = Favorites(stored: defaults.stringArray(forKey: "favoriteThreadIDs") ?? [])
        paused = defaults.bool(forKey: "paused")
        alerts = defaults.bool(forKey: "taskAlerts")
        floatingVisible = defaults.object(forKey: "floatingWindowVisible") as? Bool ?? true
        floatingAlwaysOnTop = defaults.object(forKey: "floatingAlwaysOnTop") as? Bool ?? true
        floatingRailStyle = defaults.string(forKey: "floatingRailStyle").flatMap(FloatingRailStyle.init(rawValue:)) ?? .berth
        // 遵循 AGENTS.md：自动贴边默认关闭，手动贴边不受开关影响。
        floatingAutoDock = defaults.bool(forKey: "floatingAutoDock")
        floatingDockAutoRetract = defaults.object(forKey: "floatingDockAutoRetract") as? Bool ?? false
        floatingLivingMotion = defaults.object(forKey: "floatingLivingMotion") as? Bool ?? true
        floatingNetworkMonitor = defaults.object(forKey: "floatingNetworkMonitor") as? Bool ?? true
        let savedPerPage = defaults.object(forKey: "floatingAppsPerPage") as? Int ?? FloatingPlacement.defaultAppsPerPage
        floatingAppsPerPage = FloatingPlacement.clampAppsPerPage(savedPerPage)
        let savedScale = (defaults.object(forKey: "floatingRailScale") as? NSNumber)?.doubleValue ?? FloatingPlacement.defaultRailScale
        floatingRailScale = FloatingPlacement.clampRailScale(savedScale)
        floatingSurfaceHex = FloatingRGBColor.normalizedHex(defaults.string(forKey: "floatingSurfaceHex"))
        openControlCenterOnLaunch = defaults.object(forKey: "openControlCenterOnLaunch") as? Bool ?? true
        silentLoginLaunch = defaults.object(forKey: "silentLoginLaunch") as? Bool ?? true
        controlCenterTheme = defaults.string(forKey: "controlCenterTheme").flatMap(ControlCenterTheme.init(rawValue:)) ?? .dark
        floatingVisibilityMode = defaults.string(forKey: "floatingVisibilityMode").flatMap(FloatingVisibilityMode.init(rawValue:)) ?? .alwaysShow
        floatingDisplayMode = defaults.string(forKey: "floatingDisplayMode").flatMap(FloatingDisplayMode.init(rawValue:)) ?? .primaryScreen
        if let rawDisplay = defaults.object(forKey: "floatingPreferredDisplayID") as? NSNumber {
            preferredDisplayID = rawDisplay.uint32Value
        } else {
            preferredDisplayID = nil
        }
        if let rawHotKeys = defaults.data(forKey: "haloHotKeyConfig"),
           let decoded = try? JSONDecoder().decode(HaloHotKeyConfig.self, from: rawHotKeys) {
            hotKeyConfig = decoded
        } else {
            hotKeyConfig = .default
        }
        focusProfile = defaults.string(forKey: "haloFocusProfile").flatMap(FocusProfile.init(rawValue:)) ?? .standard
        appLanguage = defaults.string(forKey: "haloAppLanguage").flatMap(AppLanguage.init(rawValue:)) ?? .system
        onboardingCompletedVersion = defaults.integer(forKey: "haloOnboardingCompletedVersion")
        pricingAutoSyncEnabled = defaults.object(forKey: "usagePricingAutoSync") as? Bool ?? true
        let savedSyncAttempt = defaults.double(forKey: "usagePricingAutoSyncLastAttempt")
        if savedSyncAttempt > 0 {
            lastAutoPricingSyncAttemptAt = Date(timeIntervalSince1970: savedSyncAttempt)
        }
        var restoredGroups: [PulseAppID: String] = [:]
        for id in PulseAppID.allCases {
            if let saved = defaults.string(forKey: "pulsePinnedQuotaGroup.\(id.rawValue)"), !saved.isEmpty {
                restoredGroups[id] = saved
            }
        }
        manualFocus = focusProfile
        if let data = defaults.data(forKey: "haloRail"), let saved = try? JSONDecoder().decode(RailPreferences.self, from: data) { rail = saved }
        if let data = defaults.data(forKey: "haloRecovery"), let saved = try? JSONDecoder().decode([RecoveryWatch].self, from: data) { watches = saved }
        pinnedQuotaGroups = restoredGroups
        appOrder = PulseAppOrdering.normalize(defaults.stringArray(forKey: "pulseAppOrder"))
    }

    func start() {
        extraApps = multiApp.currentSnapshots()
        checkSettings()
        tick()
        if floatingNetworkMonitor {
            networkMonitor.start()
        }
        refreshUsageBilling(force: true)
        let clock = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            DispatchQueue.main.async { self?.tick() }
        }
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }
    func stop() {
        timer?.invalidate()
        for item in celebrationWorkItems.values { item.cancel() }
        celebrationWorkItems.removeAll()
        networkResetNoticeClearWorkItem?.cancel()
        networkResetNoticeClearWorkItem = nil
        configTransferNoticeClearWorkItem?.cancel()
        configTransferNoticeClearWorkItem = nil
        monitor.stop()
        multiApp.stop()
        networkMonitor.stop()
    }
    func tick(force: Bool = false) {
        now = Date()
        refreshFocus()
        processReminders()
        if let value = quota, value.windows.contains(where: { ($0.reset ?? .distantFuture) <= now }) {
            onBadgeChange?(bottleneck(.codex)?.statusPercent)
        }
        let codexTarget = paused ? CodexTarget.paused : CodexInstallation.detect()
        let nextCodexRunning: Bool
        if case .running = codexTarget { nextCodexRunning = true } else { nextCodexRunning = false }
        if codexRunning != nextCodexRunning { codexRunning = nextCodexRunning }
        monitor.tick(codexTarget, force: force)
        multiApp.tick(paused: paused, force: force)
        if force || Date().timeIntervalSince(lastUsageRefreshAt) >= 60 {
            refreshUsageBilling(force: force)
        }
    }

    func refreshApp(_ id: PulseAppID) {
        guard snapshot(for: id).refreshAction(paused: paused, at: Date())?.enabled == true else { return }
        if id == .codex { tick(force: true) }
        else { multiApp.refresh(id: id) }
    }

    func enableAntigravityCLI() { multiApp.enableAntigravityCLI() }
    func authorizeApp(_ id: PulseAppID) { multiApp.authorize(id: id) }
    func authorizeGrokBot() { multiApp.authorize(id: .grokBot) }
    func cancelAppAuthorization(_ id: PulseAppID) { multiApp.cancelAuthorization(id: id) }
    func disconnectApp(_ id: PulseAppID) { multiApp.disconnect(id: id) }

    func apply(_ event: MonitorEvent) {
        if paused {
            clear("已暂停读取")
            return
        }
        switch event {
        case .unavailable(let message): clear(message)
        case .connected: connected = true; status = "Codex 已连接 · 只读"
        case .quota(let value):
            let changed = quota != value
            quota = value
            if value != nil { lastSuccess[.codex] = Date() }
            onBadgeChange?(bottleneck(.codex)?.statusPercent)
            confirmRecovery(snapshot(for: .codex))
            recordQuotaHistoryNow()
            if changed {
                refreshUsageBilling(force: false)
            }
        case .threads(let value):
            guard let value else { feed.reset(); cancelCelebration(for: .codex); return }
            let changed = feed.update(value)
            let waiting = Set(value.filter { $0.state == .attention }.map { $0.id })
            attention.snoozed = attention.snoozed.filter { waiting.contains($0.key) }
            if value.contains(where: { $0.state == .attention }) {
                cancelCelebration(for: .codex)
            } else if !focusProfile.isMinimalFocus && changed.contains(where: { $0.state == .completed }) {
                triggerCelebration(for: .codex)
            }
            if alerts { for task in changed where !focusProfile.isMinimalFocus || task.state == .attention { notify(task) } }
        }
    }

    private func clear(_ message: String) {
        status = message; connected = false; quota = nil; feed.reset()
        cancelCelebration(for: .codex)
        onBadgeChange?(nil)
    }

    func togglePause() {
        paused.toggle()
        defaults.set(paused, forKey: "paused")
        note = nil
        if paused { clear("已暂停读取") }
        tick(force: true)
    }

    func toggleFloatingVisible() {
        floatingVisible.toggle()
        defaults.set(floatingVisible, forKey: "floatingWindowVisible")
        onFloatingSettingsChange?()
    }

    func toggleFloatingAlwaysOnTop() {
        floatingAlwaysOnTop.toggle()
        defaults.set(floatingAlwaysOnTop, forKey: "floatingAlwaysOnTop")
        onFloatingSettingsChange?()
    }

    func setFloatingRailStyle(_ style: FloatingRailStyle) {
        guard floatingRailStyle != style else { return }
        floatingRailStyle = style
        defaults.set(style.rawValue, forKey: "floatingRailStyle")
        onFloatingSettingsChange?()
    }

    func toggleFloatingAutoDock() {
        floatingAutoDock.toggle()
        defaults.set(floatingAutoDock, forKey: "floatingAutoDock")
        onFloatingSettingsChange?()
    }

    func setFloatingDockAutoRetract(_ enabled: Bool) {
        guard floatingDockAutoRetract != enabled else { return }
        floatingDockAutoRetract = enabled
        defaults.set(enabled, forKey: "floatingDockAutoRetract")
        onFloatingSettingsChange?()
    }

    func toggleFloatingDockAutoRetract() {
        setFloatingDockAutoRetract(!floatingDockAutoRetract)
    }

    func toggleFloatingLivingMotion() {
        floatingLivingMotion.toggle()
        defaults.set(floatingLivingMotion, forKey: "floatingLivingMotion")
    }

    func toggleOpenControlCenterOnLaunch() {
        openControlCenterOnLaunch.toggle()
        defaults.set(openControlCenterOnLaunch, forKey: "openControlCenterOnLaunch")
    }

    func setSilentLoginLaunch(_ enabled: Bool) {
        guard silentLoginLaunch != enabled else { return }
        silentLoginLaunch = enabled
        defaults.set(enabled, forKey: "silentLoginLaunch")
    }

    func toggleSilentLoginLaunch() {
        setSilentLoginLaunch(!silentLoginLaunch)
    }

    func setFloatingVisibilityMode(_ mode: FloatingVisibilityMode) {
        guard floatingVisibilityMode != mode else { return }
        floatingVisibilityMode = mode
        defaults.set(mode.rawValue, forKey: "floatingVisibilityMode")
        onFloatingSettingsChange?()
    }

    func setFloatingDisplayMode(_ mode: FloatingDisplayMode) {
        guard floatingDisplayMode != mode else { return }
        floatingDisplayMode = mode
        defaults.set(mode.rawValue, forKey: "floatingDisplayMode")
        onFloatingSettingsChange?()
    }

    func setPreferredDisplayID(_ displayID: UInt32?) {
        guard preferredDisplayID != displayID else { return }
        preferredDisplayID = displayID
        if let displayID {
            defaults.set(NSNumber(value: displayID), forKey: "floatingPreferredDisplayID")
        } else {
            defaults.removeObject(forKey: "floatingPreferredDisplayID")
        }
        onFloatingSettingsChange?()
    }

    func setHotKeysEnabled(_ enabled: Bool) {
        var next = hotKeyConfig
        next.enabled = enabled
        updateHotKeyConfig(next)
    }

    func updateHotKeyConfig(_ config: HaloHotKeyConfig) {
        guard hotKeyConfig != config else { return }
        hotKeyConfig = config
        if let data = try? JSONEncoder().encode(config) {
            defaults.set(data, forKey: "haloHotKeyConfig")
        }
        onHotKeysChange?()
    }

    func setFocusProfile(_ profile: FocusProfile) {
        manualFocus = profile
        defaults.set(profile.rawValue, forKey: "haloFocusProfile")
        refreshFocus()
    }

    private func refreshFocus() {
        let foreground = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        let profile: FocusProfile = manualFocus == .standard && rail.focusApps.contains(foreground) ? .minimal : manualFocus
        guard focusProfile != profile else { return }
        focusProfile = profile
        if profile.isMinimalFocus {
            for id in Array(celebratingApps) { cancelCelebration(for: id) }
        }
        onFloatingSettingsChange?()
    }

    func setAppLanguage(_ language: AppLanguage) {
        guard appLanguage != language else { return }
        appLanguage = language
        defaults.set(language.rawValue, forKey: "haloAppLanguage")
        onFloatingSettingsChange?()
    }

    var hasExistingUserPreferences: Bool {
        let probeKeys = [
            "floatingSurfaceHex",
            "floatingAppsPerPage",
            "floatingRailScale",
            "floatingRailStyle",
            "floatingDockAutoRetract",
            "pulseAppOrder",
            "controlCenterTheme",
            "floatingAutoDock",
            "floatingNetworkMonitor",
            "halodockMigratedFromPulseV1"
        ]
        return probeKeys.contains(where: { defaults.object(forKey: $0) != nil })
    }

    func shouldPresentOnboardingOnLaunch(isSelfTest: Bool = false) -> Bool {
        HaloLaunchPolicy.shouldPresentOnboarding(
            completedVersion: onboardingCompletedVersion,
            hasExistingUserPreferences: hasExistingUserPreferences,
            isSelfTest: isSelfTest
        )
    }

    func markOnboardingCompleted() {
        onboardingCompletedVersion = HaloLaunchPolicy.currentOnboardingVersion
        defaults.set(onboardingCompletedVersion, forKey: "haloOnboardingCompletedVersion")
    }

    func jumpToPriorityTaskOrOpenTasks() {
        if let rows = feed.rows {
            let available = queue
            if let id = attention.next(available) {
                open(id)
                return
            }
            if rows.contains(where: { $0.state == .attention }) { onOpenControlCenter?(.tasks); return }
            if let completed = rows.first(where: { $0.state == .completed }) {
                open(completed.id)
                return
            }
        }
        onOpenControlCenter?(.tasks)
    }

    func checkForUpdates() {
        if case .checking = updateOutcome { return }
        if case .downloading = updateOutcome { return }
        updateOutcome = .checking
        HaloUpdateService.checkForUpdates { [weak self] outcome in
            DispatchQueue.main.async {
                self?.updateOutcome = outcome
            }
        }
    }

    func downloadAvailableUpdate() {
        guard case .available(let info) = updateOutcome else { return }
        updateOutcome = .downloading(version: info.version)
        HaloUpdateService.downloadAndVerifyDMG(info: info) { [weak self] outcome in
            DispatchQueue.main.async {
                self?.updateOutcome = outcome
                if case .downloadedAndVerified(let fileURL, _) = outcome {
                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                }
            }
        }
    }

    func makeConfigBackup() -> HaloConfigBackup {
        var pinned: [String: String] = [:]
        for (k, v) in pinnedQuotaGroups {
            pinned[k.rawValue] = v
        }
        return HaloConfigBackup(
            appVersion: HaloUpdateService.currentAppVersion,
            controlCenterTheme: controlCenterTheme.rawValue,
            floatingSurfaceHex: floatingSurfaceHex,
            appLanguage: appLanguage.rawValue,
            floatingVisible: floatingVisible,
            floatingAlwaysOnTop: floatingAlwaysOnTop,
            floatingRailStyle: floatingRailStyle.rawValue,
            floatingAutoDock: floatingAutoDock,
            floatingDockAutoRetract: floatingDockAutoRetract,
            floatingLivingMotion: floatingLivingMotion,
            floatingNetworkMonitor: floatingNetworkMonitor,
            floatingAppsPerPage: floatingAppsPerPage,
            floatingRailScale: floatingRailScale,
            floatingVisibilityMode: floatingVisibilityMode.rawValue,
            floatingDisplayMode: floatingDisplayMode.rawValue,
            preferredDisplayID: preferredDisplayID,
            openControlCenterOnLaunch: openControlCenterOnLaunch,
            silentLoginLaunch: silentLoginLaunch,
            alerts: alerts,
            focusProfile: manualFocus.rawValue,
            rail: rail,
            hotKeys: hotKeyConfig,
            appOrder: appOrder.map(\.rawValue),
            pinnedQuotaGroups: pinned
        )
    }

    func applyConfigBackup(_ backup: HaloConfigBackup) {
        changeRail { $0 = backup.rail }
        if let theme = ControlCenterTheme(rawValue: backup.controlCenterTheme) {
            setControlCenterTheme(theme)
        }
        setFloatingSurfaceHex(backup.floatingSurfaceHex)
        if let lang = AppLanguage(rawValue: backup.appLanguage) {
            setAppLanguage(lang)
        }
        if floatingVisible != backup.floatingVisible { toggleFloatingVisible() }
        if floatingAlwaysOnTop != backup.floatingAlwaysOnTop { toggleFloatingAlwaysOnTop() }
        if let style = FloatingRailStyle(rawValue: backup.floatingRailStyle) {
            setFloatingRailStyle(style)
        }
        if floatingAutoDock != backup.floatingAutoDock { toggleFloatingAutoDock() }
        setFloatingDockAutoRetract(backup.floatingDockAutoRetract)
        if floatingLivingMotion != backup.floatingLivingMotion { toggleFloatingLivingMotion() }
        if floatingNetworkMonitor != backup.floatingNetworkMonitor { toggleFloatingNetworkMonitor() }
        setFloatingAppsPerPage(backup.floatingAppsPerPage)
        setFloatingRailScale(backup.floatingRailScale)
        if let vis = FloatingVisibilityMode(rawValue: backup.floatingVisibilityMode) {
            setFloatingVisibilityMode(vis)
        }
        if let disp = FloatingDisplayMode(rawValue: backup.floatingDisplayMode) {
            setFloatingDisplayMode(disp)
        }
        setPreferredDisplayID(backup.preferredDisplayID)
        if openControlCenterOnLaunch != backup.openControlCenterOnLaunch {
            toggleOpenControlCenterOnLaunch()
        }
        setSilentLoginLaunch(backup.silentLoginLaunch)
        if let profile = FocusProfile(rawValue: backup.focusProfile) {
            setFocusProfile(profile)
        }
        updateHotKeyConfig(backup.hotKeys)

        let normalizedOrder = PulseAppOrdering.normalize(backup.appOrder)
        appOrder = normalizedOrder
        defaults.set(normalizedOrder.map(\.rawValue), forKey: "pulseAppOrder")

        var restoredGroups: [PulseAppID: String] = [:]
        for id in PulseAppID.allCases {
            if let group = backup.pinnedQuotaGroups[id.rawValue], !group.isEmpty {
                restoredGroups[id] = group
                defaults.set(group, forKey: "pulsePinnedQuotaGroup.\(id.rawValue)")
            } else {
                defaults.removeObject(forKey: "pulsePinnedQuotaGroup.\(id.rawValue)")
            }
        }
        pinnedQuotaGroups = restoredGroups
        onFloatingSettingsChange?()
    }

    func exportConfigBackupWithPanel() {
        let panel = NSSavePanel()
        panel.title = HaloI18n.text("导出 HaloDock 配置文件（已自动剔除凭据）", en: "Export HaloDock Config (Credentials Excluded)", language: appLanguage)
        panel.nameFieldStringValue = "halodock-config-v\(HaloUpdateService.currentAppVersion).json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try makeConfigBackup().encodedJSON()
            guard !HaloConfigBackup.containsForbiddenSecretKeys(in: data) else {
                setConfigTransferNotice(HaloI18n.text("检测到敏感字段，已中止导出", en: "Aborted export due to secret key guard", language: appLanguage))
                return
            }
            try data.write(to: url, options: .atomic)
            setConfigTransferNotice(HaloI18n.text("已导出配置到 \(url.lastPathComponent)", en: "Exported config to \(url.lastPathComponent)", language: appLanguage))
        } catch {
            setConfigTransferNotice(HaloI18n.text("导出失败：\(error.localizedDescription)", en: "Export failed: \(error.localizedDescription)", language: appLanguage))
        }
    }

    func importConfigBackupWithPanel() {
        let panel = NSOpenPanel()
        panel.title = HaloI18n.text("选择 HaloDock 配置文件进行导入", en: "Choose HaloDock Config JSON to Import", language: appLanguage)
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let incoming = try Data(contentsOf: url)
            let decoded = try HaloConfigBackup.decode(from: incoming)
            // 导入前自动保存一份当前配置到本机 backups 目录，确保随时可回滚
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            let backupDir = appSupport.appendingPathComponent("HaloDock/backups", isDirectory: true)
            try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            if let preData = try? makeConfigBackup().encodedJSON() {
                try? preData.write(to: backupDir.appendingPathComponent("pre-import-\(stamp).json"), options: .atomic)
            }
            applyConfigBackup(decoded)
            setConfigTransferNotice(HaloI18n.text("已导入配置并自动备份旧设置", en: "Imported config (previous settings auto-backed up)", language: appLanguage))
        } catch {
            setConfigTransferNotice(HaloI18n.text("导入失败：\(error.localizedDescription)", en: "Import failed: \(error.localizedDescription)", language: appLanguage))
        }
    }

    private func setConfigTransferNotice(_ message: String) {
        configTransferNotice = message
        configTransferNoticeClearWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.configTransferNotice = nil
            self?.configTransferNoticeClearWorkItem = nil
        }
        configTransferNoticeClearWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: item)
    }

    func setControlCenterTheme(_ theme: ControlCenterTheme) {
        guard controlCenterTheme != theme else { return }
        controlCenterTheme = theme
        defaults.set(theme.rawValue, forKey: "controlCenterTheme")
    }

    func toggleControlCenterTheme() {
        setControlCenterTheme(controlCenterTheme.nextTheme)
    }

    func toggleFloatingNetworkMonitor() {
        floatingNetworkMonitor.toggle()
        defaults.set(floatingNetworkMonitor, forKey: "floatingNetworkMonitor")
        if floatingNetworkMonitor {
            networkHealth = .initial
            networkMonitor.start()
        } else {
            networkMonitor.stop()
        }
        onFloatingSettingsChange?()
    }

    func refreshNetworkHealth() {
        guard floatingNetworkMonitor else { return }
        networkMonitor.probeNow()
    }

    func openNetworkHistoryFolder() {
        let dir = NetworkHistoryStore.defaultDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    func triggerOfflineNetworkReset() {
        guard !networkResetInProgress else { return }
        networkResetInProgress = true
        networkResetNoticeClearWorkItem?.cancel()
        networkResetNoticeClearWorkItem = nil
        networkResetNotice = nil

        NetworkRecoveryRunner.confirmAndRun { [weak self] outcome in
            guard let self else { return }
            self.networkResetInProgress = false
            switch outcome {
            case .succeeded(let message):
                self.setNetworkResetNotice(message, clearAfter: 12.0)
                if self.floatingNetworkMonitor {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                        self?.networkMonitor.probeNow()
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [weak self] in
                        self?.networkMonitor.probeNow()
                    }
                }
            case .cancelled:
                self.setNetworkResetNotice("已取消离线复位", clearAfter: 5.0)
            case .failed(let message):
                self.setNetworkResetNotice(message, clearAfter: 12.0)
            }
        }
    }

    private func setNetworkResetNotice(_ message: String, clearAfter seconds: TimeInterval) {
        networkResetNotice = message
        networkResetNoticeClearWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.networkResetNotice = nil
            self?.networkResetNoticeClearWorkItem = nil
        }
        networkResetNoticeClearWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
    }

    func setFloatingAppsPerPage(_ count: Int) {
        let clamped = FloatingPlacement.clampAppsPerPage(count)
        guard clamped != floatingAppsPerPage else { return }
        floatingAppsPerPage = clamped
        defaults.set(clamped, forKey: "floatingAppsPerPage")
        onFloatingSettingsChange?()
    }

    func adjustFloatingAppsPerPage(by delta: Int) {
        setFloatingAppsPerPage(floatingAppsPerPage + delta)
    }

    func setFloatingRailScale(_ scale: Double) {
        let clamped = FloatingPlacement.clampRailScale(scale)
        guard abs(clamped - floatingRailScale) > 0.001 else { return }
        floatingRailScale = clamped
        defaults.set(clamped, forKey: "floatingRailScale")
        onFloatingSettingsChange?()
    }

    func adjustFloatingRailScale(by delta: Double) {
        setFloatingRailScale(floatingRailScale + delta)
    }

    func resetFloatingRailScale() {
        setFloatingRailScale(FloatingPlacement.defaultRailScale)
    }

    var floatingTheme: FloatingSurfaceTheme {
        FloatingSurfaceTheme(hex: floatingSurfaceHex)
    }

    func setFloatingSurfaceHex(_ raw: String) {
        let normalized = FloatingRGBColor.normalizedHex(raw)
        guard normalized != floatingSurfaceHex else { return }
        floatingSurfaceHex = normalized
        defaults.set(normalized, forKey: "floatingSurfaceHex")
        onFloatingSettingsChange?()
    }

    func resetFloatingSurfaceColor() {
        setFloatingSurfaceHex(FloatingRGBColor.defaultBlack.hexString)
    }

    func requestResetFloatingPosition() {
        if !floatingVisible {
            floatingVisible = true
            defaults.set(true, forKey: "floatingWindowVisible")
            onFloatingSettingsChange?()
        }
        onResetFloatingPosition?()
    }

    func toggleFavorite(_ id: UUID) {
        var updated = favorites
        guard updated.toggle(id) else { note = "最多关注 \(Favorites.limit) 项；可先取消一项。"; return }
        favorites = updated
        // 不存标题或正文；离线时保留按选择顺序排列的 UUID。
        defaults.set(updated.ids.map { $0.uuidString.lowercased() }, forKey: "favoriteThreadIDs")
        note = nil
    }

    func open(_ id: UUID) {
        guard let app = CodexInstallation.detect().bundleURL else { note = "没有找到可打开该对话的 Codex 桌面端。"; return }
        monitor.open(id, in: app) { [weak self] ok in
            self?.note = ok ? nil : "无法打开对话；请核对官方 Codex 桌面端的安装。"
        }
    }

    func checkSettings() {
        loginStatus = SMAppService.mainApp.status
        guard alerts else { return }
        center.getNotificationSettings { [weak self] settings in
            if settings.authorizationStatus == .denied {
                DispatchQueue.main.async { self?.setAlerts(false); self?.note = "系统通知未获允许。" }
            }
        }
    }

    func toggleAlerts() {
        if alerts { setAlerts(false); note = nil; return }
        center.requestAuthorization(options: [.alert]) { [weak self] allowed, _ in
            DispatchQueue.main.async {
                self?.setAlerts(allowed)
                self?.note = allowed ? "将在任务完成或需要处理时提醒。" : "未获通知权限；可在系统设置→通知中更改。"
            }
        }
    }

    private func setAlerts(_ value: Bool) {
        alerts = value
        defaults.set(value, forKey: "taskAlerts")
    }

    private func notify(_ task: CompanionThread) {
        let content = UNMutableNotificationContent()
        content.title = task.state == .attention
            ? HaloI18n.text("Codex 需要你处理", en: "Codex Needs Attention", language: appLanguage)
            : HaloI18n.text("Codex 任务已完成", en: "Codex Task Completed", language: appLanguage)
        content.body = focusProfile.maskedTaskTitle(task.title, language: appLanguage)
        content.userInfo = ["threadID": task.id.uuidString.lowercased()]
        center.add(UNNotificationRequest(identifier: "thread-" + task.id.uuidString, content: content, trigger: nil)) { [weak self] error in
            if error != nil { DispatchQueue.main.async { self?.note = "系统未能投递通知；可检查通知设置。" } }
        }
    }

    func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() }
            else if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            else {
                let location = Bundle.main.bundleURL.standardizedFileURL.path
                let userApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path
                guard location.hasPrefix("/Applications/") || location.hasPrefix(userApps + "/") else {
                    note = "先将 HaloDock 拖到「应用程序」，再启用登录启动。"
                    return
                }
                try service.register()
            }
            loginStatus = service.status
            note = loginStatus == .requiresApproval ? "请在系统设置的登录项中批准。" : nil
        } catch { note = "无法更改登录启动；请检查系统设置中的登录项。" }
    }
}


extension Dashboard {
    func safeStatus(_ text: String) -> String { focusProfile.maskedAccount(text, language: appLanguage) }
    var detectedCount: Int { appOrder.filter { $0 == .codex ? codexRunning : extraApps[$0]?.isOpen == true }.count }
    func bottleneck(_ app: PulseAppID) -> QuotaWindow? {
        snapshot(for: app).bottleneck(pinnedGroup: pinnedQuotaGroups[app])
    }
    var lowest: (app: PulseAppID, window: QuotaWindow)? {
        visibleApps.compactMap { app in bottleneck(app).map { (app, $0) } }.min { $0.1.remainingPercent < $1.1.remainingPercent }
    }
    func isLive(_ app: PulseAppID, at date: Date? = nil) -> Bool {
        let running = app == .codex ? connected && feed.highlightedTelemetryThread?.state == .running : snapshot(for: app).isOpen && snapshot(for: app).readMode != .off
        return telemetry(for: app)?.isLive(running: running, now: date ?? now) == true
    }
    var latestSpeed: (app: PulseAppID, telemetry: ThreadTelemetry)? {
        [PulseAppID.codex, .antigravity].compactMap { id in telemetry(for: id).map { (id, $0) } }
            .sorted { a, b in
                let live = isLive(a.0)
                return live != isLive(b.0) ? live : a.1.updatedAt > b.1.updatedAt
            }.first
    }
    func age(_ date: Date) -> String {
        let seconds = max(0, Int(max(Date(), now).timeIntervalSince(date)))
        if seconds < 60 { return "\(seconds) 秒前" }
        return seconds < 3600 ? "\(seconds / 60) 分钟前" : "\(seconds / 3600) 小时前"
    }
    func speedLabel(_ id: PulseAppID, _ t: ThreadTelemetry) -> String {
        let rate = String(format: "%.1f tok/s", t.tokensPerSecond)
        return isLive(id) ? rate : "上次 \(rate) · \(age(t.updatedAt))"
    }

    var showNetwork: Bool { rail.network && floatingNetworkMonitor && !focusProfile.isMinimalFocus }
    var showQuota: Bool { rail.quota || focusProfile.isMinimalFocus }
    var showSpeed: Bool { rail.speed && !focusProfile.isMinimalFocus && !focusProfile.hidesBillingAmounts }
    var showTasks: Bool { rail.tasks || focusProfile.isMinimalFocus }
    func railSpeed(_ id: PulseAppID) -> ThreadTelemetry? { showSpeed ? telemetry(for: id) : nil }
    func railQuota(_ id: PulseAppID) -> RailQuotaDisplay {
        if showQuota && !focusProfile.isMinimalFocus { return railDisplay(for: id) }
        return RailQuotaDisplay(outer: showQuota ? bottleneck(id) : nil, inner: nil, activeGroup: nil, availableGroups: [], isGroupPinned: false)
    }
    func changeRail(_ edit: (inout RailPreferences) -> Void) {
        edit(&rail)
        defaults.set(try? JSONEncoder().encode(rail), forKey: "haloRail")
        refreshFocus()
        onFloatingSettingsChange?()
    }
    func recordLink(_ sample: NetworkHealthSnapshot) {
        guard let stamp = sample.updatedAt, linkReadings.first?.id != stamp else { return }
        let live = latestSpeed.flatMap { isLive($0.app, at: stamp) ? $0 : nil }
        linkReadings.insert(LinkReading(id: stamp, direct: sample.directPublic.latencyMs, proxy: sample.proxyChannel.latencyMs,
                                        speed: live?.telemetry.tokensPerSecond, app: live?.app), at: 0)
        if linkReadings.count > 120 { linkReadings.removeLast() }
    }
    var queue: [CompanionThread] { attention.ordered(feed.rows ?? [], favorites: favorites.ids, now: now) }
    func snooze(_ task: CompanionThread) { attention.snoozed[task.id] = Date().addingTimeInterval(600) }
    func resumeQueue() { attention.snoozed.removeAll() }

    private func saveWatches() { defaults.set(try? JSONEncoder().encode(watches), forKey: "haloRecovery") }
    func unwatch(_ id: String) {
        watches.removeAll { $0.id == id }
        saveWatches()
    }
    func watch(_ id: PulseAppID, _ win: QuotaWindow) {
        guard (win.reset ?? .distantFuture) > Date(), win.remainingPercent == 0, !watches.contains(where: { $0.id == win.watchID(id) }) else { return }
        watches.append(RecoveryWatch(id: win.watchID(id), app: id.rawValue, label: [win.group, win.label].compactMap { $0 }.joined(separator: " "), created: Date(), due: win.reset))
        saveWatches()
        center.requestAuthorization(options: [.alert]) { [weak self] allowed, _ in
            if !allowed { DispatchQueue.main.async { self?.note = "系统通知未授权，恢复时仅在应用内提示。" } }
        }
    }
    private func processReminders() {
        guard !paused else { return }
        for (id, date) in attention.snoozed where date <= now {
            guard let task = feed[id] else { continue }
            attention.snoozed.removeValue(forKey: id)
            if task.state == .attention {
                note = "待处理队列有任务仍在等你确认"
                if alerts { notify(task) }
            }
        }
        var dueApps: Set<PulseAppID> = []
        for index in watches.indices {
            let item = watches[index]
            if let app = PulseAppID(rawValue: item.app), snapshot(for: app).readMode != .off, (item.due ?? item.created) <= now,
               now.timeIntervalSince(item.attempted ?? .distantPast) >= 120 {
                watches[index].attempted = now
                dueApps.insert(app)
            }
        }
        // Codex 走本轮 tick 的强制刷新，避免递归 tick。
        for id in dueApps where id != .codex { multiApp.refresh(id: id) }
        if dueApps.contains(.codex) { monitor.tick(CodexInstallation.detect(), force: true) }
    }
    private func confirmRecovery(_ snapshot: AppQuotaSnapshot) {
        for item in watches.filter({ $0.app == snapshot.id.rawValue && $0.recovered(in: snapshot) }) {
            unwatch(item.id)
            let content = UNMutableNotificationContent()
            content.title = "\(snapshot.id.displayName) 额度已恢复"
            content.body = focusProfile.hidesAccountIdentifiers ? "已重新读取并确认" : item.label
            note = content.title
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)) { _ in }
        }
    }
}
