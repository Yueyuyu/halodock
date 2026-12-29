import Foundation

enum PhysicalInterfaceKind: String, Equatable {
    case wifi
    case ethernet
    case cellular
    case other
    case none

    var displayName: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .ethernet: return "有线网"
        case .cellular: return "个人热点"
        case .other: return "物理网卡"
        case .none: return "未连接"
        }
    }
}

enum ProxyChannelMode: String, Equatable {
    case systemProxy
    case tun
    case systemAndTun
    case direct

    var displayName: String {
        switch self {
        case .systemProxy: return "系统代理"
        case .tun: return "虚拟网卡"
        case .systemAndTun: return "系统代理 + TUN"
        case .direct: return "未启用代理"
        }
    }

    var isActive: Bool {
        self != .direct
    }
}

enum LayerHealthStatus: String, Equatable {
    case healthy
    case degraded
    case failed
    case filtered
    case inactive
    case probing

    var label: String {
        switch self {
        case .healthy: return "正常"
        case .degraded: return "波动"
        case .failed: return "异常"
        case .filtered: return "禁 Ping"
        case .inactive: return "未启用"
        case .probing: return "检测中"
        }
    }
}

enum NetworkVerdictCode: String, Equatable {
    case probing
    case allHealthy
    case physicalDisconnected
    case wifiOrLanIssue
    case ispOrWanIssue
    case localDNSIssue
    case proxyPortUnreachable
    case vpnIssue
    case physicalLossAmplifiedOnVPN
    case vpnSlow
    case physicalJitter
}

struct WiFiRadioInfo: Equatable {
    let rssi: Int             // dBm, e.g. -45
    let noise: Int            // dBm, e.g. -85
    let transmitRateMbps: Double
    let channelNumber: Int?
    let bandLabel: String?    // "2.4GHz" / "5GHz" / "6GHz"
    let ssid: String?

    var snr: Int { rssi - noise }

    var isWeakSignal: Bool {
        rssi <= -78 || snr < 16
    }

    var summaryText: String {
        var parts: [String] = []
        if let ssid, !ssid.isEmpty { parts.append(ssid) }
        if let bandLabel {
            if let ch = channelNumber { parts.append("\(bandLabel) Ch\(ch)") }
            else { parts.append(bandLabel) }
        }
        parts.append("\(rssi)dBm")
        if transmitRateMbps > 0 {
            parts.append(String(format: "%.0fM", transmitRateMbps))
        }
        return parts.joined(separator: " · ")
    }
}

struct ProxyConfigurationInfo: Equatable {
    let mode: ProxyChannelMode
    let httpHost: String?
    let httpPort: UInt16?
    let socksHost: String?
    let socksPort: UInt16?
    let tunInterface: String?

    static let direct = ProxyConfigurationInfo(
        mode: .direct, httpHost: nil, httpPort: nil, socksHost: nil, socksPort: nil, tunInterface: nil
    )

    var endpointSummary: String {
        switch mode {
        case .direct:
            return "直连模式"
        case .tun:
            return tunInterface.map { "TUN (\($0))" } ?? "虚拟网卡"
        case .systemProxy, .systemAndTun:
            if let h = httpHost, let p = httpPort {
                let base = "\(h):\(p)"
                return mode == .systemAndTun ? "\(base) + TUN" : base
            }
            if let h = socksHost, let p = socksPort {
                let base = "SOCKS \(h):\(p)"
                return mode == .systemAndTun ? "\(base) + TUN" : base
            }
            return mode.displayName
        }
    }
}

struct PhysicalInterfaceInfo: Equatable {
    let name: String?          // e.g. "en0", "en3"
    let kind: PhysicalInterfaceKind
    let localIP: String?
    let gatewayIP: String?
    let dnsServers: [String]
    let activePhysicalNames: [String]
    let wifi: WiFiRadioInfo?

    static let disconnected = PhysicalInterfaceInfo(
        name: nil, kind: .none, localIP: nil, gatewayIP: nil, dnsServers: [], activePhysicalNames: [], wifi: nil
    )

    var isConnected: Bool {
        kind != .none && name != nil && localIP != nil
    }

    var hasMultipleInterfaces: Bool {
        activePhysicalNames.count > 1
    }

    var interfaceSubtitle: String {
        guard let name else { return "无可用物理接口" }
        var parts = ["\(kind.displayName) (\(name))"]
        if let wifi {
            if let band = wifi.bandLabel { parts.append(band) }
            parts.append("SNR \(wifi.snr)dB")
        }
        if hasMultipleInterfaces {
            parts.append("多网卡")
        }
        return parts.joined(separator: " · ")
    }
}

struct ProbeLayerMetrics: Equatable {
    let status: LayerHealthStatus
    let latencyMs: Double?
    let lossPercent: Int       // 0...100
    let jitterMs: Double?
    let targetLabel: String
    let detail: String

    static func probing(target: String = "—") -> ProbeLayerMetrics {
        ProbeLayerMetrics(status: .probing, latencyMs: nil, lossPercent: 0, jitterMs: nil, targetLabel: target, detail: "检测中…")
    }

    static func inactive(detail: String = "未启用") -> ProbeLayerMetrics {
        ProbeLayerMetrics(status: .inactive, latencyMs: nil, lossPercent: 0, jitterMs: nil, targetLabel: "—", detail: detail)
    }
}

