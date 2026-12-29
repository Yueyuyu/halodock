import Foundation
#if canImport(SQLite3)
import SQLite3
#endif
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

private struct CheckFailure: Error, CustomStringConvertible { let description: String }
private func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw CheckFailure(description: message) }
}

@main
enum CoreTests {
    static let id = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    static let now = Date(timeIntervalSince1970: 1700000000)
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        do {
            guard CommandLine.arguments.count == 2 else { throw CheckFailure(description: "missing fixture executable") }
            try insights(); try quotaTests(); try threadTests(); try favoritesTests(); try lifecycleTests(); try telemetryTests()
            try floatingPlacementTests(); try floatingThemeTests(); try multiAppQuotaTests(); try networkHealthTests(); try usageBillingTests(); try platformFeaturesTests()
            try transportTest(executable: URL(fileURLWithPath: CommandLine.arguments[1]))
            print("PASS weekly fields, missing/stale limits, task states, transitions, five favorites, scoped rollout, token telemetry, floating placement, floating theme, multi-app quotas, 5-layer network health, multi-AI usage billing, platform features, real stdio transport")
        } catch { print("FAIL: " + String(describing: error)); exit(1) }
    }

    static func insights() throws {
        let short: JSONObject = ["usedPercent": 15, "windowDurationMins": 300]
        let result = WeeklyQuota.parse(["rateLimits": ["primary": short]], now: now, allowShortOnly: true)
        try check(result?.windows.count == 1 && result?.windows.first?.durationMins == 300, "valid standalone 5h without invented week")
        let reset = now.addingTimeInterval(3600)
        let hours = QuotaWindow(id: "hours", label: "5h", remaining: 85, reset: reset, group: "A")
        let week = QuotaWindow(id: "week", label: "周", remaining: 0, reset: reset, group: "A")
        let fractional = QuotaWindow(id: "other", label: "周", remaining: 0, remainingPercent: 0.2, reset: reset, group: "B")
        func snapshot(_ windows: [QuotaWindow], at time: Date, state: AppQuotaState = .ready) -> AppQuotaSnapshot {
            AppQuotaSnapshot(id: .codex, isOpen: true, quotaState: state, readMode: .auto, windows: windows, sourceLabel: "fixture", notice: nil, hasStoredCredential: false, updatedAt: time)
        }
        let sample = snapshot([fractional, hours, week], at: now)
        try check(sample.bottleneck(pinnedGroup: nil) == week && sample.primaryRemaining == 0, "weekly zero overrides healthy short window")
        try check(sample.bottleneck(pinnedGroup: "B") == fractional && fractional.percentText == "<1%" && fractional.statusPercent == 1, "pin isolated fractional pool")
        try check(sample.prioritizedWindows(pinnedGroup: nil) == [week, fractional, hours] &&
                  sample.prioritizedWindows(pinnedGroup: "B").first == fractional, "show limiting window first without changing ring order")
        try check(week.quotaTitle == "周额度" && week.resetDescription(now: reset).contains("待确认"), "expired label")
        try check(hours.resetDescription(now: reset.addingTimeInterval(-86400)).hasPrefix("明天"), "next-day reset")
        let recovered = QuotaWindow(id: "week", label: "周", remaining: 95, reset: reset, group: "A")
        let watch = RecoveryWatch(id: week.watchID(.codex), app: "codex", label: "周", created: now.addingTimeInterval(-120), due: now)
        try check(!watch.recovered(in: sample) && !watch.recovered(in: snapshot([recovered], at: now.addingTimeInterval(-20))), "no stale or zero recovery")
        try check(!watch.recovered(in: snapshot([recovered], at: now, state: .error)), "no alert on failed read")
        try check(watch.recovered(in: snapshot([recovered], at: now)), "same pool after confirmed reset")
        let future = QuotaWindow(id: "short", label: "5h", remaining: 85, reset: reset.addingTimeInterval(60))
        let untimed = QuotaWindow(id: "untimed", label: "月", remaining: 100, reset: nil)
        var cached = AppQuotaSnapshot(id: .claude, isOpen: true, quotaState: .ready, readMode: .web,
                                      windows: [week, future, untimed], sourceLabel: "fixture", notice: nil,
                                      hasStoredCredential: true, updatedAt: now)
        let current = cached.current(at: reset)
        try check(cached.current(at: now) == cached && current.windows == [future, untimed] &&
                  current.primaryRemaining == 85 && current.railDisplay(pinnedGroup: nil).outer == future &&
                  current.resetting == ["A 周"], "expired week excluded at boundary, keep active and untimed quotas")
        let waiting = sample.current(at: reset)
        try check(waiting.windows.isEmpty && waiting.quotaState == .unavailable && waiting.primaryRemaining == nil &&
                  waiting.resetNotice != nil && waiting.refreshAction(paused: false, at: reset)?.title == "刷新" &&
                  waiting.current(at: reset) == waiting, "all expired is unknown, not full")
        try check(!watch.recovered(in: snapshot([recovered], at: now).current(at: reset)), "expired recovery ignored")
        try check(cached.refreshAction(paused: false, at: now)?.title == "刷新" &&
                  cached.refreshAction(paused: true, at: now)?.enabled == false, "ready and paused")
        cached = AppQuotaSnapshot(id: .claude, isOpen: true, quotaState: .rateLimited, readMode: .web,
                                  windows: [], sourceLabel: "fixture", notice: nil, hasStoredCredential: true, updatedAt: nil)
        try check(cached.refreshAction(paused: false, at: now)?.title == "稍后再试" &&
                  cached.refreshAction(paused: false, at: now)?.enabled == false, "unknown cooldown")
        cached.retryAt = now.addingTimeInterval(3600)
        try check(cached.refreshAction(paused: false, at: now)?.title == "60:00 后重试", "bounded cooldown label")
        cached.retryAt = now.addingTimeInterval(4.5)
        try check(cached.refreshAction(paused: false, at: now)?.title == "5秒后重试" &&
                  cached.refreshAction(paused: false, at: now.addingTimeInterval(4))?.enabled == false &&
                  cached.refreshAction(paused: false, at: now.addingTimeInterval(5))?.enabled == true, "retry respects deadline")
        let points = [91, 88, 85].enumerated().map { i, balance in
            QuotaHistoryPoint(timestampMs: Int64(now.timeIntervalSince1970 - Double(2-i) * 360) * 1000,
                              appID: "codex", windowID: "hours", windowLabel: "5h", remaining: balance,
                              resetsAtMs: Int64(reset.timeIntervalSince1970) * 1000)
        }
        try check(QuotaForecast.estimate(points, app: .codex, window: hours, now: now) != nil, "same-cycle forecast")
        try check(QuotaForecast.estimate(points, app: .antigravity, window: hours, now: now) == nil, "no cross-app forecast")
        let phase = MotionPhase()
        let t = 810000123.0
        let start = phase.advance(app: .codex, mood: .working, speed: 27, now: t, active: true).degrees
        let end = phase.advance(app: .codex, mood: .working, speed: 28, now: t + 1/30, active: true).degrees
        try check((2.45...2.48).contains(end - start), "rate change preserves phase")
        let settled = PulseBrandMotionKinematics.sample(appID: .codex, mood: .attention, speedTps: nil, time: 2.28, motionEnabled: true)
        try check(settled.offsetY == 0 && settled.showOuterAttentionDot, "attention bounces once")
        let newer = CompanionThread(id: UUID(), title: "A", state: .attention, activity: now, telemetry: nil)
        let older = CompanionThread(id: UUID(), title: "B", state: .attention, activity: now.addingTimeInterval(-3), telemetry: nil)
        var queue = AttentionQueue()
        let rows = [newer, older]
        let ordered = queue.ordered(rows, favorites: [newer.id], now: now)
        try check(ordered.first?.id == newer.id && queue.ordered(rows, favorites: [], now: now).first?.id == older.id, "favorite then oldest")
        try check(queue.next(ordered) == newer.id && queue.next(ordered) == older.id, "cycle attention")
        queue.snoozed[older.id] = now.addingTimeInterval(10)
        try check(queue.ordered(rows, favorites: [], now: now).count == 1 && queue.ordered(rows, favorites: [], now: now.addingTimeInterval(11)).count == 2, "snooze and resume")
        print("PASS queue, recovery, independent quotas, forecast, continuous motion")
    }

    static func quotaTests() throws {
        let weekly: JSONObject = ["usedPercent": 32.5, "windowDurationMins": 10080, "resetsAt": 1700000060]
        let short: JSONObject = ["usedPercent": 0, "windowDurationMins": 300]
        let extra: JSONObject = ["usedPercent": 90, "windowDurationMins": 10080]
        let result: JSONObject = ["rateLimitsByLimitId": ["extras": ["primary": extra], "codex": ["primary": short, "secondary": weekly]]]
        let quota = WeeklyQuota.parse(result, now: now)
        try check(quota?.remaining == 68 && quota?.reset == now.addingTimeInterval(60), "weekly pool / reset")
        try check(quota?.windows.count == 2 && quota?.windows[0].shortTag == "5h" && quota?.windows[0].remaining == 100 && quota?.windows[1].shortTag == "周" && quota?.windows[1].remaining == 68, "Codex Plus keeps both 5h and weekly windows")
        let proOnly = WeeklyQuota.parse(["rateLimits": ["limitId": "codex", "secondary": weekly]], now: now)
        try check(proOnly?.windows.count == 1 && proOnly?.windows[0].shortTag == "周", "Codex Pro weekly-only stays single window")
        for invalid: JSONObject in [short, ["windowDurationMins": 10080], ["usedPercent": true, "windowDurationMins": 10080],
                                    ["usedPercent": 101, "windowDurationMins": 10080], ["usedPercent": 5, "windowDurationMins": 10080, "resetsAt": 2]] {
            try check(WeeklyQuota.parse(["rateLimits": ["primary": invalid]], now: now) == nil, "invalid windows must not be 100%")
        }
    }

    static func threadTests() throws {
        func task(_ type: String, flags: [String] = [], observed: LifecycleEvent? = nil) -> CompanionThread? {
            let row: JSONObject = ["id": id.uuidString, "name": "  状态  测试 ", "updatedAt": now.timeIntervalSince1970,
                                   "status": ["type": type, "activeFlags": flags] as JSONObject, "path": "fixture"]
            return CompanionThread.parseList(["data": [row]], now: now, lifecycle: { _, _ in observed })?.first
        }
        guard let running = task("active"), let attention = task("active", flags: ["waitingOnApproval"]),
              let completed = task("notLoaded", observed: LifecycleEvent(state: .completed, date: now)),
              let unknown = task("notLoaded"), let idle = task("idle") else { throw CheckFailure(description: "valid thread") }
        try check(running.state == .running && running.title == "状态 测试", "runtime active")
        try check(attention.state == .attention && task("systemError")?.state == .attention, "both attention sources")
        try check(completed.state == .completed && unknown.state == .unknown && idle.state == .idle, "idle/notLoaded are not completed")
        try check(task("notLoaded", observed: LifecycleEvent(state: .running, date: now.addingTimeInterval(-86400)))?.state == .unknown,
                  "stale start is unknown")
        let noThread: JSONObject = ["id": "../not-an-id", "name": "不应显示"]
        let ephemeral: JSONObject = ["id": id.uuidString, "ephemeral": true]
        try check(CompanionThread.parseList(["data": [noThread, ephemeral]])?.isEmpty == true, "invalid or ephemeral is filtered")
        try check(CompanionThread.parseList(["unexpected": []]) == nil, "missing response is not an empty task list")
        try check(ThreadIdentity.parse("codex://threads/" + id.uuidString) == nil, "only UUID input")
        try check(ThreadIdentity.deepLink(id).absoluteString == "codex://threads/" + id.uuidString.lowercased(), "safe deep link")
        var changes = ThreadFeed()
        try check(changes.update([running]).isEmpty, "baseline is silent")
        try check(changes.rows?.first?.id == id && changes[id]?.state == .running, "list and watched lookup share a snapshot")
        try check(changes.update([attention]).count == 1 && changes.update([attention]).isEmpty, "notify attention once")
        _ = changes.update([running])
        try check(changes.update([completed]).count == 1, "confirmed completion")
        _ = changes.update([running])
        try check(changes.update([]).isEmpty && changes.update([completed]).isEmpty, "absence is not completion")
        changes.reset()
        try check(changes.rows == nil && changes[id] == nil, "disconnect clears list and lookup together")
        try check(changes.update([attention]).isEmpty, "reconnect baseline is silent")
    }

    static func favoritesTests() throws {
        let ids = (0..<7).map { _ in UUID() }
        var favorites = Favorites(stored: ["invalid", ids[0].uuidString] + ids.map { $0.uuidString })
        try check(favorites.ids == Array(ids.prefix(5)), "ordered deduplicated capped restore")
        try check(!favorites.toggle(ids[5]), "sixth rejected")
        try check(favorites.toggle(ids[2]) && favorites.toggle(ids[5]), "remove then add")
        let restored = Favorites(stored: favorites.ids.map { $0.uuidString.lowercased() })
        try check(restored.ids == [ids[0],ids[1],ids[3],ids[4],ids[5]], "round-trip order")
    }

    static func lifecycleTests() throws {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("pulse-mac-tests-" + UUID().uuidString, isDirectory: true)
        let root = scratch.appendingPathComponent("sessions")
        let day = root.appendingPathComponent("2025/01/02")
        try fm.createDirectory(at: day, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let reader = CodexLifecycle(sessions: root)
        let filename = "rollout-2025-01-02T00-00-00-" + id.uuidString.lowercased() + ".jsonl"
        let file = day.appendingPathComponent(filename)
        func record(_ type: String, _ kind: String, extra: JSONObject = [:]) throws -> Data {
            var payload = extra; payload["type"] = kind
            var line = try JSONSerialization.data(withJSONObject: ["type": type, "timestamp": "2025-01-02T00:00:00.000Z", "payload": payload] as JSONObject)
            line.append(10)
            return line
        }
        var log = try record("event_msg", "task_started")
        log.append(try record("response_item", "task_complete"))
        try log.write(to: file)
        try check(reader.event(id: id, path: file.path)?.state == .running, "ignore lookalike message content")
        log.append(try record("event_msg", "task_complete"))
        try log.write(to: file)
        try check(reader.event(id: id, path: file.path)?.state == .completed, "confirmed completion marker")
        log.append(try record("event_msg", "task_complete", extra: ["error": ["code": "fixture"]]))
        try log.write(to: file)
        try check(reader.event(id: id, path: file.path)?.state == .attention, "structured failure")
        log.append(try record("event_msg", "turn_aborted"))
        try log.write(to: file)
        try check(reader.event(id: id, path: file.path)?.state == .stopped, "cancel is not completion")
        let external = scratch.appendingPathComponent(filename)
        try fm.moveItem(at: file, to: external)
        try fm.createSymbolicLink(at: file, withDestinationURL: external)
        try check(reader.event(id: id, path: file.path) == nil, "reject an escaping symlink")
        try check(reader.event(id: UUID(), path: external.path) == nil, "reject outside root")
    }

    static func telemetryTests() throws {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent("pulse-mac-telemetry-" + UUID().uuidString, isDirectory: true)
        let root = scratch.appendingPathComponent("sessions")
        let day = root.appendingPathComponent("2026/11/29")
        try fm.createDirectory(at: day, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }
        let reader = CodexLifecycle(sessions: root)
        let file = day.appendingPathComponent("rollout-2026-11-29T03-10-00-" + id.uuidString.lowercased() + ".jsonl")

        func line(_ obj: JSONObject) throws -> Data {
            var data = try JSONSerialization.data(withJSONObject: obj)
            data.append(10)
            return data
        }

        var log = Data()
        // 任务启动到 turn_context 之间存在 4s 初始化耗时，应以 turn_context 为第一步起点。
        log.append(try line(["type": "event_msg", "timestamp": "2026-11-29T03:10:00.000Z", "payload": ["type": "task_started"]]))
        log.append(try line(["type": "turn_context", "timestamp": "2026-11-29T03:10:04.000Z", "payload": [:]]))
        // 伪造的 response_item 包含 token_usage_record 关键字，必须忽略。
        log.append(try line(["type": "response_item", "timestamp": "2026-11-29T03:10:09.000Z",
                             "payload": ["type": "message", "note": "token_usage_record"]]))
        // 第一步：10.0s 输出 600 tok => 60.0 tok/s
        log.append(try line(["type": "token_usage_record", "timestamp": "2026-11-29T03:10:14.000Z",
                             "payload": ["usage": ["input_tokens": 20000, "cached_input_tokens": 15000,
                                                   "output_tokens": 600, "reasoning_output_tokens": 100]]]))
        // 模拟本地工具执行耗时 6.0s，随后落盘 event_msg:token_count（必须排除工具耗时）
        log.append(try line(["type": "event_msg", "timestamp": "2026-11-29T03:10:20.000Z",
                             "payload": ["type": "token_count",
                                         "info": ["model_context_window": 200000,
                                                  "last_token_usage": ["input_tokens": 20000, "cached_input_tokens": 15000,
                                                                       "output_tokens": 600, "reasoning_output_tokens": 100]]]]))
        // 第二步：5.0s 输出 500 tok => 100.0 tok/s（若未排除工具耗时则会错误算成 500/11 = 45.5）
        log.append(try line(["type": "token_usage_record", "timestamp": "2026-11-29T03:10:25.000Z",
                             "payload": ["usage": ["input_tokens": 100000, "cached_input_tokens": 90000,
                                                   "output_tokens": 500, "reasoning_output_tokens": 80]]]))
        log.append(try line(["type": "event_msg", "timestamp": "2026-11-29T03:10:25.010Z",
                             "payload": ["type": "token_count",
                                         "info": ["model_context_window": 200000,
                                                  "last_token_usage": ["input_tokens": 100000, "cached_input_tokens": 90000,
                                                                       "output_tokens": 500, "reasoning_output_tokens": 80]]]]))
        log.append(try line(["type": "event_msg", "timestamp": "2026-11-29T03:10:25.020Z", "payload": ["type": "task_complete"]]))
        try log.write(to: file)

        let obs = reader.observe(id: id, path: file.path)
        try check(obs.event?.state == .completed, "lifecycle event preserved alongside telemetry")
        guard let tel = obs.telemetry else { throw CheckFailure(description: "expected telemetry") }
        try check(abs(tel.tokensPerSecond - 100.0) < 0.01, "second step speed excludes tool execution time")
        try check(abs((tel.averageTokensPerSecond ?? 0) - (1100.0 / 15.0)) < 0.05, "weighted average tok/s")
        try check(abs((tel.peakTokensPerSecond ?? 0) - 100.0) < 0.01, "peak tok/s")
        try check(tel.recentSpeeds.count == 2, "two step samples recorded")
        try check(tel.lastOutputTokens == 500 && abs(tel.lastStepDuration - 5.0) < 0.01, "last step output and duration")
        try check(abs((tel.contextUsageRatio ?? 0) - 0.5) < 0.001, "context usage ratio 100k/200k")
        try check(abs((tel.cacheHitRatio ?? 0) - 0.9) < 0.001, "cache hit ratio 90k/100k")

        // 仅含 event_msg:token_count 的兼容回退
        let fallbackID = UUID(uuidString: "10000000-0000-4000-8000-000000000002")!
        let fallbackFile = day.appendingPathComponent("rollout-2026-11-29T03-20-00-" + fallbackID.uuidString.lowercased() + ".jsonl")
        var fallbackLog = Data()
        fallbackLog.append(try line(["type": "event_msg", "timestamp": "2026-11-29T03:20:00.000Z", "payload": ["type": "task_started"]]))
        fallbackLog.append(try line(["type": "event_msg", "timestamp": "2026-11-29T03:20:04.000Z",
                                     "payload": ["type": "token_count",
                                                 "info": ["model_context_window": 100000,
                                                          "last_token_usage": ["input_tokens": 10000, "cached_input_tokens": 5000,
                                                                               "output_tokens": 320]]]]))
        try fallbackLog.write(to: fallbackFile)
        let fallbackObs = reader.observe(id: fallbackID, path: fallbackFile.path)
        try check(abs((fallbackObs.telemetry?.tokensPerSecond ?? 0) - 80.0) < 0.01, "token_count fallback speed")

        // active 线程也会挂接 telemetry，且 highlightedTelemetryThread 优先选运行中线程
        let activeRow: JSONObject = ["id": id.uuidString, "name": "运行中任务", "updatedAt": now.timeIntervalSince1970,
                                     "status": ["type": "active", "activeFlags": []] as JSONObject, "path": file.path]
        let doneRow: JSONObject = ["id": fallbackID.uuidString, "name": "已完成任务", "updatedAt": now.timeIntervalSince1970,
                                   "status": ["type": "notLoaded"] as JSONObject, "path": fallbackFile.path]
        let parsed = CompanionThread.parseList(["data": [doneRow, activeRow]], now: now, observe: reader.observe)
        try check(parsed?.first(where: { $0.id == id })?.telemetry?.tokensPerSecond == tel.tokensPerSecond,
                  "active thread receives rollout telemetry")
        var feed = ThreadFeed()
        _ = feed.update(parsed ?? [])
        try check(feed.highlightedTelemetryThread?.id == id, "running thread prioritized for speed card")
    }

    static func floatingPlacementTests() throws {
        let primary = FloatingRect(x: 0, y: 0, width: 1512, height: 944)
        let secondary = FloatingRect(x: 1512, y: 0, width: 1920, height: 1080)
        let railSize = FloatingPlacement.railSize(mode: .compact, attached: false)
        try check(railSize == FloatingSize(width: 64, height: 102), "floating single-ring rail is 64x102")
        try check(FloatingPlacement.railSize(mode: .expanded, attached: true) == FloatingSize(width: 64, height: 150), "attached berth is 64x150")
        try check(FloatingPlacement.railSize(mode: .docked, attached: true) == FloatingSize(width: 20, height: 96), "docked sliver hit width 20x96")
        try check(FloatingPlacement.canvasWidth == 342, "fixed canvas width 270+8+64=342")

        // 四档额度分层与 ui-design-lab web/model.js 一致
        try check(PulseQuotaTone.from(remaining: nil) == .unknown, "unknown quota")
        try check(PulseQuotaTone.from(remaining: 0) == .spent, "0% is spent")
        try check(PulseQuotaTone.from(remaining: 25) == .critical, "25% is critical")
        try check(PulseQuotaTone.from(remaining: 50) == .caution, "50% is caution")
        try check(PulseQuotaTone.from(remaining: 51) == .healthy, "51% is healthy")

        // 6px 拖动阈值
        try check(!FloatingPlacement.isDrag(deltaX: 3, deltaY: 4), "5pt stays click under 6pt threshold")
        try check(!FloatingPlacement.isDrag(deltaX: 6, deltaY: 0), "exact 6pt stays click")
        try check(FloatingPlacement.isDrag(deltaX: 5, deltaY: 5), "7.07pt enters drag")

        // 屏幕保护仅保证侧轨至少 16x24 可抓取区域，允许部分越界
        let clamped = FloatingPlacement.clampRailOrigin(FloatingPoint(x: -500, y: 1200), railSize: railSize, visibleFrame: primary)
        try check(clamped == FloatingPoint(x: -(64 - 16), y: 944 - 24), "16x24 grabbable rail screen guard")

        // 28px 自动贴边阈值
        try check(FloatingPlacement.dockingSide(railOrigin: FloatingPoint(x: 20, y: 300), visibleFrame: primary) == .left, "left edge dock <= 28")
        try check(FloatingPlacement.dockingSide(railOrigin: FloatingPoint(x: 1512 - 64 - 20, y: 300), visibleFrame: primary) == .right, "right edge dock <= 28")
        try check(FloatingPlacement.dockingSide(railOrigin: FloatingPoint(x: 600, y: 300), visibleFrame: primary) == nil, "middle does not dock")

        // 浮窗样式（贴边弧翼 / 悬浮胶囊）与贴边自动收回策略
        try check(FloatingPlacement.collapsedMode(attached: true, autoRetract: false) == .compact, "attached berth stays open when auto-retract is off")
        try check(FloatingPlacement.collapsedMode(attached: true, autoRetract: true) == .docked, "attached berth retracts to sliver when auto-retract is on")
        try check(FloatingPlacement.collapsedMode(attached: false, autoRetract: true) == .compact, "floating capsule never retracts to sliver")
        try check(FloatingPlacement.initialAttached(style: .berth, savedAttached: false) == true, "berth style always starts attached")
        try check(FloatingPlacement.initialAttached(style: .capsule, savedAttached: false) == false, "capsule style starts detached when unsaved")
        try check(FloatingPlacement.initialMode(pinned: false, attached: true, autoRetract: false) == .compact, "berth without auto-retract starts expanded rail on edge")
        try check(FloatingPlacement.initialMode(pinned: false, attached: true, autoRetract: true) == .docked, "berth with auto-retract starts as sliver")
        try check(FloatingPlacement.initialMode(pinned: true, attached: true, autoRetract: true) == .expanded, "pinned dock always starts expanded")
        try check(FloatingPlacement.dragEndAttachSide(style: .berth, autoDock: false, railOrigin: FloatingPoint(x: 900, y: 300), visibleFrame: primary) == .right, "berth style always snaps to nearest right edge")
        try check(FloatingPlacement.dragEndAttachSide(style: .berth, autoDock: false, railOrigin: FloatingPoint(x: 300, y: 300), visibleFrame: primary) == .left, "berth style always snaps to nearest left edge")
        try check(FloatingPlacement.dragEndAttachSide(style: .capsule, autoDock: false, railOrigin: FloatingPoint(x: 1512 - 64 - 10, y: 300), visibleFrame: primary) == nil, "capsule with autoDock off does not snap")
        try check(FloatingPlacement.dragEndAttachSide(style: .capsule, autoDock: true, railOrigin: FloatingPoint(x: 1512 - 64 - 10, y: 300), visibleFrame: primary) == .right, "capsule with autoDock on snaps at edge")
        let capLayout = FloatingPlacement.multiAppLayout(hasSpeeds: [false, true], attached: false, hasTopPin: true, hasPanelButton: true)
        let berthLayout = FloatingPlacement.multiAppLayout(hasSpeeds: [false, true], attached: true, hasTopPin: true, hasPanelButton: true)
        let alignedY = FloatingPlacement.alignedOriginY(fromOriginY: 400, fromHeight: capLayout.railHeight, fromAttached: false, toHeight: berthLayout.railHeight, toAttached: true)
        let capSlot0Top = 400 + capLayout.railHeight - FloatingPlacement.floatingEndPad
        let berthSlot0Top = alignedY + berthLayout.railHeight - FloatingPlacement.attachedEndPad
        try check(abs(capSlot0Top - berthSlot0Top) < 0.001, "toggling berth/capsule preserves slot0 screen Y")
        try check(FloatingPlacement.detachedCapsuleX(side: .right, visibleFrame: primary) == primary.maxX - FloatingPlacement.railWidth - FloatingPlacement.defaultRightMargin, "detached capsule right inset")
        try check(FloatingPlacement.detachedCapsuleX(side: .left, visibleFrame: primary) == primary.minX + FloatingPlacement.defaultRightMargin, "detached capsule left inset")

        // 贴边弧翼拖动迟滞：贴边状态下横向手抖 <= 72pt 不脱离，超过 72pt 脱离，回靠边缘 <= 28pt 重新吸附
        try check(FloatingPlacement.berthDragEdge(candidate: FloatingPoint(x: primary.maxX - 64 - 45, y: 300), currentAttached: true, currentSide: .right, visibleFrame: primary) == .right, "berth stays attached on right with 45pt hand drift")
        try check(FloatingPlacement.berthDragEdge(candidate: FloatingPoint(x: primary.maxX - 64 - 80, y: 300), currentAttached: true, currentSide: .right, visibleFrame: primary) == nil, "berth detaches into capsule past 72pt pull")
        try check(FloatingPlacement.berthDragEdge(candidate: FloatingPoint(x: primary.maxX - 64 - 45, y: 300), currentAttached: false, currentSide: .right, visibleFrame: primary) == nil, "detached drag stays capsule until within 28pt")
        try check(FloatingPlacement.berthDragEdge(candidate: FloatingPoint(x: 20, y: 300), currentAttached: false, currentSide: .right, visibleFrame: primary) == .left, "detached drag re-attaches on opposite left edge within 28pt")

        // 稳定透明合成画布：右侧展开或收起，侧轨顶右坐标不变
        let rail = FloatingPoint(x: 1432, y: 360)
        let canvasOrigin = FloatingPlacement.canvasOrigin(forRailOrigin: rail, railSize: railSize, side: .right)
        let railInCanvas = FloatingPlacement.railFrameInCanvas(railSize: railSize, side: .right)
        try check(canvasOrigin.x + railInCanvas.x == rail.x && canvasOrigin.y + railInCanvas.y == rail.y,
                  "rail screen origin invariant inside fixed synthesis canvas")

        // 副屏断开回退主屏默认位置
        let onSecond = FloatingPlacement.resolveRailOrigin(saved: FloatingPoint(x: 1800, y: 300), railSize: railSize, screens: [primary, secondary])
        try check(onSecond?.origin == FloatingPoint(x: 1800, y: 300), "preserves saved rail on connected secondary monitor")
        let disconnected = FloatingPlacement.resolveRailOrigin(saved: FloatingPoint(x: 1800, y: 300), railSize: railSize, screens: [primary])
        try check(disconnected?.origin == FloatingPlacement.defaultRailOrigin(visibleFrame: primary), "falls back cleanly when monitor unplugged")

        let startup = FloatingSize(width: 64, height: 219)
        let restored = FloatingPlacement.resolveRailOrigin(saved: rail, railSize: startup, screens: [primary], savedHeight: 397)
        try check(restored?.origin == FloatingPoint(x: rail.x, y: rail.y + 178), "warm slots restore without moving the rail top")
        let legacy = FloatingPlacement.resolveRailOrigin(saved: rail, railSize: startup, screens: [primary], savedHeight: .nan)
        try check(legacy?.origin == rail, "missing or invalid saved height leaves the old position intact")
        let sliver = FloatingPoint(x: primary.maxX - 20, y: 300)
        let pinned = FloatingPlacement.resolveRailOrigin(saved: sliver, railSize: startup, screens: [primary], savedHeight: 96)
        try check(pinned?.origin.y == 300 + (96 - 219) / 2.0, "pinning a right sliver preserves the centre")

        // 方案 A 多应用侧轨高度与环心定位（底端项含速率时增加 4pt 底部圆弧留白）
        let singleSpeed = FloatingPlacement.multiAppLayout(hasSpeeds: [true], attached: false)
        try check(singleSpeed.railHeight == 120 && singleSpeed.slots[0].ringCenterY == 40, "single app Option A height=120 (with 4pt bottom speed cushion), ringCenter=40")
        let threeApps = FloatingPlacement.multiAppLayout(hasSpeeds: [true, false, false], attached: false)
        try check(threeApps.railHeight == 268 && threeApps.slots.count == 3, "three apps floating with Option A speed=268")
        try check(FloatingPlacement.slotIndex(atYFromTop: 35, layout: threeApps) == 0, "hit slot 0 (Codex)")
        try check(FloatingPlacement.slotIndex(atYFromTop: 130, layout: threeApps) == 1, "hit slot 1 (Antigravity)")
        try check(FloatingPlacement.slotIndex(atYFromTop: 220, layout: threeApps) == 2, "hit slot 2 (Grok Bot)")

        // 应用展示顺序规范化与拖拽重排（保持未打开应用的相对位置）
        let normOrder = PulseAppOrdering.normalize(["antigravity", "invalid", "codex", "antigravity"])
        try check(normOrder.count == PulseAppID.allCases.count && normOrder[0] == .antigravity && normOrder[1] == .codex, "app order normalized with dedup and missing defaults")
        let reordered = PulseAppOrdering.reorder(order: PulseAppID.allCases, visible: [.codex, .grokBot, .antigravity], moving: .antigravity, toVisibleIndex: 0)
        let visibleAfter = reordered.filter { [.codex, .grokBot, .antigravity].contains($0) }
        try check(visibleAfter == [.antigravity, .codex, .grokBot], "moving Antigravity to slot 0 updates visible order cleanly")
        try check(reordered.firstIndex(of: .cursor) == 1, "hidden apps preserve their relative slots")

        // 防回弹中心阈值校验（58pt 与 84pt 不等高槽位互换后在原位置不来回抖动）
        let unevenBefore = FloatingPlacement.multiAppLayout(
            slots: [RailSlotSpec(hasSpeed: true, hasDualQuota: false), RailSlotSpec(hasSpeed: false, hasDualQuota: false), RailSlotSpec(hasSpeed: true, hasDualQuota: true)],
            attached: false
        )
        // slot1 (58pt: 112..170), slot2 (84pt: 188..272, center=230)
        try check(FloatingPlacement.reorderTargetIndex(currentIndex: 1, yFromTop: 195, layout: unevenBefore) == 1, "does not prematurely swap before crossing next slot center")
        try check(FloatingPlacement.reorderTargetIndex(currentIndex: 1, yFromTop: 235, layout: unevenBefore) == 2, "swaps downward cleanly once crossing next slot center")
        let unevenAfter = FloatingPlacement.multiAppLayout(
            slots: [RailSlotSpec(hasSpeed: true, hasDualQuota: false), RailSlotSpec(hasSpeed: true, hasDualQuota: true), RailSlotSpec(hasSpeed: false, hasDualQuota: false)],
            attached: false
        )
        // After swap: slot1 is 84pt (112..196, center=154), slot2 is 58pt (214..272); cursor at y=235 stays stably at slot 2
        try check(FloatingPlacement.reorderTargetIndex(currentIndex: 2, yFromTop: 235, layout: unevenAfter) == 2, "no ping-pong after uneven slot swap")

        // 可配置每页应用数量（1..9）、多槽位动态画布高度与气泡下移锚点
        try check(FloatingPlacement.clampAppsPerPage(0) == 1 && FloatingPlacement.clampAppsPerPage(4) == 4 && FloatingPlacement.clampAppsPerPage(12) == 9, "appsPerPage clamped cleanly to 1...9")
        try check(FloatingPlacement.pageCount(totalApps: 4, perPage: 3) == 2, "4 apps with perPage=3 uses 2 pages")
        try check(FloatingPlacement.pageCount(totalApps: 4, perPage: 4) == 1, "4 apps with perPage=4 fits on 1 page without pager")
        try check(FloatingPlacement.pageSliceRange(totalApps: 4, page: 1, perPage: 3) == 3..<4, "page 2 slice with 4 apps & perPage=3 is 3..<4")
        let sixSlots = Array(repeating: RailSlotSpec(hasSpeed: true, hasDualQuota: true), count: 6)
        let sixLayout = FloatingPlacement.multiAppLayout(slots: sixSlots, attached: false, hasPager: false)
        try check(sixLayout.slots.count == 6 && sixLayout.railHeight > FloatingPlacement.canvasHeight, "6-slot layout preserves all 6 slots and exceeds 520pt base canvas")
        let topSlotOffset = FloatingPlacement.panelTopOffset(forRingCenterY: sixLayout.slots[0].ringCenterY, attached: false)
        let lowerSlotOffset = FloatingPlacement.panelTopOffset(forRingCenterY: sixLayout.slots[4].ringCenterY, attached: false)
        try check(topSlotOffset == 0 && lowerSlotOffset > 0, "slots 0..2 stay top-aligned while lower slots shift bubble down cleanly")
        let dynCanvasH = FloatingPlacement.requiredCanvasHeight(railHeight: sixLayout.railHeight, panelTopOffset: lowerSlotOffset, panelHeight: 360)
        try check(dynCanvasH >= lowerSlotOffset + 360, "dynamic canvas height accommodates shifted lower bubble without clipping")

        // 跨页拖拽边缘触发与目标索引校验（含第 1 页拖入第 2 页末尾、以及第 2 页单项拖回第 1 页）
        let page1Layout = FloatingPlacement.multiAppLayout(
            slots: [RailSlotSpec(hasSpeed: true, hasDualQuota: false), RailSlotSpec(hasSpeed: false, hasDualQuota: false), RailSlotSpec(hasSpeed: true, hasDualQuota: true)],
            attached: false,
            hasPager: true
        )
        try check(FloatingPlacement.reorderEdgeFlipDirection(yFromTop: 290, layout: page1Layout, currentPage: 0, pageCount: 2) == 1, "dragging past bottom slot into pager on page 1 flips forward")
        try check(FloatingPlacement.reorderEdgeFlipDirection(yFromTop: 10, layout: page1Layout, currentPage: 0, pageCount: 2) == 0, "dragging above top on page 1 does not flip backward")
        let page2SingleLayout = FloatingPlacement.multiAppLayout(hasSpeeds: [false], attached: false, hasPager: true)
        try check(FloatingPlacement.reorderEdgeFlipDirection(yFromTop: 12, layout: page2SingleLayout, currentPage: 1, pageCount: 2) == -1, "single-item page 2 dragging above top flips back to page 1")
        try check(FloatingPlacement.reorderEdgeFlipDirection(yFromTop: 110, layout: page2SingleLayout, currentPage: 1, pageCount: 2) == 0, "last page dragging past bottom does not flip further")
        try check(FloatingPlacement.crossPageTargetIndex(direction: 1, currentPage: 0, perPage: 3, totalApps: 4) == 3, "page 1 -> page 2 lands at index 3 (very last slot for 4 apps)")
        try check(FloatingPlacement.crossPageTargetIndex(direction: -1, currentPage: 1, perPage: 3, totalApps: 4) == 2, "page 2 -> page 1 lands at index 2 (last slot of page 1)")
        let fourVisible: [PulseAppID] = [.codex, .cursor, .antigravity, .grokBot]
        let movedCursorEnd = PulseAppOrdering.reorder(order: PulseAppID.allCases, visible: fourVisible, moving: .cursor, toVisibleIndex: 3)
        try check(movedCursorEnd.filter { fourVisible.contains($0) } == [.codex, .antigravity, .grokBot, .cursor], "Cursor moves across pages to the very last position")
    }

    static func multiAppQuotaTests() throws {
        // Antigravity CLI 严格版本门禁 (>= 1.1.11)
        try check(PulseAntigravityParser.supportsUsage(versionOutput: "1.1.11"), "1.1.11 supported")
        try check(PulseAntigravityParser.supportsUsage(versionOutput: "1.5.15\n"), "1.5.15 supported")
        try check(!PulseAntigravityParser.supportsUsage(versionOutput: "1.1.10"), "1.1.10 rejected")
        try check(!PulseAntigravityParser.supportsUsage(versionOutput: "dev-build"), "unknown version rejected")

        let futureISO = "2026-12-10T00:00:00Z"
        let pastISO = "2020-01-01T00:00:00Z"
        let epochZeroISO = "1970-01-01T00:00:00Z"
        let agyJSON: JSONObject = [
            "status": "SUCCESS",
            "command": [
                "name": "usage",
                "data": [
                    "groups": [
                        [
                            "name": "Gemini Pro Models",
                            "buckets": [
                                ["id": "wk", "window": "weekly", "remaining_fraction": 0.82, "reset_time": futureISO],
                                ["id": "5h", "window": "5h", "remaining_fraction": 0.95, "reset_time": futureISO],
                                ["id": "expired", "window": "daily", "remaining_fraction": 0.1, "reset_time": pastISO],
                                ["id": "bad-epoch", "window": "daily", "remaining_fraction": 0.5, "reset_time": epochZeroISO]
                            ]
                        ],
                        [
                            "name": "Claude and GPT models",
                            "buckets": [
                                ["id": "3p-wk", "window": "weekly", "remaining_fraction": 1, "reset_time": epochZeroISO],
                                ["id": "3p-5h", "window": "5h", "remaining_fraction": 1, "reset_time": epochZeroISO]
                            ]
                        ]
                    ]
                ]
            ]
        ]
        let agyData = try JSONSerialization.data(withJSONObject: agyJSON)
        let agyWindows = PulseAntigravityParser.parseCLIOutput(agyData, now: now) ?? []
        try check(agyWindows.count == 4, "expired and partial epoch-0 filtered, full untouched epoch-0 buckets preserved")
        try check(agyWindows[0].label == "Gemini Pro 5 小时剩余" && agyWindows[0].remaining == 95, "shorter window sorted first + Models stripped")
        try check(agyWindows[1].label == "Gemini Pro 周剩余" && agyWindows[1].remaining == 82, "weekly window second")
        try check(agyWindows[2].label == "Claude and GPT 5 小时剩余" && agyWindows[2].remaining == 100 && agyWindows[2].reset == nil, "full untouched 5h bucket uses nil reset")
        try check(agyWindows[3].label == "Claude and GPT 周剩余" && agyWindows[3].remaining == 100 && agyWindows[3].reset == nil, "full untouched weekly bucket uses nil reset")

        // Grok Bot 额度解析与边界拒绝
        let grokValid = try JSONSerialization.data(withJSONObject: [
            "hasNonZeroIncludedLimit": true,
            "includedLimitZero": false,
            "usesPooledEnterpriseAllowance": false,
            "usagePercent": 9.4,
            "nextResetTimestampUtc": futureISO
        ] as JSONObject)
        let grokWindows = PulseGrokBotParser.parseUsage(grokValid, now: now) ?? []
        try check(grokWindows.count == 1 && grokWindows[0].remaining == 91 && grokWindows[0].label == "Grok Bot 周剩余", "grok bot valid weekly remaining")

        let grokPooled = try JSONSerialization.data(withJSONObject: [
            "hasNonZeroIncludedLimit": true,
            "usesPooledEnterpriseAllowance": true,
            "usagePercent": 10.0
        ] as JSONObject)
        try check((PulseGrokBotParser.parseUsage(grokPooled, now: now) ?? []).isEmpty, "enterprise pooled rejected")

        // 凭据与端点白名单校验
        let header = PulseTokenValidation.base64URLEncode(Data("{\"alg\":\"none\"}".utf8))
        let payload = PulseTokenValidation.base64URLEncode(Data("{\"sub\":\"auth0|user_123\",\"exp\":2000000000}".utf8))
        let fakeJWT = "\(header).\(payload).sig"
        try check(PulseTokenValidation.cursorSessionCookie(accessToken: fakeJWT)?.hasPrefix("WorkosCursorSessionToken=user_123") == true, "cursor session cookie assembled")
        try check(PulseTokenValidation.jwtExpirationDate(fakeJWT)?.timeIntervalSince1970 == 2000000000, "jwt exp decoded")
        try check(PulseTokenValidation.allowedEndpoint(url: URL(string: "https://cursor.com/api/usage-summary")!, method: "GET"), "allow cursor usage GET")
        try check(PulseTokenValidation.allowedEndpoint(url: URL(string: "https://cursor.com/api/dashboard/get-sand-usage-status")!, method: "POST"), "allow sand usage POST")
        try check(PulseTokenValidation.allowedEndpoint(url: URL(string: "https://api2.cursor.sh/auth/poll?uuid=1&verifier=2")!, method: "GET"), "allow poll GET")
        try check(PulseTokenValidation.allowedEndpoint(url: URL(string: "https://platform.claude.com/v1/oauth/token")!, method: "POST"), "allow claude token POST")
        try check(PulseTokenValidation.allowedEndpoint(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, method: "GET"), "allow claude usage GET")
        try check(!PulseTokenValidation.allowedEndpoint(url: URL(string: "http://cursor.com/api/dashboard/get-sand-usage-status")!, method: "POST"), "reject non-HTTPS")
        try check(!PulseTokenValidation.allowedEndpoint(url: URL(string: "https://evil.example/api")!, method: "GET"), "reject untrusted host")

        // 9 应用清单与分页高度校验
        try check(PulseAppID.allCases.count == 9, "all 9 Pulse applications registered on macOS")
        let pagedLayout = FloatingPlacement.multiAppLayout(hasSpeeds: [true, false, true], attached: false, hasPager: true)
        try check(pagedLayout.railHeight == 314 && pagedLayout.slots.count == 3, "paged 3-slot layout adds 32pt pager")

        // Cursor 额度解析
        let cursorValid = try JSONSerialization.data(withJSONObject: [
            "billingCycleEnd": futureISO,
            "individualUsage": ["plan": ["autoPercentUsed": 12.4, "apiPercentUsed": 69.0]]
        ] as JSONObject)
        let cursorWindows = PulseCursorParser.parseUsage(cursorValid, now: now) ?? []
        try check(cursorWindows.count == 2 && cursorWindows[0].remaining == 88 && cursorWindows[1].remaining == 31, "cursor individual plan windows parsed")
        let cursorZero = try JSONSerialization.data(withJSONObject: ["individualUsage": ["plan": ["used": 0, "limit": 0]]] as JSONObject)
        try check((PulseCursorParser.parseUsage(cursorZero, now: now) ?? []).isEmpty, "cursor zero limit rejected")

        // Claude 额度解析与锁定拦截 + 回环回调校验
        let claudeValid = try JSONSerialization.data(withJSONObject: [
            "limits": [
                ["kind": "session", "percent": 76, "severity": "warning", "resets_at": futureISO],
                ["kind": "weekly_scoped", "percent": 10, "scope": ["model": ["display_name": "Opus"]], "resets_at": futureISO]
            ]
        ] as JSONObject)
        let claudeWindows = PulseClaudeParser.parseUsage(claudeValid, now: now) ?? []
        try check(claudeWindows.count == 2 && claudeWindows[0].remaining == 24 && claudeWindows[1].label == "Opus 周剩余", "claude warning + scoped window preserved")
        let claudeLocked = try JSONSerialization.data(withJSONObject: [
            "limits": [
                ["kind": "session", "percent": 1, "locked_reason": "blocked"],
                ["kind": "weekly_all", "percent": 1]
            ]
        ] as JSONObject)
        try check((PulseClaudeParser.parseUsage(claudeLocked, now: now) ?? []).isEmpty, "claude locked_reason blocks all windows")
        try check(PulseTokenValidation.claudeCallbackCode(target: "/callback?code=abc123&state=nonce1", expectedState: "nonce1") == "abc123", "claude valid callback accepted")
        try check(PulseTokenValidation.claudeCallbackCode(target: "/callback?code=abc&state=nonce1&state=bad", expectedState: "nonce1") == nil, "duplicate state rejected")
        try check(PulseTokenValidation.claudeCallbackDenied(target: "/callback?error=access_denied&state=nonce1", expectedState: "nonce1"), "claude denied callback matched")

        // Antigravity gen_metadata 纯数值 Protobuf 解码与最近一次速率汇总
        func encodeVarint(_ value: UInt64) -> Data {
            var v = value
            var out = Data()
            repeat {
                var b = UInt8(v & 0x7F)
                v >>= 7
                if v != 0 { b |= 0x80 }
                out.append(b)
            } while v != 0
            return out
        }
        func fieldVarint(_ num: UInt64, _ val: UInt64) -> Data {
            var d = encodeVarint((num << 3) | 0)
            d.append(encodeVarint(val))
            return d
        }
        func fieldBytes(_ num: UInt64, _ bytes: Data) -> Data {
            var d = encodeVarint((num << 3) | 2)
            d.append(encodeVarint(UInt64(bytes.count)))
            d.append(bytes)
            return d
        }
        func durationProto(sec: UInt64, nanos: UInt64 = 0) -> Data {
            var d = fieldVarint(1, sec)
            if nanos > 0 { d.append(fieldVarint(2, nanos)) }
            return d
        }
        func genBlob(inTok: UInt64, cacheTok: UInt64, outTok: UInt64, thinkTok: UInt64,
                     ttftSec: UInt64, streamSec: UInt64, ctxUsed: UInt64, ctxMax: UInt64) -> Data {
            var usage = Data()
            usage.append(fieldVarint(2, inTok))
            usage.append(fieldVarint(3, outTok))
            usage.append(fieldVarint(5, cacheTok))
            usage.append(fieldVarint(9, thinkTok))
            var ctx = Data()
            ctx.append(fieldVarint(1, ctxUsed))
            ctx.append(fieldVarint(4, ctxMax))
            let start = fieldBytes(10, ctx)
            var chat = Data()
            chat.append(fieldBytes(4, usage))
            chat.append(fieldBytes(9, start))
            chat.append(fieldBytes(11, durationProto(sec: ttftSec)))
            chat.append(fieldBytes(12, durationProto(sec: streamSec)))
            return fieldBytes(1, chat)
        }

        let b1 = genBlob(inTok: 4000, cacheTok: 196000, outTok: 1000, thinkTok: 400, ttftSec: 5, streamSec: 10, ctxUsed: 200000, ctxMax: 500000) // 100.0 tok/s
        let b2 = genBlob(inTok: 2000, cacheTok: 198000, outTok: 2400, thinkTok: 1200, ttftSec: 4, streamSec: 20, ctxUsed: 250000, ctxMax: 500000) // 120.0 tok/s
        let agyTel = AntigravityTelemetryParser.summarize(blobs: [b1, b2], updatedAt: now)
        try check(agyTel != nil, "Antigravity protobuf telemetry decoded")
        try check(abs((agyTel?.tokensPerSecond ?? 0) - 120.0) < 0.1, "latest Antigravity stream tok/s=120")
        try check(abs((agyTel?.peakTokensPerSecond ?? 0) - 120.0) < 0.1, "peak Antigravity tok/s=120")
        try check(abs((agyTel?.contextUsageRatio ?? 0) - 0.5) < 0.01, "context ratio=50%")
        try check(abs((agyTel?.cacheHitRatio ?? 0) - 0.99) < 0.01, "cache hit ratio=99%")
        try check(agyTel?.recentSpeeds.count == 2, "two recent speeds collected")

        // Buffered tail flush fallback (streaming 200ms vs total 20s for 1000 tokens -> uses whole duration = 50 tok/s)
        let buffered = AntigravityTelemetryParser.resolveSpeed(outputTokens: 1000, ttftMs: 19800, streamingMs: 200, durationMs: 20000)
        try check(buffered != nil && abs(buffered!.tps - 50.0) < 0.1, "buffered tail flush falls back to whole-request duration")

        // usage-history-cache.json fallback parser
        let histJSON: [JSONObject] = [
            ["conversationId": "conv-latest", "timestampMs": 1795943275000.0, "inputTokens": 2500, "cacheReadTokens": 197500, "outputTokens": 1200, "thinkingTokens": 500, "ttftMs": 5000.0, "streamingMs": 10000.0, "durationMs": 15000.0],
            ["conversationId": "conv-old", "timestampMs": 1795940000000.0, "inputTokens": 1000, "cacheReadTokens": 0, "outputTokens": 500, "ttftMs": 1000.0, "streamingMs": 5000.0, "durationMs": 6000.0]
        ]
        let histData = try JSONSerialization.data(withJSONObject: histJSON)
        let histTel = AntigravityTelemetryParser.parseUsageHistoryCache(histData)
        try check(histTel != nil, "usage-history-cache fallback decoded")
        try check(abs((histTel?.tokensPerSecond ?? 0) - 120.0) < 0.1 && abs((histTel?.cacheHitRatio ?? 0) - 0.9875) < 0.01, "usage-history-cache latest conversation parsed")

        // Multi-group auto bottleneck & pinned group selection + dual-ring layout math
        let agyDual = AppQuotaSnapshot(
            id: .antigravity, isOpen: true, quotaState: .ready, readMode: .auto,
            windows: [
                QuotaWindow(id: "g-5h", label: "Gemini 5 小时剩余", remaining: 78, reset: now.addingTimeInterval(3600), group: "Gemini", shortTag: "5h"),
                QuotaWindow(id: "g-wk", label: "Gemini 周剩余", remaining: 89, reset: now.addingTimeInterval(86400), group: "Gemini", shortTag: "周"),
                QuotaWindow(id: "c-5h", label: "Claude and GPT 5 小时剩余", remaining: 42, reset: now.addingTimeInterval(3600), group: "Claude and GPT", shortTag: "5h"),
                QuotaWindow(id: "c-wk", label: "Claude and GPT 周剩余", remaining: 95, reset: now.addingTimeInterval(86400), group: "Claude and GPT", shortTag: "周")
            ],
            sourceLabel: "官方 agy CLI", notice: nil, hasStoredCredential: false, updatedAt: now
        )
        let autoPick = agyDual.railDisplay(pinnedGroup: nil)
        try check(autoPick.isDual && autoPick.activeGroup == "Claude and GPT" && !autoPick.isGroupPinned && autoPick.outer?.remaining == 42 && autoPick.inner?.remaining == 95, "auto selects lowest-remaining model group")
        let pinnedPick = agyDual.railDisplay(pinnedGroup: "Gemini")
        try check(pinnedPick.isDual && pinnedPick.activeGroup == "Gemini" && pinnedPick.isGroupPinned && pinnedPick.outer?.remaining == 78 && pinnedPick.inner?.remaining == 89, "pinned group overrides auto bottleneck")
        let dualLayout = FloatingPlacement.multiAppLayout(
            slots: [RailSlotSpec(hasSpeed: true, hasDualQuota: false), RailSlotSpec(hasSpeed: true, hasDualQuota: true), RailSlotSpec(hasSpeed: false, hasDualQuota: false)],
            attached: false, hasPager: false
        )
        try check(dualLayout.railHeight == 22 + 72 + 18 + 84 + 18 + 58 + 22, "dual-ring + speed layout height exact")

        // Living Brand Marks (Plan 1) mood resolution & kinematics verification
        let freshTel = ThreadTelemetry(
            tokensPerSecond: 165.9, averageTokensPerSecond: 147.4, peakTokensPerSecond: 210.0,
            lastOutputTokens: 1200, lastStepDuration: 7.2, recentSpeeds: [140.0, 165.9],
            contextUsedTokens: 100000, contextWindowTokens: 512000, cachedInputTokens: 80000,
            reasoningOutputTokens: nil, updatedAt: now.addingTimeInterval(-8)
        )
        let staleTel = ThreadTelemetry(
            tokensPerSecond: 120.0, averageTokensPerSecond: 120.0, peakTokensPerSecond: 120.0,
            lastOutputTokens: 800, lastStepDuration: 6.6, recentSpeeds: [120.0],
            contextUsedTokens: nil, contextWindowTokens: nil, cachedInputTokens: nil,
            reasoningOutputTokens: nil, updatedAt: now.addingTimeInterval(-120)
        )
        try check(freshTel.isLive(running: true, now: now) && !freshTel.isLive(running: false, now: now) && !staleTel.isLive(running: true, now: now), "live requires running and fresh")
        try check(PulseBrandMotionKinematics.resolveMood(muted: true, quotaState: .ready, outerRemaining: 80, hasAttentionTask: true, hasRunningTask: true, isCelebrating: true, telemetry: freshTel, now: now) == .offline, "offline overrides all")
        try check(PulseBrandMotionKinematics.resolveMood(muted: false, quotaState: .ready, outerRemaining: 0, hasAttentionTask: true, hasRunningTask: true, isCelebrating: true, telemetry: freshTel, now: now) == .attention, "attention beats celebrating/working/spent")
        try check(PulseBrandMotionKinematics.resolveMood(muted: false, quotaState: .ready, outerRemaining: 80, hasAttentionTask: false, hasRunningTask: false, isCelebrating: true, telemetry: nil, now: now) == .celebrating, "celebrating resolved")
        try check(PulseBrandMotionKinematics.resolveMood(muted: false, quotaState: .loading, outerRemaining: nil, hasAttentionTask: false, hasRunningTask: false, isCelebrating: false, telemetry: nil, now: now) == .thinking, "loading resolves to thinking")
        try check(PulseBrandMotionKinematics.resolveMood(muted: false, quotaState: .ready, outerRemaining: 78, hasAttentionTask: false, hasRunningTask: false, isCelebrating: false, telemetry: freshTel, now: now) == .working, "fresh telemetry enters working")
        try check(PulseBrandMotionKinematics.resolveMood(muted: false, quotaState: .ready, outerRemaining: 78, hasAttentionTask: false, hasRunningTask: false, isCelebrating: false, telemetry: staleTel, now: now) == .idle, "stale telemetry relaxes to idle")
        try check(PulseBrandMotionKinematics.resolveMood(muted: false, quotaState: .ready, outerRemaining: 0, hasAttentionTask: false, hasRunningTask: false, isCelebrating: false, telemetry: nil, now: now) == .spent, "zero remaining enters spent")

        let attnPeak = PulseBrandMotionKinematics.sample(appID: .antigravity, mood: .attention, speedTps: nil, time: 0.42, motionEnabled: true)
        try check(attnPeak.showOuterAttentionDot && attnPeak.offsetY < -0.15 && attnPeak.whiteBloomAlpha > 0.1, "attention Dock bounce peak lifts with white bloom and outer amber dot")
        let attnReduced = PulseBrandMotionKinematics.sample(appID: .codex, mood: .attention, speedTps: nil, time: 0.42, motionEnabled: false)
        try check(attnReduced.showOuterAttentionDot && attnReduced.offsetY == 0 && attnReduced.rotationDegrees == 0, "reduced motion preserves static outer attention dot with zero motion")
        let codexSlow = PulseBrandMotionKinematics.sample(appID: .codex, mood: .working, speedTps: 30, time: 1.0, motionEnabled: true)
        let codexFast = PulseBrandMotionKinematics.sample(appID: .codex, mood: .working, speedTps: 180, time: 1.0, motionEnabled: true)
        try check(codexFast.rotationDegrees > codexSlow.rotationDegrees && codexFast.showWorkingSparks && !codexSlow.showWorkingSparks, "Codex rotation & sparks scale with real tok/s")
        let grokWork = PulseBrandMotionKinematics.sample(appID: .grokBot, mood: .working, speedTps: 90, time: 1.0, motionEnabled: true)
        try check(grokWork.grokCometAngle != nil, "Grok Bot renders orbital comet")
    }

    static func networkHealthTests() throws {
        // 1. 顶部固定网络槽位几何、命中区域与 AI 分页拖拽边界
        let appSpecs = [
            RailSlotSpec(hasSpeed: true, hasDualQuota: false),
            RailSlotSpec(hasSpeed: true, hasDualQuota: true),
            RailSlotSpec(hasSpeed: false, hasDualQuota: false)
        ]
        let noTop = FloatingPlacement.multiAppLayout(slots: appSpecs, attached: false, hasPager: false, hasTopPin: false)
        let withTop = FloatingPlacement.multiAppLayout(slots: appSpecs, attached: false, hasPager: false, hasTopPin: true)
        try check(noTop.topPinSlot == nil && noTop.topDividerY == nil, "no top pin keeps nil header")
        try check(withTop.topPinSlot != nil && withTop.topDividerY != nil, "top pin produces slot and hairline divider")
        let delta = FloatingPlacement.networkSlotHeight + FloatingPlacement.topPinDividerGap
        try check(abs(withTop.railHeight - (noTop.railHeight + delta)) < 0.01, "top pin adds exact height + divider gap")
        try check(withTop.topPinSlot?.top == FloatingPlacement.floatingEndPad, "top pin sits at very top pad")
        try check(withTop.topDividerY == FloatingPlacement.floatingEndPad + FloatingPlacement.networkSlotHeight + FloatingPlacement.topPinDividerGap / 2.0, "divider centered between top pin and AI apps")
        try check(withTop.slots.count == 3 && abs(withTop.slots[0].top - (noTop.slots[0].top + delta)) < 0.01, "AI app slots shift below divider")
        try check(FloatingPlacement.isTopPinHit(atYFromTop: 40, layout: withTop), "pointer inside top network slot hits top pin")
        try check(!FloatingPlacement.isTopPinHit(atYFromTop: withTop.slots[0].ringCenterY, layout: withTop), "pointer on first AI app does not hit top pin")
        try check(FloatingPlacement.slotIndex(atYFromTop: withTop.slots[0].ringCenterY, layout: withTop) == 0, "first AI app maps to slot 0 below divider")
        try check(FloatingPlacement.slotIndex(atYFromTop: withTop.slots[2].ringCenterY, layout: withTop) == 2, "third AI app maps to slot 2")
        // 拖拽 AI 应用向上超过第一项（接近分隔线）仍触发上一页翻页，不侵入顶部网络槽位
        let flipUp = FloatingPlacement.reorderEdgeFlipDirection(yFromTop: withTop.slots[0].top - 6.0, layout: withTop, currentPage: 1, pageCount: 2)
        try check(flipUp == -1, "cross-page AI drag upward triggers cleanly below top network pin")

        // 2. 5 层归因引擎与黑匣子事件记录
        let wifiIface = PhysicalInterfaceInfo(
            name: "en0", kind: .wifi, localIP: "192.168.1.10", gatewayIP: "192.168.1.1",
            dnsServers: ["223.5.5.5"], activePhysicalNames: ["en0"],
            wifi: WiFiRadioInfo(rssi: -45, noise: -88, transmitRateMbps: 433, channelNumber: 149, bandLabel: "5GHz", ssid: nil)
        )
        let ethIface = PhysicalInterfaceInfo(
            name: "en3", kind: .ethernet, localIP: "192.168.1.11", gatewayIP: "192.168.1.1",
            dnsServers: ["223.5.5.5"], activePhysicalNames: ["en3"], wifi: nil
        )
        let sysProxy = ProxyConfigurationInfo(
            mode: .systemProxy, httpHost: "127.0.0.1", httpPort: 7890, socksHost: "127.0.0.1", socksPort: 7890, tunInterface: nil
        )

        var eval = NetworkHealthEvaluator()
        let t0 = now
        // 全链路正常
        let healthySnap = eval.ingest(NetworkProbeSample(
            timestamp: t0, interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 3.2, gatewayReachable: true,
            directLatencyMs: 22.4, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 9.1, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 245.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(healthySnap.verdictCode == .allHealthy && healthySnap.physicalStatus == .healthy && healthySnap.proxyStatus == .healthy, "both layers healthy")
        try check(healthySnap.railPhysicalReadout == "22ms" && healthySnap.railProxyReadout == "245ms", "compact rail readouts formatted cleanly")

        // 物理网稳定但代理通道超时 -> 实锤 VPN 问题，并写入 1 条黑匣子事件
        let vpnDownSnap = eval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(5), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 3.0, gatewayReachable: true,
            directLatencyMs: 23.0, directReachable: true, directTarget: "119.29.29.29",
            dnsLatencyMs: 8.5, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "cp.cloudflare.com"
        ))
        try check(vpnDownSnap.verdictCode == .vpnIssue && vpnDownSnap.physicalStatus == .healthy && vpnDownSnap.proxyStatus == .failed, "healthy physical + dead proxy attributes to VPN")
        try check(vpnDownSnap.railProxyReadout == "超时" && vpnDownSnap.needsAttention, "proxy outage triggers attention")
        try check(vpnDownSnap.incidents.count == 1 && vpnDownSnap.incidents[0].severity == .critical, "records single proxy outage event")

        // 连续第二次代理失败不重复刷屏黑匣子
        let vpnStillDown = eval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(10), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 3.1, gatewayReachable: true,
            directLatencyMs: 24.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 8.8, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "www.gstatic.com"
        ))
        try check(vpnStillDown.incidents.count == 1, "deduplicates continuous proxy outage")

        // 代理恢复 -> 记录恢复与持续时长
        let vpnRecovered = eval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(20), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 3.0, gatewayReachable: true,
            directLatencyMs: 22.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 9.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 210.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        // 注意窗口中最近4次有2次丢包(50%)会先处于 failed/degraded；清空窗口验证恢复及企业禁 Ping 场景
        try check(vpnRecovered.directHistoryMs.count == 4, "tracks direct latency sparkline history")

        // 系统代理端口未响应
        var portEval = NetworkHealthEvaluator()
        let portDead = portEval.ingest(NetworkProbeSample(
            timestamp: t0, interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 4.0, gatewayReachable: true,
            directLatencyMs: 25.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 10.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: false, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "www.gstatic.com"
        ))
        try check(portDead.verdictCode == .proxyPortUnreachable && portDead.railProxyReadout == "未启", "dead local proxy port distinguished from remote VPN timeout")

        // 企业网关禁 Ping 但物理直连公网正常 -> 标记 filtered，不误报局域网故障
        var corpEval = NetworkHealthEvaluator()
        let corpSnap = corpEval.ingest(NetworkProbeSample(
            timestamp: t0, interface: wifiIface, proxyConfig: .direct,
            gatewayLatencyMs: nil, gatewayReachable: false,
            directLatencyMs: 28.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 11.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: nil, proxyLatencyMs: nil, proxyReachable: nil, proxyHTTPStatus: nil, proxyTarget: ""
        ))
        try check(corpSnap.gateway.status == .filtered && corpSnap.physicalStatus == .healthy && corpSnap.verdictCode == .allHealthy, "ICMP-filtered corporate gateway with working direct internet does not false-alarm")
        try check(corpSnap.proxyStatus == .inactive && corpSnap.proxyScore == nil && corpSnap.railProxyReadout == "未开", "direct mode leaves proxy inactive")

        // 物理直连中断（网关正常）-> 宽带/出口故障
        var wanEval = NetworkHealthEvaluator()
        let wanDown = wanEval.ingest(NetworkProbeSample(
            timestamp: t0, interface: ethIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 1.5, gatewayReachable: true,
            directLatencyMs: nil, directReachable: false, directTarget: "223.5.5.5",
            dnsLatencyMs: nil, dnsReachable: false, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "www.gstatic.com"
        ))
        try check(wanDown.verdictCode == .ispOrWanIssue && wanDown.physicalStatus == .failed && wanDown.railPhysicalReadout == "断网", "gateway ok + direct down -> ISP/WAN fault")
        try check(wanDown.verdictDetail.contains("不可达"), "100% direct outage reports unreachable/outage wording")

        // 网关与直连仅部分丢包（15%）且有延迟读数 -> 报丢包波动而非“中断”
        let partialLossDiag = NetworkHealthEvaluator.diagnose(
            interface: ethIface,
            proxyConfig: sysProxy,
            gateway: ProbeLayerMetrics(status: .degraded, latencyMs: 2.0, lossPercent: 15, jitterMs: 0.4, targetLabel: "192.168.0.1", detail: "丢包 15%"),
            direct: ProbeLayerMetrics(status: .failed, latencyMs: 50.0, lossPercent: 15, jitterMs: 5.0, targetLabel: "119.29.29.29", detail: "严重丢包 15%"),
            dns: ProbeLayerMetrics(status: .degraded, latencyMs: 4.0, lossPercent: 15, jitterMs: nil, targetLabel: "192.168.0.1", detail: "192.168.0.1 · 失败率 15%"),
            proxy: ProbeLayerMetrics(status: .healthy, latencyMs: 346.0, lossPercent: 0, jitterMs: 12.0, targetLabel: "cp.cloudflare.com", detail: "127.0.0.1:7890 · cp.cloudflare.com"),
            proxyPortReachable: true
        )
        try check(partialLossDiag.0 == NetworkVerdictCode.wifiOrLanIssue && partialLossDiag.2.contains("丢包") && !partialLossDiag.2.contains("中断"), "partial packet loss with live latency reports packet-loss jitter rather than outage")
        let partialLossSnap = NetworkHealthSnapshot(
            updatedAt: t0, interface: ethIface, proxyConfig: sysProxy,
            gateway: ProbeLayerMetrics(status: .degraded, latencyMs: 2.0, lossPercent: 15, jitterMs: 0.4, targetLabel: "192.168.0.1", detail: "丢包 15%"),
            directPublic: ProbeLayerMetrics(status: .failed, latencyMs: 50.0, lossPercent: 15, jitterMs: 5.0, targetLabel: "119.29.29.29", detail: "严重丢包 15%"),
            localDNS: ProbeLayerMetrics(status: .degraded, latencyMs: 4.0, lossPercent: 15, jitterMs: nil, targetLabel: "192.168.0.1", detail: "失败率 15%"),
            proxyChannel: ProbeLayerMetrics(status: .healthy, latencyMs: 346.0, lossPercent: 0, jitterMs: 12.0, targetLabel: "cp.cloudflare.com", detail: "正常"),
            verdictCode: .wifiOrLanIssue, verdictHeadline: partialLossDiag.1, verdictDetail: partialLossDiag.2,
            physicalScore: 0, physicalStatus: .failed, proxyScore: 86, proxyStatus: .healthy,
            directHistoryMs: [50], proxyHistoryMs: [346], incidents: [], isProbing: false, pollingIntervalSeconds: 3, todaySummary: nil
        )
        try check(partialLossSnap.railPhysicalReadout == "丢15%", "rail readout shows 丢15% instead of 断网 when reachable with partial packet loss")

        // 本地 DNS 异常（物理直连正常）
        var dnsEval = NetworkHealthEvaluator()
        let dnsDown = dnsEval.ingest(NetworkProbeSample(
            timestamp: t0, interface: ethIface, proxyConfig: .direct,
            gatewayLatencyMs: 1.2, gatewayReachable: true,
            directLatencyMs: 20.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: nil, dnsReachable: false, dnsTarget: "202.103.44.150",
            proxyPortReachable: nil, proxyLatencyMs: nil, proxyReachable: nil, proxyHTTPStatus: nil, proxyTarget: ""
        ))
        try check(dnsDown.verdictCode == .localDNSIssue && dnsDown.localDNS.status == .failed, "direct ok + DNS failed -> local DNS issue")

        // 物理轻度丢包被海外代理放大
        var ampEval = NetworkHealthEvaluator()
        for i in 0..<9 {
            _ = ampEval.ingest(NetworkProbeSample(
                timestamp: t0.addingTimeInterval(Double(i * 5)), interface: wifiIface, proxyConfig: sysProxy,
                gatewayLatencyMs: 5.0, gatewayReachable: true,
                directLatencyMs: 25.0, directReachable: true, directTarget: "223.5.5.5",
                dnsLatencyMs: 9.0, dnsReachable: true, dnsTarget: "223.5.5.5",
                proxyPortReachable: true, proxyLatencyMs: 250.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
            ))
        }
        _ = ampEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(45), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 5.0, gatewayReachable: true,
            directLatencyMs: nil, directReachable: false, directTarget: "223.5.5.5",
            dnsLatencyMs: 9.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 950.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        let amplified = ampEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(50), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 5.0, gatewayReachable: true,
            directLatencyMs: 26.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 9.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "www.gstatic.com"
        ))
        try check(amplified.verdictCode == .physicalLossAmplifiedOnVPN, "mild physical packet loss + proxy failure attributes to loss amplification")

        // 物理网卡切换写入黑匣子
        let switched = ampEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(55), interface: ethIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 1.5, gatewayReachable: true,
            directLatencyMs: 20.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 8.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 220.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(switched.incidents.contains(where: { $0.title == "物理网卡变化" }), "interface switch captured in incident log")

        // 代理延迟分级阈值：<=600ms 绿，601~999ms 黄，>=1000ms 红且展示真实延迟而非“超时”
        var threshEval = NetworkHealthEvaluator()
        let p600 = threshEval.ingest(NetworkProbeSample(
            timestamp: t0, interface: ethIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 2.0, gatewayReachable: true,
            directLatencyMs: 20.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 8.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 600.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(p600.proxyStatus == .healthy && p600.verdictCode == .allHealthy && p600.railProxyReadout == "600ms", "proxy 600ms stays green healthy")
        let p750 = threshEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(5), interface: ethIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 2.0, gatewayReachable: true,
            directLatencyMs: 20.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 8.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 750.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(p750.proxyStatus == .degraded && p750.verdictCode == .vpnSlow && p750.railProxyReadout == "750ms", "proxy 750ms is amber degraded")
        let p1000 = threshEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(10), interface: ethIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 2.0, gatewayReachable: true,
            directLatencyMs: 20.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 8.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 1200.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(p1000.proxyStatus == .failed && p1000.verdictCode == .vpnSlow && p1000.railProxyReadout == "1.2s", "proxy >=1000ms turns red failed while showing real latency")

        // 自适应采样频率：正常 5s，异常立即提频 2s，恢复连续 2 轮全绿后回落 5s
        try check(p600.pollingIntervalSeconds == 5.0 && !p600.isFastCadence, "healthy stays on 5s normal cadence")
        try check(p750.pollingIntervalSeconds == 2.0 && p750.isFastCadence, "degraded escalates immediately to 2s fast capture")
        try check(p1000.pollingIntervalSeconds == 2.0 && p1000.isFastCadence, "red proxy stays on 2s fast capture")
        let recover1 = threshEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(12), interface: ethIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 2.0, gatewayReachable: true,
            directLatencyMs: 20.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 8.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 260.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(recover1.proxyStatus == .healthy && recover1.pollingIntervalSeconds == 2.0, "first healthy sample holds 2s confirmation before stepping down")
        let recover2 = threshEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(14), interface: ethIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 2.0, gatewayReachable: true,
            directLatencyMs: 20.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 8.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 250.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(recover2.proxyStatus == .healthy && recover2.pollingIntervalSeconds == 5.0 && !recover2.isFastCadence, "second consecutive healthy sample relaxes back to 5s")

        // 切网卡与断网恢复快速识别：
        // 1) 有线网 en7 连续 14 轮中断后切至健康的 Wi-Fi en0，首轮探测即清空旧网卡遗留丢包并变绿（不再滞留 88s 假红灯 直 丢25%）
        var switchEval = NetworkHealthEvaluator()
        for i in 0..<14 {
            _ = switchEval.ingest(NetworkProbeSample(
                timestamp: t0.addingTimeInterval(Double(i * 2)), interface: ethIface, proxyConfig: sysProxy,
                gatewayLatencyMs: 1.1, gatewayReachable: true,
                directLatencyMs: nil, directReachable: false, directTarget: "223.5.5.5",
                dnsLatencyMs: nil, dnsReachable: false, dnsTarget: "223.5.5.5",
                proxyPortReachable: true, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "www.gstatic.com"
            ))
        }
        let afterIfSwitch = switchEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(30), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 3.7, gatewayReachable: true,
            directLatencyMs: 28.9, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 9.3, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 259.4, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(afterIfSwitch.verdictCode == .allHealthy && afterIfSwitch.physicalStatus == .healthy && afterIfSwitch.proxyStatus == .healthy, "switching from dead Ethernet to healthy Wi-Fi turns green on the very first probe")
        try check(afterIfSwitch.directPublic.lossPercent == 0 && afterIfSwitch.proxyChannel.lossPercent == 0 && afterIfSwitch.railPhysicalReadout == "29ms" && afterIfSwitch.railProxyReadout == "259ms", "clears old interface packet-loss tail immediately on interface switch")

        // 2) 同一网卡发生连续超时或偶发漫游尖峰后，连续 3 轮健康探测快速退火恢复绿灯（~4-6s 内恢复，不再拖尾 60-80s）
        var sameIfRecoverEval = NetworkHealthEvaluator()
        for i in 0..<8 {
            _ = sameIfRecoverEval.ingest(NetworkProbeSample(
                timestamp: t0.addingTimeInterval(Double(i * 2)), interface: wifiIface, proxyConfig: sysProxy,
                gatewayLatencyMs: 4.0, gatewayReachable: true,
                directLatencyMs: nil, directReachable: false, directTarget: "223.5.5.5",
                dnsLatencyMs: nil, dnsReachable: false, dnsTarget: "223.5.5.5",
                proxyPortReachable: true, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "www.gstatic.com"
            ))
        }
        var lastRecSnap = sameIfRecoverEval.ingest(NetworkProbeSample(
            timestamp: t0.addingTimeInterval(18), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 3.9, gatewayReachable: true,
            directLatencyMs: 29.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 9.8, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 270.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        ))
        try check(lastRecSnap.physicalStatus == .failed, "1st healthy probe after 8 timeouts still reflects recent loss before streak confirmation")
        for step in 1...2 {
            lastRecSnap = sameIfRecoverEval.ingest(NetworkProbeSample(
                timestamp: t0.addingTimeInterval(Double(18 + step * 2)), interface: wifiIface, proxyConfig: sysProxy,
                gatewayLatencyMs: 3.8, gatewayReachable: true,
                directLatencyMs: 29.2, directReachable: true, directTarget: "119.29.29.29",
                dnsLatencyMs: 9.6, dnsReachable: true, dnsTarget: "223.5.5.5",
                proxyPortReachable: true, proxyLatencyMs: 265.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "cp.cloudflare.com"
            ))
        }
        try check(lastRecSnap.verdictCode == .allHealthy && lastRecSnap.directPublic.lossPercent == 0 && lastRecSnap.proxyChannel.lossPercent == 0, "3 consecutive healthy low-latency probes anneal prior timeout tail to 0% loss")

        // 长期按天 JSONL 落盘、重启回载与 30 天自动清理
        let fm = FileManager.default
        let histRoot = fm.temporaryDirectory.appendingPathComponent("halodock-net-hist-" + UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: histRoot) }
        let store = NetworkHistoryStore(directory: histRoot, retentionDays: 30)
        var persistEval = NetworkHealthEvaluator()
        let s1 = NetworkProbeSample(
            timestamp: t0, interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 4.0, gatewayReachable: true,
            directLatencyMs: 30.0, directReachable: true, directTarget: "223.5.5.5",
            dnsLatencyMs: 10.0, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: 220.0, proxyReachable: true, proxyHTTPStatus: 204, proxyTarget: "www.gstatic.com"
        )
        let snap1 = persistEval.ingest(s1)
        store.appendSample(s1, snapshot: snap1)
        store.appendIncidents(persistEval.lastNewIncidents, sample: s1, snapshot: snap1)

        let s2 = NetworkProbeSample(
            timestamp: t0.addingTimeInterval(12), interface: wifiIface, proxyConfig: sysProxy,
            gatewayLatencyMs: 4.2, gatewayReachable: true,
            directLatencyMs: 32.0, directReachable: true, directTarget: "119.29.29.29",
            dnsLatencyMs: 9.5, dnsReachable: true, dnsTarget: "223.5.5.5",
            proxyPortReachable: true, proxyLatencyMs: nil, proxyReachable: false, proxyHTTPStatus: nil, proxyTarget: "cp.cloudflare.com"
        )
        let snap2 = persistEval.ingest(s2)
        store.appendSample(s2, snapshot: snap2)
        store.appendIncidents(persistEval.lastNewIncidents, sample: s2, snapshot: snap2)

        // 放置一个 45 天前的旧文件，验证自动清理不会误删当天文件
        let oldDay = NetworkHistoryStore.dayKey(for: t0.addingTimeInterval(-45 * 86400))
        let oldURL = store.samplesFileURL(forDayKey: oldDay)
        try Data("{\"stale\":true}\n".utf8).write(to: oldURL)
        store.pruneOldFiles(referenceDate: t0.addingTimeInterval(20))
        try check(!fm.fileExists(atPath: oldURL.path), "files older than retentionDays are pruned")

        let restored = store.loadStartupState(now: t0.addingTimeInterval(20))
        try check(restored.todaySummary.totalSamples == 2 && restored.todaySummary.physicalOkSamples == 2, "reloaded daily summary preserves physical availability")
        try check(restored.todaySummary.proxyActiveSamples == 2 && restored.todaySummary.proxyOkSamples == 1, "reloaded daily summary preserves proxy availability (50%)")
        try check(restored.incidents.count == 1 && restored.incidents[0].severity == .critical, "reloaded startup state restores persisted incidents")

        // 离线网络复位计划构造与安全校验
        let rawServices = """
        An asterisk (*) denotes that a network service is disabled.
        Thunderbolt Bridge
        *Disabled LAN
        Wi-Fi
        USB 10/100/1000 LAN
        Bluetooth PAN
        """
        let parsedServices = NetworkRecoveryPlanner.parseNetworkServices(from: rawServices)
        try check(parsedServices == ["Wi-Fi", "USB 10/100/1000 LAN"], "filters disabled/bridge/bluetooth services and keeps active physical services")
        let rawPorts = """
        Hardware Port: Ethernet Adapter (en3)
        Device: en3

        Hardware Port: Wi-Fi
        Device: en0
        Ethernet Address: aa:bb:cc:dd:ee:ff
        """
        try check(NetworkRecoveryPlanner.parseWiFiDevice(from: rawPorts) == "en0", "parses Wi-Fi BSD device")
        try check(!NetworkRecoveryPlanner.isSafeBSDInterfaceName("en0; rm -rf /"), "rejects unsafe BSD device string")
        let recoveryPlan = NetworkRecoveryPlanner.buildPlan(
            services: parsedServices,
            locations: ["Automatic", "网络调优"],
            currentLocation: "网络调优",
            wifiDevice: "en0"
        )
        try check(recoveryPlan.switchToAutomaticLocation, "switches back to Automatic when currently in custom location")
        try check(recoveryPlan.shellScript.contains("-switchtolocation 'Automatic'"), "includes Automatic location switch")
        try check(recoveryPlan.shellScript.contains("-setdnsservers 'Wi-Fi' Empty"), "clears manual Wi-Fi DNS")
        try check(recoveryPlan.shellScript.contains("-setwebproxystate 'USB 10/100/1000 LAN' off"), "clears proxy on USB LAN safely quoted")
        try check(recoveryPlan.shellScript.contains("-setairportpower 'en0' off"), "soft-bounces Wi-Fi radio")
        let alreadyAutoPlan = NetworkRecoveryPlanner.buildPlan(
            services: ["Wi-Fi"], locations: ["Automatic"], currentLocation: "Automatic", wifiDevice: "en0"
        )
        try check(!alreadyAutoPlan.switchToAutomaticLocation && !alreadyAutoPlan.shellScript.contains("-switchtolocation"), "skips location switch when already Automatic")
    }

    static func floatingThemeTests() throws {
        try check(FloatingRGBColor.normalizedHex(nil) == "#000000", "nil hex defaults to pure black")
        try check(FloatingRGBColor.normalizedHex("invalid") == "#000000", "invalid hex falls back to pure black")
        try check(FloatingRGBColor.normalizedHex(" #0f172a ") == "#0F172A", "normalizes lowercase hex with spaces")
        try check(FloatingRGBColor.normalizedHex("#fff") == "#FFFFFF", "expands 3-digit shorthand hex")
        try check(FloatingRGBColor.normalizedHex("0a5") == "#00AA55", "expands 3-digit shorthand without leading hash")

        for darkHex in ["#000000", "#0F172A", "#1A132B", "#0B1F1A", "#334155"] {
            let rgb = FloatingRGBColor(hex: darkHex)
            try check(rgb != nil && rgb!.isLightSurface == false, "\(darkHex) must classify as dark surface")
        }
        for lightHex in ["#FFFFFF", "#F8FAFC", "#FAF6F0", "#FFE4E6", "#E2E8F0", "#FB923C", "#FACC15"] {
            let rgb = FloatingRGBColor(hex: lightHex)
            try check(rgb != nil && rgb!.isLightSurface == true, "\(lightHex) must classify as light surface")
        }
        try check(FloatingColorPreset.all.count >= 6 && FloatingColorPreset.all[0].hex == "#000000", "presets start with obsidian black")

        // 方案 A 四层自适应色彩引擎：对比度底线 + 撞色避让 + 彩色标智能托底
        let probeHexes = ["#000000", "#F8FAFC", "#0F172A", "#1A132B", "#0B1F1A", "#FAF6F0", "#22C55E", "#DC2626", "#FACC15", "#1D4ED8", "#FB923C", "#6B7280"]
        for hex in probeHexes {
            let bg = FloatingRGBColor(hex: hex)!
            let pal = AdaptiveFloatingPalette(surface: bg)
            try check(bg.contrastRatio(with: pal.ink) >= 4.5, "\(hex) ink contrast >= 4.5 (got \(bg.contrastRatio(with: pal.ink)))")
            try check(bg.contrastRatio(with: pal.muted) >= 4.0, "\(hex) muted contrast >= 4.0 (got \(bg.contrastRatio(with: pal.muted)))")
            try check(bg.contrastRatio(with: pal.green) >= 3.5, "\(hex) green contrast >= 3.5 (got \(bg.contrastRatio(with: pal.green)))")
            try check(bg.contrastRatio(with: pal.amber) >= 3.2, "\(hex) amber contrast >= 3.2 (got \(bg.contrastRatio(with: pal.amber)))")
            try check(bg.contrastRatio(with: pal.red) >= 3.5, "\(hex) red contrast >= 3.5 (got \(bg.contrastRatio(with: pal.red)))")
        }

        for level in 0...255 {
            let value = Double(level) / 255
            let surface = FloatingRGBColor(red: value, green: value, blue: value)
            let colors = AdaptiveFloatingPalette(surface: surface)
            for ink in [colors.ink, colors.muted, colors.spent, colors.green, colors.amber, colors.red] {
                try check(surface.contrastRatio(with: ink) >= 4.5, "readable labels on gray level \(level)")
            }
        }
        let blackPal = AdaptiveFloatingPalette(surface: FloatingRGBColor(hex: "#000000")!)
        try check(!blackPal.hasAnyCollisionAdaptation, "pure black keeps canonical semantic colors untouched")
        try check(!blackPal.needsBrandBacking(for: .antigravity) && !blackPal.needsBrandBacking(for: .codex) && !blackPal.needsBrandBacking(for: .claude), "pure black needs zero brand backing")

        let greenPal = AdaptiveFloatingPalette(surface: FloatingRGBColor(hex: "#22C55E")!)
        try check(greenPal.avoidedGreenCollision, "vivid green surface triggers green hue-collision guard")
        try check(greenPal.needsBrandBacking(for: .workbuddy) && !greenPal.needsBrandBacking(for: .codex), "vivid green backs WorkBuddy while monochrome Codex stays clean")

        let yellowPal = AdaptiveFloatingPalette(surface: FloatingRGBColor(hex: "#FACC15")!)
        try check(yellowPal.avoidedAmberCollision, "bright yellow surface triggers amber hue-collision guard")

        let redPal = AdaptiveFloatingPalette(surface: FloatingRGBColor(hex: "#DC2626")!)
        try check(redPal.avoidedRedCollision, "vivid red surface triggers red hue-collision guard")

        let bluePal = AdaptiveFloatingPalette(surface: FloatingRGBColor(hex: "#1D4ED8")!)
        try check(bluePal.needsBrandBacking(for: .antigravity) && !bluePal.needsBrandBacking(for: .codex), "royal blue surface triggers Antigravity smart backing")

        let coralPal = AdaptiveFloatingPalette(surface: FloatingRGBColor(hex: "#E07A5F")!)
        try check(coralPal.needsBrandBacking(for: .claude), "terracotta surface triggers Claude smart backing")

        // 控制中心面板级 4 层自适应配色（跟随浮窗任意色均满足可读性与分层）
        for hex in probeHexes {
            let bg = FloatingRGBColor(hex: hex)!
            let cc = AdaptiveControlCenterColors(baseSurface: bg)
            try check(cc.cardBg.contrastRatio(with: cc.inkPrimary) >= 4.5, "panel \(hex) card inkPrimary contrast >= 4.5")
            try check(cc.cardBg.contrastRatio(with: cc.inkMuted) >= 4.0, "panel \(hex) card inkMuted contrast >= 4.0")
            try check(cc.cardBg.contrastRatio(with: cc.green) >= 3.5, "panel \(hex) card green contrast >= 3.5")
            try check(cc.cardBg.contrastRatio(with: cc.red) >= 3.5, "panel \(hex) card red contrast >= 3.5")
            try check(cc.accentButtonBg.contrastRatio(with: cc.accentButtonFg) >= 4.5, "panel \(hex) accent button contrast >= 4.5")
        }
    }

    static func usageBillingTests() throws {
        // 1. Codex paired token_usage_record + event_msg:token_count must NOT double count
        let codexJsonl = """
        {"timestamp":"2026-12-10T08:49:00.000Z","type":"session_meta","payload":{"cwd":"/Users/demo/workspace/halodock"}}
        {"timestamp":"2026-12-10T08:49:01.000Z","type":"turn_context","payload":{"model":"gpt-6.2-astra"}}
        {"timestamp":"2026-12-10T08:49:06.000Z","type":"token_usage_record","payload":{"usage":{"input_tokens":30000,"cached_input_tokens":10000,"cache_write_input_tokens":0,"output_tokens":500,"reasoning_output_tokens":120}}}
        {"timestamp":"2026-12-10T08:49:06.100Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":30000,"cached_input_tokens":10000,"output_tokens":500},"total_token_usage":{"total_tokens":30500}},"rate_limits":{"plan_type":"pro"}}}
        {"timestamp":"2026-12-10T08:49:10.000Z","type":"event_msg","payload":{"type":"turn_aborted","reason":"user_cancel"}}
        """
        let codexParsed = UsageLogParsers.parseCodexJSONL(data: Data(codexJsonl.utf8), fileKey: "sample.jsonl")
        try check(codexParsed.requests.count == 1, "paired Codex token_usage_record + token_count deduplicates to 1 step")
        try check(codexParsed.requests[0].uncachedInputTokens == 20_000 && codexParsed.requests[0].cachedInputTokens == 10_000, "Codex uncached input subtracts cached tokens")
        try check(codexParsed.requests[0].projectLabel == "halodock", "project attribution keeps basename only")
        try check(codexParsed.detectedPlan == "ChatGPT Pro", "Codex plan_type mapped cleanly")
        try check(codexParsed.errors.count == 1 && codexParsed.errors[0].category == "任务中止", "turn_aborted maps to error/warning event")

        // 2. Pricing engine normalization, exact/tier fallback, long-context, catalog sync & 3-layer merge
        let rules = ModelPriceRule.defaultRules
        try check(ModelPricingEngine.normalizeKey("Gemini 4 Neon (XHigh)") == "gemini-4-neon", "strips effort suffix")
        try check(ModelPricingEngine.normalizeKey("Claude Opus 5.5 (High)") == "claude-opus-5-5", "normalizes Claude dot version")
        try check(ModelPricingEngine.normalizeKey("openai/gpt-6.3-astra") == "gpt-6.3-astra", "strips provider prefix")
        try check(UsageSanitizer.formatCodexPlan("prolite") == "ChatGPT Pro Lite", "formats prolite cleanly")

        let cost = codexParsed.requests[0].estimatedCostUSD(rules: rules)
        let expected = (20_000 * 8.00 + 10_000 * 0.40 + 500 * 40.0) / 1_000_000.0
        try check(abs(cost - expected) < 0.000001, "exact USD estimation for gpt-6.2-astra")
        let res63 = ModelPricingEngine.resolve(for: "gpt-6.3-astra", rules: rules)
        try check(res63.matchKind == .exact && abs(res63.rule.inputPerMillion - 8.00) < 1e-6, "exact match for gpt-6.3-astra")

        // Future uncatalogued models must fall back to highest-version same-tier rule, never old gpt-5 / claude-4
        let resFutureAstra = ModelPricingEngine.resolve(for: "gpt-6.4-astra", rules: rules)
        try check(resFutureAstra.matchKind == .tierFallback && resFutureAstra.rule.id == "gpt-6.3-astra", "future gpt-6.4-astra falls back to latest astra tier")
        let resFutureSol = ModelPricingEngine.resolve(for: "gpt-6.4-sol", rules: rules)
        try check(resFutureSol.matchKind == .tierFallback && resFutureSol.rule.id == "gpt-6.2-sol", "future gpt-6.4-sol falls back to latest sol tier")
        let resFutureOpus = ModelPricingEngine.resolve(for: "claude-opus-6", rules: rules)
        try check(resFutureOpus.matchKind == .tierFallback && resFutureOpus.rule.id == "claude-opus-5-5", "future claude-opus-6 falls back to latest opus")
        let resFutureNeon = ModelPricingEngine.resolve(for: "gemini-5-neon", rules: rules)
        try check(resFutureNeon.matchKind == .tierFallback && resFutureNeon.rule.id == "gemini-4-neon", "future gemini-5-neon falls back to latest neon")
        let resNoFalsePrefix = ModelPricingEngine.resolve(for: "gpt-50-experimental", rules: rules)
        try check(resNoFalsePrefix.matchKind.isFallback && resNoFalsePrefix.rule.id != "gpt-5", "strict prefix boundary prevents gpt-5 matching gpt-50")

        // Long-context (>272K) & priority/fast service_tier multipliers
        let longCtx = ModelPricingEngine.estimateCostUSD(
            modelName: "gpt-6.3-astra", uncachedInput: 100_000, cachedInput: 200_000, cacheWrite: 0, output: 1_000, rules: rules
        )
        let expectedLongCtx = (100_000 * 16.00 + 200_000 * 0.80 + 1_000 * 60.0) / 1_000_000.0
        try check(abs(longCtx - expectedLongCtx) < 0.000001, "long-context >272K scales input 2x and output 1.5x")
        let fastTier = ModelPricingEngine.estimateCostUSD(
            modelName: "gpt-6.3-astra", uncachedInput: 10_000, cachedInput: 0, cacheWrite: 0, output: 1_000, rules: rules, serviceTier: "priority"
        )
        let expectedFast = (10_000 * 8.00 + 1_000 * 40.00) * 2.0 / 1_000_000.0
        try check(abs(fastTier - expectedFast) < 0.000001, "priority/fast service tier doubles rate")

        let sampleRule = ModelPriceRule(
            id: "sample", displayName: "Sample", provider: "test",
            inputPerMillion: 1, cachedInputPerMillion: 2, cacheWritePerMillion: 3, outputPerMillion: 4, isCustom: true
        )
        let allParts = ModelPricingEngine.estimateCostUSD(
            modelName: "sample", uncachedInput: 1, cachedInput: 10, cacheWrite: 100, output: 1_000, rules: [sampleRule]
        )
        try check(abs(allParts - 0.004321) < 1e-12, "input, cache read, cache write and output each use their own rate")
        var negativeRule = sampleRule
        negativeRule.cacheWritePerMillion = -3
        let clamped = ModelPricingEngine.estimateCostUSD(
            modelName: "sample", uncachedInput: -1, cachedInput: 10, cacheWrite: 100, output: 0, rules: [negativeRule]
        )
        try check(abs(clamped - 0.000020) < 1e-12, "negative counts and rates cannot offset valid costs")
        let savings = codexParsed.requests[0].cacheSavingsUSD(rules: rules)
        try check(abs(savings - (10_000 * 7.60 / 1_000_000.0)) < 0.000001, "cache savings calculation")

        // OpenRouter & curated catalog parsers + 3-layer merge + legacy v1.3.1 migration
        let sampleOR = """
        {"data":[
          {"id":"openai/gpt-6.4-astra","name":"OpenAI: GPT-6.4 Astra","pricing":{"prompt":"0.000009","completion":"0.000045","input_cache_read":"0.00000045","input_cache_write":"0.000011"}},
          {"id":"openai/gpt-6.4-astra:batch","name":"Batch","pricing":{"prompt":"0.0000045","completion":"0.0000225"}},
          {"id":"anthropic/claude-opus-6","name":"Anthropic: Claude Opus 6","pricing":{"prompt":"0.000005","completion":"0.000025","input_cache_read":"0.00000025","input_cache_write":"0.00000625"}},
          {"id":"google/gemini-5-neon","name":"Google: Gemini 5 Neon","pricing":{"prompt":"0.000003","completion":"0.000015","input_cache_read":"0.00000015","input_cache_write":"0.000000083"}},
          {"id":"openai/gpt-6-image","name":"Image","pricing":{"prompt":"0.000008","completion":"0.000015"}}
        ]}
        """
        let parsedOR = PricingCatalogParser.parseOpenRouterModels(Data(sampleOR.utf8)) ?? []
        try check(parsedOR.count == 3, "OpenRouter parser filters batch/image variants and keeps canonical models")
        let orGpt64 = parsedOR.first(where: { $0.id == "gpt-6.4-astra" })
        let orClaude6 = parsedOR.first(where: { $0.id == "claude-opus-6" })
        let orGem5 = parsedOR.first(where: { $0.id == "gemini-5-neon" })
        try check(orGpt64 != nil && abs(orGpt64!.inputPerMillion - 9.0) < 1e-6 && orGpt64!.cacheWritePerMillion == 0 && orGpt64!.longContextThreshold == 272_000, "OpenRouter OpenAI rule normalizes rate and long-context")
        try check(orClaude6 != nil && abs(orClaude6!.cacheWritePerMillion - 6.25) < 1e-6, "OpenRouter preserves Anthropic cache write rate")
        try check(orGem5 != nil && orGem5!.cacheWritePerMillion == 0, "OpenRouter ignores Google hourly cache storage rate")

        let sampleCurated = """
        {"schemaVersion":1,"rules":[{"id":"gpt-6.4-astra","displayName":"GPT-6.4 Astra (Curated)","provider":"OpenAI","inputPerMillion":8.5,"cachedInputPerMillion":0.425,"cacheWritePerMillion":0,"outputPerMillion":42.5}],"agyModelEnums":{"1999":"Gemini 5 Neon (High)"}}
        """
        let parsedCurated = PricingCatalogParser.parseCuratedCatalog(Data(sampleCurated.utf8))
        try check(parsedCurated != nil && parsedCurated!.rules.count == 1 && parsedCurated!.agyEnums[1999] == "Gemini 5 Neon (High)", "curated catalog parser reads rules and agy enums")
        let mergedRemote = PricingCatalogParser.mergeRemoteCatalogs(curated: parsedCurated!.rules, openRouter: parsedOR)
        try check(mergedRemote.first(where: { $0.id == "gpt-6.4-astra" })?.inputPerMillion == 8.5, "curated catalog wins over OpenRouter on identical ID")
        try check(mergedRemote.contains(where: { $0.id == "claude-opus-6" }), "OpenRouter supplements models missing from curated catalog")

        // 3. Claude Code JSONL streaming deduplication by requestId
        let claudeJsonl = """
        {"timestamp":"2026-12-10T09:00:00Z","requestId":"req-abc","message":{"model":"claude-sonnet-4-6","usage":{"input_tokens":1000,"cache_read_input_tokens":4000,"cache_creation_input_tokens":500,"output_tokens":50}}}
        {"timestamp":"2026-12-10T09:00:02Z","requestId":"req-abc","message":{"model":"claude-sonnet-4-6","usage":{"input_tokens":1000,"cache_read_input_tokens":4000,"cache_creation_input_tokens":500,"output_tokens":420}}}
        """
        let claudeParsed = UsageLogParsers.parseClaudeJSONL(data: Data(claudeJsonl.utf8), fileKey: "c.jsonl", projectLabel: "demo")
        try check(claudeParsed.requests.count == 1 && claudeParsed.requests[0].outputTokens == 420, "Claude requestId deduplication keeps final usage")

        // 4. Sensitive string redaction
        let redacted = UsageSanitizer.shortText("Authorization: Bearer eyJhbGciOi...")
        try check(redacted == "已脱敏错误详情（含敏感字段标记）", "sanitizer strips bearer/JWT tokens")

        // 5. Window attribution aligns Antigravity Gemini vs Claude/GPT groups cleanly
        let refNow = UsageLogParsers.parseISO("2026-12-10T10:00:00Z")!
        let gemReq = UsageRequestEvent(
            id: "a1", appID: .antigravity, timestamp: refNow.addingTimeInterval(-600),
            modelName: "Gemini 4 Neon (XHigh)", projectLabel: nil,
            uncachedInputTokens: 100_000, cachedInputTokens: 200_000, cacheWriteTokens: 0, outputTokens: 10_000, reasoningTokens: 2_000,
            durationSeconds: 50, tokensPerSecond: 200, status: .success, retries: 0, errorSummary: nil
        )
        let claudeReq = UsageRequestEvent(
            id: "a2", appID: .antigravity, timestamp: refNow.addingTimeInterval(-300),
            modelName: "Claude Opus 5.5 (High)", projectLabel: nil,
            uncachedInputTokens: 10_000, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 2_000, reasoningTokens: 0,
            durationSeconds: 20, tokensPerSecond: 100, status: .success, retries: 0, errorSummary: nil
        )
        let snap = UsageBillingSnapshot(
            updatedAt: refNow, isScanning: false, requests: [gemReq, claudeReq], errors: [],
            quotaHistory: [], detectedPlans: [.codex: "ChatGPT Pro"], pricingRules: rules
        )
        let agyQuota = AppQuotaSnapshot(
            id: .antigravity, isOpen: true, quotaState: .ready, readMode: .auto,
            windows: [
                QuotaWindow(id: "g5", label: "Gemini 5 小时剩余", remaining: 80, reset: refNow.addingTimeInterval(3600), group: "Gemini 模型", shortTag: "5h"),
                QuotaWindow(id: "c5", label: "Claude / GPT 5 小时剩余", remaining: 90, reset: refNow.addingTimeInterval(3600), group: "Claude / GPT 模型", shortTag: "5h")
            ],
            sourceLabel: "官方 agy CLI", notice: nil, hasStoredCredential: false, updatedAt: refNow
        )
        let summaries = UsageBillingAggregator.buildAppSummaries(
            snapshot: snap, quotaSnapshots: [.antigravity: agyQuota], appOrder: [.antigravity], timeRange: .sevenDays, now: refNow
        )
        try check(summaries.count == 1 && summaries[0].windowAttributions.count == 2, "builds both model-group window attributions")
        try check(summaries[0].windowAttributions[0].totalTokens == 310_000 && summaries[0].windowAttributions[1].totalTokens == 12_000, "model group window attribution isolates Gemini vs Claude")

        // 6. Pricing (3-layer merge + legacy v1.3.1 migration + remote cache) & Quota history stores round-trip
        let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("halodock-usage-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }
        let pStore = UsagePricingStore(fileURL: tmpDir.appendingPathComponent("pricing.json"))
        // Simulate legacy v1.3.1 full-dump JSON with stale unmodified gpt-5.4 (2.0/0.2/14.0) + user-edited gpt-5 (3.33) + custom-model
        let legacyDump: [ModelPriceRule] = [
            ModelPriceRule(id: "gpt-5.4", displayName: "GPT-5.4", provider: "OpenAI", inputPerMillion: 2.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 14.00, isCustom: false),
            ModelPriceRule(id: "gpt-5", displayName: "GPT-5 系列", provider: "OpenAI", inputPerMillion: 3.33, cachedInputPerMillion: 0.33, cacheWritePerMillion: 0, outputPerMillion: 11.00, isCustom: false),
            ModelPriceRule(id: "custom-model", displayName: "Custom", provider: "自定义", inputPerMillion: 1, cachedInputPerMillion: 0.1, cacheWritePerMillion: 0, outputPerMillion: 5, isCustom: true),
        ]
        try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        try JSONEncoder().encode(legacyDump).write(to: pStore.fileURL)
        let migratedLoaded = pStore.load()
        try check(migratedLoaded.contains(where: { $0.id == "custom-model" && $0.isCustom }), "pricing store persists custom rules")
        try check(abs((migratedLoaded.first(where: { $0.id == "gpt-5.4" })?.inputPerMillion ?? 0) - 2.50) < 1e-6, "stale unmodified legacy builtin upgrades to new default price")
        try check(abs((migratedLoaded.first(where: { $0.id == "gpt-5" })?.inputPerMillion ?? 0) - 3.33) < 1e-6 && migratedLoaded.first(where: { $0.id == "gpt-5" })?.isUserOverride == true, "user-edited legacy builtin is preserved as override")

        let remoteCache = RemotePricingCatalogCache(
            syncedAtMs: Int64(refNow.timeIntervalSince1970 * 1000),
            sources: ["HaloDock 公开价目", "OpenRouter 公开目录"],
            rules: mergedRemote,
            agyModelEnums: parsedCurated!.agyEnums
        )
        try check(pStore.saveRemoteCache(remoteCache), "remote catalog cache saves atomically")
        let threeLayer = pStore.load()
        try check(threeLayer.first(where: { $0.id == "gpt-6.4-astra" })?.source == .remote, "remote synced rule overlays into active table")
        try check(abs((threeLayer.first(where: { $0.id == "gpt-5" })?.inputPerMillion ?? 0) - 3.33) < 1e-6, "user override outranks builtin and remote layers")

        // Uncatalogued model detection + window fallbackModels surfacing
        let futureReq = UsageRequestEvent(
            id: "c-future", appID: .codex, timestamp: refNow.addingTimeInterval(-120),
            modelName: "gpt-6.9-astra", projectLabel: "demo",
            uncachedInputTokens: 100_000, cachedInputTokens: 400_000, cacheWriteTokens: 0, outputTokens: 10_000, reasoningTokens: 0,
            durationSeconds: 10, tokensPerSecond: 1000, status: .success, retries: 0, errorSummary: nil
        )
        let codexQuota = AppQuotaSnapshot(
            id: .codex, isOpen: true, quotaState: .ready, readMode: .auto,
            windows: [QuotaWindow(id: "weekly", label: "周剩余额度", remaining: 90, reset: refNow.addingTimeInterval(6 * 86_400), shortTag: "周")],
            sourceLabel: "Codex 只读", notice: nil, hasStoredCredential: false, updatedAt: refNow
        )
        let preSnap = UsageBillingAggregator.precomputeSnapshot(
            requests: [futureReq, futureReq, futureReq], errors: [], quotaHistory: [],
            detectedPlans: [.codex: "ChatGPT Pro Lite"], pricingRules: rules,
            quotaSnapshots: [.codex: codexQuota], now: refNow
        )
        try check(preSnap.uncataloguedModels.count == 1 && preSnap.uncataloguedModels[0].id == "gpt-6.9-astra" && preSnap.uncataloguedModels[0].fallbackRule.id == "gpt-6.3-astra", "precomputed snapshot flags uncatalogued models with tier fallback")
        let codexWin = preSnap.precomputedAppSummaries[.sevenDays]?[.codex]?.windowAttributions.first(where: { !$0.isUnthrottledCompanion })
        try check(codexWin?.hasFallbackPricing == true && codexWin?.fallbackModels == ["gpt-6.9-astra"], "window attribution surfaces fallback models to prevent silent misestimation")

        let hStore = QuotaHistoryStore(fileURL: tmpDir.appendingPathComponent("history.jsonl"))
        let pts1 = hStore.record(snapshots: [.antigravity: agyQuota], now: refNow)
        let pts2 = hStore.record(snapshots: [.antigravity: agyQuota], now: refNow.addingTimeInterval(60))
        try check(pts1.count == 2 && pts2.count == 2, "quota history deduplicates unchanged points within 10m")

        // 7. 100% full-cycle quota projection (matches Powertools: consumed / usedFraction when used >= 1% && reqs >= 3)
        let projWin = WindowUsageAttribution(
            id: "codex:weekly", appID: .codex, windowLabel: "周限额", shortTag: "周",
            remaining: 96, remainingPercent: 96.0, resetsAt: refNow.addingTimeInterval(86_400),
            durationSeconds: 7 * 86_400, modelGroupLabel: nil,
            totalTokens: 20_000_000, estimatedCostUSD: 8.00, cacheSavingsUSD: 1.0,
            requestCount: 10, hasLocalTokenData: true, isUnthrottledCompanion: false
        )
        try check(projWin.estimatedFullTokens == 500_000_000, "4% used of 20M projects to 500M full-cycle quota")
        try check(projWin.estimatedFullCostUSD != nil && abs(projWin.estimatedFullCostUSD! - 200.0) < 0.01, "4% used of $8 projects to $200 full-cycle quota")
        try check(projWin.estimatedRemainingCostUSD != nil && abs(projWin.estimatedRemainingCostUSD! - 192.0) < 0.01, "96% remaining of $200 projects to $192 remaining")

        let lowUseWin = WindowUsageAttribution(
            id: "codex:low", appID: .codex, windowLabel: "周限额", shortTag: "周",
            remaining: 100, remainingPercent: 99.5, resetsAt: refNow.addingTimeInterval(86_400),
            durationSeconds: 7 * 86_400, modelGroupLabel: nil,
            totalTokens: 500_000, estimatedCostUSD: 0.5, cacheSavingsUSD: 0,
            requestCount: 5, hasLocalTokenData: true, isUnthrottledCompanion: false
        )
        try check(lowUseWin.estimatedFullTokens == nil && lowUseWin.estimatedFullCostUSD == nil, "below 1% used suppresses noisy full-cycle extrapolation")

        let lowReqWin = WindowUsageAttribution(
            id: "codex:lowreq", appID: .codex, windowLabel: "周限额", shortTag: "周",
            remaining: 95, remainingPercent: 95.0, resetsAt: refNow.addingTimeInterval(86_400),
            durationSeconds: 7 * 86_400, modelGroupLabel: nil,
            totalTokens: 500_000, estimatedCostUSD: 0.5, cacheSavingsUSD: 0,
            requestCount: 2, hasLocalTokenData: true, isUnthrottledCompanion: false
        )
        try check(lowReqWin.estimatedFullTokens == nil, "fewer than 3 requests suppresses noisy extrapolation")

        let compWin = WindowUsageAttribution(
            id: "codex:companion-5h", appID: .codex, windowLabel: "5 小时限额", shortTag: "5h",
            remaining: 100, remainingPercent: 100.0, resetsAt: nil,
            durationSeconds: 5 * 3_600, modelGroupLabel: nil,
            totalTokens: 3_500_000, estimatedCostUSD: 1.56, cacheSavingsUSD: 0,
            requestCount: 8, hasLocalTokenData: true, isUnthrottledCompanion: true
        )
        try check(compWin.estimatedFullTokens == nil && compWin.estimatedFullCostUSD == nil, "unthrottled Pro companion never extrapolates 100% cap")

        // 8. Floating rail bottom panel button geometry & hit testing
        let panelLayout = FloatingPlacement.multiAppLayout(
            slots: [RailSlotSpec(hasSpeed: true, hasDualQuota: false), RailSlotSpec(hasSpeed: true, hasDualQuota: true)],
            attached: false, hasPager: true, hasTopPin: true, hasPanelButton: true
        )
        try check(panelLayout.bottomDividerY != nil && panelLayout.bottomPanelButtonTop != nil && panelLayout.pagerTopY != nil, "layout computes bottom panel button & pager coordinates")
        try check(FloatingPlacement.isBottomPanelButtonHit(atYFromTop: panelLayout.bottomPanelButtonTop! + 8.0, layout: panelLayout), "hit-tests bottom panel button")
        try check(!FloatingPlacement.isBottomPanelButtonHit(atYFromTop: panelLayout.slots[0].ringCenterY, layout: panelLayout), "app slot does not trigger panel button")
        try check(FloatingPlacement.isPagerHit(atYFromTop: panelLayout.pagerTopY! + 8.0, layout: panelLayout), "pager region stays cleanly above panel button")
        try check(!FloatingPlacement.isPagerHit(atYFromTop: panelLayout.bottomPanelButtonTop! + 8.0, layout: panelLayout), "panel button does not trigger pager")

        // 9. WAL-mode SQLite DB without -shm opens cleanly in read-only mode
        #if canImport(SQLite3)
        let walDBURL = tmpDir.appendingPathComponent("wal-only.db")
        var setupDB: OpaquePointer?
        if sqlite3_open_v2(walDBURL.path, &setupDB, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK, let setupDB {
            sqlite3_exec(setupDB, "PRAGMA journal_mode=WAL; CREATE TABLE t(id INTEGER PRIMARY KEY); INSERT INTO t VALUES (1); PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
            sqlite3_close(setupDB)
            try? FileManager.default.removeItem(atPath: walDBURL.path + "-shm")
            try? FileManager.default.removeItem(atPath: walDBURL.path + "-wal")
            let opened = UsageBillingCollector.openSQLiteReadOnly(at: walDBURL)
            try check(opened != nil, "WAL-mode SQLite DB without -shm opens via immutable read-only URI")
            if let opened {
                sqlite3_close(opened.db)
                if let dir = opened.cleanupDir { try? FileManager.default.removeItem(at: dir) }
            }
            try check(!FileManager.default.fileExists(atPath: walDBURL.path + "-shm"), "read-only open creates zero sidecar -shm files")
        }
        #endif

        // 10. Daily estimated weekly quota recording, backfill, cycle-reset merge & cut/raise shift detection
        let now = Date(timeIntervalSince1970: 1_798_360_000) // 2026-12-27
        let dayMinus6 = now.addingTimeInterval(-6 * 86_400)
        let dayMinus5 = now.addingTimeInterval(-5 * 86_400)
        let dayMinus1 = now.addingTimeInterval(-1 * 86_400)
        let cycle1Reset = now.addingTimeInterval(-2 * 86_400)
        let cycle2Reset = now.addingTimeInterval(5 * 86_400)

        let liveWeeklyAttr = WindowUsageAttribution(
            id: "codex:codex-primary-10080",
            appID: .codex,
            windowLabel: "周限额",
            shortTag: "周",
            remaining: 70,
            remainingPercent: 70.0,
            resetsAt: cycle2Reset,
            durationSeconds: 7 * 86_400,
            modelGroupLabel: nil,
            totalTokens: 78_000_000,
            estimatedCostUSD: 156.0,
            cacheSavingsUSD: 20.0,
            requestCount: 60,
            hasLocalTokenData: true
        )
        let live5hAttr = WindowUsageAttribution(
            id: "codex:5h",
            appID: .codex,
            windowLabel: "5 小时限额",
            shortTag: "5h",
            remaining: 80,
            remainingPercent: 80.0,
            resetsAt: now.addingTimeInterval(3600),
            durationSeconds: 5 * 3_600,
            modelGroupLabel: nil,
            totalTokens: 5_000_000,
            estimatedCostUSD: 10.0,
            cacheSavingsUSD: 1.0,
            requestCount: 12,
            hasLocalTokenData: true
        )
        let extractedLive = UsageBillingAggregator.extractLiveDailyWeeklyRecords(
            attributions: [liveWeeklyAttr, live5hAttr, compWin],
            detectedPlans: [.codex: "ChatGPT Pro Lite"],
            now: now
        )
        try check(extractedLive.count == 1 && extractedLive[0].seriesKey == "codex::weekly", "only weekly non-companion windows produce daily weekly quota records")
        try check(abs(extractedLive[0].estimatedFullCostUSD - 520.0) < 0.05 && extractedLive[0].estimatedFullTokens == 260_000_000, "live daily record matches 100% extrapolated weekly quota")

        // Mid-day cycle reset protection: high-confidence pre-reset sample is preserved when new cycle only used 2%
        let preResetToday = DailyWeeklyQuotaRecord(
            dateKey: extractedLive[0].dateKey, appID: "codex", seriesKey: "codex::weekly",
            windowLabel: "周限额", modelGroupLabel: nil,
            estimatedFullTokens: 400_000_000, estimatedFullCostUSD: 800.0,
            usedTokens: 280_000_000, usedCostUSD: 560.0, usedPercent: 70.0, remainingPercent: 30.0,
            requestCount: 150, resetsAtMs: Int64(cycle1Reset.timeIntervalSince1970 * 1000.0),
            planLabel: "ChatGPT Pro Lite", hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.addingTimeInterval(-3600).timeIntervalSince1970 * 1000.0)
        )
        let noisyPostReset = DailyWeeklyQuotaRecord(
            dateKey: extractedLive[0].dateKey, appID: "codex", seriesKey: "codex::weekly",
            windowLabel: "周限额", modelGroupLabel: nil,
            estimatedFullTokens: 150_000_000, estimatedFullCostUSD: 300.0,
            usedTokens: 3_000_000, usedCostUSD: 6.0, usedPercent: 2.0, remainingPercent: 98.0,
            requestCount: 4, resetsAtMs: Int64(cycle2Reset.timeIntervalSince1970 * 1000.0),
            planLabel: "ChatGPT Pro Lite", hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.timeIntervalSince1970 * 1000.0)
        )
        let mergedNoisy = UsageBillingAggregator.mergeDailyWeeklyRecords(existing: [preResetToday], incoming: [noisyPostReset])
        try check(mergedNoisy.count == 1 && abs(mergedNoisy[0].estimatedFullCostUSD - 800.0) < 0.01, "mid-day cycle reset keeps pre-reset high-confidence sample until new cycle reaches >= 5%")
        let mergedConfident = UsageBillingAggregator.mergeDailyWeeklyRecords(existing: [preResetToday], incoming: extractedLive)
        try check(mergedConfident.count == 1 && abs(mergedConfident[0].estimatedFullCostUSD - 520.0) < 0.05, "new cycle transitions once >= 5% used")

        // Backfill from quota-history + requests + horizon & earliest-log coverage guard
        let histPts: [QuotaHistoryPoint] = [
            // Incomplete early-cycle point (cycle starts at dayMinus12, 2.5 days before earliest local log at dayMinus9.5) -> must be skipped
            QuotaHistoryPoint(
                timestampMs: Int64(now.addingTimeInterval(-8 * 86_400).timeIntervalSince1970 * 1000.0),
                appID: "codex", windowID: "codex-primary-10080", windowLabel: "周剩余额度",
                remaining: 30, remainingPercent: 30.0,
                resetsAtMs: Int64(now.addingTimeInterval(-5 * 86_400).timeIntervalSince1970 * 1000.0)
            ),
            QuotaHistoryPoint(
                timestampMs: Int64(dayMinus6.timeIntervalSince1970 * 1000.0),
                appID: "codex", windowID: "codex-primary-10080", windowLabel: "周剩余额度",
                remaining: 75, remainingPercent: 75.0,
                resetsAtMs: Int64(cycle1Reset.timeIntervalSince1970 * 1000.0)
            ),
            QuotaHistoryPoint(
                timestampMs: Int64(dayMinus5.timeIntervalSince1970 * 1000.0),
                appID: "codex", windowID: "codex-primary-10080", windowLabel: "周剩余额度",
                remaining: 50, remainingPercent: 50.0,
                resetsAtMs: Int64(cycle1Reset.timeIntervalSince1970 * 1000.0)
            ),
            // Out-of-horizon history point whose 7-day cycle starts before logHorizonStart -> must be skipped
            QuotaHistoryPoint(
                timestampMs: Int64(now.addingTimeInterval(-35 * 86_400).timeIntervalSince1970 * 1000.0),
                appID: "codex", windowID: "codex-primary-10080", windowLabel: "周剩余额度",
                remaining: 60, remainingPercent: 60.0,
                resetsAtMs: Int64(now.addingTimeInterval(-33 * 86_400).timeIntervalSince1970 * 1000.0)
            )
        ]
        var backfillReqs: [UsageRequestEvent] = [
            // Anchor local log earlier than cycle1's windowStart (now - 9d), but after incomplete cycle's windowStart (now - 12d)
            UsageRequestEvent(
                id: "bf-anchor", appID: .codex, timestamp: now.addingTimeInterval(-9.5 * 86_400),
                modelName: "gpt-5.4", projectLabel: "p",
                uncachedInputTokens: 100_000, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 10_000,
                reasoningTokens: 0, durationSeconds: nil, tokensPerSecond: nil, status: .success, retries: 0, errorSummary: nil,
                precomputedCostUSD: 0.4, precomputedCacheSavingsUSD: 0, precomputedMatchKind: .exact
            )
        ]
        for i in 0..<12 {
            // 12 requests before dayMinus6: each costs $16.6667 -> $200 total at 25% used => $800 full weekly
            backfillReqs.append(UsageRequestEvent(
                id: "bf-a-\(i)", appID: .codex, timestamp: dayMinus6.addingTimeInterval(-Double(i + 1) * 600),
                modelName: "gpt-5.4", projectLabel: "p",
                uncachedInputTokens: 4_000_000, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 619_048,
                reasoningTokens: 0, durationSeconds: nil, tokensPerSecond: nil, status: .success, retries: 0, errorSummary: nil,
                precomputedCostUSD: 200.0 / 12.0, precomputedCacheSavingsUSD: 0, precomputedMatchKind: .exact
            ))
            // 12 more requests before dayMinus5: +$210 -> $410 total at 50% used => $820 full weekly
            backfillReqs.append(UsageRequestEvent(
                id: "bf-b-\(i)", appID: .codex, timestamp: dayMinus5.addingTimeInterval(-Double(i + 1) * 600),
                modelName: "gpt-5.4", projectLabel: "p",
                uncachedInputTokens: 4_000_000, cachedInputTokens: 0, cacheWriteTokens: 0, outputTokens: 650_000,
                reasoningTokens: 0, durationSeconds: nil, tokensPerSecond: nil, status: .success, retries: 0, errorSummary: nil,
                precomputedCostUSD: 210.0 / 12.0, precomputedCacheSavingsUSD: 0, precomputedMatchKind: .exact
            ))
        }
        let backfilled = UsageBillingAggregator.backfillDailyWeeklyRecords(
            quotaHistory: histPts,
            requests: backfillReqs,
            rules: ModelPriceRule.defaultRules,
            detectedPlans: [.codex: "ChatGPT Pro Lite"],
            existingPersisted: extractedLive,
            logHorizonStart: now.addingTimeInterval(-38 * 86_400),
            now: now
        )
        try check(backfilled.count == 2, "backfills two fully-covered days and skips both incomplete-early-log and out-of-horizon cycles")
        try check(abs(backfilled[0].estimatedFullCostUSD - 800.0) < 0.5 && abs(backfilled[1].estimatedFullCostUSD - 820.0) < 0.5, "backfill accurately reconstructs historical daily full weekly estimates")
        try check(backfilled[0].dominantModelKey == "gpt-5.4" && (backfilled[0].dominantModelShare ?? 0) >= 0.99, "backfill captures dominant model and share")

        // Store persistence + stale backfill reconciliation + cut detection + low-confidence & model-mix-shift suppression
        let staleBadBackfill = DailyWeeklyQuotaRecord(
            dateKey: UsageBillingAggregator.dayKey(for: now.addingTimeInterval(-8 * 86_400)),
            appID: "codex", seriesKey: "codex::weekly", windowLabel: "周限额", modelGroupLabel: nil,
            estimatedFullTokens: 100_000_000, estimatedFullCostUSD: 102.63,
            usedTokens: 70_000_000, usedCostUSD: 71.84, usedPercent: 70.0, remainingPercent: 30.0,
            requestCount: 50, resetsAtMs: Int64(now.addingTimeInterval(-5 * 86_400).timeIntervalSince1970 * 1000.0),
            planLabel: "ChatGPT Pro Lite", hasFallbackPricing: false, sampleSource: "backfill",
            recordedAtMs: Int64(now.addingTimeInterval(-8 * 86_400).timeIntervalSince1970 * 1000.0)
        )
        let dailyStoreURL = tmpDir.appendingPathComponent("daily-weekly-quota.json")
        let dailyStore = DailyWeeklyQuotaStore(fileURL: dailyStoreURL)
        _ = dailyStore.upsert([staleBadBackfill] + backfilled + extractedLive, now: now)
        _ = dailyStore.reconcile(
            liveIncoming: extractedLive,
            backfillIncoming: backfilled,
            quotaHistory: histPts,
            earliestAppLogByApp: [.codex: now.addingTimeInterval(-9.5 * 86_400)],
            now: now
        )
        let reloadedDaily = DailyWeeklyQuotaStore(fileURL: dailyStoreURL).loadAll(now: now)
        try check(reloadedDaily.count == 3 && !reloadedDaily.contains(where: { abs($0.estimatedFullCostUSD - 102.63) < 0.1 }), "reconcile purges stale incomplete-cycle backfill while keeping valid records")
        let seriesCut = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(records: reloadedDaily, appID: .codex)
        try check(seriesCut.count == 1 && seriesCut[0].status == .cut, "flags -35.8% drop vs $810 baseline as .cut")
        try check(seriesCut[0].points.last?.isNewCycle == true && (seriesCut[0].vsPreviousCycleCostPct ?? 0) < -30.0, "marks new weekly cycle boundary and computes vsPreviousCycleCostPct")

        let lowConfDay = DailyWeeklyQuotaRecord(
            dateKey: UsageBillingAggregator.dayKey(for: dayMinus1), appID: "codex", seriesKey: "codex::weekly",
            windowLabel: "周限额", modelGroupLabel: nil,
            estimatedFullTokens: 100_000_000, estimatedFullCostUSD: 508.65,
            usedTokens: 7_000_000, usedCostUSD: 35.6, usedPercent: 7.0, remainingPercent: 93.0,
            requestCount: 40, resetsAtMs: Int64(cycle2Reset.timeIntervalSince1970 * 1000.0),
            planLabel: "ChatGPT Pro Lite", hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(dayMinus1.timeIntervalSince1970 * 1000.0)
        )
        let seriesLow = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(records: backfilled + [lowConfDay], appID: .codex)
        try check(seriesLow.count == 1 && seriesLow[0].status == .lowConfidence && (lowConfDay.roundingUncertaintyPct ?? 0) > 6.0, "suppresses alarm when latest day usedPercent < 10% and computes integer rounding uncertainty")

        // Exact matching for renamed Antigravity Gemini models (Gemini Neon / Carbon / Helium) + model-mix-shift suppression
        let neonRes = ModelPricingEngine.resolve(for: "Gemini Neon (XHigh)", rules: ModelPriceRule.defaultRules)
        let carbonRes = ModelPricingEngine.resolve(for: "Gemini Carbon (High)", rules: ModelPriceRule.defaultRules)
        let heliumRes = ModelPricingEngine.resolve(for: "Gemini Helium (High)", rules: ModelPriceRule.defaultRules)
        try check(neonRes.matchKind == .exact && neonRes.rule.id == "gemini-neon" && abs(neonRes.rule.inputPerMillion - 3.0) < 1e-6, "Gemini Neon matches exact official pricing")
        try check(carbonRes.matchKind == .exact && carbonRes.rule.id == "gemini-carbon" && abs(carbonRes.rule.inputPerMillion - 4.0) < 1e-6, "Gemini Carbon matches exact official pricing")
        try check(heliumRes.matchKind == .exact && heliumRes.rule.id == "gemini-helium" && abs(heliumRes.rule.inputPerMillion - 1.5) < 1e-6, "Gemini Helium matches exact official pricing")

        let agyCarbonDay = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-23", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 1_200_000_000, estimatedFullCostUSD: 800.0,
            usedTokens: 540_000_000, usedCostUSD: 360.0, usedPercent: 45.0, remainingPercent: 55.0,
            requestCount: 200, resetsAtMs: Int64(cycle1Reset.timeIntervalSince1970 * 1000.0),
            planLabel: nil, hasFallbackPricing: false, sampleSource: "backfill",
            recordedAtMs: Int64(dayMinus5.timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Carbon", dominantModelKey: "gemini-carbon", dominantModelShare: 0.75
        )
        let agyNeonDay1 = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-27", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 5_000_000_000, estimatedFullCostUSD: 1860.0,
            usedTokens: 525_000_000, usedCostUSD: 195.3, usedPercent: 10.5, remainingPercent: 89.5,
            requestCount: 1500, resetsAtMs: Int64(cycle2Reset.timeIntervalSince1970 * 1000.0),
            planLabel: nil, hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Neon", dominantModelKey: "gemini-neon", dominantModelShare: 0.89
        )
        let agyShift = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(records: [agyCarbonDay, agyNeonDay1], appID: .antigravity)
        try check(agyShift.count == 1 && agyShift[0].status == .modelMixShift && !agyShift[0].baselineMatchedSameModel, "switching from Carbon baseline to Neon suppresses false .raised alarm as .modelMixShift")

        let agyNeonDay2Cut = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-28", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 3_500_000_000, estimatedFullCostUSD: 1300.0,
            usedTokens: 700_000_000, usedCostUSD: 260.0, usedPercent: 20.0, remainingPercent: 80.0,
            requestCount: 2200, resetsAtMs: Int64(cycle2Reset.timeIntervalSince1970 * 1000.0),
            planLabel: nil, hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.addingTimeInterval(86_400).timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Neon", dominantModelKey: "gemini-neon", dominantModelShare: 0.90
        )
        let agySameModelCut = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(records: [agyCarbonDay, agyNeonDay1, agyNeonDay2Cut], appID: .antigravity)
        try check(agySameModelCut.count == 1 && agySameModelCut[0].baselineMatchedSameModel && agySameModelCut[0].status == .cut, "once same-model high-confidence baseline exists, Neon vs Neon drop accurately triggers .cut")

        let unverifiedDay = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-27", appID: "codex", seriesKey: "codex::weekly",
            windowLabel: "周限额", modelGroupLabel: nil,
            estimatedFullTokens: 200_000_000, estimatedFullCostUSD: 400.0,
            usedTokens: 60_000_000, usedCostUSD: 120.0, usedPercent: 30.0, remainingPercent: 70.0,
            requestCount: 80, resetsAtMs: Int64(cycle2Reset.timeIntervalSince1970 * 1000.0),
            planLabel: "ChatGPT Pro Lite", hasFallbackPricing: true, sampleSource: "live",
            recordedAtMs: Int64(now.timeIntervalSince1970 * 1000.0)
        )
        let seriesUnverified = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(records: backfilled + [unverifiedDay], appID: .codex)
        try check(seriesUnverified.count == 1 && seriesUnverified[0].status == .unverifiedPricing, "fallback pricing suppresses false cut alarm as .unverifiedPricing")

        // Multi-model shared pool capacity solver (Plan A):
        // True capacities: Carbon = $750 (1.3B tok), Neon = $2300 (6.8B tok).
        // Day 1 (cycle 1): 40% used on pure Carbon ($300) -> raw full $750
        // Day 2 (cycle 2): 13% used ($229 Neon + $23.4 Carbon = $252.4, Neon 90.7%) -> raw full $1941.5
        // Day 3 (cycle 2): user switches to Carbon -> 32.5% used ($266 Neon + $157.5 Carbon = $423.5, Neon still 62.8% >= 55%!) -> raw full drops -32.9% to $1303.1
        let c1Rst = Int64(cycle1Reset.timeIntervalSince1970 * 1000.0)
        let c2Rst = Int64(cycle2Reset.timeIntervalSince1970 * 1000.0)
        let pureCarbonRec = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-24", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 1_300_000_000, estimatedFullCostUSD: 750.0,
            usedTokens: 520_000_000, usedCostUSD: 300.0, usedPercent: 40.0, remainingPercent: 60.0,
            requestCount: 600, resetsAtMs: c1Rst, planLabel: nil, hasFallbackPricing: false, sampleSource: "backfill",
            recordedAtMs: Int64(dayMinus5.timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Carbon", dominantModelKey: "gemini-carbon", dominantModelShare: 1.0,
            modelSlices: [
                QuotaModelUsageSlice(modelKey: "gemini-carbon", modelName: "Gemini Carbon", usedTokens: 520_000_000, usedCostUSD: 300.0, requestCount: 600, share: 1.0)
            ]
        )
        let mostlyNeonRec = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-27", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 5_560_000_000, estimatedFullCostUSD: 1941.5,
            usedTokens: 722_800_000, usedCostUSD: 252.4, usedPercent: 13.0, remainingPercent: 87.0,
            requestCount: 2800, resetsAtMs: c2Rst, planLabel: nil, hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(dayMinus1.timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Neon", dominantModelKey: "gemini-neon", dominantModelShare: 0.91,
            modelSlices: [
                QuotaModelUsageSlice(modelKey: "gemini-neon", modelName: "Gemini Neon", usedTokens: 677_000_000, usedCostUSD: 229.0, requestCount: 2600, share: 0.9073),
                QuotaModelUsageSlice(modelKey: "gemini-carbon", modelName: "Gemini Carbon", usedTokens: 45_800_000, usedCostUSD: 23.4, requestCount: 200, share: 0.0927)
            ]
        )
        let mixedSwitchBackRec = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-28", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 3_180_000_000, estimatedFullCostUSD: 1303.1,
            usedTokens: 1_033_500_000, usedCostUSD: 423.5, usedPercent: 32.5, remainingPercent: 67.5,
            requestCount: 4100, resetsAtMs: c2Rst, planLabel: nil, hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Neon", dominantModelKey: "gemini-neon", dominantModelShare: 0.63,
            modelSlices: [
                QuotaModelUsageSlice(modelKey: "gemini-neon", modelName: "Gemini Neon", usedTokens: 786_000_000, usedCostUSD: 266.0, requestCount: 3000, share: 0.6281),
                QuotaModelUsageSlice(modelKey: "gemini-carbon", modelName: "Gemini Carbon", usedTokens: 247_500_000, usedCostUSD: 157.5, requestCount: 1100, share: 0.3719)
            ]
        )
        let multiStable = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(
            records: [pureCarbonRec, mostlyNeonRec, mixedSwitchBackRec],
            appID: .antigravity
        )
        try check(multiStable.count == 1 && multiStable[0].status == .stable, "switching from Neon back to Carbon (63% Neon / 37% Carbon) solves per-model weights and reports .stable instead of false -33% cut")
        try check(abs(multiStable[0].vsBaselineCostPct ?? 99.0) < 6.0, "normalized vsBaselineCostPct stays within ±6% despite -32.9% raw mixed USD drop")
        try check(multiStable[0].points.last?.marginalModelKey == "gemini-carbon", "detects Gemini Carbon as latest intra-cycle marginal active model")
        try check(multiStable[0].calibratedModels.count == 2, "calibrates independent 100% capacities for both Carbon and Neon")
        let carbonRuler = multiStable[0].resolvedView(selectedReferenceModelKey: "gemini-carbon")
        let neonRuler = multiStable[0].resolvedView(selectedReferenceModelKey: "gemini-neon")
        try check((carbonRuler.latestCostUSD ?? 0) > 680 && (carbonRuler.latestCostUSD ?? 0) < 820, "Carbon ruler normalizes mixed day to ~$750 Carbon scale")
        try check((neonRuler.latestCostUSD ?? 0) > 2050 && (neonRuler.latestCostUSD ?? 0) < 2550, "Neon ruler normalizes mixed day to ~$2300 Neon scale")

        // True quota cut during a multi-model mix must STILL be caught as .cut
        let c3Rst = c2Rst + 7 * 86_400 * 1000
        let trueMixedCutRec = DailyWeeklyQuotaRecord(
            dateKey: "2027-01-03", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 1_100_000_000, estimatedFullCostUSD: 662.5,
            usedTokens: 440_000_000, usedCostUSD: 265.0, usedPercent: 40.0, remainingPercent: 60.0,
            requestCount: 1500, resetsAtMs: c3Rst, planLabel: nil, hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.addingTimeInterval(6 * 86_400).timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Carbon", dominantModelKey: "gemini-carbon", dominantModelShare: 0.57,
            modelSlices: [
                // Expected burn = 150 / 750 (20%) + 115 / 2300 (5%) = 25%, but actual usedPercent = 40% => -37.5% cut!
                QuotaModelUsageSlice(modelKey: "gemini-carbon", modelName: "Gemini Carbon", usedTokens: 260_000_000, usedCostUSD: 150.0, requestCount: 800, share: 0.566),
                QuotaModelUsageSlice(modelKey: "gemini-neon", modelName: "Gemini Neon", usedTokens: 180_000_000, usedCostUSD: 115.0, requestCount: 700, share: 0.434)
            ]
        )
        let multiTrueCut = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(
            records: [pureCarbonRec, mostlyNeonRec, mixedSwitchBackRec, trueMixedCutRec],
            appID: .antigravity
        )
        try check(multiTrueCut.count == 1 && multiTrueCut[0].status == .cut && (multiTrueCut[0].vsBaselineCostPct ?? 0) <= -30.0, "detects genuine -37.5% pool cut even on a 57%/43% multi-model mixed day")

        // Brand-new install with no prior Carbon baseline switching intra-cycle to uncalibrated Argon -> suppresses false cut as .modelMixShift
        let uncalSwitchRec = DailyWeeklyQuotaRecord(
            dateKey: "2026-12-28", appID: "antigravity", seriesKey: "antigravity::gemini",
            windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 3_000_000_000, estimatedFullCostUSD: 1250.0,
            usedTokens: 900_000_000, usedCostUSD: 375.0, usedPercent: 30.0, remainingPercent: 70.0,
            requestCount: 3500, resetsAtMs: c2Rst, planLabel: nil, hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Neon", dominantModelKey: "gemini-neon", dominantModelShare: 0.61,
            modelSlices: [
                QuotaModelUsageSlice(modelKey: "gemini-neon", modelName: "Gemini Neon", usedTokens: 677_000_000, usedCostUSD: 229.0, requestCount: 2600, share: 0.6107),
                QuotaModelUsageSlice(modelKey: "gemini-argon", modelName: "Gemini Argon", usedTokens: 223_000_000, usedCostUSD: 146.0, requestCount: 900, share: 0.3893)
            ]
        )
        let uncalSwitchSummary = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(
            records: [mostlyNeonRec, uncalSwitchRec],
            appID: .antigravity
        )
        try check(uncalSwitchSummary.count == 1 && uncalSwitchSummary[0].status == .modelMixShift, "intra-cycle switch to uncalibrated model (39% Argon) suppresses false cut alarm as .modelMixShift")

        // WindowUsageAttribution active-model projection for shared 5h / weekly windows across apps (Codex / Antigravity / Claude)
        let shared5hAttr = WindowUsageAttribution(
            id: "codex:5h", appID: .codex, windowLabel: "5 小时限额", shortTag: "5h",
            remaining: 50, remainingPercent: 50.0, resetsAt: now.addingTimeInterval(2 * 3600), durationSeconds: 5 * 3600,
            modelGroupLabel: nil, totalTokens: 120_000_000, estimatedCostUSD: 170.0, cacheSavingsUSD: 0, requestCount: 90,
            hasLocalTokenData: true,
            dominantModel: "GPT-5.4", dominantModelKey: "gpt-5.4", dominantModelShare: 0.65,
            modelSlices: [
                // Expected burn = 110 / 440 (25%) + 60 / 240 (25%) = 50% == actual 50% used!
                QuotaModelUsageSlice(modelKey: "gpt-5.4", modelName: "GPT-5.4", usedTokens: 90_000_000, usedCostUSD: 110.0, requestCount: 60, share: 0.647),
                QuotaModelUsageSlice(modelKey: "gpt-6.3-astra", modelName: "GPT-6.3 Astra", usedTokens: 30_000_000, usedCostUSD: 60.0, requestCount: 30, share: 0.353)
            ],
            modelCapacities: [
                ModelQuotaCapacityEstimate(modelKey: "gpt-5.4", modelName: "GPT-5.4", estimatedFullCostUSD: 440.0, estimatedFullTokens: 360_000_000, observedQuotaBurn: 0.50, isCalibrated: true),
                ModelQuotaCapacityEstimate(modelKey: "gpt-6.3-astra", modelName: "GPT-6.3 Astra", estimatedFullCostUSD: 240.0, estimatedFullTokens: 120_000_000, observedQuotaBurn: 0.40, isCalibrated: true)
            ],
            activeModelName: "GPT-6.3 Astra", activeModelKey: "gpt-6.3-astra"
        )
        try check(shared5hAttr.hasMultiModelCalibration, "shared 5h window activates multi-model active projection")
        try check(abs((shared5hAttr.activeModelFullCostUSD ?? 0) - 240.0) < 1.0 && abs((shared5hAttr.activeModelRemainingCostUSD ?? 0) - 120.0) < 1.0, "active model remaining capacity accurately reflects 50% of Astra ($120) instead of inflated mixed average ($170)")

        // Mid-cycle quota refill WITHOUT resetsAt changing ("日期没变，额度加满", e.g. Gemini 60.7% -> 100% with same resetsAt)
        // vs early full reset WITH resetsAt advancing ("日期额度都重置了", e.g. GPT/Codex 63% -> 100% and resetsAt -> now + 7d)
        let fixedCycleReset = now.addingTimeInterval(3 * 86_400) // e.g. 01-01 09:13
        let fixedCycleResetMs = Int64((fixedCycleReset.timeIntervalSince1970 * 1000.0).rounded())
        let refillPreTime = now.addingTimeInterval(-3 * 3600)    // 06:05: rem = 60.7%
        let refillAtTime = now.addingTimeInterval(-2 * 3600)     // 07:08: rem = 100.0% (resetsAt UNCHANGED!)
        let refillObsTime = now                                  // 09:21: rem = 97.5% (2.5% used since 07:08)
        let refillHist: [QuotaHistoryPoint] = [
            QuotaHistoryPoint(timestampMs: Int64(now.addingTimeInterval(-2 * 86_400).timeIntervalSince1970 * 1000.0), appID: "antigravity", windowID: "Gemini-gemini-weekly-604800", windowLabel: "Gemini 周剩余", remaining: 87, remainingPercent: 87.0, resetsAtMs: fixedCycleResetMs),
            QuotaHistoryPoint(timestampMs: Int64(refillPreTime.timeIntervalSince1970 * 1000.0), appID: "antigravity", windowID: "Gemini-gemini-weekly-604800", windowLabel: "Gemini 周剩余", remaining: 61, remainingPercent: 60.7, resetsAtMs: fixedCycleResetMs),
            QuotaHistoryPoint(timestampMs: Int64(refillAtTime.timeIntervalSince1970 * 1000.0), appID: "antigravity", windowID: "Gemini-gemini-weekly-604800", windowLabel: "Gemini 周剩余", remaining: 100, remainingPercent: 100.0, resetsAtMs: fixedCycleResetMs),
            QuotaHistoryPoint(timestampMs: Int64(refillObsTime.timeIntervalSince1970 * 1000.0), appID: "antigravity", windowID: "Gemini-gemini-weekly-604800", windowLabel: "Gemini 周剩余", remaining: 98, remainingPercent: 97.5, resetsAtMs: fixedCycleResetMs)
        ]
        // Pre-refill requests ($475 across 20 events before 07:08) + Post-refill requests ($17.50 across 5 events after 07:08)
        // Carbon pricing: input $1.25/M, output $10.0/M => 1.75M output tokens = $17.50; 47.5M output tokens = $475.0
        var refillReqs: [UsageRequestEvent] = []
        for i in 0..<20 {
            refillReqs.append(UsageRequestEvent(
                id: "pre-refill-\(i)", appID: .antigravity,
                timestamp: now.addingTimeInterval(-30 * 3600 + Double(i) * 600),
                modelName: "Gemini Carbon", projectLabel: nil,
                uncachedInputTokens: 0, cachedInputTokens: 0, cacheWriteTokens: 0,
                outputTokens: 1_187_500, reasoningTokens: 0, durationSeconds: 2.0,
                tokensPerSecond: nil, status: .success, retries: 0, errorSummary: nil
            ))
        }
        for i in 0..<5 {
            refillReqs.append(UsageRequestEvent(
                id: "post-refill-\(i)", appID: .antigravity,
                timestamp: refillAtTime.addingTimeInterval(1800 + Double(i) * 600),
                modelName: "Gemini Carbon", projectLabel: nil,
                uncachedInputTokens: 0, cachedInputTokens: 0, cacheWriteTokens: 0,
                outputTokens: 175_000, reasoningTokens: 0, durationSeconds: 1.5,
                tokensPerSecond: nil, status: .success, retries: 0, errorSummary: nil
            ))
        }
        let refillBaseSnap = UsageBillingSnapshot(
            updatedAt: refillObsTime, isScanning: false,
            requests: refillReqs, errors: [], quotaHistory: refillHist,
            detectedPlans: [.antigravity: "Google AI Ultra"],
            pricingRules: ModelPriceRule.defaultRules,
            requestsByApp: [.antigravity: refillReqs]
        )
        let agyRefillLiveQuota = AppQuotaSnapshot(
            id: .antigravity, isOpen: true, quotaState: .ready, readMode: .auto,
            windows: [QuotaWindow(id: "Gemini-gemini-weekly-604800", label: "Gemini 周剩余", remaining: 98, remainingPercent: 97.5, reset: fixedCycleReset, group: "Gemini")],
            sourceLabel: "agy CLI", notice: nil, hasStoredCredential: false, updatedAt: refillObsTime
        )
        let refillSummaries = UsageBillingAggregator.buildAppSummaries(
            snapshot: refillBaseSnap,
            quotaSnapshots: [.antigravity: agyRefillLiveQuota],
            appOrder: [.antigravity],
            now: refillObsTime
        )
        let refillWin = refillSummaries[0].windowAttributions[0]
        try check(refillWin.requestCount == 5 && abs(refillWin.estimatedCostUSD - 17.50) < 0.05, "same-date quota refill counts only post-refill requests ($17.50 / 5 reqs) instead of pre-refill $492.50")
        try check(abs((refillWin.estimatedFullCostUSD ?? 0) - 700.0) < 1.0, "same-date quota refill estimates ~$700 full weekly capacity instead of inflated $19,700")

        // Self-healing of pre-existing poisoned live record ($19,657 / 25 reqs) in reconcileDailyWeeklyRecords
        let preRefillDayRec = DailyWeeklyQuotaRecord(
            dateKey: UsageBillingAggregator.dayKey(for: now.addingTimeInterval(-86_400)),
            appID: "antigravity", seriesKey: "antigravity::gemini", windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini 模型",
            estimatedFullTokens: 1_200_000_000, estimatedFullCostUSD: 714.0,
            usedTokens: 47_500_000, usedCostUSD: 280.6, usedPercent: 39.3, remainingPercent: 60.7,
            requestCount: 20, resetsAtMs: fixedCycleResetMs, planLabel: "Google AI Ultra", hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(now.addingTimeInterval(-86_400).timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Carbon", dominantModelKey: "gemini-carbon", dominantModelShare: 1.0
        )
        let poisonedTodayRec = DailyWeeklyQuotaRecord(
            dateKey: UsageBillingAggregator.dayKey(for: refillObsTime),
            appID: "antigravity", seriesKey: "antigravity::gemini", windowLabel: "Gemini 模型 · 周限额", modelGroupLabel: "Gemini",
            estimatedFullTokens: 19_700_000_000, estimatedFullCostUSD: 19_700.0,
            usedTokens: 49_250_000, usedCostUSD: 492.50, usedPercent: 2.5, remainingPercent: 97.5,
            requestCount: 25, resetsAtMs: fixedCycleResetMs, planLabel: "Google AI Ultra", hasFallbackPricing: false, sampleSource: "live",
            recordedAtMs: Int64(refillObsTime.timeIntervalSince1970 * 1000.0),
            dominantModel: "Gemini Carbon", dominantModelKey: "gemini-carbon", dominantModelShare: 1.0
        )
        let healedList = UsageBillingAggregator.reconcileDailyWeeklyRecords(
            existing: [preRefillDayRec, poisonedTodayRec],
            liveIncoming: [],
            backfillIncoming: [],
            quotaHistory: refillHist,
            earliestAppLogByApp: [.antigravity: now.addingTimeInterval(-5 * 86_400)],
            requestsByApp: [.antigravity: refillReqs],
            rules: ModelPriceRule.defaultRules
        )
        let healedToday = healedList.last!
        try check(healedToday.requestCount == 5 && abs(healedToday.estimatedFullCostUSD - 700.0) < 1.0, "reconcileDailyWeeklyRecords automatically repairs refill-contaminated live record from $19,700 back to $700")
        let healedSeries = UsageBillingAggregator.buildWeeklyQuotaSeriesSummaries(
            records: healedList,
            appID: .antigravity,
            quotaHistory: refillHist,
            requests: refillReqs,
            earliestAppLog: now.addingTimeInterval(-5 * 86_400)
        )
        try check(healedSeries.count == 1 && healedSeries[0].points.last?.isQuotaRefill == true && healedSeries[0].points.last?.isNewCycle == true, "marks same-date quota refill day with isQuotaRefill=true and isNewCycle=true")

        // GPT / Codex early date+quota reset where new resetsAt - 7d slightly precedes the actual reset poll timestamp
        let codexOldRstMs = Int64(now.addingTimeInterval(5 * 86_400).timeIntervalSince1970 * 1000.0)
        let codexNewRstDate = now.addingTimeInterval(7 * 86_400 - 600) // nominalStart = now - 10min (07:23)
        let codexNewRstMs = Int64(codexNewRstDate.timeIntervalSince1970 * 1000.0)
        let codexOldPoll = now.addingTimeInterval(-300) // 07:28 (still in old cycle at 63%!)
        let codexResetPoll = now.addingTimeInterval(-120) // 07:31 (reset to 100% with new resetsAt!)
        let codexAnchor = UsageBillingAggregator.resolveEffectiveWindowCycleAnchor(
            appID: .codex,
            nominalStart: codexNewRstDate.addingTimeInterval(-7 * 86_400),
            obsTime: now,
            obsResetMs: codexNewRstMs,
            obsRemainingPercent: 98.0,
            durationSeconds: 7 * 86_400,
            modelGroupLabel: nil,
            quotaHistory: [
                QuotaHistoryPoint(timestampMs: Int64(codexOldPoll.timeIntervalSince1970 * 1000.0), appID: "codex", windowID: "codex-primary-10080", windowLabel: "周剩余额度", remaining: 63, remainingPercent: 63.0, resetsAtMs: codexOldRstMs),
                QuotaHistoryPoint(timestampMs: Int64(codexResetPoll.timeIntervalSince1970 * 1000.0), appID: "codex", windowID: "codex-primary-10080", windowLabel: "周剩余额度", remaining: 100, remainingPercent: 100.0, resetsAtMs: codexNewRstMs)
            ]
        )
        try check(codexAnchor.start >= codexResetPoll && !codexAnchor.isMidCycleRefill, "date+quota reset clamps start to actual reset transition so pre-reset requests in [nominalStart, resetPoll) do not leak in")
    }

    static func platformFeaturesTests() throws {
        // 1. Notched MacBook fullscreen & borderless fullscreen detection
        let notchedScreen = FloatingRect(x: 0, y: 0, width: 1512, height: 982)
        let nativeNotchFS = FloatingRect(x: 0, y: 33, width: 1512, height: 949)
        try check(
            HaloDisplayPolicy.isFullscreenWindowMatch(axFullScreen: true, windowRect: nativeNotchFS, targetScreenCGFrame: notchedScreen),
            "AXFullScreen=true matches notched MacBook native fullscreen below Y=33"
        )
        try check(
            !HaloDisplayPolicy.isFullscreenWindowMatch(axFullScreen: false, windowRect: nativeNotchFS, targetScreenCGFrame: notchedScreen),
            "normal maximized window under menu bar does not false-positive as fullscreen"
        )
        let borderlessFS = FloatingRect(x: 0, y: 0, width: 1512, height: 982)
        try check(
            HaloDisplayPolicy.isFullscreenWindowMatch(axFullScreen: nil, windowRect: borderlessFS, targetScreenCGFrame: notchedScreen),
            "borderless full-frame video/game window matches fullscreen fallback"
        )

        // 2. Multi-display resolution & disconnect fallback
        let primary = HaloDisplayDescriptor(id: 1, name: "Built-in", frame: FloatingRect(x: 0, y: 0, width: 1512, height: 982), visibleFrame: FloatingRect(x: 0, y: 60, width: 1512, height: 890), isPrimary: true)
        let external = HaloDisplayDescriptor(id: 2, name: "Studio Display", frame: FloatingRect(x: 1512, y: 0, width: 2560, height: 1440), visibleFrame: FloatingRect(x: 1512, y: 60, width: 2560, height: 1350), isPrimary: false)
        try check(
            HaloDisplayPolicy.resolveTargetDisplay(mode: .followMouse, preferredDisplayID: nil, mouseLocation: FloatingPoint(x: 2000, y: 500), displays: [primary, external])?.id == 2,
            "followMouse selects display containing pointer"
        )
        try check(
            HaloDisplayPolicy.resolveTargetDisplay(mode: .specificScreen, preferredDisplayID: 999, mouseLocation: FloatingPoint(x: 2000, y: 500), displays: [primary, external])?.id == 1,
            "disconnected specific display gracefully falls back to primary"
        )

        // 3. Auto-hide visibility rules
        try check(
            HaloDisplayPolicy.shouldAutoHide(mode: .autoHideOnFullscreen, isFrontmostFullscreenOnTargetScreen: true, isPointerAtRevealEdge: false, isPointerInsideRail: false, isExpandedOrPinned: false, isDragging: false),
            "hides when fullscreen active and pointer away"
        )
        try check(
            !HaloDisplayPolicy.shouldAutoHide(mode: .autoHideOnFullscreen, isFrontmostFullscreenOnTargetScreen: true, isPointerAtRevealEdge: true, isPointerInsideRail: false, isExpandedOrPinned: false, isDragging: false),
            "reveals when pointer reaches reveal edge"
        )
        try check(
            !HaloDisplayPolicy.shouldAutoHide(mode: .autoHideAlways, isFrontmostFullscreenOnTargetScreen: false, isPointerAtRevealEdge: false, isPointerInsideRail: false, isExpandedOrPinned: true, isDragging: false),
            "stays visible while expanded or pinned"
        )

        // 4. Silent login launch & onboarding rules
        try check(
            !HaloLaunchPolicy.shouldOpenControlCenterAtLaunch(openOnManualLaunch: true, silentLoginLaunch: true, isLoginItemLaunch: true, isSilentCLIArg: false),
            "login-item launch stays silent when silentLoginLaunch=true"
        )
        try check(
            HaloLaunchPolicy.shouldOpenControlCenterAtLaunch(openOnManualLaunch: true, silentLoginLaunch: true, isLoginItemLaunch: false, isSilentCLIArg: false),
            "manual launch still opens Control Center"
        )
        try check(
            !HaloLaunchPolicy.shouldPresentOnboarding(completedVersion: 0, hasExistingUserPreferences: true, isSelfTest: false),
            "existing upgrading user auto-skips onboarding"
        )
        try check(
            HaloLaunchPolicy.shouldPresentOnboarding(completedVersion: 0, hasExistingUserPreferences: false, isSelfTest: false),
            "fresh install presents onboarding once"
        )

        // 5. Focus profiles & localization
        try check(FocusProfile.presentationPrivacy.maskedCurrency("$537.58") == "$••••", "privacy mode masks USD currency")
        try check(FocusProfile.standard.maskedCurrency("$537.58") == "$537.58", "standard mode keeps USD verbatim")
        try check(FocusProfile.presentationPrivacy.maskedTaskTitle("Secret Thread", language: .en).contains("Hidden"), "privacy mode masks thread titles in EN")
        try check(HaloI18n.text("总览", en: "Overview", language: .en) == "Overview", "i18n explicit EN")
        try check(HaloI18n.text("总览", en: "Overview", language: .zhHans) == "总览", "i18n explicit ZH")

        // 6. Versioned config backup round-trip, resilient decoding & secret guard
        let backup = HaloConfigBackup(
            controlCenterTheme: "follow",
            floatingSurfaceHex: "#F8FAFC",
            appLanguage: "en",
            floatingRailStyle: FloatingRailStyle.capsule.rawValue,
            floatingDockAutoRetract: true,
            floatingAppsPerPage: 6,
            floatingRailScale: 1.25,
            floatingVisibilityMode: FloatingVisibilityMode.autoHideOnFullscreen.rawValue,
            floatingDisplayMode: FloatingDisplayMode.followMouse.rawValue,
            silentLoginLaunch: true,
            focusProfile: FocusProfile.presentationPrivacy.rawValue
        )
        let jsonData = try backup.encodedJSON()
        try check(!HaloConfigBackup.containsForbiddenSecretKeys(in: jsonData), "config export contains zero forbidden secret keys")
        let decoded = try HaloConfigBackup.decode(from: jsonData)
        try check(decoded.floatingSurfaceHex == "#F8FAFC" && decoded.floatingAppsPerPage == 6 && abs(decoded.floatingRailScale - 1.25) < 0.001 && decoded.focusProfile == "presentationPrivacy" && decoded.floatingRailStyle == "capsule" && decoded.floatingDockAutoRetract == true, "config round-trip preserves fields including rail scale")
        let partialOldJSON = Data("{\"schemaVersion\":1,\"floatingSurfaceHex\":\"#1E3A8A\"}".utf8)
        let resilient = try HaloConfigBackup.decode(from: partialOldJSON)
        try check(resilient.floatingSurfaceHex == "#1E3A8A" && resilient.floatingRailStyle == "berth" && resilient.floatingDockAutoRetract == false && abs(resilient.floatingRailScale - 1.0) < 0.001 && resilient.silentLoginLaunch == true && resilient.hotKeys.enabled == true, "partial legacy config decodes with safe defaults including 1.0 scale")
        let leakyJSON = Data("{\"oauthToken\":\"abc\"}".utf8)
        try check(HaloConfigBackup.containsForbiddenSecretKeys(in: leakyJSON), "secret key guard flags token fields")

        // 6b. Floating rail scale clamping & scaled geometry
        try check(abs(FloatingPlacement.clampRailScale(0.40) - 0.75) < 0.001, "rail scale clamps to min 75%")
        try check(abs(FloatingPlacement.clampRailScale(2.40) - 1.50) < 0.001, "rail scale clamps to max 150%")
        try check(abs(FloatingPlacement.clampRailScale(1.13) - 1.15) < 0.001, "rail scale snaps to 5% step")
        try check(FloatingPlacement.railScalePercent(1.30) == 130, "railScalePercent formats integer percentage")
        let scaledRail = FloatingPlacement.scaledRailSize(mode: .compact, attached: true, scale: 1.25)
        try check(abs(scaledRail.width - FloatingPlacement.railWidth * 1.25) < 0.01, "scaledRailSize scales width proportionally")
        let scaledW80 = FloatingPlacement.scaledCanvasWidth(scale: 0.80)
        let scaledH80 = FloatingPlacement.scaledCanvasHeight(logicalHeight: 560.0, scale: 0.80)
        let rightBubble80 = FloatingPlacement.panelFrameInCanvas(panelHeight: 300.0, panelTopOffset: 0.0, side: .right, canvasWidth: scaledW80, canvasHeight: scaledH80, scale: 0.80)
        let rightRail80 = FloatingPlacement.railFrameInCanvas(railSize: FloatingPlacement.scaledRailSize(mode: .expanded, attached: true, scale: 0.80), side: .right, canvasWidth: scaledW80, canvasHeight: scaledH80)
        try check(abs((rightRail80.minX - rightBubble80.maxX) - FloatingPlacement.railPanelGap * 0.80) < 0.01, "scaled right-edge bubble preserves exact scaled gap to rail")

        // 7. Native GitHub Releases SemVer & SHA-256 parsing
        try check(HaloUpdateLogic.isNewer("1.4.0", than: "1.3.1"), "1.4.0 > 1.3.1")
        try check(HaloUpdateLogic.isNewer("1.10.0", than: "1.9.9"), "1.10.0 > 1.9.9")
        try check(!HaloUpdateLogic.isNewer("1.3.1", than: "1.3.1"), "same version is not newer")
        let sampleRelease = """
        {
          "tag_name": "v1.4.0",
          "html_url": "https://github.com/Yueyuyu/halodock/releases/tag/v1.4.0",
          "body": "Highlights---Details",
          "assets": [
            {"name": "HaloDock-1.4.0-macOS-universal.dmg", "browser_download_url": "https://example.com/HaloDock-1.4.0-macOS-universal.dmg"},
            {"name": "SHA256SUMS.txt", "browser_download_url": "https://example.com/SHA256SUMS.txt"}
          ]
        }
        """
        let parsedRel = try HaloUpdateLogic.parseReleaseJSON(Data(sampleRelease.utf8))
        try check(parsedRel.version == "1.4.0" && parsedRel.dmgAssetName == "HaloDock-1.4.0-macOS-universal.dmg" && parsedRel.checksumsDownloadURL != nil, "parses GitHub release assets cleanly")
        let sums = """
        aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  HaloDock-1.4.0-Windows-x64-Setup.exe
        bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb  HaloDock-1.4.0-macOS-universal.dmg
        """
        try check(HaloUpdateLogic.extractExpectedSHA256(from: sums, assetName: "HaloDock-1.4.0-macOS-universal.dmg") == String(repeating: "b", count: 64), "extracts matching asset SHA-256 from SHA256SUMS.txt")
    }

    static func transportTest(executable: URL) throws {
        let queue = DispatchQueue(label: "pulse.offline.protocol")
        let first = DispatchSemaphore(value: 0), second = DispatchSemaphore(value: 0)
        var gotQuota = false, gotActive = false, firstDone = false, gotAttention = false
        let rpc = CodexRPC(queue: queue, sessions: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)) { event in
            switch event {
            case .quota(let result): gotQuota = result?.remaining == 63 && result?.reset != nil
            case .threads(let tasks):
                if tasks?.first?.state == .running { gotActive = true }
                if tasks?.first?.state == .attention { gotAttention = true; second.signal() }
            default: break
            }
            if gotActive && gotQuota && !firstDone { firstDone = true; first.signal() }
        }
        try queue.sync { try rpc.start(executable: executable) }
        defer { queue.sync { rpc.stop() } }
        try check(first.wait(timeout: .now() + 10) == .success, "child handshake + two real stdio responses")
        queue.sync { rpc.poll(force: true) }
        try check(second.wait(timeout: .now() + 10) == .success && queue.sync { gotAttention }, "second live RPC changed status")
    }
}
