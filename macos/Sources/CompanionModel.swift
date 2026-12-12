import CoreFoundation
import Foundation

typealias JSONObject = [String: Any]

enum ThreadIdentity {
    static func parse(_ raw: Any?) -> UUID? {
        guard let text = raw as? String, text.utf8.count == 36,
              let uuid = UUID(uuidString: text), uuid.uuidString.lowercased() == text.lowercased(),
              uuid.uuidString != "00000000-0000-0000-0000-000000000000" else { return nil }
        return uuid
    }

    static func deepLink(_ id: UUID) -> URL {
        // 不接收来自响应或 UI 的任意 URL，只用经过校验的 UUID 组装固定协议。
        URL(string: "codex://threads/" + id.uuidString.lowercased())!
    }
}

private func number(_ value: Any?) -> Double? {
    guard let value = value as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
          value.doubleValue.isFinite else { return nil }
    return value.doubleValue
}

struct CodexRateWindow: Equatable {
    let id: String
    let label: String
    let shortTag: String
    let durationMins: Int
    let remaining: Int
    let remainingPercent: Double
    let reset: Date?

    init(id: String, label: String, shortTag: String, durationMins: Int, remaining: Int, remainingPercent: Double? = nil, reset: Date?) {
        self.id = id
        self.label = label
        self.shortTag = shortTag
        self.durationMins = durationMins
        self.remaining = remaining
        self.remainingPercent = remainingPercent ?? Double(remaining)
        self.reset = reset
    }
}

struct WeeklyQuota: Equatable {
    let remaining: Int
    let reset: Date?
    let windows: [CodexRateWindow]

    init(remaining: Int, reset: Date?, windows: [CodexRateWindow]? = nil) {
        self.remaining = remaining
        self.reset = reset
        self.windows = windows ?? [
            CodexRateWindow(id: "codex-weekly", label: "周剩余额度", shortTag: "周", durationMins: 10080, remaining: remaining, reset: reset)
        ]
    }

    // 旧调用方明确要求周额度。状态栏与浮窗可接受经过校验的独立 5h 窗口。
    static func parse(_ result: JSONObject, now: Date = Date(), allowShortOnly: Bool = false) -> WeeklyQuota? {
        var buckets: [(String, JSONObject)] = []
        if let keyed = result["rateLimitsByLimitId"] as? [String: JSONObject] {
            for key in keyed.keys.sorted() { if let bucket = keyed[key] { buckets.append((key, bucket)) } }
        }
        if let single = result["rateLimits"] as? JSONObject { buckets.append(("", single)) }
        var best: (rank: Int, remaining: Int, reset: Date?, bucketIndex: Int)?
        for (bucketIndex, (key, bucket)) in buckets.enumerated() {
            let codex = ((bucket["limitId"] as? String) ?? key).lowercased() == "codex"
            for name in ["secondary", "primary"] {
                guard let window = bucket[name] as? JSONObject,
                      let duration = number(window["windowDurationMins"]), duration.rounded() == duration,
                      ((8640...11520).contains(duration) || (allowShortOnly && duration == 300 && (codex || (key.isEmpty && bucket["limitId"] == nil)))), let used = number(window["usedPercent"]),
                      (0...100).contains(used) else { continue }
                var reset: Date?
                if let raw = window["resetsAt"], !(raw is NSNull) {
                    guard let timestamp = number(raw), timestamp > now.timeIntervalSince1970,
                          timestamp < 253402300800 else { continue }
                    reset = Date(timeIntervalSince1970: timestamp)
                }
                let rank = (duration == 300 ? 10000 : Int(abs(duration - 10080)) * 4) + (codex ? 0 : (allowShortOnly ? 20000 : 2)) + (name == "secondary" ? 0 : 1)
                if best == nil || rank < best!.rank {
                    best = (rank, Int((100 - used).rounded()), reset, bucketIndex)
                }
            }
        }
        guard let winner = best else { return nil }

        // 从同一命中桶保留所有有效窗口（Plus 同时返回 5h + 周，Pro 仅返回周），按周期由短到长排序。
        let winningBucket = buckets[winner.bucketIndex].1
        var seenDurations: Set<Int> = []
        var parsedWindows: [CodexRateWindow] = []
        for name in ["primary", "secondary"] {
            guard let window = winningBucket[name] as? JSONObject,
                  let duration = number(window["windowDurationMins"]), duration.rounded() == duration,
                  duration >= 1, duration <= 44640,
                  let used = number(window["usedPercent"]), (0...100).contains(used) else { continue }
            var reset: Date?
            if let raw = window["resetsAt"], !(raw is NSNull) {
                guard let timestamp = number(raw), timestamp > now.timeIntervalSince1970,
                      timestamp < 253402300800 else { continue }
                reset = Date(timeIntervalSince1970: timestamp)
            }
            let mins = Int(duration)
            if seenDurations.contains(mins) { continue }
            seenDurations.insert(mins)
            let (label, shortTag) = Self.formatDuration(mins)
            let exactPct = max(0.0, min(100.0, 100.0 - used))
            parsedWindows.append(CodexRateWindow(
                id: "codex-\(name)-\(mins)",
                label: label,
                shortTag: shortTag,
                durationMins: mins,
                remaining: Int(exactPct.rounded()),
                remainingPercent: exactPct,
                reset: reset
            ))
        }
        parsedWindows.sort { $0.durationMins < $1.durationMins }
        if parsedWindows.isEmpty {
            parsedWindows = [
                CodexRateWindow(id: "codex-weekly", label: "周剩余额度", shortTag: "周", durationMins: 10080, remaining: winner.remaining, reset: winner.reset)
            ]
        }
        return WeeklyQuota(remaining: winner.remaining, reset: winner.reset, windows: parsedWindows)
    }