struct NetworkProbeSample: Equatable {
    let timestamp: Date
    let interface: PhysicalInterfaceInfo
    let proxyConfig: ProxyConfigurationInfo
    let gatewayLatencyMs: Double?
    let gatewayReachable: Bool
    let directLatencyMs: Double?
    let directReachable: Bool
    let directTarget: String
    let dnsLatencyMs: Double?
    let dnsReachable: Bool
    let dnsTarget: String
    let proxyPortReachable: Bool?      // nil when system proxy not configured
    let proxyLatencyMs: Double?
    let proxyReachable: Bool?          // nil when proxy inactive
    let proxyHTTPStatus: Int?
    let proxyTarget: String
}

enum NetworkIncidentSeverity: String, Equatable {
    case info
    case warning
    case critical
    case recovered
}

struct NetworkIncidentEvent: Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    let severity: NetworkIncidentSeverity
    let title: String
    let detail: String

    init(id: UUID = UUID(), timestamp: Date, severity: NetworkIncidentSeverity, title: String, detail: String) {
        self.id = id
        self.timestamp = timestamp
        self.severity = severity
        self.title = title
        self.detail = detail
    }
}

struct NetworkHealthSnapshot: Equatable {
    let updatedAt: Date?
    let interface: PhysicalInterfaceInfo
    let proxyConfig: ProxyConfigurationInfo
    let gateway: ProbeLayerMetrics
    let directPublic: ProbeLayerMetrics
    let localDNS: ProbeLayerMetrics
    let proxyChannel: ProbeLayerMetrics
    let verdictCode: NetworkVerdictCode
    let verdictHeadline: String
    let verdictDetail: String
    let physicalScore: Int?            // 0...100 for outer ring
    let physicalStatus: LayerHealthStatus
    let proxyScore: Int?               // 0...100 for inner ring (nil when inactive)
    let proxyStatus: LayerHealthStatus
    let directHistoryMs: [Double]
    let proxyHistoryMs: [Double]
    let incidents: [NetworkIncidentEvent]
    let isProbing: Bool
    let pollingIntervalSeconds: TimeInterval
    let todaySummary: NetworkDailySummary?

    var isFastCadence: Bool {
        pollingIntervalSeconds <= NetworkPollingPolicy.fastIntervalSeconds + 0.1
    }

    static let initial = NetworkHealthSnapshot(
        updatedAt: nil,
        interface: .disconnected,
        proxyConfig: .direct,
        gateway: .probing(),
        directPublic: .probing(),
        localDNS: .probing(),
        proxyChannel: .probing(),
        verdictCode: .probing,
        verdictHeadline: "正在检测网络链路…",
        verdictDetail: "即将对比本地物理直连与代理通道",
        physicalScore: nil,
        physicalStatus: .probing,
        proxyScore: nil,
        proxyStatus: .probing,
        directHistoryMs: [],
        proxyHistoryMs: [],
        incidents: [],
        isProbing: true,
        pollingIntervalSeconds: NetworkPollingPolicy.normalIntervalSeconds,
        todaySummary: nil
    )

    var railPhysicalReadout: String {
        switch physicalStatus {
        case .probing:
            return "测中"
        case .failed:
            if !interface.isConnected { return "断开" }
            if directPublic.latencyMs != nil && directPublic.lossPercent > 0 && directPublic.lossPercent < 100 {
                return "丢\(directPublic.lossPercent)%"
            }
            return "断网"
        case .degraded:
            if directPublic.lossPercent >= 10 { return "丢\(directPublic.lossPercent)%" }
            if let ms = directPublic.latencyMs { return Self.formatShortLatency(ms) }
            if gateway.lossPercent >= 10 { return "网关丢" }
            return "波动"
        case .healthy, .filtered:
            if let ms = directPublic.latencyMs { return Self.formatShortLatency(ms) }
            return "正常"
        case .inactive:
            return "—"
        }
    }

    var railProxyReadout: String {
        switch proxyStatus {
        case .inactive:
            return "未开"
        case .probing:
            return "测中"
        case .failed:
            if verdictCode == .proxyPortUnreachable { return "未启" }
            if let ms = proxyChannel.latencyMs { return Self.formatShortLatency(ms) }
            return "超时"
        case .degraded, .healthy, .filtered:
            if let ms = proxyChannel.latencyMs { return Self.formatShortLatency(ms) }
            return proxyStatus == .degraded ? "波动" : "正常"
        }
    }

    static func formatShortLatency(_ ms: Double) -> String {
        if ms >= 1000 {
            return String(format: "%.1fs", ms / 1000.0)
        }
        return "\(max(1, Int(ms.rounded())))ms"
    }

    var needsAttention: Bool {
        physicalStatus == .failed || proxyStatus == .failed
    }
}

/// 自适应采样间隔策略：网络正常时每 5 秒采样；出现丢包/超时/延迟超标时立即提频至 2 秒抓拍，
/// 恢复后连续 2 轮全链路正常再退回 5 秒，兼顾秒级故障发现与低开销。
struct NetworkPollingPolicy: Equatable {
    static let normalIntervalSeconds: TimeInterval = 5.0
    static let fastIntervalSeconds: TimeInterval = 2.0
    static let recoveryConfirmationCount: Int = 2

    private(set) var currentIntervalSeconds: TimeInterval = normalIntervalSeconds
    private(set) var consecutiveHealthyAfterAnomaly: Int = 0
    private(set) var inFastMode: Bool = false

    mutating func reset() {
        currentIntervalSeconds = Self.normalIntervalSeconds
        consecutiveHealthyAfterAnomaly = 0
        inFastMode = false
    }

