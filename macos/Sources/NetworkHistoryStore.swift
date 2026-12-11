import Foundation

struct NetworkDailySummary: Equatable, Codable {
    let dayKey: String                 // "YYYY-MM-DD"
    var totalSamples: Int
    var physicalOkSamples: Int
    var proxyActiveSamples: Int
    var proxyOkSamples: Int
    var dnsOkSamples: Int
    var incidentCount: Int
    var physicalLatencySumMs: Double
    var physicalLatencyCount: Int
    var proxyLatencySumMs: Double
    var proxyLatencyCount: Int

    static func empty(dayKey: String) -> NetworkDailySummary {
        NetworkDailySummary(
            dayKey: dayKey,
            totalSamples: 0,
            physicalOkSamples: 0,
            proxyActiveSamples: 0,
            proxyOkSamples: 0,
            dnsOkSamples: 0,
            incidentCount: 0,
            physicalLatencySumMs: 0,
            physicalLatencyCount: 0,
            proxyLatencySumMs: 0,
            proxyLatencyCount: 0
        )
    }

    var physicalAvailabilityPercent: Double? {
        guard totalSamples > 0 else { return nil }
        return Double(physicalOkSamples) / Double(totalSamples) * 100.0
    }

    var proxyAvailabilityPercent: Double? {
        guard proxyActiveSamples > 0 else { return nil }
        return Double(proxyOkSamples) / Double(proxyActiveSamples) * 100.0
    }

    var avgPhysicalLatencyMs: Double? {
        guard physicalLatencyCount > 0 else { return nil }
        return physicalLatencySumMs / Double(physicalLatencyCount)
    }

    var avgProxyLatencyMs: Double? {
        guard proxyLatencyCount > 0 else { return nil }
        return proxyLatencySumMs / Double(proxyLatencyCount)
    }

    mutating func accumulate(sample: NetworkProbeSample, snapshot: NetworkHealthSnapshot) {
        totalSamples += 1
        if snapshot.physicalStatus == .healthy || snapshot.physicalStatus == .degraded || snapshot.physicalStatus == .filtered {
            physicalOkSamples += 1
        }
        if sample.dnsReachable {
            dnsOkSamples += 1
        }
        if let ms = sample.directLatencyMs {
            physicalLatencySumMs += ms
            physicalLatencyCount += 1
        }
        if sample.proxyConfig.mode.isActive {
            proxyActiveSamples += 1
            if sample.proxyReachable == true && (sample.proxyPortReachable ?? true) {
                proxyOkSamples += 1
            }
            if let ms = sample.proxyLatencyMs, sample.proxyReachable == true {
                proxyLatencySumMs += ms
                proxyLatencyCount += 1
            }
        }
    }
}

struct PersistedNetworkSample: Codable, Equatable {
    let ts: String
    let epoch: Double
    let verdict: String
    let fastCadence: Bool
    let ifKind: String
    let ifName: String?
    let multiIf: Bool
    let wifiBand: String?
    let wifiChannel: Int?
    let wifiRssi: Int?
    let wifiNoise: Int?
    let wifiSnr: Int?
    let wifiTxMbps: Double?
    let gwOk: Bool
    let gwMs: Double?
    let directOk: Bool
    let directMs: Double?
    let directTarget: String
    let directLoss: Int
    let dnsOk: Bool
    let dnsMs: Double?
    let dnsTarget: String
    let proxyMode: String
    let proxyPortOk: Bool?
    let proxyOk: Bool?
    let proxyMs: Double?
    let proxyLoss: Int
    let proxyStatus: String
    let proxyHTTP: Int?
    let proxyTarget: String
}

struct PersistedNetworkIncident: Codable, Equatable {
    let id: String
    let ts: String
    let epoch: Double
    let severity: String
    let verdict: String
    let title: String
    let detail: String
    let ifKind: String
    let wifiBand: String?
    let wifiChannel: Int?
    let gwMs: Double?
    let directMs: Double?
    let dnsMs: Double?
    let proxyMs: Double?
    let proxyLoss: Int
}

/// 按天滚动落盘的轻量级本地网络历史存储（Foundation-only，跨平台可单测）。
/// 存储在 ~/Library/Application Support/HaloDock/network-history/，自动保留最近 30 天。
final class NetworkHistoryStore {
    static let defaultRetentionDays = 30

    let directory: URL
    let retentionDays: Int
    private let fm = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var lastPrunedDayKey: String?

    init(directory: URL? = nil, retentionDays: Int = defaultRetentionDays) {
        self.directory = directory ?? Self.defaultDirectory()
        self.retentionDays = max(1, retentionDays)
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        self.encoder = enc
        self.decoder = JSONDecoder()
    }

