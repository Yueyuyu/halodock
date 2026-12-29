import Foundation

#if canImport(AppKit) && canImport(Darwin) && canImport(SystemConfiguration) && canImport(CoreWLAN) && canImport(Network)
import AppKit
import CoreWLAN
import Darwin
import Network
import SystemConfiguration

final class NetworkHealthMonitor {
    private final class WeakMonitorBox {
        weak var monitor: NetworkHealthMonitor?
        init(_ monitor: NetworkHealthMonitor) { self.monitor = monitor }
    }

    private let queue = DispatchQueue(label: "io.github.yueyuyu.halodock.net-monitor", qos: .utility)
    private let probeQueue = DispatchQueue(label: "io.github.yueyuyu.halodock.net-probe", qos: .utility, attributes: .concurrent)
    private let historyStore: NetworkHistoryStore
    private let onUpdate: (NetworkHealthSnapshot) -> Void

    private var scheduledProbeWorkItem: DispatchWorkItem?
    private var pathMonitor: NWPathMonitor?
    private var dynamicStore: SCDynamicStore?
    private var debounceWorkItem: DispatchWorkItem?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var evaluator = NetworkHealthEvaluator()
    private var historyLoaded = false
    private var isRunning = false
    private var inFlight = false
    private var probeGeneration: UInt64 = 0
    private var lastPreemptUptimeSec: Double = 0
    private var pendingImmediateProbe = false
    private var systemSleeping = false
    private var screenSleeping = false
    private var screenLocked = false
    private var currentIntervalSeconds: TimeInterval = NetworkPollingPolicy.normalIntervalSeconds
    private var sequence: UInt16 = 0
    private var preferTCPDirectByInterface: [String: Bool] = [:]

    private static let directTargets = ["223.5.5.5", "119.29.29.29"]
    private static let dnsDomains = ["www.baidu.com", "www.qq.com"]
    private static let proxyTargets: [(url: String, host: String, path: String)] = [
        ("http://www.gstatic.com/generate_204", "www.gstatic.com", "/generate_204"),
        ("http://cp.cloudflare.com/generate_204", "cp.cloudflare.com", "/generate_204"),
    ]

    private var isPausedForPower: Bool {
        systemSleeping || screenSleeping || screenLocked
    }

    init(historyStore: NetworkHistoryStore = NetworkHistoryStore(), onUpdate: @escaping (NetworkHealthSnapshot) -> Void) {
        self.historyStore = historyStore
        self.onUpdate = onUpdate
    }