    static func isAbnormal(
        physicalStatus: LayerHealthStatus,
        proxyStatus: LayerHealthStatus,
        gatewayStatus: LayerHealthStatus,
        directStatus: LayerHealthStatus,
        dnsStatus: LayerHealthStatus
    ) -> Bool {
        let unhealthy: Set<LayerHealthStatus> = [.failed, .degraded]
        return unhealthy.contains(physicalStatus)
            || unhealthy.contains(proxyStatus)
            || unhealthy.contains(gatewayStatus)
            || unhealthy.contains(directStatus)
            || unhealthy.contains(dnsStatus)
    }

    @discardableResult
    mutating func update(
        physicalStatus: LayerHealthStatus,
        proxyStatus: LayerHealthStatus,
        gatewayStatus: LayerHealthStatus,
        directStatus: LayerHealthStatus,
        dnsStatus: LayerHealthStatus
    ) -> TimeInterval {
        let abnormal = Self.isAbnormal(
            physicalStatus: physicalStatus,
            proxyStatus: proxyStatus,
            gatewayStatus: gatewayStatus,
            directStatus: directStatus,
            dnsStatus: dnsStatus
        )
        if abnormal {
            inFastMode = true
            consecutiveHealthyAfterAnomaly = 0
            currentIntervalSeconds = Self.fastIntervalSeconds
            return currentIntervalSeconds
        }
        if inFastMode {
            consecutiveHealthyAfterAnomaly += 1
            if consecutiveHealthyAfterAnomaly >= Self.recoveryConfirmationCount {
                inFastMode = false
                consecutiveHealthyAfterAnomaly = 0
                currentIntervalSeconds = Self.normalIntervalSeconds
            } else {
                currentIntervalSeconds = Self.fastIntervalSeconds
            }
        } else {
            currentIntervalSeconds = Self.normalIntervalSeconds
        }
        return currentIntervalSeconds
    }
}

/// 纯函数滑动窗口统计与 5 层网络归因引擎（Foundation-only，跨平台可单测）。
struct NetworkHealthEvaluator {
    struct OutcomePoint: Equatable {
        let timestamp: Date
        let ok: Bool
        let latencyMs: Double?
    }

    static let statsWindowSize = 20
    static let recoveryStreakThreshold = 3
    static let recentJitterWindowSize = 6
    static let historyLimit = 36
    static let incidentLimit = 200
    static let incidentRetention: TimeInterval = 24 * 3600

    private(set) var gatewayWindow: [OutcomePoint] = []
    private(set) var directWindow: [OutcomePoint] = []
    private(set) var dnsWindow: [OutcomePoint] = []
    private(set) var proxyWindow: [OutcomePoint] = []
    private(set) var directHistory: [Double] = []
    private(set) var proxyHistory: [Double] = []
    private(set) var incidents: [NetworkIncidentEvent] = []
    private(set) var lastNewIncidents: [NetworkIncidentEvent] = []
    private(set) var todaySummary: NetworkDailySummary?

    private var lastInterfaceSignature: String?
    private var lastProxyEndpointSignature: String?
    private var lastWiFiBandChannel: String?
    private var lastProxyMode: ProxyChannelMode?
    private var lastPhysicalStatus: LayerHealthStatus = .probing
    private var lastProxyStatus: LayerHealthStatus = .probing
    private var physicalOutageStartedAt: Date?
    private var proxyOutageStartedAt: Date?
    private(set) var pollingPolicy = NetworkPollingPolicy()

    mutating func restoreHistory(incidents restored: [NetworkIncidentEvent], todaySummary summary: NetworkDailySummary) {
        incidents = Array(restored.prefix(Self.incidentLimit))
        todaySummary = summary
    }

    mutating func reset() {
        gatewayWindow.removeAll()
        directWindow.removeAll()
        dnsWindow.removeAll()
        proxyWindow.removeAll()
        directHistory.removeAll()
        proxyHistory.removeAll()
        incidents.removeAll()
        lastNewIncidents.removeAll()
        todaySummary = nil
        lastInterfaceSignature = nil
        lastProxyEndpointSignature = nil
        lastWiFiBandChannel = nil
        lastProxyMode = nil
        lastPhysicalStatus = .probing
        lastProxyStatus = .probing
        physicalOutageStartedAt = nil
        proxyOutageStartedAt = nil
        pollingPolicy.reset()
    }

