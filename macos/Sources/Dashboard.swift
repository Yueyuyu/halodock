import AppKit
import Combine
import ServiceManagement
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
    @Published private(set) var floatingAutoDock: Bool
    @Published private(set) var floatingLivingMotion: Bool
    @Published private(set) var floatingAppsPerPage: Int
    @Published private(set) var celebratingApps: Set<PulseAppID> = []
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published private(set) var note: String?
    private let defaults: UserDefaults
    private lazy var center = UNUserNotificationCenter.current()
    private var timer: Timer?
    private var celebrationWorkItems: [PulseAppID: DispatchWorkItem] = [:]
    private lazy var monitor = ReadOnlyMonitor { [weak self] event in self?.apply(event) }
    private lazy var multiApp = MultiAppQuotaCoordinator(
        defaults: defaults,
        onUpdate: { [weak self] updated in
            self?.extraApps = updated
        },
        onTelemetryUpdate: { [weak self] updated in
            self?.extraTelemetry = updated
        }
    )
    var onBadgeChange: ((Int?) -> Void)?
    var onFloatingSettingsChange: (() -> Void)?
    var onResetFloatingPosition: (() -> Void)?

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

    func snapshot(for id: PulseAppID) -> AppQuotaSnapshot {
        if id == .codex {
            let state: AppQuotaState
            if paused { state = .unavailable }
            else if quota != nil { state = .ready }
            else if connected { state = .unavailable }
            else { state = .signedOut }
            let now = Date()
            let windows: [QuotaWindow] = quota?.windows.compactMap { w in
                if let reset = w.reset, reset <= now { return nil }
                return QuotaWindow(id: w.id, label: w.label, remaining: w.remaining, reset: w.reset, shortTag: w.shortTag)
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
                updatedAt: nil
            )
        }
        return extraApps[id] ?? AppQuotaSnapshot(
            id: id, isOpen: false, quotaState: id.canReadQuota ? .unavailable : .unsupported, readMode: .off,
            windows: [], sourceLabel: id == .antigravity ? "官方 agy CLI" : (id.canAuthorize ? "官方网页 只读" : "适配待完成"),
            notice: id.canReadQuota ? nil : "此应用的只读额度与实时任务接口尚未接通；不会使用其他产品的额度替代。",
            hasStoredCredential: false, updatedAt: nil
        )
    }

    func telemetry(for id: PulseAppID) -> ThreadTelemetry? {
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
        let display = railDisplay(for: id)
        let muted = (id == .codex && (!connected || paused)) || (id != .codex && snap.readMode == .off)
        let rows = (id == .codex) ? (feed.rows ?? []) : []
        let hasAttention = rows.contains(where: { $0.state == .attention })
        let hasRunning = rows.contains(where: { $0.state == .running })
        return PulseBrandMotionKinematics.resolveMood(
            muted: muted,
            quotaState: snap.quotaState,
            outerRemaining: display.outer?.remaining,
            hasAttentionTask: hasAttention,
            hasRunningTask: hasRunning,
            isCelebrating: celebratingApps.contains(id),
            telemetry: telemetry(for: id),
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
        // 遵循 AGENTS.md：自动贴边默认关闭，手动贴边不受开关影响。
        floatingAutoDock = defaults.bool(forKey: "floatingAutoDock")
        floatingLivingMotion = defaults.object(forKey: "floatingLivingMotion") as? Bool ?? true
        let savedPerPage = defaults.object(forKey: "floatingAppsPerPage") as? Int ?? FloatingPlacement.defaultAppsPerPage
        floatingAppsPerPage = FloatingPlacement.clampAppsPerPage(savedPerPage)
        var restoredGroups: [PulseAppID: String] = [:]
        for id in PulseAppID.allCases {
            if let saved = defaults.string(forKey: "pulsePinnedQuotaGroup.\(id.rawValue)"), !saved.isEmpty {
                restoredGroups[id] = saved
            }
        }
        pinnedQuotaGroups = restoredGroups
        appOrder = PulseAppOrdering.normalize(defaults.stringArray(forKey: "pulseAppOrder"))
    }

    func start() {
        extraApps = multiApp.currentSnapshots()
        checkSettings()
        tick()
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
        monitor.stop()
        multiApp.stop()
    }
    func tick(force: Bool = false) {
        if let reset = quota?.reset, reset <= Date() { quota = nil; onBadgeChange?(nil) }
        let codexTarget = paused ? CodexTarget.paused : CodexInstallation.detect()
        if case .running = codexTarget { codexRunning = true } else { codexRunning = false }
        monitor.tick(codexTarget, force: force)
        multiApp.tick(paused: paused, force: force)
    }

    func refreshApp(_ id: PulseAppID) {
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
        case .quota(let value): quota = value; onBadgeChange?(value?.remaining)
        case .threads(let value):
            guard let value else { feed.reset(); cancelCelebration(for: .codex); return }
            let changed = feed.update(value)
            if value.contains(where: { $0.state == .attention }) {
                cancelCelebration(for: .codex)
            } else if changed.contains(where: { $0.state == .completed }) {
                triggerCelebration(for: .codex)
            }
            if alerts { for task in changed { notify(task) } }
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

    func toggleFloatingAutoDock() {
        floatingAutoDock.toggle()
        defaults.set(floatingAutoDock, forKey: "floatingAutoDock")
        onFloatingSettingsChange?()
    }

    func toggleFloatingLivingMotion() {
        floatingLivingMotion.toggle()
        defaults.set(floatingLivingMotion, forKey: "floatingLivingMotion")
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
        content.title = task.state == .attention ? "Codex 需要你处理" : "Codex 任务已完成"
        content.body = task.title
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