    deinit {
        if let store = dynamicStore {
            SCDynamicStoreSetDispatchQueue(store, nil)
        }
        removePowerObservers()
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.isRunning else { return }
            self.isRunning = true
            self.systemSleeping = false
            self.screenSleeping = false
            self.screenLocked = false
            self.pendingImmediateProbe = false
            self.currentIntervalSeconds = NetworkPollingPolicy.normalIntervalSeconds
            if !self.historyLoaded {
                self.historyLoaded = true
                self.historyStore.ensureDirectoryExists()
                self.historyStore.pruneOldFiles()
                let restored = self.historyStore.loadStartupState()
                self.evaluator.restoreHistory(incidents: restored.incidents, todaySummary: restored.todaySummary)
            }
            self.installPowerObservers()
            self.startPathMonitor()
            self.startDynamicStoreObserver()
            self.runProbeCycle(preemptInFlight: true)
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isRunning = false
            self.pendingImmediateProbe = false
            self.debounceWorkItem?.cancel()
            self.debounceWorkItem = nil
            self.scheduledProbeWorkItem?.cancel()
            self.scheduledProbeWorkItem = nil
            self.pathMonitor?.cancel()
            self.pathMonitor = nil
            if let store = self.dynamicStore {
                SCDynamicStoreSetDispatchQueue(store, nil)
                self.dynamicStore = nil
            }
            self.removePowerObservers()
        }
    }

    func probeNow() {
        queue.async { [weak self] in
            guard let self, self.isRunning else { return }
            // 用户手动点击「复测」代表屏幕已点亮且处于活跃态，重置休眠/锁屏暂停状态并立即抢占采样。
            self.systemSleeping = false
            self.screenSleeping = false
            self.screenLocked = false
            self.debounceWorkItem?.cancel()
            self.debounceWorkItem = nil
            self.scheduledProbeWorkItem?.cancel()
            self.scheduledProbeWorkItem = nil
            self.runProbeCycle(preemptInFlight: true)
        }
    }

    private func scheduleNextProbe(after delay: TimeInterval) {
        scheduledProbeWorkItem?.cancel()
        scheduledProbeWorkItem = nil
        guard isRunning, !isPausedForPower else { return }
        let clamped = max(0.8, delay)
        let item = DispatchWorkItem { [weak self] in
            self?.runProbeCycle(preemptInFlight: false)
        }
        scheduledProbeWorkItem = item
        queue.asyncAfter(deadline: .now() + clamped, execute: item)
    }

    private func installPowerObservers() {
        removePowerObservers()
        let wsCenter = NSWorkspace.shared.notificationCenter
        let distCenter = DistributedNotificationCenter.default()

        workspaceObservers = [
            wsCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: nil) { [weak self] _ in
                self?.handlePowerStateChange(systemSleeping: true)
            },
            wsCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { [weak self] _ in
                self?.handlePowerStateChange(systemSleeping: false, screenSleeping: false, resumeDelay: 1.2)
            },
            wsCenter.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: nil) { [weak self] _ in
                self?.handlePowerStateChange(screenSleeping: true)
            },
            wsCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: nil) { [weak self] _ in
                self?.handlePowerStateChange(screenSleeping: false, resumeDelay: 0.6)
            },
        ]

        distributedObservers = [
            distCenter.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: nil) { [weak self] _ in
                self?.handlePowerStateChange(screenLocked: true)
            },
            distCenter.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: nil) { [weak self] _ in
                self?.handlePowerStateChange(screenSleeping: false, screenLocked: false, resumeDelay: 0.5)
            },
        ]
    }

    private func removePowerObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers { wsCenter.removeObserver(obs) }
        workspaceObservers.removeAll()
        let distCenter = DistributedNotificationCenter.default()
        for obs in distributedObservers { distCenter.removeObserver(obs) }
        distributedObservers.removeAll()
    }

    private func handlePowerStateChange(
        systemSleeping: Bool? = nil,
        screenSleeping: Bool? = nil,
        screenLocked: Bool? = nil,
        resumeDelay: TimeInterval = 0.6
    ) {
        queue.async { [weak self] in
            guard let self, self.isRunning else { return }
            let wasPaused = self.isPausedForPower
            if let systemSleeping { self.systemSleeping = systemSleeping }
            if let screenSleeping { self.screenSleeping = screenSleeping }
            if let screenLocked { self.screenLocked = screenLocked }
            let nowPaused = self.isPausedForPower

            if nowPaused {
                self.scheduledProbeWorkItem?.cancel()
                self.scheduledProbeWorkItem = nil
                self.debounceWorkItem?.cancel()
                self.debounceWorkItem = nil
            } else if wasPaused {
                // 亮屏或解锁后短暂等待网卡恢复关联，随即自动恢复探测。
                self.scheduleNextProbe(after: resumeDelay)
            }
        }
    }

    private func requestImmediateProbe(debounceMs: Int = 220) {
        guard isRunning, !isPausedForPower else { return }
        debounceWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.runProbeCycle(preemptInFlight: true)
        }
        debounceWorkItem = item
        queue.asyncAfter(deadline: .now() + .milliseconds(debounceMs), execute: item)
    }

    private func startPathMonitor() {
        pathMonitor?.cancel()
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] _ in
            guard let self else { return }
            self.queue.async { [weak self] in
                self?.requestImmediateProbe(debounceMs: 220)
            }
        }
        monitor.start(queue: queue)
        pathMonitor = monitor
    }

    private func startDynamicStoreObserver() {
        if let existing = dynamicStore {
            SCDynamicStoreSetDispatchQueue(existing, nil)
            dynamicStore = nil
        }
        let box = WeakMonitorBox(self)
        var ctx = SCDynamicStoreContext(
            version: 0,
            info: Unmanaged.passRetained(box).toOpaque(),
            retain: { ptr in
                guard let ptr else { return nil }
                _ = Unmanaged<WeakMonitorBox>.fromOpaque(ptr).retain()
                return ptr
            },
            release: { ptr in
                guard let ptr else { return }
                Unmanaged<WeakMonitorBox>.fromOpaque(ptr).release()
            },
            copyDescription: nil
        )
        let callback: SCDynamicStoreCallBack = { _, _, info in
            guard let info else { return }
            let weakBox = Unmanaged<WeakMonitorBox>.fromOpaque(info).takeUnretainedValue()
            weakBox.monitor?.requestImmediateProbe(debounceMs: 200)
        }
        guard let store = SCDynamicStoreCreate(nil, "HaloDockNetworkChangeWatcher" as CFString, callback, &ctx) else {
            Unmanaged.passUnretained(box).release()
            return
        }
        Unmanaged.passUnretained(box).release()
        let keys = [
            "State:/Network/Global/IPv4",
            "State:/Network/Global/DNS",
            "State:/Network/Global/Proxies",
        ] as CFArray
        let patterns = [
            "State:/Network/Interface/.*/Link",
            "State:/Network/Service/.*/IPv4",
        ] as CFArray
        if SCDynamicStoreSetNotificationKeys(store, keys, patterns),
           SCDynamicStoreSetDispatchQueue(store, queue) {
            dynamicStore = store
        }
    }

    private func runProbeCycle(preemptInFlight: Bool = false) {
        guard isRunning, !isPausedForPower else { return }
        let nowSec = Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000_000.0
        if inFlight {
            if !preemptInFlight {
                return
            }
            // 短时间内连续收到多次路由变更通知时，合并为当前轮一结束立刻补跑，避免瞬间并发风暴；
            // 若旧探测已飞行超过 350ms（例如正在旧断网网卡上等超时），立即递增 generation 并发抢占新链路探测。
            if (nowSec - lastPreemptUptimeSec) < 0.35 {
                pendingImmediateProbe = true
                return
            }
        }
        scheduledProbeWorkItem?.cancel()
        scheduledProbeWorkItem = nil
        pendingImmediateProbe = false
        inFlight = true
        if preemptInFlight {
            lastPreemptUptimeSec = nowSec
        }
        probeGeneration &+= 1
        let gen = probeGeneration
        sequence = sequence &+ 1
        let seq = sequence

        let iface = Self.discoverPhysicalInterface()
        let proxyCfg = Self.discoverProxyConfiguration()

        let directTarget = Self.directTargets[Int(seq) % Self.directTargets.count]
        let dnsDomain = Self.dnsDomains[Int(seq) % Self.dnsDomains.count]
        let dnsServer = iface.dnsServers.first ?? "223.5.5.5"
        let proxyTarget = Self.proxyTargets[Int(seq) % Self.proxyTargets.count]
        let ifName = iface.name
        let preferTCP = ifName.flatMap { preferTCPDirectByInterface[$0] } ?? false

        let group = DispatchGroup()
        let lock = NSLock()

        var gwMs: Double?
        var gwOk = false
        var directMs: Double?
        var directOk = false
        var detectedTCPFallback = false
        var dnsMs: Double?
        var dnsOk = false
        var proxyPortOk: Bool?
        var proxyMs: Double?
        var proxyOk: Bool?
        var proxyHTTPStatus: Int?

        if iface.isConnected, let gwIP = iface.gatewayIP, let ifName {
            group.enter()
            probeQueue.async {
                var latency = Self.icmpEcho(ip: gwIP, ifName: ifName, seq: seq, timeoutMs: 800)
                if latency == nil {
                    // 部分企业路由器禁 Ping 但开放管理口 80/443，补充一次短超时 TCP 握手避免误报。
                    latency = Self.tcpConnect(host: gwIP, port: 80, ifName: ifName, timeoutMs: 350)
                }
                lock.lock()
                gwMs = latency
                gwOk = (latency != nil)
                lock.unlock()
                group.leave()
            }
        }

        if iface.isConnected, let ifName {
            group.enter()
            probeQueue.async {
                var latency: Double?
                var usedTCP = preferTCP
                if preferTCP {
                    latency = Self.tcpConnect(host: "223.5.5.5", port: 443, ifName: ifName, timeoutMs: 1000)
                } else {
                    latency = Self.icmpEcho(ip: directTarget, ifName: ifName, seq: seq &+ 100, timeoutMs: 1000)
                    if latency == nil && seq <= 2 {
                        // 首次探测若 ICMP 被公司防火墙完全拦截，尝试 TCP 443 确认是否仅禁 Ping。
                        if let tcpMs = Self.tcpConnect(host: "223.5.5.5", port: 443, ifName: ifName, timeoutMs: 900) {
                            latency = tcpMs
                            usedTCP = true
                        }
                    }
                }
                lock.lock()
                directMs = latency
                directOk = (latency != nil)
                detectedTCPFallback = usedTCP
                lock.unlock()
                group.leave()
            }
        }

        if iface.isConnected, let ifName {
            group.enter()
            probeQueue.async {
                let latency = Self.udpDNSProbe(serverIP: dnsServer, domain: dnsDomain, ifName: ifName, timeoutMs: 1000)
                lock.lock()
                dnsMs = latency
                dnsOk = (latency != nil)
                lock.unlock()
                group.leave()
            }
        }

        if proxyCfg.mode.isActive {
            group.enter()
            probeQueue.async {
                let result = Self.probeProxyChannel(config: proxyCfg, target: proxyTarget)
                lock.lock()
                proxyPortOk = result.portReachable
                proxyMs = result.latencyMs
                proxyOk = result.channelReachable
                proxyHTTPStatus = result.httpStatus
                lock.unlock()
                group.leave()
            }
        }

        group.notify(queue: queue) { [weak self] in
            guard let self else { return }
            // 若该轮旧慢超时探测期间已被更新的路由/代理切换抢占，直接丢弃陈旧网卡的过时结果
            guard gen == self.probeGeneration else { return }
            self.inFlight = false
            guard self.isRunning else { return }
            if let ifName, detectedTCPFallback {
                self.preferTCPDirectByInterface[ifName] = true
            }
            let effectiveDirectTarget = detectedTCPFallback ? "223.5.5.5:443" : directTarget
            let sample = NetworkProbeSample(
                timestamp: Date(),
                interface: iface,
                proxyConfig: proxyCfg,
                gatewayLatencyMs: gwMs,
                gatewayReachable: gwOk,
                directLatencyMs: directMs,
                directReachable: directOk,
                directTarget: effectiveDirectTarget,
                dnsLatencyMs: dnsMs,
                dnsReachable: dnsOk,
                dnsTarget: dnsServer,
                proxyPortReachable: proxyPortOk,
                proxyLatencyMs: proxyMs,
                proxyReachable: proxyOk,
                proxyHTTPStatus: proxyHTTPStatus,
                proxyTarget: proxyTarget.host
            )
            let snapshot = self.evaluator.ingest(sample)
            self.historyStore.appendSample(sample, snapshot: snapshot)
            self.historyStore.appendIncidents(self.evaluator.lastNewIncidents, sample: sample, snapshot: snapshot)
            self.currentIntervalSeconds = snapshot.pollingIntervalSeconds
            DispatchQueue.main.async {
                self.onUpdate(snapshot)
            }
            if !self.isPausedForPower {
                if self.pendingImmediateProbe {
                    self.pendingImmediateProbe = false
                    self.runProbeCycle(preemptInFlight: true)
                } else {
                    self.scheduleNextProbe(after: self.currentIntervalSeconds)
                }
            }
        }
    }

    // MARK: - macOS Physical Interface & Proxy Discovery

    private static let virtualInterfacePrefixes = [
        "utun", "tun", "tap", "ppp", "ipsec", "lo", "gif", "stf",
        "anpi", "awdl", "llw", "ap", "bridge", "vmnet", "vmenet"
    ]

    private static func isVirtualInterface(_ bsdName: String) -> Bool {
        let lower = bsdName.lowercased()
        return virtualInterfacePrefixes.contains { lower.hasPrefix($0) }
    }

    private static func hardwareKindMap() -> [String: PhysicalInterfaceKind] {
        var map: [String: PhysicalInterfaceKind] = [:]
        guard let all = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return map }
        for iface in all {
            guard let bsd = SCNetworkInterfaceGetBSDName(iface) as String? else { continue }
            let type = SCNetworkInterfaceGetInterfaceType(iface) as String?
            let name = (SCNetworkInterfaceGetLocalizedDisplayName(iface) as String? ?? "").lowercased()
            if type == (kSCNetworkInterfaceTypeIEEE80211 as String) {
                map[bsd] = .wifi
            } else if type == (kSCNetworkInterfaceTypeWWAN as String) || name.contains("iphone") || name.contains("hotspot") {
                map[bsd] = .cellular
            } else if type == (kSCNetworkInterfaceTypeEthernet as String) {
                map[bsd] = .ethernet
            } else {
                map[bsd] = .other
            }
        }
        return map
    }

    private static func discoverPhysicalInterface() -> PhysicalInterfaceInfo {
        guard let store = SCDynamicStoreCreate(nil, "HaloDockNetworkMonitor" as CFString, nil, nil) else {
            return .disconnected
        }
        let kindMap = hardwareKindMap()

        let globalIPv4 = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        let primaryService = globalIPv4?["PrimaryService"] as? String
        let primaryInterface = globalIPv4?["PrimaryInterface"] as? String
        let globalRouter = globalIPv4?["Router"] as? String

        let setupGlobal = SCDynamicStoreCopyValue(store, "Setup:/Network/Global/IPv4" as CFString) as? [String: Any]
        let serviceOrder = setupGlobal?["ServiceOrder"] as? [String] ?? []

        struct Candidate {
            let serviceID: String
            let bsdName: String
            let kind: PhysicalInterfaceKind
            let localIP: String
            let router: String?
            let orderRank: Int
            let isPrimary: Bool
        }

        var candidates: [Candidate] = []
        if let keys = SCDynamicStoreCopyKeyList(store, "State:/Network/Service/.*/IPv4" as CFString) as? [String] {
            for key in keys {
                guard let dict = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
                      let bsd = dict["InterfaceName"] as? String,
                      !isVirtualInterface(bsd),
                      let addrs = dict["Addresses"] as? [String],
                      let ip = addrs.first(where: { !$0.hasPrefix("127.") && !$0.hasPrefix("169.254.") }) else {
                    continue
                }
                let comps = key.split(separator: "/")
                let serviceID = comps.count >= 4 ? String(comps[3]) : ""
                let router = dict["Router"] as? String
                let kind = kindMap[bsd] ?? (bsd == "en0" ? .wifi : .ethernet)
                let rank = serviceOrder.firstIndex(of: serviceID) ?? Int.max
                let isPrim = (serviceID == primaryService && bsd == primaryInterface)
                candidates.append(Candidate(
                    serviceID: serviceID,
                    bsdName: bsd,
                    kind: kind,
                    localIP: ip,
                    router: router,
                    orderRank: rank,
                    isPrimary: isPrim
                ))
            }
        }

        // 按「主服务优先 → 具备默认网关优先 → macOS 服务优先级顺序」选出真实物理出口网卡。
        candidates.sort { a, b in
            if a.isPrimary != b.isPrimary { return a.isPrimary }
            let aHasGw = (a.router != nil && !(a.router?.isEmpty ?? true))
            let bHasGw = (b.router != nil && !(b.router?.isEmpty ?? true))
            if aHasGw != bHasGw { return aHasGw }
            if a.orderRank != b.orderRank { return a.orderRank < b.orderRank }
            return a.bsdName < b.bsdName
        }

        guard let chosen = candidates.first else {
            return .disconnected
        }

        let activePhysicalNames = Array(NSOrderedSet(array: candidates.map(\.bsdName))) as? [String] ?? [chosen.bsdName]
        let gatewayIP = chosen.router ?? (chosen.bsdName == primaryInterface ? globalRouter : nil)
        let dnsServers = discoverPhysicalDNS(store: store, serviceID: chosen.serviceID)
        let wifiInfo = (chosen.kind == .wifi) ? readWiFiRadioInfo(interfaceName: chosen.bsdName) : nil

        return PhysicalInterfaceInfo(
            name: chosen.bsdName,
            kind: chosen.kind,
            localIP: chosen.localIP,
            gatewayIP: gatewayIP,
            dnsServers: dnsServers,
            activePhysicalNames: activePhysicalNames,
            wifi: wifiInfo
        )
    }

    private static func discoverPhysicalDNS(store: SCDynamicStore, serviceID: String) -> [String] {
        var result: [String] = []
        func collect(_ raw: Any?) {
            guard let dict = raw as? [String: Any], let list = dict["ServerAddresses"] as? [String] else { return }
            for ip in list where isValidDirectIPv4DNS(ip) && !result.contains(ip) {
                result.append(ip)
            }
        }
        if !serviceID.isEmpty {
            collect(SCDynamicStoreCopyValue(store, "State:/Network/Service/\(serviceID)/DNS" as CFString))
        }
        if result.isEmpty {
            collect(SCDynamicStoreCopyValue(store, "State:/Network/Global/DNS" as CFString))
        }
        return result
    }

    private static func isValidDirectIPv4DNS(_ ip: String) -> Bool {
        guard !ip.contains(":"),
              !ip.hasPrefix("127."),
              !ip.hasPrefix("198.18."),
              !ip.hasPrefix("198.19."),
              !ip.hasPrefix("0.") else { return false }
        var addr = in_addr()
        return inet_pton(AF_INET, ip, &addr) == 1
    }

    private static func readWiFiRadioInfo(interfaceName: String) -> WiFiRadioInfo? {
        guard let iface = CWWiFiClient.shared().interface(withName: interfaceName), iface.powerOn() else {
            return nil
        }
        let rssi = iface.rssiValue()
        let noise = iface.noiseMeasurement()
        let tx = iface.transmitRate()
        guard rssi != 0 || tx > 0 else { return nil }
        let channel = iface.wlanChannel()
        let bandLabel: String?
        if let channel {
            switch channel.channelBand {
            case .band2GHz: bandLabel = "2.4GHz"
            case .band5GHz: bandLabel = "5GHz"
            case .band6GHz: bandLabel = "6GHz"
            default: bandLabel = nil
            }
        } else {
            bandLabel = nil
        }
        return WiFiRadioInfo(
            rssi: rssi,
            noise: noise,
            transmitRateMbps: tx,
            channelNumber: channel?.channelNumber,
            bandLabel: bandLabel,
            ssid: iface.ssid()
        )
    }

    private static func discoverProxyConfiguration() -> ProxyConfigurationInfo {
        let store = SCDynamicStoreCreate(nil, "HaloDockProxyReader" as CFString, nil, nil)
        let proxies = (store.flatMap { SCDynamicStoreCopyProxies($0) as? [String: Any] }) ?? [:]

        let httpEnabled = (proxies[kSCPropNetProxiesHTTPEnable as String] as? Int ?? 0) == 1
        let httpsEnabled = (proxies[kSCPropNetProxiesHTTPSEnable as String] as? Int ?? 0) == 1
        let socksEnabled = (proxies[kSCPropNetProxiesSOCKSEnable as String] as? Int ?? 0) == 1

        var httpHost: String?
        var httpPort: UInt16?
        if httpEnabled, let host = proxies[kSCPropNetProxiesHTTPProxy as String] as? String, !host.isEmpty,
           let portNum = proxies[kSCPropNetProxiesHTTPPort as String] as? Int, portNum > 0, portNum <= 65535 {
            httpHost = host
            httpPort = UInt16(portNum)
        } else if httpsEnabled, let host = proxies[kSCPropNetProxiesHTTPSProxy as String] as? String, !host.isEmpty,
                  let portNum = proxies[kSCPropNetProxiesHTTPSPort as String] as? Int, portNum > 0, portNum <= 65535 {
            httpHost = host
            httpPort = UInt16(portNum)
        }

        var socksHost: String?
        var socksPort: UInt16?
        if socksEnabled, let host = proxies[kSCPropNetProxiesSOCKSProxy as String] as? String, !host.isEmpty,
           let portNum = proxies[kSCPropNetProxiesSOCKSPort as String] as? Int, portNum > 0, portNum <= 65535 {
            socksHost = host
            socksPort = UInt16(portNum)
        }

        let hasSystemProxy = (httpHost != nil && httpPort != nil) || (socksHost != nil && socksPort != nil)
        let tunIface = detectActiveTUNInterface(store: store)
        let mode: ProxyChannelMode
        if hasSystemProxy && tunIface != nil {
            mode = .systemAndTun
        } else if hasSystemProxy {
            mode = .systemProxy
        } else if tunIface != nil {
            mode = .tun
        } else {
            mode = .direct
        }

        return ProxyConfigurationInfo(
            mode: mode,
            httpHost: httpHost,
            httpPort: httpPort,
            socksHost: socksHost,
            socksPort: socksPort,
            tunInterface: tunIface
        )
    }

    private static func detectActiveTUNInterface(store: SCDynamicStore?) -> String? {
        if let store,
           let global = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
           let primary = global["PrimaryInterface"] as? String,
           primary.lowercased().hasPrefix("utun") {
            return primary
        }
        var addrsPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrsPtr) == 0, let first = addrsPtr else { return nil }
        defer { freeifaddrs(first) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_RUNNING) != 0,
                  let namePtr = current.pointee.ifa_name,
                  let sa = current.pointee.ifa_addr,
                  sa.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            let name = String(cString: namePtr)
            guard name.lowercased().hasPrefix("utun") else { continue }
            var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &hostBuf, socklen_t(hostBuf.count), nil, 0, NI_NUMERICHOST) == 0 {
                let ip = String(cString: hostBuf)
                // Mihomo/FlClash/Sing-box/WireGuard TUN 通常分配 198.18.x.x / 172.19.x.x / 100.64.x.x / 10.x.x.x。
                if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                    return name
                }
            }
        }
        return nil
    }

    // MARK: - Low-Level Bound Physical Probes & Proxy Probes

    private static func bindToInterface(fd: Int32, ifName: String?) {
        guard let ifName, !ifName.isEmpty else { return }
        var idx = if_nametoindex(ifName)
        if idx != 0 {
            _ = setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &idx, socklen_t(MemoryLayout<UInt32>.size))
        }
    }

    private static func resolveIPv4(_ host: String) -> in_addr? {
        var direct = in_addr()
        if inet_pton(AF_INET, host, &direct) == 1 {
            return direct
        }
        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_STREAM
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &res) == 0, let first = res else { return nil }
        defer { freeaddrinfo(first) }
        guard let sa = first.pointee.ai_addr else { return nil }
        return sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
    }

    private static func icmpEcho(ip: String, ifName: String, seq: UInt16, timeoutMs: Int32) -> Double? {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        bindToInterface(fd: fd, ifName: ifName)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return nil }

        let ident = UInt16.random(in: 1...65000)
        var pkt = [UInt8](repeating: 0, count: 64)
        pkt[0] = 8; pkt[1] = 0
        pkt[4] = UInt8(ident >> 8); pkt[5] = UInt8(ident & 0xFF)
        pkt[6] = UInt8(seq >> 8); pkt[7] = UInt8(seq & 0xFF)
        for i in 8..<64 { pkt[i] = UInt8(i & 0xFF) }
        var sum: UInt32 = 0
        for i in stride(from: 0, to: pkt.count, by: 2) {
            sum += (UInt32(pkt[i]) << 8) | UInt32(pkt[i + 1])
        }
        while (sum >> 16) != 0 { sum = (sum & 0xFFFF) + (sum >> 16) }
        let cksum = ~UInt16(sum & 0xFFFF)
        pkt[2] = UInt8(cksum >> 8); pkt[3] = UInt8(cksum & 0xFF)

        let t0 = DispatchTime.now().uptimeNanoseconds
        let sent = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                sendto(fd, pkt, pkt.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard sent == pkt.count else { return nil }

        let deadline = t0 + UInt64(max(100, timeoutMs)) * 1_000_000
        var buf = [UInt8](repeating: 0, count: 512)
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            if now >= deadline { return nil }
            let remMs = Int32(max(1, (deadline - now) / 1_000_000))
            var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            if poll(&pfd, 1, remMs) <= 0 { return nil }
            let n = recv(fd, &buf, buf.count, 0)
            if n <= 0 { continue }
            let dt = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0
            let ihl = (n >= 20 && (buf[0] >> 4) == 4) ? Int(buf[0] & 0x0F) * 4 : 0
            if n >= ihl + 8 && buf[ihl] == 0 {
                let rSeq = (UInt16(buf[ihl + 6]) << 8) | UInt16(buf[ihl + 7])
                if rSeq == seq { return dt }
            }
        }
    }

    private static func tcpConnect(host: String, port: UInt16, ifName: String?, timeoutMs: Int32) -> Double? {
        guard let ipv4 = resolveIPv4(host) else { return nil }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        bindToInterface(fd: fd, ifName: ifName)
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = ipv4

        let t0 = DispatchTime.now().uptimeNanoseconds
        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if rc == 0 {
            return Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0
        }
        guard errno == EINPROGRESS else { return nil }
        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        guard poll(&pfd, 1, timeoutMs) > 0 else { return nil }
        var err: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len)
        guard err == 0 else { return nil }
        return Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0
    }

    private static func udpDNSProbe(serverIP: String, domain: String, ifName: String, timeoutMs: Int32) -> Double? {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        bindToInterface(fd: fd, ifName: ifName)

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(53).bigEndian
        guard inet_pton(AF_INET, serverIP, &addr.sin_addr) == 1 else { return nil }

        let txid = UInt16.random(in: 1...65535)
        var pkt: [UInt8] = [
            UInt8(txid >> 8), UInt8(txid & 0xFF),
            0x01, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
        ]
        for label in domain.split(separator: ".") {
            let bytes = Array(label.utf8)
            guard !bytes.isEmpty, bytes.count <= 63 else { return nil }
            pkt.append(UInt8(bytes.count))
            pkt.append(contentsOf: bytes)
        }
        pkt.append(contentsOf: [0x00, 0x00, 0x01, 0x00, 0x01])

        let t0 = DispatchTime.now().uptimeNanoseconds
        let sent = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                sendto(fd, pkt, pkt.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard sent == pkt.count else { return nil }

        var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        guard poll(&pfd, 1, timeoutMs) > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: 512)
        let n = recv(fd, &buf, buf.count, 0)
        let dt = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0
        guard n >= 12, buf[0] == pkt[0], buf[1] == pkt[1] else { return nil }
        let rcode = buf[3] & 0x0F
        let ancount = (UInt16(buf[6]) << 8) | UInt16(buf[7])
        return (rcode == 0 && ancount > 0) ? dt : nil
    }

    private struct ProxyProbeResult {
        let portReachable: Bool?
        let channelReachable: Bool
        let latencyMs: Double?
        let httpStatus: Int?
    }

    private static func probeProxyChannel(
        config: ProxyConfigurationInfo,
        target: (url: String, host: String, path: String)
    ) -> ProxyProbeResult {
        if let host = config.httpHost, let port = config.httpPort {
            return probeViaHTTPProxy(host: host, port: port, target: target)
        }
        if let host = config.socksHost, let port = config.socksPort {
            return probeViaSOCKS5Proxy(host: host, port: port, target: target)
        }
        // 纯 TUN 虚拟网卡模式：不设 IP_BOUND_IF，经系统默认路由（utun）请求海外 204 检测接口。
        return probeViaTUNRoute(target: target)
    }

    private static func connectNonBlocking(host: String, port: UInt16, timeoutMs: Int32) -> Int32? {
        guard let ipv4 = resolveIPv4(host) else { return nil }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        var noSigPipe: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr = ipv4

        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if rc == 0 { return fd }
        guard errno == EINPROGRESS else { close(fd); return nil }
        var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        guard poll(&pfd, 1, timeoutMs) > 0 else { close(fd); return nil }
        var err: Int32 = 0
        var len = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len)
        guard err == 0 else { close(fd); return nil }
        return fd
    }

    private static func sendAll(fd: Int32, bytes: [UInt8], timeoutMs: Int32) -> Bool {
        var offset = 0
        let deadline = DispatchTime.now().uptimeNanoseconds + UInt64(max(100, timeoutMs)) * 1_000_000
        while offset < bytes.count {
            let now = DispatchTime.now().uptimeNanoseconds
            if now >= deadline { return false }
            let remMs = Int32(max(1, (deadline - now) / 1_000_000))
            var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            guard poll(&pfd, 1, remMs) > 0 else { return false }
            let written = bytes.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return send(fd, base.advanced(by: offset), bytes.count - offset, 0)
            }
            if written <= 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK { continue }
                return false
            }
            offset += written
        }
        return true
    }

    private static func recvSome(fd: Int32, maxBytes: Int, timeoutMs: Int32) -> [UInt8]? {
        var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        guard poll(&pfd, 1, timeoutMs) > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: maxBytes)
        let n = recv(fd, &buf, buf.count, 0)
        guard n > 0 else { return nil }
        return Array(buf[0..<n])
    }

    private static func parseHTTPStatus(_ bytes: [UInt8]) -> Int? {
        guard let text = String(bytes: bytes, encoding: .utf8),
              let firstLine = text.split(separator: "\r\n", maxSplits: 1).first else { return nil }
        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2, parts[0].hasPrefix("HTTP/") else { return nil }
        return Int(parts[1])
    }

    private static func probeViaHTTPProxy(
        host: String,
        port: UInt16,
        target: (url: String, host: String, path: String)
    ) -> ProxyProbeResult {
        let t0 = DispatchTime.now().uptimeNanoseconds
        guard let fd = connectNonBlocking(host: host, port: port, timeoutMs: 600) else {
            return ProxyProbeResult(portReachable: false, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }
        defer { close(fd) }

        let req = "GET \(target.url) HTTP/1.1\r\nHost: \(target.host)\r\nUser-Agent: HaloDock-NetProbe/1.0\r\nProxy-Connection: close\r\nConnection: close\r\n\r\n"
        guard sendAll(fd: fd, bytes: Array(req.utf8), timeoutMs: 600),
              let resp = recvSome(fd: fd, maxBytes: 512, timeoutMs: 1600),
              let status = parseHTTPStatus(resp) else {
            return ProxyProbeResult(portReachable: true, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }
        let dt = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0
        let ok = (200...399).contains(status)
        return ProxyProbeResult(portReachable: true, channelReachable: ok, latencyMs: ok ? dt : nil, httpStatus: status)
    }

    private static func probeViaSOCKS5Proxy(
        host: String,
        port: UInt16,
        target: (url: String, host: String, path: String)
    ) -> ProxyProbeResult {
        let t0 = DispatchTime.now().uptimeNanoseconds
        guard let fd = connectNonBlocking(host: host, port: port, timeoutMs: 600) else {
            return ProxyProbeResult(portReachable: false, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }
        defer { close(fd) }

        // SOCKS5 greeting: VER=5, NMETHODS=1, METHOD=0 (no auth)
        guard sendAll(fd: fd, bytes: [0x05, 0x01, 0x00], timeoutMs: 600),
              let greet = recvSome(fd: fd, maxBytes: 8, timeoutMs: 800),
              greet.count >= 2, greet[0] == 0x05, greet[1] == 0x00 else {
            return ProxyProbeResult(portReachable: true, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }

        let hostBytes = Array(target.host.utf8)
        guard hostBytes.count <= 255 else {
            return ProxyProbeResult(portReachable: true, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }
        var connectReq: [UInt8] = [0x05, 0x01, 0x00, 0x03, UInt8(hostBytes.count)]
        connectReq.append(contentsOf: hostBytes)
        connectReq.append(contentsOf: [0x00, 0x50]) // port 80
        guard sendAll(fd: fd, bytes: connectReq, timeoutMs: 600),
              let reply = recvSome(fd: fd, maxBytes: 32, timeoutMs: 1400),
              reply.count >= 2, reply[0] == 0x05, reply[1] == 0x00 else {
            return ProxyProbeResult(portReachable: true, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }

        let httpReq = "GET \(target.path) HTTP/1.1\r\nHost: \(target.host)\r\nUser-Agent: HaloDock-NetProbe/1.0\r\nConnection: close\r\n\r\n"
        guard sendAll(fd: fd, bytes: Array(httpReq.utf8), timeoutMs: 600),
              let resp = recvSome(fd: fd, maxBytes: 512, timeoutMs: 1400),
              let status = parseHTTPStatus(resp) else {
            return ProxyProbeResult(portReachable: true, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }
        let dt = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0
        let ok = (200...399).contains(status)
        return ProxyProbeResult(portReachable: true, channelReachable: ok, latencyMs: ok ? dt : nil, httpStatus: status)
    }

    private static func probeViaTUNRoute(target: (url: String, host: String, path: String)) -> ProxyProbeResult {
        guard let url = URL(string: target.url) else {
            return ProxyProbeResult(portReachable: nil, channelReachable: false, latencyMs: nil, httpStatus: nil)
        }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 1.7
        cfg.timeoutIntervalForResource = 1.8
        cfg.waitsForConnectivity = false
        cfg.connectionProxyDictionary = [:]
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let session = URLSession(configuration: cfg)
        defer { session.invalidateAndCancel() }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("HaloDock-NetProbe/1.0", forHTTPHeaderField: "User-Agent")

        let sem = DispatchSemaphore(value: 0)
        var status: Int?
        let t0 = DispatchTime.now().uptimeNanoseconds
        let task = session.dataTask(with: req) { _, response, _ in
            status = (response as? HTTPURLResponse)?.statusCode
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + .milliseconds(1800))
        let dt = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1_000_000.0
        if let code = status, (200...399).contains(code) {
            return ProxyProbeResult(portReachable: nil, channelReachable: true, latencyMs: dt, httpStatus: code)
        }
        return ProxyProbeResult(portReachable: nil, channelReachable: false, latencyMs: nil, httpStatus: status)
    }
}
#endif