    mutating func ingest(_ sample: NetworkProbeSample) -> NetworkHealthSnapshot {
        let ts = sample.timestamp
        let connected = sample.interface.isConnected
        let ifSig = "\(sample.interface.kind.rawValue):\(sample.interface.name ?? "none"):\(sample.interface.gatewayIP ?? "none")"
        let proxySig = "\(sample.proxyConfig.mode.rawValue):\(sample.proxyConfig.endpointSummary)"

        // 切换物理网卡/网关时立即清空旧接口遗留的丢包与延迟滑窗，避免切到正常新网络后仍被旧故障拖尾数十秒
        if let prevIf = lastInterfaceSignature, prevIf != ifSig {
            gatewayWindow.removeAll()
            directWindow.removeAll()
            dnsWindow.removeAll()
            proxyWindow.removeAll()
        } else if let prevProxy = lastProxyEndpointSignature, prevProxy != proxySig {
            // 切换系统代理/TUN 端口或模式时立即重置代理统计滑窗
            proxyWindow.removeAll()
        }
        lastProxyEndpointSignature = proxySig

        if connected {
            Self.append(&gatewayWindow, OutcomePoint(timestamp: ts, ok: sample.gatewayReachable, latencyMs: sample.gatewayLatencyMs))
            Self.append(&directWindow, OutcomePoint(timestamp: ts, ok: sample.directReachable, latencyMs: sample.directLatencyMs))
            Self.append(&dnsWindow, OutcomePoint(timestamp: ts, ok: sample.dnsReachable, latencyMs: sample.dnsLatencyMs))
            Self.pruneRecoveredTail(&gatewayWindow, maxHealthyLatencyMs: 50.0, maxHealthyJitterMs: nil)
            Self.pruneRecoveredTail(&directWindow, maxHealthyLatencyMs: 120.0, maxHealthyJitterMs: 40.0)
            Self.pruneRecoveredTail(&dnsWindow, maxHealthyLatencyMs: 250.0, maxHealthyJitterMs: nil)
            if let ms = sample.directLatencyMs {
                Self.appendHistory(&directHistory, ms)
            }
        } else {
            Self.append(&gatewayWindow, OutcomePoint(timestamp: ts, ok: false, latencyMs: nil))
            Self.append(&directWindow, OutcomePoint(timestamp: ts, ok: false, latencyMs: nil))
            Self.append(&dnsWindow, OutcomePoint(timestamp: ts, ok: false, latencyMs: nil))
        }

        if sample.proxyConfig.mode.isActive {
            let proxyOk = (sample.proxyReachable == true) && (sample.proxyPortReachable ?? true)
            Self.append(&proxyWindow, OutcomePoint(timestamp: ts, ok: proxyOk, latencyMs: proxyOk ? sample.proxyLatencyMs : nil))
            Self.pruneRecoveredTail(&proxyWindow, maxHealthyLatencyMs: 600.0, maxHealthyJitterMs: nil)
            if proxyOk, let ms = sample.proxyLatencyMs {
                Self.appendHistory(&proxyHistory, ms)
            }
        } else {
            proxyWindow.removeAll()
            proxyHistory.removeAll()
        }

        let gwLoss = Self.lossPercent(in: gatewayWindow)
        let gwJitter = Self.jitterMs(in: gatewayWindow)
        let directLoss = Self.lossPercent(in: directWindow)
        let directJitter = Self.jitterMs(in: directWindow)
        let dnsLoss = Self.lossPercent(in: dnsWindow)
        let proxyLoss = Self.lossPercent(in: proxyWindow)
        let proxyJitter = Self.jitterMs(in: proxyWindow)

        // 1. 评估物理直连公网层
        let directStatus: LayerHealthStatus
        let directDetail: String
        if !connected {
            directStatus = .failed
            directDetail = "物理网卡未连接"
        } else if !sample.directReachable {
            directStatus = .failed
            directDetail = directLoss > 0 ? "直连超时 · 丢包 \(directLoss)%" : "直连公网超时"
        } else if directLoss >= 15 {
            directStatus = .failed
            directDetail = "严重丢包 \(directLoss)%"
        } else if directLoss >= 3 || (sample.directLatencyMs ?? 0) >= 120 || (directJitter ?? 0) >= 40 {
            directStatus = .degraded
            var parts: [String] = []
            if directLoss > 0 { parts.append("丢包 \(directLoss)%") }
            if let j = directJitter, j >= 1 { parts.append("抖动 \(Int(j.rounded()))ms") }
            if parts.isEmpty { parts.append("延迟偏高") }
            directDetail = parts.joined(separator: " · ")
        } else {
            directStatus = .healthy
            var parts: [String] = []
            if let j = directJitter, j >= 1 { parts.append("抖动 \(Int(j.rounded()))ms") }
            parts.append("0% 丢包")
            directDetail = parts.joined(separator: " · ")
        }
        let directMetrics = ProbeLayerMetrics(
            status: directStatus,
            latencyMs: sample.directLatencyMs,
            lossPercent: directLoss,
            jitterMs: directJitter,
            targetLabel: sample.directTarget,
            detail: directDetail
        )

        // 2. 评估局域网网关层（支持自动识别“企业网关禁 Ping 但公网直连正常”）
        let gwStatus: LayerHealthStatus
        let gwDetail: String
        let gwTarget = sample.interface.gatewayIP ?? "—"
        if !connected || sample.interface.gatewayIP == nil {
            gwStatus = .failed
            gwDetail = "未获取到默认网关"
        } else if !sample.gatewayReachable {
            let allFailedInWindow = !gatewayWindow.isEmpty && gatewayWindow.allSatisfy { !$0.ok }
            if sample.directReachable && allFailedInWindow {
                gwStatus = .filtered
                gwDetail = "网关禁 Ping · 直连路由正常"
            } else if sample.directReachable {
                gwStatus = .degraded
                gwDetail = "网关偶发丢包 \(gwLoss)%"
            } else {
                gwStatus = .failed
                gwDetail = "网关无响应 · 丢包 \(gwLoss)%"
            }
        } else if gwLoss >= 10 || (sample.gatewayLatencyMs ?? 0) >= 50 {
            gwStatus = .degraded
            var parts: [String] = []
            if gwLoss > 0 { parts.append("丢包 \(gwLoss)%") }
            if let j = gwJitter, j >= 1 { parts.append("抖动 \(Int(j.rounded()))ms") }
            if parts.isEmpty { parts.append("延迟偏高") }
            gwDetail = parts.joined(separator: " · ")
        } else {
            gwStatus = .healthy
            var parts: [String] = []
            if gwLoss > 0 { parts.append("丢包 \(gwLoss)%") }
            else if let j = gwJitter, j >= 1 { parts.append("抖动 \(Int(j.rounded()))ms") }
            else { parts.append("局域网稳定") }
            gwDetail = parts.joined(separator: " · ")
        }
        let gwMetrics = ProbeLayerMetrics(
            status: gwStatus,
            latencyMs: sample.gatewayLatencyMs,
            lossPercent: gwStatus == .filtered ? 0 : gwLoss,
            jitterMs: gwJitter,
            targetLabel: gwTarget,
            detail: gwDetail
        )

        // 3. 评估本地 DNS 层
        let dnsStatus: LayerHealthStatus
        let dnsDetail: String
        if !connected {
            dnsStatus = .failed
            dnsDetail = "物理网卡未连接"
        } else if !sample.dnsReachable {
            dnsStatus = .failed
            dnsDetail = "DNS 解析超时（\(sample.dnsTarget)）"
        } else if dnsLoss >= 15 || (sample.dnsLatencyMs ?? 0) >= 250 {
            dnsStatus = .degraded
            dnsDetail = dnsLoss > 0 ? "\(sample.dnsTarget) · 失败率 \(dnsLoss)%" : "\(sample.dnsTarget) · 解析偏慢"
        } else {
            dnsStatus = .healthy
            dnsDetail = "\(sample.dnsTarget) · 解析正常"
        }
        let dnsMetrics = ProbeLayerMetrics(
            status: dnsStatus,
            latencyMs: sample.dnsLatencyMs,
            lossPercent: dnsLoss,
            jitterMs: Self.jitterMs(in: dnsWindow),
            targetLabel: sample.dnsTarget,
            detail: dnsDetail
        )

        // 4. 评估代理 / VPN 通道层
        let proxyStatus: LayerHealthStatus
        let proxyDetail: String
        let proxyScore: Int?
        if !sample.proxyConfig.mode.isActive {
            proxyStatus = .inactive
            proxyDetail = "系统代理与虚拟网卡均未启用"
            proxyScore = nil
        } else if sample.proxyPortReachable == false {
            proxyStatus = .failed
            proxyDetail = "本地代理端口无响应（\(sample.proxyConfig.endpointSummary)）"
            proxyScore = 0
        } else if sample.proxyReachable != true {
            proxyStatus = .failed
            if let code = sample.proxyHTTPStatus {
                proxyDetail = "代理返回 HTTP \(code) · 丢包 \(proxyLoss)%"
            } else {
                proxyDetail = proxyLoss > 0 ? "代理通道超时 · 丢包 \(proxyLoss)%" : "代理通道超时"
            }
            proxyScore = 0
        } else if proxyLoss >= 20 {
            proxyStatus = .failed
            proxyDetail = "代理丢包 \(proxyLoss)%"
            proxyScore = max(10, 100 - proxyLoss * 2)
        } else if let ms = sample.proxyLatencyMs, ms >= 1000 {
            proxyStatus = .failed
            var parts = [sample.proxyConfig.endpointSummary]
            if proxyLoss > 0 { parts.append("丢包 \(proxyLoss)%") }
            else { parts.append("延迟过高 (≥1s)") }
            proxyDetail = parts.joined(separator: " · ")
            proxyScore = Self.computeProxyScore(latencyMs: ms, lossPercent: proxyLoss)
        } else if proxyLoss >= 5 || (sample.proxyLatencyMs ?? 0) > 600 {
            proxyStatus = .degraded
            var parts = [sample.proxyConfig.endpointSummary]
            if proxyLoss > 0 { parts.append("丢包 \(proxyLoss)%") }
            else { parts.append("延迟偏高") }
            proxyDetail = parts.joined(separator: " · ")
            proxyScore = Self.computeProxyScore(latencyMs: sample.proxyLatencyMs, lossPercent: proxyLoss)
        } else {
            proxyStatus = .healthy
            let targetHost = sample.proxyTarget.isEmpty ? "已连通" : sample.proxyTarget
            proxyDetail = "\(sample.proxyConfig.endpointSummary) · \(targetHost)"
            proxyScore = Self.computeProxyScore(latencyMs: sample.proxyLatencyMs, lossPercent: proxyLoss)
        }
        let proxyMetrics = ProbeLayerMetrics(
            status: proxyStatus,
            latencyMs: sample.proxyLatencyMs,
            lossPercent: proxyLoss,
            jitterMs: proxyJitter,
            targetLabel: sample.proxyTarget,
            detail: proxyDetail
        )

        // 5. 综合物理链路健康状态与外环分值
        let physicalStatus: LayerHealthStatus
        if !connected || directStatus == .failed || gwStatus == .failed {
            physicalStatus = .failed
        } else if directStatus == .degraded || gwStatus == .degraded || dnsStatus == .failed || dnsStatus == .degraded || (sample.interface.wifi?.isWeakSignal == true && (sample.directLatencyMs ?? 0) >= 60) {
            physicalStatus = .degraded
        } else {
            physicalStatus = .healthy
        }

        let physicalScore: Int = Self.computePhysicalScore(
            connected: connected,
            directStatus: directStatus,
            gatewayStatus: gwStatus,
            dnsStatus: dnsStatus,
            directLatencyMs: sample.directLatencyMs,
            directLoss: directLoss,
            gatewayLoss: gwStatus == .filtered ? 0 : gwLoss,
            wifi: sample.interface.wifi
        )

        // 6. 自动归因决策矩阵（核心：明确区分物理网络 vs VPN 订阅/节点）
        let (verdictCode, headline, detail) = Self.diagnose(
            interface: sample.interface,
            proxyConfig: sample.proxyConfig,
            gateway: gwMetrics,
            direct: directMetrics,
            dns: dnsMetrics,
            proxy: proxyMetrics,
            proxyPortReachable: sample.proxyPortReachable
        )

        // 7. 异常黑匣子事件记录（去抖 + 恢复时长）
        lastNewIncidents.removeAll()
        recordIncidentsIfNeeded(
            sample: sample,
            physicalStatus: physicalStatus,
            proxyStatus: proxyStatus,
            verdictCode: verdictCode,
            verdictHeadline: headline
        )

        // 8. 自适应采样间隔决策（正常 12s / 异常 3s / 恢复连续 2 轮后回落）
        let nextInterval = pollingPolicy.update(
            physicalStatus: physicalStatus,
            proxyStatus: proxyStatus,
            gatewayStatus: gwStatus,
            directStatus: directStatus,
            dnsStatus: dnsStatus
        )

        // 9. 更新当日累计统计摘要（跨自然日自动翻篇）
        let dayKey = NetworkHistoryStore.dayKey(for: ts)
        var summary = (todaySummary?.dayKey == dayKey) ? (todaySummary ?? .empty(dayKey: dayKey)) : .empty(dayKey: dayKey)
        let provisional = NetworkHealthSnapshot(
            updatedAt: ts,
            interface: sample.interface,
            proxyConfig: sample.proxyConfig,
            gateway: gwMetrics,
            directPublic: directMetrics,
            localDNS: dnsMetrics,
            proxyChannel: proxyMetrics,
            verdictCode: verdictCode,
            verdictHeadline: headline,
            verdictDetail: detail,
            physicalScore: physicalScore,
            physicalStatus: physicalStatus,
            proxyScore: proxyScore,
            proxyStatus: proxyStatus,
            directHistoryMs: directHistory,
            proxyHistoryMs: proxyHistory,
            incidents: incidents,
            isProbing: false,
            pollingIntervalSeconds: nextInterval,
            todaySummary: nil
        )
        summary.accumulate(sample: sample, snapshot: provisional)
        summary.incidentCount += lastNewIncidents.count
        todaySummary = summary

        return NetworkHealthSnapshot(
            updatedAt: ts,
            interface: sample.interface,
            proxyConfig: sample.proxyConfig,
            gateway: gwMetrics,
            directPublic: directMetrics,
            localDNS: dnsMetrics,
            proxyChannel: proxyMetrics,
            verdictCode: verdictCode,
            verdictHeadline: headline,
            verdictDetail: detail,
            physicalScore: physicalScore,
            physicalStatus: physicalStatus,
            proxyScore: proxyScore,
            proxyStatus: proxyStatus,
            directHistoryMs: directHistory,
            proxyHistoryMs: proxyHistory,
            incidents: incidents,
            isProbing: false,
            pollingIntervalSeconds: nextInterval,
            todaySummary: summary
        )
    }