    static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base
            .appendingPathComponent("HaloDock", isDirectory: true)
            .appendingPathComponent("network-history", isDirectory: true)
    }

    static func dayKey(for date: Date, timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
    }

    private static func isoTimestamp(for date: Date) -> String {
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        fmt.timeZone = .current
        return fmt.string(from: date)
    }

    func samplesFileURL(forDayKey key: String) -> URL {
        directory.appendingPathComponent("samples-\(key).jsonl", isDirectory: false)
    }

    func incidentsFileURL(forDayKey key: String) -> URL {
        directory.appendingPathComponent("incidents-\(key).jsonl", isDirectory: false)
    }

    func ensureDirectoryExists() {
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func appendSample(_ sample: NetworkProbeSample, snapshot: NetworkHealthSnapshot) {
        ensureDirectoryExists()
        let key = Self.dayKey(for: sample.timestamp)
        pruneIfNeeded(currentDate: sample.timestamp, currentDayKey: key)

        let record = PersistedNetworkSample(
            ts: Self.isoTimestamp(for: sample.timestamp),
            epoch: (sample.timestamp.timeIntervalSince1970 * 1000).rounded() / 1000,
            verdict: snapshot.verdictCode.rawValue,
            fastCadence: snapshot.isFastCadence,
            ifKind: sample.interface.kind.rawValue,
            ifName: sample.interface.name,
            multiIf: sample.interface.hasMultipleInterfaces,
            wifiBand: sample.interface.wifi?.bandLabel,
            wifiChannel: sample.interface.wifi?.channelNumber,
            wifiRssi: sample.interface.wifi?.rssi,
            wifiNoise: sample.interface.wifi?.noise,
            wifiSnr: sample.interface.wifi?.snr,
            wifiTxMbps: sample.interface.wifi?.transmitRateMbps,
            gwOk: sample.gatewayReachable,
            gwMs: sample.gatewayLatencyMs.map { ($0 * 10).rounded() / 10 },
            directOk: sample.directReachable,
            directMs: sample.directLatencyMs.map { ($0 * 10).rounded() / 10 },
            directTarget: sample.directTarget,
            directLoss: snapshot.directPublic.lossPercent,
            dnsOk: sample.dnsReachable,
            dnsMs: sample.dnsLatencyMs.map { ($0 * 10).rounded() / 10 },
            dnsTarget: sample.dnsTarget,
            proxyMode: sample.proxyConfig.mode.rawValue,
            proxyPortOk: sample.proxyPortReachable,
            proxyOk: sample.proxyReachable,
            proxyMs: sample.proxyLatencyMs.map { ($0 * 10).rounded() / 10 },
            proxyLoss: snapshot.proxyChannel.lossPercent,
            proxyStatus: snapshot.proxyStatus.rawValue,
            proxyHTTP: sample.proxyHTTPStatus,
            proxyTarget: sample.proxyTarget
        )
        appendJSONLine(record, to: samplesFileURL(forDayKey: key))
    }

    func appendIncidents(_ events: [NetworkIncidentEvent], sample: NetworkProbeSample, snapshot: NetworkHealthSnapshot) {
        guard !events.isEmpty else { return }
        ensureDirectoryExists()
        for ev in events {
            let key = Self.dayKey(for: ev.timestamp)
            let record = PersistedNetworkIncident(
                id: ev.id.uuidString.lowercased(),
                ts: Self.isoTimestamp(for: ev.timestamp),
                epoch: (ev.timestamp.timeIntervalSince1970 * 1000).rounded() / 1000,
                severity: ev.severity.rawValue,
                verdict: snapshot.verdictCode.rawValue,
                title: ev.title,
                detail: ev.detail,
                ifKind: sample.interface.kind.rawValue,
                wifiBand: sample.interface.wifi?.bandLabel,
                wifiChannel: sample.interface.wifi?.channelNumber,
                gwMs: sample.gatewayLatencyMs.map { ($0 * 10).rounded() / 10 },
                directMs: sample.directLatencyMs.map { ($0 * 10).rounded() / 10 },
                dnsMs: sample.dnsLatencyMs.map { ($0 * 10).rounded() / 10 },
                proxyMs: sample.proxyLatencyMs.map { ($0 * 10).rounded() / 10 },
                proxyLoss: snapshot.proxyChannel.lossPercent
            )
            appendJSONLine(record, to: incidentsFileURL(forDayKey: key))
        }
    }

    /// 启动时恢复最近 24 小时内的异常事件（倒序：最新在前）以及今日统计摘要。
    func loadStartupState(now: Date = Date(), maxIncidents: Int = NetworkHealthEvaluator.incidentLimit) -> (incidents: [NetworkIncidentEvent], todaySummary: NetworkDailySummary) {
        let todayKey = Self.dayKey(for: now)
        let yesterdayKey = Self.dayKey(for: now.addingTimeInterval(-86400))
        let cutoff = now.addingTimeInterval(-NetworkHealthEvaluator.incidentRetention)

        var loadedIncidents: [NetworkIncidentEvent] = []
        let keysToCheck = (yesterdayKey == todayKey) ? [todayKey] : [yesterdayKey, todayKey]
        for key in keysToCheck {
            for rec in readLines(PersistedNetworkIncident.self, from: incidentsFileURL(forDayKey: key)) {
                let date = Date(timeIntervalSince1970: rec.epoch)
                guard date >= cutoff else { continue }
                let sev = NetworkIncidentSeverity(rawValue: rec.severity) ?? .info
                let uid = UUID(uuidString: rec.id) ?? UUID()
                loadedIncidents.append(NetworkIncidentEvent(id: uid, timestamp: date, severity: sev, title: rec.title, detail: rec.detail))
            }
        }
        loadedIncidents.sort { $0.timestamp > $1.timestamp }
        if loadedIncidents.count > maxIncidents {
            loadedIncidents = Array(loadedIncidents.prefix(maxIncidents))
        }

        var summary = NetworkDailySummary.empty(dayKey: todayKey)
        for rec in readLines(PersistedNetworkSample.self, from: samplesFileURL(forDayKey: todayKey)) {
            summary.totalSamples += 1
            if rec.directOk && rec.ifKind != PhysicalInterfaceKind.none.rawValue {
                summary.physicalOkSamples += 1
            }
            if rec.dnsOk {
                summary.dnsOkSamples += 1
            }
            if let ms = rec.directMs {
                summary.physicalLatencySumMs += ms
                summary.physicalLatencyCount += 1
            }
            if rec.proxyMode != ProxyChannelMode.direct.rawValue {
                summary.proxyActiveSamples += 1
                if rec.proxyOk == true && (rec.proxyPortOk ?? true) {
                    summary.proxyOkSamples += 1
                }
                if let ms = rec.proxyMs, rec.proxyOk == true {
                    summary.proxyLatencySumMs += ms
                    summary.proxyLatencyCount += 1
                }
            }
        }
        let todayIncidentRecords = readLines(PersistedNetworkIncident.self, from: incidentsFileURL(forDayKey: todayKey))
        summary.incidentCount = todayIncidentRecords.count

        return (loadedIncidents, summary)
    }

    func pruneOldFiles(referenceDate: Date = Date()) {
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        let cutoffKey = Self.dayKey(for: referenceDate.addingTimeInterval(-Double(retentionDays) * 86400.0))
        for url in items {
            let name = url.lastPathComponent
            guard name.hasSuffix(".jsonl"),
                  (name.hasPrefix("samples-") || name.hasPrefix("incidents-")) else { continue }
            let prefixLen = name.hasPrefix("samples-") ? 8 : 10
            let startIdx = name.index(name.startIndex, offsetBy: prefixLen)
            let endIdx = name.index(name.endIndex, offsetBy: -6)
            guard startIdx < endIdx else { continue }
            let fileDay = String(name[startIdx..<endIdx])
            guard fileDay.count == 10 else { continue }
            if fileDay < cutoffKey {
                try? fm.removeItem(at: url)
            }
        }
    }

    private func pruneIfNeeded(currentDate: Date, currentDayKey: String) {
        guard lastPrunedDayKey != currentDayKey else { return }
        lastPrunedDayKey = currentDayKey
        pruneOldFiles(referenceDate: currentDate)
    }

    private func appendJSONLine<T: Encodable>(_ value: T, to url: URL) {
        guard var data = try? encoder.encode(value) else { return }
        data.append(0x0A) // '\n'
        if fm.fileExists(atPath: url.path), let fh = try? FileHandle(forWritingTo: url) {
            defer { try? fh.close() }
            _ = try? fh.seekToEnd()
            try? fh.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func readLines<T: Decodable>(_ type: T.Type, from url: URL) -> [T] {
        guard let data = try? Data(contentsOf: url),
              let content = String(data: data, encoding: .utf8) else { return [] }
        var out: [T] = []
        for rawLine in content.split(separator: "\n") {
            guard !rawLine.isEmpty, let lineData = rawLine.data(using: .utf8),
                  let decoded = try? decoder.decode(type, from: lineData) else { continue }
            out.append(decoded)
        }
        return out
    }
}
