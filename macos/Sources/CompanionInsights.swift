import Foundation

/// Per-view accumulator. Ignore suspended frames rather than catching up a hidden window.
final class MotionPhase {
    private var key = ""
    private var last: TimeInterval?
    private(set) var elapsed = 0.0
    private(set) var degrees = 0.0
    private(set) var wave = 0.0
    private(set) var comet = 0.0
    private var velocity = 0.0

    func advance(app: PulseAppID, mood: PulseBrandMood, speed: Double?, now: TimeInterval, active: Bool) -> MotionPhase {
        let nextKey = app.rawValue + "/" + mood.rawValue
        let target = max(0, min(speed ?? 60, 260))
        if key != nextKey || !active {
            key = nextKey
            last = nil
            elapsed = 0
            degrees = 0
            wave = 0
            comet = 0
            velocity = target
        }
        let dt = max(0, min(0.1, now - (last ?? now)))
        last = active ? now : nil
        elapsed += dt
        velocity += (target - velocity) * (1 - exp(-dt / 0.18))
        degrees += dt * (app == .claude ? 26 + velocity * 0.42 : 48 + velocity * 0.95)
        wave += dt * min(2.2, 0.78 + velocity / 95)
        comet += dt * (2.6 + velocity / 95)
        return self
    }
}

extension QuotaWindow {
    var statusPercent: Int { remainingPercent > 0 ? max(1, remaining) : 0 }
    var percentText: String {
        if remainingPercent > 0 && remainingPercent < 1 { return "<1%" }
        return remainingPercent == Double(remaining) ? "\(remaining)%" : String(format: "%.1f%%", remainingPercent)
    }
    var resetText: String { reset?.formatted(date: .abbreviated, time: .shortened) ?? "重置时间未知" }
    var quotaTitle: String {
        switch shortTag {
        case "5h": return "5 小时额度"
        case "周", "月", "日": return shortTag + "额度"
        default: return shortTag.isEmpty ? label : shortTag + " 额度"
        }
    }

    func resetDescription(now: Date, calendar: Calendar = .current) -> String {
        guard let reset else { return remainingPercent == 100 ? "使用后开始计时" : "重置时间未知" }
        guard reset > now else { return "重置中，待确认" }
        let time = reset.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(reset, inSameDayAs: now) { return "今天 \(time) 重置" }
        if let next = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(reset, inSameDayAs: next) {
            return "明天 \(time) 重置"
        }
        return resetText + " 重置"
    }

    func watchID(_ app: PulseAppID) -> String { [app.rawValue, group ?? "", id].joined(separator: "/") }
}

extension ThreadTelemetry {
    func isLive(running: Bool, now: Date) -> Bool {
        running && tokensPerSecond > 0 && (-5...PulseBrandMotionKinematics.telemetryActiveFreshness).contains(now.timeIntervalSince(updatedAt))
    }
}

struct AttentionQueue {
    var snoozed: [UUID: Date] = [:]
    var cursor: UUID?

    func ordered(_ tasks: [CompanionThread], favorites: [UUID], now: Date) -> [CompanionThread] {
        tasks.filter { $0.state == .attention && (snoozed[$0.id] ?? .distantPast) <= now }.sorted {
            let a = favorites.contains($0.id), b = favorites.contains($1.id)
            if a != b { return a }
            if $0.activity != $1.activity { return $0.activity < $1.activity }
            return $0.id.uuidString < $1.id.uuidString
        }
    }

    mutating func next(_ rows: [CompanionThread]) -> UUID? {
        guard !rows.isEmpty else { cursor = nil; return nil }
        let index = rows.firstIndex { $0.id == cursor } ?? -1
        cursor = rows[(index + 1) % rows.count].id
        return cursor
    }
}

struct RecoveryWatch: Codable, Equatable, Identifiable {
    let id: String
    let app: String
    let label: String
    let created: Date
    var due: Date?
    var attempted: Date?
    func recovered(in snapshot: AppQuotaSnapshot) -> Bool {
        guard snapshot.quotaState == .ready, let updated = snapshot.updatedAt,
              updated > created, updated >= (due ?? created) else { return false }
        return snapshot.windows.contains { $0.watchID(snapshot.id) == id && $0.remainingPercent > 0 && ($0.reset ?? .distantFuture) > updated }
    }
}

struct RailPreferences: Codable, Equatable, Sendable {
    var quota = true
    var speed = true
    var tasks = true
    var network = true
    var focusApps: [String] = []
}

struct LinkReading: Identifiable {
    let id: Date
    let direct: Double?
    let proxy: Double?
    let speed: Double?
    let app: PulseAppID?
}

struct ProjectSpend: Identifiable, Equatable {
    let id: String
    var tokens = 0
    var amount = 0.0
    var requests = 0

    static func today(_ events: [UsageRequestEvent], now: Date, prices: [ModelPriceRule]) -> [Self] {
        let start = Calendar.current.startOfDay(for: now)
        var sums: [String: Self] = [:]
        for event in events where event.timestamp >= start && event.timestamp <= now {
            let name = event.projectLabel?.isEmpty == false ? event.projectLabel! : "未归属"
            var item = sums[name] ?? Self(id: name)
            item.tokens += event.totalTokens
            item.amount += event.estimatedCostUSD(rules: prices)
            item.requests += 1
            sums[name] = item
        }
        return sums.values.sorted { $0.amount == $1.amount ? $0.id < $1.id : $0.amount > $1.amount }
    }
}

enum QuotaForecast {
    // Never join cycles, model groups or applications. A rising balance invalidates the sample.
    static func estimate(_ history: [QuotaHistoryPoint], app: PulseAppID, window: QuotaWindow, now: Date) -> String? {
        guard let reset = window.reset, reset > now, window.remainingPercent > 0 else { return nil }
        let points = history.filter {
            $0.appID == app.rawValue && $0.windowID == window.id && $0.windowLabel == window.label &&
            $0.resetsAtMs == Int64((reset.timeIntervalSince1970 * 1000).rounded()) &&
            (0...21600).contains(now.timeIntervalSince($0.timestamp))
        }.sorted { $0.timestamp < $1.timestamp }
        guard points.count >= 3, let first = points.first, let last = points.last,
              now.timeIntervalSince(last.timestamp) < 900, last.timestamp.timeIntervalSince(first.timestamp) >= 600,
              zip(points, points.dropFirst()).allSatisfy({ $0.remaining >= $1.remaining }),
              last.remaining == window.remaining, first.remaining - last.remaining >= 2 else { return nil }
        let seconds = last.timestamp.timeIntervalSince(first.timestamp) * window.remainingPercent / Double(first.remaining - last.remaining)
        let confidence = points.count >= 8 && first.remaining - last.remaining >= 5 ? "中" : "低"
        let text = seconds >= reset.timeIntervalSince(now) ? "预计可用至重置" : "约 \(max(1, Int(ceil(seconds / 60)))) 分钟后耗尽"
        return "\(text) · 置信度\(confidence) · \(points.count) 个样本"
    }
}