    static func diagnose(
        interface: PhysicalInterfaceInfo,
        proxyConfig: ProxyConfigurationInfo,
        gateway: ProbeLayerMetrics,
        direct: ProbeLayerMetrics,
        dns: ProbeLayerMetrics,
        proxy: ProbeLayerMetrics,
        proxyPortReachable: Bool?
    ) -> (NetworkVerdictCode, String, String) {
        if !interface.isConnected {
            return (.physicalDisconnected, "本地物理网络未连接", "请检查 Wi-Fi 开关或有线网线连接（非 VPN 问题）")
        }
        if gateway.status == .failed {
            return (.wifiOrLanIssue, "局域网 / \(interface.kind.displayName) 断开", "无法到达默认网关 \(gateway.targetLabel)，请检查路由器或 \(interface.kind.displayName)（非 VPN 问题）")
        }
        if direct.status == .failed {
            let isPartialLoss = direct.lossPercent < 100 && direct.latencyMs != nil
            if gateway.status == .degraded {
                if isPartialLoss {
                    let peakLoss = max(direct.lossPercent, gateway.lossPercent)
                    return (.wifiOrLanIssue, "\(interface.kind.displayName) / 局域网波动", "网关与直连出现丢包（\(peakLoss)%），非代理问题")
                }
                return (.wifiOrLanIssue, "\(interface.kind.displayName) / 局域网严重波动", "网关已出现丢包或高延迟，连带物理直连中断（非代理问题）")
            }
            if isPartialLoss {
                return (.ispOrWanIssue, "宽带直连严重丢包", "局域网网关正常，但物理直连丢包 \(direct.lossPercent)%（非代理问题）")
            }
            return (.ispOrWanIssue, "宽带 / 出口网络中断", "局域网网关正常，但物理直连公网不可达，属运营商或出口网络故障（非代理问题）")
        }
        if dns.status == .failed {
            return (.localDNSIssue, "本地 DNS 解析异常", "物理线路通畅（直连 \(direct.latencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "正常")），但本地 DNS 无响应（非 VPN 问题）")
        }
        if proxyConfig.mode.isActive && proxyPortReachable == false {
            return (.proxyPortUnreachable, "本地代理端口未响应", "物理网络正常，但系统代理端口 \(proxyConfig.endpointSummary) 无法连接，请检查代理软件是否开启")
        }
        if proxyConfig.mode.isActive && (proxy.status == .failed || proxy.status == .degraded) {
            if direct.lossPercent >= 2 || gateway.lossPercent >= 10 {
                return (.physicalLossAmplifiedOnVPN, "物理轻度丢包被代理放大", "本地链路已有 \(max(direct.lossPercent, gateway.lossPercent))% 丢包，经海外高延迟代理会明显卡顿或断流")
            }
            if gateway.status == .degraded {
                return (.wifiOrLanIssue, "\(interface.kind.displayName) 波动拖慢代理", "到网关 \(gateway.targetLabel) 延迟偏高（\(gateway.detail)），连带代理变慢，先排查本地无线/网线")
            }
            if direct.status == .degraded {
                return (.physicalJitter, "物理网波动 · 代理同步变慢", "本地直连已偏慢（\(direct.detail)），先排查宽带或 \(interface.kind.displayName) 质量")
            }
            if proxy.status == .failed {
                if let ms = proxy.latencyMs, ms >= 1000, proxy.lossPercent < 20 {
                    return (.vpnSlow, "物理网正常 · 代理延迟过高", "物理直连稳定（\(direct.latencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "正常") / 0% 丢包），但代理延迟达 \(NetworkHealthSnapshot.formatShortLatency(ms))，疑似 VPN 节点拥堵")
                }
                return (.vpnIssue, "物理网正常 · 疑似 VPN 节点异常", "物理直连稳定（\(direct.latencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "正常") / 0% 丢包），但代理通道超时或丢包")
            }
            return (.vpnSlow, "物理网正常 · 代理延迟偏高", "本地物理链路健康，当前卡顿来自 VPN 节点拥堵或线路抖动")
        }
        if gateway.status == .degraded {
            return (.wifiOrLanIssue, "\(interface.kind.displayName) / 局域网波动", "到网关 \(gateway.targetLabel) 延迟偏高或丢包，建议排查无线干扰或网线接触")
        }
        if direct.status == .degraded {
            return (.physicalJitter, "宽带直连延迟偏高 / 抖动", "物理直连出现波动（\(direct.detail)），可能影响所有联网体验")
        }
        if dns.status == .degraded {
            return (.localDNSIssue, "本地 DNS 解析偏慢", "本地 DNS 响应偏慢（\(dns.detail)），可能导致打开新网页停顿")
        }
        if !proxyConfig.mode.isActive {
            return (.allHealthy, "物理网络稳定（直连模式）", "\(interface.kind.displayName) 与宽带直连均健康，当前未启用代理")
        }
        return (.allHealthy, "物理网络与代理均正常", "物理直连 \(direct.latencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "—") · 代理 \(proxy.latencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "—")")
    }