    private static func formatDuration(_ mins: Int) -> (String, String) {
        if (8640...11520).contains(mins) { return ("周剩余额度", "周") }
        if mins == 1440 { return ("每日剩余额度", "日") }
        if mins % 1440 == 0 { let d = mins / 1440; return ("\(d) 天剩余额度", "\(d)d") }
        if mins % 60 == 0 { let h = mins / 60; return ("\(h) 小时剩余额度", "\(h)h") }
        return ("\(mins) 分钟剩余额度", "\(mins)m")
    }
}

enum ThreadState: String {
    case running = "执行中", attention = "需要处理", completed = "已完成"
    case stopped = "已中止", idle = "空闲", unknown = "状态未知"

    var priority: Int {
        switch self { case .attention: return 0; case .running: return 1; default: return 2 }
    }
}

struct LifecycleEvent: Equatable {
    let state: ThreadState
    let date: Date
}

struct ThreadTelemetry: Equatable {
    let tokensPerSecond: Double
    let averageTokensPerSecond: Double?
    let peakTokensPerSecond: Double?
    let lastOutputTokens: Int
    let lastStepDuration: TimeInterval
    let recentSpeeds: [Double]
    let contextUsedTokens: Int?
    let contextWindowTokens: Int?
    let cachedInputTokens: Int?
    let totalInputTokens: Int?
    let reasoningOutputTokens: Int?
    let updatedAt: Date

    init(
        tokensPerSecond: Double,
        averageTokensPerSecond: Double?,
        peakTokensPerSecond: Double?,
        lastOutputTokens: Int,
        lastStepDuration: TimeInterval,
        recentSpeeds: [Double],
        contextUsedTokens: Int?,
        contextWindowTokens: Int?,
        cachedInputTokens: Int?,
        totalInputTokens: Int? = nil,
        reasoningOutputTokens: Int?,
        updatedAt: Date
    ) {
        self.tokensPerSecond = tokensPerSecond
        self.averageTokensPerSecond = averageTokensPerSecond
        self.peakTokensPerSecond = peakTokensPerSecond
        self.lastOutputTokens = lastOutputTokens
        self.lastStepDuration = lastStepDuration
        self.recentSpeeds = recentSpeeds
        self.contextUsedTokens = contextUsedTokens
        self.contextWindowTokens = contextWindowTokens
        self.cachedInputTokens = cachedInputTokens
        self.totalInputTokens = totalInputTokens
        self.reasoningOutputTokens = reasoningOutputTokens
        self.updatedAt = updatedAt
    }

    var contextUsageRatio: Double? {
        guard let used = contextUsedTokens, let window = contextWindowTokens, window > 0, used >= 0 else { return nil }
        return min(1.0, Double(used) / Double(window))
    }

    var cacheHitRatio: Double? {
        let denom = totalInputTokens ?? contextUsedTokens
        guard let denom, let cached = cachedInputTokens, denom > 0, cached >= 0 else { return nil }
        return min(1.0, Double(cached) / Double(denom))
    }
}

struct RolloutObservation: Equatable {
    let event: LifecycleEvent?
    let telemetry: ThreadTelemetry?

    static let empty = RolloutObservation(event: nil, telemetry: nil)
}

struct CompanionThread: Identifiable {
    let id: UUID
    let title: String
    let state: ThreadState
    let activity: Date
    let telemetry: ThreadTelemetry?

    init(id: UUID, title: String, state: ThreadState, activity: Date, telemetry: ThreadTelemetry? = nil) {
        self.id = id
        self.title = title
        self.state = state
        self.activity = activity
        self.telemetry = telemetry
    }

