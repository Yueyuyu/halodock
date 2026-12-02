import Foundation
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
            try quotaTests(); try threadTests(); try favoritesTests(); try lifecycleTests(); try telemetryTests()
            try floatingPlacementTests(); try multiAppQuotaTests()
            try transportTest(executable: URL(fileURLWithPath: CommandLine.arguments[1]))
            print("PASS weekly fields, missing/stale limits, task states, transitions, five favorites, scoped rollout, token telemetry, floating placement, multi-app quotas, real stdio transport")
        } catch { print("FAIL: " + String(describing: error)); exit(1) }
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