    static func lossPercent(in window: [OutcomePoint]) -> Int {
        guard !window.isEmpty else { return 0 }
        let failed = window.filter { !$0.ok }.count
        return Int((Double(failed) / Double(window.count) * 100.0).rounded())
    }

    static func jitterMs(in window: [OutcomePoint]) -> Double? {
        let allLatencies = window.compactMap(\.latencyMs)
        let latencies = Array(allLatencies.suffix(Self.recentJitterWindowSize))
        guard latencies.count >= 2 else { return nil }
        var sum = 0.0
        for i in 1..<latencies.count {
            sum += abs(latencies[i] - latencies[i - 1])
        }
        return sum / Double(latencies.count - 1)
    }

    /// 连续 `recoveryStreakThreshold`（3）轮探测全通且延迟/近期抖动完全健康时，快速退火裁掉更早的历史超时与毛刺尾数，
    /// 使断网恢复或偶发漫游尖峰在 ~4–6 秒内即时转绿，不再被 20 点旧样本拖尾一分多钟。
    private static func pruneRecoveredTail(
        _ window: inout [OutcomePoint],
        maxHealthyLatencyMs: Double,
        maxHealthyJitterMs: Double?
    ) {
        let n = Self.recoveryStreakThreshold
        guard window.count > n else { return }
        let tail = Array(window.suffix(n))
        let allHealthy = tail.allSatisfy { pt in
            guard pt.ok else { return false }
            if let ms = pt.latencyMs {
                return ms < maxHealthyLatencyMs
            }
            return true
        }
        guard allHealthy else { return }
        if let maxJ = maxHealthyJitterMs {
            let lats = tail.compactMap(\.latencyMs)
            if lats.count >= 2 {
                var diffSum = 0.0
                for i in 1..<lats.count {
                    diffSum += abs(lats[i] - lats[i - 1])
                }
                let tailJitter = diffSum / Double(lats.count - 1)
                if tailJitter >= maxJ { return }
            }
        }
        let hasPriorAnomaly = window.dropLast(n).contains { pt in
            if !pt.ok { return true }
            if let ms = pt.latencyMs, ms >= maxHealthyLatencyMs { return true }
            return false
        }
        if hasPriorAnomaly {
            window = tail
        }
    }