    static func fallbackTitle(_ id: UUID) -> String {
        "对话 · " + String(id.uuidString.suffix(8)).lowercased()
    }

    static func parseList(_ result: JSONObject, now: Date = Date(),
                          lifecycle: (UUID, String) -> LifecycleEvent? = { _, _ in nil }) -> [CompanionThread]? {
        parseList(result, now: now, observe: { id, path in
            RolloutObservation(event: lifecycle(id, path), telemetry: nil)
        })
    }

    static func parseList(_ result: JSONObject, now: Date = Date(),
                          observe: (UUID, String) -> RolloutObservation) -> [CompanionThread]? {
        guard let rows = result["data"] as? [JSONObject] else { return nil }
        var seen: Set<UUID> = []
        var threads: [CompanionThread] = []
        for row in rows.prefix(80) {
            guard let id = ThreadIdentity.parse(row["id"]), !seen.contains(id),
                  row["ephemeral"] as? Bool != true,
                  row["threadSource"] as? String != "memory_consolidation",
                  (row["source"] as? JSONObject)?["subAgent"] == nil else { continue }
            seen.insert(id)
            let updated = Date(timeIntervalSince1970: number(row["updatedAt"]) ?? 0)
            let status = row["status"] as? JSONObject
            let kind = status?["type"] as? String
            let flags = status?["activeFlags"] as? [String] ?? []
            var activity = updated
            let observed: RolloutObservation
            if now.timeIntervalSince(updated) <= 7 * 86400, let path = row["path"] as? String {
                observed = observe(id, path)
            } else {
                observed = .empty
            }
            let state: ThreadState
            if kind == "systemError" || (kind == "active" && (flags.contains("waitingOnApproval") || flags.contains("waitingOnUserInput"))) {
                state = .attention
            } else if kind == "active" {
                state = .running
            } else if let event = observed.event, event.date <= now.addingTimeInterval(60),
                      event.state != .running || now.timeIntervalSince(event.date) <= 12 * 3600 {
                state = event.state
                activity = event.date
            } else {
                // 独立 app-server 返回 notLoaded 很常见；空闲、未加载和被截断都不是完成证据。
                state = kind == "idle" ? .idle : .unknown
            }
            let name = (row["name"] as? String ?? "").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            threads.append(CompanionThread(id: id, title: name.isEmpty ? fallbackTitle(id) : String(name.prefix(80)),
                                           state: state, activity: activity, telemetry: observed.telemetry))
        }
        return threads.sorted {
            if $0.state.priority != $1.state.priority { return $0.state.priority < $1.state.priority }
            if $0.activity != $1.activity { return $0.activity > $1.activity }
            return $0.id.uuidString < $1.id.uuidString
        }
    }
}

struct Favorites {
    static let limit = 5
    private(set) var ids: [UUID] = []

    init(stored: [String]) {
        for raw in stored {
            if let id = ThreadIdentity.parse(raw), !ids.contains(id) { ids.append(id) }
            if ids.count == Self.limit { break }
        }
    }

    mutating func toggle(_ id: UUID) -> Bool {
        if let index = ids.firstIndex(of: id) { ids.remove(at: index); return true }
        guard ids.count < Self.limit else { return false }
        ids.append(id)
        return true
    }
}

/// 有序列表和 UUID 索引属于同一份快照，供关注行和变化提醒共用。
struct ThreadFeed {
    private(set) var rows: [CompanionThread]?
    private var byID: [UUID: CompanionThread] = [:]
    subscript(id: UUID) -> CompanionThread? { byID[id] }

    var highlightedTelemetryThread: CompanionThread? {
        guard let rows else { return nil }
        let candidates = rows.compactMap { row -> (CompanionThread, ThreadTelemetry)? in
            guard let telemetry = row.telemetry else { return nil }
            return (row, telemetry)
        }
        if let active = candidates
            .filter({ $0.0.state == .running })
            .max(by: { $0.1.updatedAt < $1.1.updatedAt }) {
            return active.0
        }
        return candidates.max(by: { $0.1.updatedAt < $1.1.updatedAt })?.0
    }

    mutating func reset() { rows = nil; byID.removeAll() }

    mutating func update(_ tasks: [CompanionThread]) -> [CompanionThread] {
        let hadBaseline = rows != nil, old = byID
        rows = tasks
        byID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        guard hadBaseline else { return [] }
        return tasks.filter { task in
            guard let before = old[task.id], task.activity >= before.activity, before.state != task.state else { return false }
            return task.state == .attention || (before.state == .running && task.state == .completed)
        }
    }
}