    static func computePhysicalScore(
        connected: Bool,
        directStatus: LayerHealthStatus,
        gatewayStatus: LayerHealthStatus,
        dnsStatus: LayerHealthStatus,
        directLatencyMs: Double?,
        directLoss: Int,
        gatewayLoss: Int,
        wifi: WiFiRadioInfo?
    ) -> Int {
        guard connected else { return 0 }
        if directStatus == .failed || gatewayStatus == .failed { return 0 }
        var score = 100.0
        score -= Double(directLoss) * 3.0
        score -= Double(gatewayLoss) * 2.0
        if let ms = directLatencyMs {
            if ms > 200 { score -= 35 }
            else if ms > 120 { score -= 24 }
            else if ms > 60 { score -= 12 }
            else if ms > 35 { score -= 5 }
        }
        if dnsStatus == .failed { score -= 30 }
        else if dnsStatus == .degraded { score -= 12 }
        if let wifi, wifi.isWeakSignal { score -= 12 }
        return min(100, max(15, Int(score.rounded())))
    }

    static func computeProxyScore(latencyMs: Double?, lossPercent: Int) -> Int {
        var score = 100.0
        score -= Double(lossPercent) * 3.0
        if let ms = latencyMs {
            if ms >= 1000 { score -= 60 }
            else if ms > 800 { score -= 42 }
            else if ms > 600 { score -= 28 }
            else if ms > 400 { score -= 12 }
            else if ms > 250 { score -= 5 }
        }
        return min(100, max(15, Int(score.rounded())))
    }

    private static func append(_ window: inout [OutcomePoint], _ point: OutcomePoint) {
        window.append(point)
        if window.count > Self.statsWindowSize {
            window.removeFirst(window.count - Self.statsWindowSize)
        }
    }

    private static func appendHistory(_ series: inout [Double], _ value: Double) {
        series.append(value)
        if series.count > Self.historyLimit {
            series.removeFirst(series.count - Self.historyLimit)
        }
    }

    private mutating func pushIncident(_ event: NetworkIncidentEvent) {
        lastNewIncidents.append(event)
        incidents.insert(event, at: 0)
        let cutoff = event.timestamp.addingTimeInterval(-Self.incidentRetention)
        incidents.removeAll { $0.timestamp < cutoff }
        if incidents.count > Self.incidentLimit {
            incidents.removeLast(incidents.count - Self.incidentLimit)
        }
    }

    private mutating func recordIncidentsIfNeeded(
        sample: NetworkProbeSample,
        physicalStatus: LayerHealthStatus,
        proxyStatus: LayerHealthStatus,
        verdictCode: NetworkVerdictCode,
        verdictHeadline: String
    ) {
        let ts = sample.timestamp
        let ifSig = "\(sample.interface.kind.rawValue):\(sample.interface.name ?? "none"):\(sample.interface.gatewayIP ?? "none")"
        if let prev = lastInterfaceSignature, prev != ifSig {
            let desc = sample.interface.isConnected
                ? "切至 \(sample.interface.kind.displayName) (\(sample.interface.name ?? "—"))"
                : "物理网络已断开"
            pushIncident(NetworkIncidentEvent(
                timestamp: ts,
                severity: sample.interface.isConnected ? .info : .critical,
                title: "物理网卡变化",
                detail: desc
            ))
        }
        lastInterfaceSignature = ifSig

        if let wifi = sample.interface.wifi, let band = wifi.bandLabel, let ch = wifi.channelNumber {
            let bandCh = "\(band) Ch\(ch)"
            if let prev = lastWiFiBandChannel, prev != bandCh {
                pushIncident(NetworkIncidentEvent(
                    timestamp: ts,
                    severity: .warning,
                    title: "Wi-Fi 频段/信道切换",
                    detail: "\(prev) → \(bandCh)（\(wifi.rssi)dBm）"
                ))
            }
            lastWiFiBandChannel = bandCh
        } else if sample.interface.kind != .wifi {
            lastWiFiBandChannel = nil
        }

        if let prevMode = lastProxyMode, prevMode != sample.proxyConfig.mode {
            pushIncident(NetworkIncidentEvent(
                timestamp: ts,
                severity: .info,
                title: "代理模式变更",
                detail: "\(prevMode.displayName) → \(sample.proxyConfig.mode.displayName)"
            ))
        }
        lastProxyMode = sample.proxyConfig.mode

        if lastPhysicalStatus != .probing {
            if physicalStatus == .failed && lastPhysicalStatus != .failed {
                physicalOutageStartedAt = ts
                pushIncident(NetworkIncidentEvent(
                    timestamp: ts,
                    severity: .critical,
                    title: verdictHeadline,
                    detail: "物理直连中断（\(sample.interface.interfaceSubtitle)）"
                ))
            } else if physicalStatus == .degraded && lastPhysicalStatus == .healthy {
                pushIncident(NetworkIncidentEvent(
                    timestamp: ts,
                    severity: .warning,
                    title: verdictHeadline,
                    detail: "物理直连 \(sample.directLatencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "超时")"
                ))
            } else if physicalStatus == .healthy && lastPhysicalStatus == .failed {
                let durText = physicalOutageStartedAt.map { "（持续 \(max(1, Int(ts.timeIntervalSince($0).rounded())))s）" } ?? ""
                physicalOutageStartedAt = nil
                pushIncident(NetworkIncidentEvent(
                    timestamp: ts,
                    severity: .recovered,
                    title: "物理网络已恢复\(durText)",
                    detail: "直连 \(sample.directLatencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "正常")"
                ))
            }
        }
        lastPhysicalStatus = physicalStatus

        if lastProxyStatus != .probing && sample.proxyConfig.mode.isActive {
            if proxyStatus == .failed && lastProxyStatus != .failed {
                proxyOutageStartedAt = ts
                let physNote = physicalStatus == .healthy
                    ? "当时物理直连正常（\(sample.directLatencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "正常")）"
                    : "当时物理网络亦不稳定"
                let title: String
                if verdictCode == .proxyPortUnreachable {
                    title = "本地代理端口未响应"
                } else if let ms = sample.proxyLatencyMs, ms >= 1000, sample.proxyReachable == true {
                    title = "代理延迟过高（\(NetworkHealthSnapshot.formatShortLatency(ms))）"
                } else {
                    title = "代理通道中断"
                }
                pushIncident(NetworkIncidentEvent(
                    timestamp: ts,
                    severity: .critical,
                    title: title,
                    detail: physNote
                ))
            } else if proxyStatus == .healthy && lastProxyStatus == .failed {
                let durText = proxyOutageStartedAt.map { "（持续 \(max(1, Int(ts.timeIntervalSince($0).rounded())))s）" } ?? ""
                proxyOutageStartedAt = nil
                pushIncident(NetworkIncidentEvent(
                    timestamp: ts,
                    severity: .recovered,
                    title: "代理通道已恢复\(durText)",
                    detail: "代理 \(sample.proxyLatencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "正常")"
                ))
            }
        } else if !sample.proxyConfig.mode.isActive {
            proxyOutageStartedAt = nil
        }
        lastProxyStatus = proxyStatus
    }
}
