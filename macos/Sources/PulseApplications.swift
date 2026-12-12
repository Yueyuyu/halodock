import CoreFoundation
import Foundation

enum PulseAppID: String, CaseIterable, Identifiable, Equatable, Hashable {
    case codex = "codex"
    case cursor = "cursor"
    case claude = "claude"
    case grokBot = "grok-bot"
    case zcode = "zcode"
    case kimi = "kimi"
    case doubaoWork = "doubao-work"
    case workbuddy = "workbuddy"
    case antigravity = "antigravity"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .codex: return "Codex"
        case .cursor: return "Cursor"
        case .claude: return "Claude"
        case .grokBot: return "Grok Bot"
        case .zcode: return "ZCode"
        case .kimi: return "Kimi"
        case .doubaoWork: return "豆包工作"
        case .workbuddy: return "WorkBuddy"
        case .antigravity: return "Antigravity"
        }
    }

    /// 无公开品牌 SVG 时的简洁文字标记（与 ui-design-lab 保持一致）。
    var brandMonogram: String {
        switch self {
        case .zcode: return "Z"
        case .doubaoWork: return "豆"
        case .workbuddy: return "W"
        default: return String(displayName.prefix(1))
        }
    }

    var bundleIdentifiers: [String] {
        switch self {
        case .codex: return ["com.openai.codex"]
        case .cursor: return ["com.todesktop.230313mzl4w4u92"]
        case .claude: return ["com.anthropic.claudefordesktop"]
        case .grokBot: return ["com.anysphere.sand"]
        case .zcode: return ["com.zcode.desktop", "ai.zcode.desktop"]
        case .kimi: return ["com.moonshot.kimi", "ai.moonshot.kimi"]
        case .doubaoWork: return ["com.bytedance.doubaowork", "com.bytedance.doubao.work"]
        case .workbuddy: return ["com.workbuddy.desktop", "com.tencent.workbuddy"]
        case .antigravity: return ["com.google.antigravity"]
        }
    }

    /// 用于补充匹配已打开的常规桌面窗口（只匹配 regular GUI 应用，不把后台 CLI 或辅助工具误判为桌面窗口）。
    var desktopProcessNames: [String] {
        switch self {
        case .codex: return []
        case .cursor: return ["cursor"]
        case .claude: return ["claude"]
        case .grokBot: return ["grok bot"]
        case .zcode: return ["zcode"]
        case .kimi: return ["kimi"]
        case .doubaoWork: return ["doubaowork", "豆包工作"]
        case .workbuddy: return ["workbuddy"]
        case .antigravity: return ["antigravity"]
        }
    }

    var bundleIdentifier: String { bundleIdentifiers.first ?? "" }
    var canAuthorize: Bool { self == .cursor || self == .claude || self == .grokBot }
    var canReadQuota: Bool { self == .codex || canAuthorize || self == .antigravity }
    var supportsTelemetry: Bool { self == .codex || self == .antigravity }
    var supportsTasks: Bool { self == .codex }
}

/// 纯函数应用顺序规范化与重排逻辑（支持在可见应用子集内重排，并保持未打开应用的相对位置）。
enum PulseAppOrdering {
    static func normalize(_ raw: [String]?) -> [PulseAppID] {
        var result: [PulseAppID] = []
        var seen: Set<PulseAppID> = []
        for item in raw ?? [] {
            if let id = PulseAppID(rawValue: item), !seen.contains(id) {
                seen.insert(id)
                result.append(id)
            }
        }
        for id in PulseAppID.allCases where !seen.contains(id) {
            result.append(id)
        }
        return result
    }

    static func reorder(order: [PulseAppID], visible: [PulseAppID], moving id: PulseAppID, toVisibleIndex targetIndex: Int) -> [PulseAppID] {
        guard visible.count > 1,
              let fromVisible = visible.firstIndex(of: id) else { return order }
        let clampedTarget = min(max(targetIndex, 0), visible.count - 1)
        guard fromVisible != clampedTarget else { return order }

        var nextVisible = visible
        let moved = nextVisible.remove(at: fromVisible)
        nextVisible.insert(moved, at: clampedTarget)

        let visibleSet = Set(visible)
        var cursor = 0
        return order.map { item in
            guard visibleSet.contains(item) else { return item }
            defer { cursor += 1 }
            return cursor < nextVisible.count ? nextVisible[cursor] : item
        }
    }
}

/// 活体品牌图腾状态机（纯 Foundation，跨平台可单测，覆盖全部 9 款应用的 6 态 + 离线态）。
enum PulseBrandMood: String, Equatable {
    case idle
    case working
    case thinking
    case attention
    case celebrating
    case spent
    case offline

    var requiresActiveFrameRate: Bool {
        switch self {
        case .working, .thinking, .attention, .celebrating: return true
        case .idle, .spent, .offline: return false
        }
    }
}

struct PulseBrandMotionFrame: Equatable {
    let offsetX: Double
    let offsetY: Double
    let rotationDegrees: Double
    let scaleX: Double
    let scaleY: Double
    let opacity: Double
    let whiteBloomAlpha: Double
    let thrustGlowAlpha: Double
    let showOuterAttentionDot: Bool
    let attentionDotPulse: Double
    let showThinkingDots: Bool
    let showCelebrationStars: Bool
    let showWorkingSparks: Bool
    let grokCometAngle: Double?
    let energy: Double
}

enum PulseBrandMotionKinematics {
    static let telemetryActiveFreshness: TimeInterval = 30.0
    static let celebrationDuration: TimeInterval = 2.6
    static let attentionBouncePeriod: TimeInterval = 1.85

    static func resolveMood(
        muted: Bool,
        quotaState: AppQuotaState,
        outerRemaining: Int?,
        hasAttentionTask: Bool,
        hasRunningTask: Bool,
        isCelebrating: Bool,
        telemetry: ThreadTelemetry?,
        now: Date = Date()
    ) -> PulseBrandMood {
        if muted { return .offline }
        if hasAttentionTask { return .attention }
        if quotaState == .ready, outerRemaining == 0 { return .spent }
        if isCelebrating { return .celebrating }
        if quotaState == .loading || quotaState == .authorizing { return .thinking }
        let telemetryActive: Bool
        if let tel = telemetry, tel.tokensPerSecond > 0 {
            let age = now.timeIntervalSince(tel.updatedAt)
            telemetryActive = age >= -5.0 && age <= telemetryActiveFreshness
        } else {
            telemetryActive = false
        }
        if hasRunningTask || telemetryActive { return .working }
        return .idle
    }

    static func sample(
        appID: PulseAppID,
        mood: PulseBrandMood,
        speedTps: Double?,
        time: TimeInterval,
        motionEnabled: Bool,
        phase: MotionPhase? = nil
    ) -> PulseBrandMotionFrame {
        let t = max(0.0, time)
        let clampedSpeed = max(0.0, min(speedTps ?? 60.0, 260.0))
        let energy = min(2.2, 0.78 + clampedSpeed / 95.0)

        let waveTime = phase?.wave ?? t * energy
        if !motionEnabled || mood == .offline {
            return PulseBrandMotionFrame(
                offsetX: 0,
                offsetY: mood == .spent ? 0.08 : 0,
                rotationDegrees: mood == .spent ? -6.0 : 0,
                scaleX: 1,
                scaleY: 1,
                opacity: (mood == .offline || mood == .spent) ? 0.55 : 1.0,
                whiteBloomAlpha: 0,
                thrustGlowAlpha: 0,
                showOuterAttentionDot: mood == .attention,
                attentionDotPulse: 0.5,
                showThinkingDots: mood == .thinking,
                showCelebrationStars: false,
                showWorkingSparks: false,
                grokCometAngle: nil,
                energy: 1.0
            )
        }

        switch mood {
        case .attention:
            // A + 外环暖黄点：原生 macOS Dock 式克制轻跃（零图标染色）+ 外环 2 点钟暖黄呼吸点。
            let ph = min(1, t / attentionBouncePeriod)
            var dy = 0.0
            var sx = 1.0
            var sy = 1.0
            var bloom = 0.0
            if ph < 0.09 {
                let s = sin((ph / 0.09) * .pi)
                dy = 0.055 * s
                sx = 1.0 + 0.07 * s
                sy = 1.0 - 0.07 * s
            } else if ph < 0.36 {
                let arc = sin(((ph - 0.09) / 0.27) * .pi)
                dy = -0.22 * arc
                sx = 1.0 - 0.06 * arc
                sy = 1.0 + 0.08 * arc
                bloom = 0.26 * arc
            } else if ph < 0.50 {
                let u = (ph - 0.36) / 0.14
                let settle = sin(u * .pi)
                dy = -0.065 * settle
                sx = 1.0 + (1.0 - u) * settle * 0.04
                sy = 1.0 - (1.0 - u) * settle * 0.04
                bloom = (1.0 - u) * 0.16
            }
            let dotPulse = ph < 0.5 ? 0.5 - 0.5 * cos(t * 3.1) : 0
            return PulseBrandMotionFrame(
                offsetX: 0, offsetY: dy, rotationDegrees: 0, scaleX: sx, scaleY: sy,
                opacity: 1.0, whiteBloomAlpha: bloom, thrustGlowAlpha: 0,
                showOuterAttentionDot: true, attentionDotPulse: dotPulse,
                showThinkingDots: false, showCelebrationStars: false,
                showWorkingSparks: false, grokCometAngle: nil, energy: 1.0
            )

        case .celebrating:
            let hop = sin(min(1, t / celebrationDuration) * .pi)
            let rot: Double
            if appID == .codex || appID == .claude {
                rot = hop * 9.0
            } else {
                rot = -hop * 7.0
            }
            return PulseBrandMotionFrame(
                offsetX: 0,
                offsetY: -hop * 0.15,
                rotationDegrees: rot,
                scaleX: 1 - hop * 0.04,
                scaleY: 1 + hop * 0.05,
                opacity: 1.0, whiteBloomAlpha: 0.12 * hop, thrustGlowAlpha: 0,
                showOuterAttentionDot: false, attentionDotPulse: 0,
                showThinkingDots: false, showCelebrationStars: true,
                showWorkingSparks: false,
                grokCometAngle: appID == .grokBot ? t * 4.4 : nil,
                energy: 1.5
            )

        case .thinking:
            let breath = sin(t * 2.4)
            return PulseBrandMotionFrame(
                offsetX: sin(t * 1.3) * 0.035,
                offsetY: sin(t * 1.9) * 0.045,
                rotationDegrees: -9.5 + sin(t * 1.3) * 3.5,
                scaleX: 0.98 + breath * 0.025,
                scaleY: 1.02 - breath * 0.025,
                opacity: 1.0, whiteBloomAlpha: 0.09 + 0.06 * breath, thrustGlowAlpha: 0,
                showOuterAttentionDot: false, attentionDotPulse: 0,
                showThinkingDots: true, showCelebrationStars: false,
                showWorkingSparks: false, grokCometAngle: nil, energy: 1.0
            )

        case .working:
            switch appID {
            case .codex:
                let degPerSec = 48.0 + clampedSpeed * 0.95
                let pulse = 1.0 + sin(waveTime * 4.6) * 0.045
                return PulseBrandMotionFrame(
                    offsetX: 0, offsetY: 0,
                    rotationDegrees: (phase?.degrees ?? t * degPerSec).truncatingRemainder(dividingBy: 360.0),
                    scaleX: pulse, scaleY: pulse,
                    opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                    showOuterAttentionDot: false, attentionDotPulse: 0,
                    showThinkingDots: false, showCelebrationStars: false,
                    showWorkingSparks: clampedSpeed >= 60.0, grokCometAngle: nil, energy: energy
                )
            case .antigravity:
                let sway = sin(waveTime * 3.0)
                let lift = -0.03 + sin(waveTime * 4.2) * 0.065
                let glow = 0.22 + 0.14 * sin(t * 7.5)
                return PulseBrandMotionFrame(
                    offsetX: sway * 0.045, offsetY: lift,
                    rotationDegrees: sway * 4.5,
                    scaleX: 1.0 + cos(waveTime * 4.2) * 0.03,
                    scaleY: 1.0 - cos(waveTime * 4.2) * 0.03,
                    opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: glow,
                    showOuterAttentionDot: false, attentionDotPulse: 0,
                    showThinkingDots: false, showCelebrationStars: false,
                    showWorkingSparks: clampedSpeed >= 40.0, grokCometAngle: nil, energy: energy
                )
            case .grokBot:
                let tilt = sin(waveTime * 3.2) * 5.2
                let sc = 1.0 + sin(t * 3.2) * 0.035
                return PulseBrandMotionFrame(
                    offsetX: 0, offsetY: 0, rotationDegrees: tilt,
                    scaleX: sc, scaleY: sc,
                    opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                    showOuterAttentionDot: false, attentionDotPulse: 0,
                    showThinkingDots: false, showCelebrationStars: false,
                    showWorkingSparks: false,
                    grokCometAngle: phase?.comet ?? t * (2.6 + clampedSpeed / 95.0),
                    energy: energy
                )
            case .claude:
                let degPerSec = 26.0 + clampedSpeed * 0.42
                let sc = 1.0 + sin(waveTime * 4.0) * 0.055
                return PulseBrandMotionFrame(
                    offsetX: 0, offsetY: 0,
                    rotationDegrees: (phase?.degrees ?? t * degPerSec).truncatingRemainder(dividingBy: 360.0),
                    scaleX: sc, scaleY: sc,
                    opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                    showOuterAttentionDot: false, attentionDotPulse: 0,
                    showThinkingDots: false, showCelebrationStars: false,
                    showWorkingSparks: true, grokCometAngle: nil, energy: energy
                )
            case .cursor:
                return PulseBrandMotionFrame(
                    offsetX: sin(waveTime * 3.4) * 0.03,
                    offsetY: sin(t * 4.4) * 0.04,
                    rotationDegrees: sin(waveTime * 3.4) * 6.0,
                    scaleX: 1.03, scaleY: 1.03,
                    opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                    showOuterAttentionDot: false, attentionDotPulse: 0,
                    showThinkingDots: false, showCelebrationStars: false,
                    showWorkingSparks: true, grokCometAngle: nil, energy: energy
                )
            case .kimi:
                let sc = 1.0 + sin(waveTime * 4.2) * 0.055
                return PulseBrandMotionFrame(
                    offsetX: 0, offsetY: -abs(sin(t * 3.4)) * 0.05,
                    rotationDegrees: sin(t * 3.4) * 3.5,
                    scaleX: sc, scaleY: sc,
                    opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                    showOuterAttentionDot: false, attentionDotPulse: 0,
                    showThinkingDots: false, showCelebrationStars: false,
                    showWorkingSparks: true, grokCometAngle: nil, energy: energy
                )
            case .zcode, .doubaoWork, .workbuddy:
                let wave = cos(waveTime * 4.0)
                return PulseBrandMotionFrame(
                    offsetX: 0, offsetY: -abs(sin(t * 3.6)) * 0.05,
                    rotationDegrees: sin(t * 3.6) * 3.5,
                    scaleX: 1.0 + wave * 0.05, scaleY: 1.0 - wave * 0.05,
                    opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                    showOuterAttentionDot: false, attentionDotPulse: 0,
                    showThinkingDots: false, showCelebrationStars: false,
                    showWorkingSparks: true, grokCometAngle: nil, energy: energy
                )
            }

        case .spent:
            let breath = sin(t * 1.3)
            return PulseBrandMotionFrame(
                offsetX: 0, offsetY: 0.10 + breath * 0.015,
                rotationDegrees: -7.0,
                scaleX: 1.04, scaleY: 0.91,
                opacity: 0.54, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                showOuterAttentionDot: false, attentionDotPulse: 0,
                showThinkingDots: false, showCelebrationStars: false,
                showWorkingSparks: false, grokCometAngle: nil, energy: 1.0
            )

        case .idle:
            let breath = sin(t * 2.1)
            let rot: Double
            switch appID {
            case .codex: rot = (t * 10.0).truncatingRemainder(dividingBy: 360.0)
            case .claude: rot = (t * 7.5).truncatingRemainder(dividingBy: 360.0)
            default: rot = 0
            }
            let dy = appID == .antigravity ? sin(t * 2.0) * 0.045 : 0.0
            return PulseBrandMotionFrame(
                offsetX: 0, offsetY: dy, rotationDegrees: rot,
                scaleX: 1.0 + breath * 0.028, scaleY: 1.0 - breath * 0.028,
                opacity: 1.0, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                showOuterAttentionDot: false, attentionDotPulse: 0,
                showThinkingDots: false, showCelebrationStars: false,
                showWorkingSparks: false,
                grokCometAngle: appID == .grokBot ? t * 1.1 : nil,
                energy: 1.0
            )

        case .offline:
            return PulseBrandMotionFrame(
                offsetX: 0, offsetY: 0, rotationDegrees: 0, scaleX: 1, scaleY: 1,
                opacity: 0.55, whiteBloomAlpha: 0, thrustGlowAlpha: 0,
                showOuterAttentionDot: false, attentionDotPulse: 0,
                showThinkingDots: false, showCelebrationStars: false,
                showWorkingSparks: false, grokCometAngle: nil, energy: 1.0
            )
        }
    }
}

enum AppQuotaState: String, Equatable {
    case ready
    case loading
    case signedOut = "signed-out"
    case authorizing
    case unavailable
    case unsupported
    case rateLimited = "rate-limited"
    case error
}

enum AppReadMode: String, Equatable {
    case auto
    case web
    case off
}

struct QuotaWindow: Equatable, Identifiable {
    let id: String
    let label: String
    let remaining: Int
    let remainingPercent: Double
    let reset: Date?
    let group: String?
    let shortTag: String

    init(
        id: String,
        label: String,
        remaining: Int,
        remainingPercent: Double? = nil,
        reset: Date?,
        group: String? = nil,
        shortTag: String? = nil
    ) {
        self.id = id
        self.label = label
        self.remaining = remaining
        self.remainingPercent = remainingPercent ?? Double(remaining)
        self.reset = reset
        self.group = group
        self.shortTag = shortTag ?? Self.inferShortTag(from: label)
    }

    static func inferShortTag(from label: String) -> String {
        if label.contains("Auto") { return "Auto" }
        if label.contains("API") { return "API" }
        if label.contains("5 小时") || label.lowercased().contains("5h") { return "5h" }
        if let range = label.range(of: #"(\d+)\s*小时"#, options: .regularExpression) {
            let digits = label[range].filter { $0.isNumber }
            if !digits.isEmpty { return "\(digits)h" }
        }
        if label.contains("每日") { return "日" }
        if let range = label.range(of: #"(\d+)\s*天"#, options: .regularExpression) {
            let digits = label[range].filter { $0.isNumber }
            if !digits.isEmpty { return "\(digits)d" }
        }
        if label.contains("周") { return "周" }
        if label.contains("月") { return "月" }
        return ""
    }
}

/// 侧轨双同心环展示决议：单窗口退化为单环，双周期（如 5h + 周）展示外环 + 内环；多模型组默认追踪最低剩余组，并支持置顶。
struct RailQuotaDisplay: Equatable {
    let outer: QuotaWindow?
    let inner: QuotaWindow?
    let activeGroup: String?
    let availableGroups: [String]
    let isGroupPinned: Bool

    var isDual: Bool { outer != nil && inner != nil }
}

struct AppQuotaSnapshot: Equatable {
    let id: PulseAppID
    let isOpen: Bool
    let quotaState: AppQuotaState
    let readMode: AppReadMode
    let windows: [QuotaWindow]
    let sourceLabel: String
    let notice: String?
    let hasStoredCredential: Bool
    let updatedAt: Date?

    var retryAt: Date? = nil
    var resetting: [String] = []

    // 缓存的快照可能跨越重置点。只裁掉已到期的窗口，未知额度不等于恢复。
    func current(at now: Date) -> Self {
        guard quotaState == .ready else { return self }
        let expired = windows.filter { ($0.reset ?? .distantFuture) <= now }
        guard !expired.isEmpty else { return self }
        let valid = windows.filter { ($0.reset ?? .distantFuture) > now }
        let labels = expired.map { win in
            [win.group, win.shortTag.isEmpty ? win.label : win.shortTag].compactMap { $0 }.joined(separator: " ")
        }
        return Self(id: id, isOpen: isOpen, quotaState: valid.isEmpty ? .unavailable : .ready,
                    readMode: readMode, windows: valid, sourceLabel: sourceLabel, notice: notice,
                    hasStoredCredential: hasStoredCredential, updatedAt: updatedAt,
                    retryAt: retryAt, resetting: resetting + labels)
    }

    var resetNotice: String? {
        resetting.isEmpty ? nil : resetting.joined(separator: "、") + "额度重置中，待确认"
    }

    func refreshAction(paused: Bool, at now: Date) -> (title: String, enabled: Bool)? {
        guard id.canReadQuota, readMode != .off, quotaState != .authorizing, quotaState != .unsupported else { return nil }
        if paused { return ("已暂停", false) }
        if quotaState == .loading { return ("读取中", false) }
        if quotaState == .rateLimited {
            guard let retryAt else { return ("稍后再试", false) }
            let seconds = Int(ceil(retryAt.timeIntervalSince(now)))
            if seconds >= 60 { return (String(format: "%d:%02d 后重试", seconds / 60, seconds % 60), false) }
            return seconds > 0 ? ("\(seconds)秒后重试", false) : ("重试", true)
        }
        let failed = quotaState == .error || (quotaState == .unavailable && resetting.isEmpty) || quotaState == .signedOut
        return (failed ? "重试" : "刷新", true)
    }

    func prioritizedWindows(pinnedGroup: String?) -> [QuotaWindow] {
        guard let first = bottleneck(pinnedGroup: pinnedGroup) else { return windows }
        return [first] + windows.filter { $0 != first }
    }

    func bottleneck(pinnedGroup: String?) -> QuotaWindow? {
        guard quotaState == .ready else { return nil }
        let group = railDisplay(pinnedGroup: pinnedGroup).activeGroup
        return windows.filter { group == nil || $0.group == group }.min { $0.remainingPercent < $1.remainingPercent }
    }

    var primaryWindow: QuotaWindow? {
        bottleneck(pinnedGroup: nil)
    }

    var primaryRemaining: Int? {
        quotaState == .ready ? primaryWindow?.remaining : nil
    }

    func railDisplay(pinnedGroup: String?) -> RailQuotaDisplay {
        guard quotaState == .ready, !windows.isEmpty else {
            return RailQuotaDisplay(outer: nil, inner: nil, activeGroup: nil, availableGroups: [], isGroupPinned: false)
        }

        var groups: [String] = []
        for w in windows {
            if let g = w.group, !g.isEmpty, !groups.contains(g) {
                groups.append(g)
            }
        }

        if groups.count > 1 {
            let chosenGroup: String
            let isPinned: Bool
            if let pinned = pinnedGroup, groups.contains(pinned) {
                chosenGroup = pinned
                isPinned = true
            } else {
                // 默认自动聚焦当前最低剩余比例（最活跃/最紧张）的模型组，平局保持原始顺序（如 Gemini 在前）。
                var bestGroup = groups[0]
                var bestMin = Double.infinity
                for g in groups {
                    let groupMin = windows.filter { $0.group == g }.map(\.remainingPercent).min() ?? Double.infinity
                    if groupMin < bestMin {
                        bestMin = groupMin
                        bestGroup = g
                    }
                }
                chosenGroup = bestGroup
                isPinned = false
            }
            let groupWindows = windows.filter { $0.group == chosenGroup }
            let outer = groupWindows.first
            let inner = groupWindows.count >= 2 ? groupWindows[1] : nil
            return RailQuotaDisplay(
                outer: outer,
                inner: inner,
                activeGroup: chosenGroup,
                availableGroups: groups,
                isGroupPinned: isPinned
            )
        }

        let outer = windows.first
        let inner = windows.count >= 2 ? windows[1] : nil
        return RailQuotaDisplay(
            outer: outer,
            inner: inner,
            activeGroup: groups.first,
            availableGroups: groups,
            isGroupPinned: false
        )
    }
}

/// 严格对齐 prototypes/pulse-desktop/webview/PulseAccounts.cs 与 PulseAccountLogin.cs。
enum PulseTokenValidation {
    static func isSafeToken(_ token: String?) -> Bool {
        guard let token, !token.isEmpty, token.utf8.count <= 16384 else { return false }
        return token.utf8.allSatisfy { $0 > 32 && $0 < 127 }
    }

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func decodeJWTPayload(_ token: String) -> JSONObject? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = base64.count % 4
        if rem != 0 { base64 += String(repeating: "=", count: 4 - rem) }
        guard let data = Data(base64Encoded: base64),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject else { return nil }
        return obj
    }

    static func cursorSessionCookie(accessToken: String) -> String? {
        guard isSafeToken(accessToken),
              let payload = decodeJWTPayload(accessToken),
              let subject = payload["sub"] as? String else { return nil }
        let userID = subject.split(separator: "|").last.map(String.init) ?? ""
        guard !userID.isEmpty, userID.count <= 200,
              userID.unicodeScalars.allSatisfy({
                  CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "-"
              }) else { return nil }
        let combined = "\(userID)::\(accessToken)"
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = combined.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return "WorkosCursorSessionToken=" + encoded
    }

    static func jwtExpirationDate(_ token: String) -> Date? {
        guard let payload = decodeJWTPayload(token),
              let expNum = payload["exp"] as? NSNumber,
              CFGetTypeID(expNum) != CFBooleanGetTypeID(),
              expNum.doubleValue.isFinite,
              expNum.doubleValue > 0,
              expNum.doubleValue < 253402300800 else { return nil }
        return Date(timeIntervalSince1970: expNum.doubleValue)
    }

    static func allowedEndpoint(url: URL, method: String) -> Bool {
        guard url.scheme == "https",
              (url.port == nil || url.port == 443),
              url.user == nil, url.password == nil, url.fragment == nil,
              let host = url.host?.lowercased() else { return false }
        let upper = method.uppercased()
        if host == "api2.cursor.sh" && url.path == "/auth/poll" && upper == "GET" { return true }
        guard url.query == nil else { return false }
        if host == "cursor.com" && url.path == "/api/usage-summary" && upper == "GET" { return true }
        if host == "cursor.com" && url.path == "/api/dashboard/get-sand-usage-status" && upper == "POST" { return true }
        if host == "platform.claude.com" && url.path == "/v1/oauth/token" && upper == "POST" { return true }
        if host == "api.anthropic.com" && url.path == "/api/oauth/usage" && upper == "GET" { return true }
        return false
    }

    static let claudeClientID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
    static let claudeScope = "user:profile"

    /// 严格对齐 PulseAccountLogin.cs CallbackMatches：拒绝重复参数、非法 state 或不安全 code。
    static func claudeCallbackCode(target: String, expectedState: String) -> String? {
        guard target.utf8.count <= 8192,
              target.hasPrefix("/callback?"),
              let comps = URLComponents(string: "http://localhost" + target),
              let items = comps.queryItems else { return nil }
        let states = items.filter { $0.name == "state" }.compactMap(\.value)
        let codes = items.filter { $0.name == "code" }.compactMap(\.value)
        guard states.count == 1, states[0] == expectedState,
              codes.count == 1, isSafeToken(codes[0]) else { return nil }
        return codes[0]
    }

    /// 严格对齐 PulseAccountLogin.cs CallbackDenied：官方拒绝授权同样要求 state 精确匹配。
    static func claudeCallbackDenied(target: String, expectedState: String) -> Bool {
        guard target.utf8.count <= 8192,
              target.hasPrefix("/callback?"),
              let comps = URLComponents(string: "http://localhost" + target),
              let items = comps.queryItems else { return false }
        let states = items.filter { $0.name == "state" }.compactMap(\.value)
        let errors = items.filter { $0.name == "error" }.compactMap(\.value)
        let codes = items.filter { $0.name == "code" }
        return states.count == 1 && states[0] == expectedState &&
            errors.count == 1 && errors[0] == "access_denied" && codes.isEmpty
    }
}

/// 严格对齐 prototypes/pulse-desktop/webview/PulseAntigravityCli.cs。
enum PulseAntigravityParser {
    private static let isoBasic = ISO8601DateFormatter()
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// 旧版 agy 会把 /usage 当模型提示词；仅严格确认为 >= 1.1.11 才允许执行。
    static func supportsUsage(versionOutput: String) -> Bool {
        let trimmed = versionOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let major = Int(parts[0]), let minor = Int(parts[1]), let patch = Int(parts[2]),
              parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy({ (48...57).contains($0) }) }) else {
            return false
        }
        if major != 1 { return major > 1 }
        if minor != 1 { return minor > 1 }
        return patch >= 11
    }

    static func parseCLIOutput(_ data: Data, now: Date = Date()) -> [QuotaWindow]? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject,
              root["status"] as? String == "SUCCESS",
              let command = root["command"] as? JSONObject,
              command["name"] as? String == "usage",
              let cmdData = command["data"] as? JSONObject,
              let groups = cmdData["groups"] as? [JSONObject] else { return nil }
        return parseGroups(groups, now: now)
    }

    static func parseGroups(_ groups: [JSONObject], now: Date = Date()) -> [QuotaWindow] {
        var result: [QuotaWindow] = []
        for group in groups {
            guard let rawName = (group["name"] as? String) ?? (group["displayName"] as? String) else { continue }
            let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { continue }
            let cleanedName: String
            if trimmed.lowercased().hasSuffix(" models") {
                cleanedName = String(trimmed.dropLast(7)).trimmingCharacters(in: .whitespaces)
            } else {
                cleanedName = trimmed
            }
            let displayName = String(cleanedName.prefix(32))
            guard let buckets = group["buckets"] as? [JSONObject] else { continue }

            let sortedBuckets = buckets.sorted {
                windowSeconds($0["window"] as? String) < windowSeconds($1["window"] as? String)
            }

            for bucket in sortedBuckets {
                guard let bucketID = (bucket["id"] as? String) ?? (bucket["bucketId"] as? String),
                      !bucketID.isEmpty,
                      let windowStr = bucket["window"] as? String else { continue }
                let seconds = windowSeconds(windowStr)
                guard seconds > 0 else { continue }
                guard let fraction = finiteNumber(bucket["remaining_fraction"] ?? bucket["remainingFraction"]),
                      fraction >= 0, fraction <= 1 else { continue }

                let rawReset = bucket["reset_time"] ?? bucket["resetTime"]
                var resetDate: Date? = nil
                if let rawReset, !(rawReset is NSNull) {
                    guard let stamp = rawReset as? String,
                          let parsed = isoFractional.date(from: stamp) ?? isoBasic.date(from: stamp) else { continue }
                    if parsed.timeIntervalSince1970 == 0 && fraction >= 1.0 {
                        // 官方 agy CLI 对满额（100%）且尚未开始计时的模型组返回 Unix epoch 0 占位。
                        resetDate = nil
                    } else if parsed > now {
                        resetDate = parsed
                    } else {
                        continue
                    }
                }

                let periodLabel = formatWindowLabel(seconds: seconds)
                let label = "\(displayName) \(periodLabel)剩余"
                let exactPct = max(0.0, min(100.0, fraction * 100.0))
                result.append(QuotaWindow(
                    id: "\(displayName)-\(bucketID)-\(seconds)",
                    label: label,
                    remaining: Int(exactPct.rounded()),
                    remainingPercent: exactPct,
                    reset: resetDate,
                    group: displayName,
                    shortTag: formatShortTag(seconds: seconds)
                ))
                if result.count >= 8 { return result }
            }
        }
        return result
    }

    private static func formatShortTag(seconds: Int) -> String {
        if seconds == 604800 { return "周" }
        if seconds == 86400 { return "日" }
        if seconds == 2592000 { return "月" }
        if seconds % 86400 == 0 { return "\(seconds / 86400)d" }
        return "\(seconds / 3600)h"
    }

    private static func finiteNumber(_ value: Any?) -> Double? {
        guard let num = value as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID(),
              num.doubleValue.isFinite else { return nil }
        return num.doubleValue
    }

    static func windowSeconds(_ raw: String?) -> Int {
        guard let lower = raw?.lowercased(), !lower.isEmpty else { return 0 }
        switch lower {
        case "weekly": return 604800
        case "daily": return 86400
        case "monthly": return 2592000
        default: break
        }
        guard lower.count >= 2, lower.count <= 5,
              let unit = lower.last, unit == "h" || unit == "d" else { return 0 }
        let digits = lower.dropLast()
        guard let count = Int(digits), count >= 1, count <= 9999,
              digits.utf8.allSatisfy({ (48...57).contains($0) }) else { return 0 }
        return count * (unit == "h" ? 3600 : 86400)
    }

    private static func formatWindowLabel(seconds: Int) -> String {
        if seconds == 604800 { return "周" }
        if seconds == 86400 { return "每日" }
        if seconds == 2592000 { return "月" }
        if seconds % 86400 == 0 { return "\(seconds / 86400) 天" }
        return "\(seconds / 3600) 小时"
    }
}

/// 严格对齐 prototypes/pulse-desktop/webview/PulseAccounts.cs Grok Bot 解析逻辑。
enum PulseGrokBotParser {
    private static let isoBasic = ISO8601DateFormatter()
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parseUsage(_ data: Data, now: Date = Date()) -> [QuotaWindow]? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject else { return nil }
        return parseUsageObject(obj, now: now)
    }

    static func parseUsageObject(_ obj: JSONObject, now: Date = Date()) -> [QuotaWindow] {
        guard (obj["usesPooledEnterpriseAllowance"] as? Bool) != true,
              (obj["includedLimitZero"] as? Bool) != true,
              (obj["hasNonZeroIncludedLimit"] as? Bool) == true,
              let usedNum = obj["usagePercent"] as? NSNumber,
              CFGetTypeID(usedNum) != CFBooleanGetTypeID(),
              usedNum.doubleValue.isFinite,
              usedNum.doubleValue >= 0 else { return [] }

        var resetDate: Date? = nil
        if let rawReset = obj["nextResetTimestampUtc"], !(rawReset is NSNull) {
            if let str = rawReset as? String,
               let parsed = isoFractional.date(from: str) ?? isoBasic.date(from: str) {
                if parsed <= now { return [] }
                resetDate = parsed
            } else if let num = rawReset as? NSNumber,
                      CFGetTypeID(num) != CFBooleanGetTypeID(),
                      num.doubleValue.isFinite, num.doubleValue > 0, num.doubleValue < 1e14 {
                let sec = num.doubleValue > 1e11 ? (num.doubleValue / 1000.0) : num.doubleValue
                let parsed = Date(timeIntervalSince1970: sec)
                if parsed <= now { return [] }
                resetDate = parsed
            }
        }

        let remaining = Int(max(0.0, min(100.0, 100.0 - usedNum.doubleValue)).rounded())
        return [QuotaWindow(id: "grok-bot-weekly", label: "Grok Bot 周剩余", remaining: remaining, reset: resetDate)]
    }
}

/// 严格对齐 prototypes/pulse-desktop/webview/PulseAccounts.cs Cursor 解析逻辑。
enum PulseCursorParser {
    private static let isoBasic = ISO8601DateFormatter()
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parseUsage(_ data: Data, now: Date = Date()) -> [QuotaWindow]? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject else { return nil }
        return parseUsageObject(obj, now: now)
    }

    static func parseUsageObject(_ obj: JSONObject, now: Date = Date()) -> [QuotaWindow] {
        var result: [QuotaWindow] = []
        let resetRaw = obj["billingCycleEnd"]
        let pools: [(obj: JSONObject?, label: String, prefix: String)] = [
            ((obj["individualUsage"] as? JSONObject)?["plan"] as? JSONObject, "个人", "individual"),
            ((obj["teamUsage"] as? JSONObject)?["pooled"] as? JSONObject, "团队", "team")
        ]

        for pool in pools {
            guard let plan = pool.obj else { continue }
            if (plan["enabled"] as? Bool) == false { continue }
            let before = result.count
            appendWindow(&result, id: "cursor-\(pool.prefix)-auto", label: "\(pool.label) Auto 月度剩余",
                         usedPercent: finiteNumber(plan["autoPercentUsed"]), rawReset: resetRaw, now: now)
            appendWindow(&result, id: "cursor-\(pool.prefix)-api", label: "\(pool.label) API 月度剩余",
                         usedPercent: finiteNumber(plan["apiPercentUsed"]), rawReset: resetRaw, now: now)
            if result.count == before,
               let used = finiteNumber(plan["used"]),
               let limit = finiteNumber(plan["limit"]), limit > 0 {
                appendWindow(&result, id: "cursor-\(pool.prefix)-plan", label: "\(pool.label) 月度剩余",
                             usedPercent: (used / limit) * 100.0, rawReset: resetRaw, now: now)
            }
        }
        return Array(result.prefix(8))
    }

    private static func appendWindow(_ result: inout [QuotaWindow], id: String, label: String,
                                     usedPercent: Double?, rawReset: Any?, now: Date) {
        guard let usedPercent, usedPercent >= 0 else { return }
        var resetDate: Date? = nil
        if let rawReset, !(rawReset is NSNull) {
            if let parsed = parseDate(rawReset) {
                if parsed <= now { return }
                resetDate = parsed
            }
        }
        let remaining = Int(max(0.0, min(100.0, 100.0 - usedPercent)).rounded())
        result.append(QuotaWindow(id: id, label: label, remaining: remaining, reset: resetDate))
    }

    private static func finiteNumber(_ value: Any?) -> Double? {
        guard let num = value as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID(), num.doubleValue.isFinite else { return nil }
        return num.doubleValue
    }

    private static func parseDate(_ raw: Any) -> Date? {
        if let str = raw as? String {
            return isoFractional.date(from: str) ?? isoBasic.date(from: str)
        }
        if let num = finiteNumber(raw), num > 0, num < 1e14 {
            let sec = num > 1e11 ? (num / 1000.0) : num
            return Date(timeIntervalSince1970: sec)
        }
        return nil
    }
}

/// 严格对齐 prototypes/pulse-desktop/webview/PulseAccounts.cs Claude 解析逻辑。
enum PulseClaudeParser {
    private static let isoBasic = ISO8601DateFormatter()
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let allowedSeverities: Set<String> = ["normal", "ok", "none", "healthy", "warning", "warn"]

    static func parseUsage(_ data: Data, now: Date = Date()) -> [QuotaWindow]? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? JSONObject else { return nil }
        return parseUsageObject(obj, now: now)
    }

    static func parseUsageObject(_ obj: JSONObject, now: Date = Date()) -> [QuotaWindow] {
        var result: [QuotaWindow] = []
        if let limits = obj["limits"] as? [JSONObject], !limits.isEmpty {
            // 锁定或未知限制语义不能只隐藏该窗口再把其他窗口画成健康绿色。
            if limits.contains(where: { isBlocked($0) }) { return [] }
            for (idx, limit) in limits.enumerated() {
                guard let kind = limit["kind"] as? String else { continue }
                var label: String?
                switch kind {
                case "session": label = "5 小时剩余"
                case "weekly_all": label = "周剩余"
                case "weekly_scoped":
                    if let scope = limit["scope"] as? JSONObject,
                       let model = scope["model"] as? JSONObject,
                       let display = (model["display_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !display.isEmpty {
                        label = "\(String(display.prefix(32))) 周剩余"
                    } else {
                        label = "模型周剩余"
                    }
                default: label = nil
                }
                guard let finalLabel = label else { continue }
                appendWindow(&result, id: "claude-\(kind)-\(idx)", label: finalLabel,
                             usedPercent: finiteNumber(limit["percent"]), rawReset: limit["resets_at"], now: now)
            }
            return Array(result.prefix(8))
        }

        for (key, label) in [("five_hour", "5 小时剩余"), ("seven_day", "周剩余")] {
            guard let bucket = obj[key] as? JSONObject else { continue }
            if isBlocked(bucket) { return [] }
            appendWindow(&result, id: "claude-\(key)", label: label,
                         usedPercent: finiteNumber(bucket["utilization"]), rawReset: bucket["resets_at"], now: now)
        }
        return Array(result.prefix(8))
    }

    private static func isBlocked(_ bucket: JSONObject) -> Bool {
        if let locked = bucket["locked_reason"], !(locked is NSNull) { return true }
        if let sev = bucket["severity"] as? String, !allowedSeverities.contains(sev.lowercased()) { return true }
        return false
    }

    private static func appendWindow(_ result: inout [QuotaWindow], id: String, label: String,
                                     usedPercent: Double?, rawReset: Any?, now: Date) {
        guard let usedPercent, usedPercent >= 0 else { return }
        var resetDate: Date? = nil
        if let rawReset, !(rawReset is NSNull) {
            if let str = rawReset as? String,
               let parsed = isoFractional.date(from: str) ?? isoBasic.date(from: str) {
                if parsed <= now { return }
                resetDate = parsed
            }
        }
        let remaining = Int(max(0.0, min(100.0, 100.0 - usedPercent)).rounded())
        result.append(QuotaWindow(id: id, label: label, remaining: remaining, reset: resetDate))
    }

    private static func finiteNumber(_ value: Any?) -> Double? {
        guard let num = value as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID(), num.doubleValue.isFinite else { return nil }
        return num.doubleValue
    }
}

/// 仅解码 Antigravity 本地只读 `gen_metadata` 中的纯数值 Token 与耗时字段（不读对话正文、提示词或密钥）。
enum AntigravityTelemetryParser {
    struct GenerationSample: Equatable {
        let inputTokens: Int
        let cacheReadTokens: Int
        let outputTokens: Int
        let thinkingTokens: Int
        let ttftMs: Double?
        let streamingMs: Double?
        let durationMs: Double?
        let contextUsedTokens: Int?
        let contextWindowTokens: Int?
    }

    private enum WireValue {
        case varint(UInt64)
        case bytes(Data)
    }

    private static func decodeFields(_ data: Data) -> [Int: [WireValue]]? {
        var result: [Int: [WireValue]] = [:]
        var offset = 0
        let count = data.count

        func readVarint() -> UInt64? {
            var value: UInt64 = 0
            var shift: UInt64 = 0
            while offset < count && shift < 70 {
                let byte = data[data.startIndex + offset]
                offset += 1
                value |= UInt64(byte & 0x7F) << shift
                if (byte & 0x80) == 0 { return value }
                shift += 7
            }
            return nil
        }

        while offset < count {
            guard let key = readVarint() else { return nil }
            let fieldNumber = Int(key >> 3)
            let wireType = Int(key & 0x7)
            guard fieldNumber > 0 else { return nil }
            switch wireType {
            case 0:
                guard let v = readVarint() else { return nil }
                result[fieldNumber, default: []].append(.varint(v))
            case 1:
                guard offset + 8 <= count else { return nil }
                offset += 8
            case 2:
                guard let rawLen = readVarint(), rawLen <= UInt64(count - offset) else { return nil }
                let len = Int(rawLen)
                let start = data.startIndex + offset
                let slice = data.subdata(in: start..<(start + len))
                offset += len
                result[fieldNumber, default: []].append(.bytes(slice))
            case 5:
                guard offset + 4 <= count else { return nil }
                offset += 4
            default:
                return nil
            }
        }
        return result
    }

    private static func firstInt(_ fields: [Int: [WireValue]], _ number: Int) -> Int? {
        guard case let .varint(raw)? = fields[number]?.first else { return nil }
        let signed = Int64(bitPattern: raw)
        guard signed >= 0, signed <= Int64(Int.max) else { return nil }
        return Int(signed)
    }

    private static func firstBytes(_ fields: [Int: [WireValue]], _ number: Int) -> Data? {
        guard case let .bytes(raw)? = fields[number]?.first else { return nil }
        return raw
    }

    private static func decodeDurationMs(_ data: Data?) -> Double? {
        guard let data, !data.isEmpty, let f = decodeFields(data) else { return nil }
        let sec = Double(firstInt(f, 1) ?? 0)
        let nanos = Double(firstInt(f, 2) ?? 0)
        let ms = sec * 1000.0 + nanos / 1_000_000.0
        return ms.isFinite && ms >= 0 ? ms : nil
    }

    static func decodeGenerationBlob(_ data: Data) -> GenerationSample? {
        guard !data.isEmpty, data.count <= 262_144,
              let root = decodeFields(data),
              let chatData = firstBytes(root, 1),
              let chat = decodeFields(chatData) else { return nil }

        let usage = firstBytes(chat, 4).flatMap(decodeFields) ?? [:]
        let inputTokens = firstInt(usage, 2) ?? 0
        let outputTokens = firstInt(usage, 3) ?? 0
        let cacheReadTokens = firstInt(usage, 5) ?? 0
        let thinkingTokens = firstInt(usage, 9) ?? 0
        guard outputTokens > 0 || inputTokens > 0 || cacheReadTokens > 0 else { return nil }

        let ttftMs = decodeDurationMs(firstBytes(chat, 11))
        let streamingMs = decodeDurationMs(firstBytes(chat, 12))
        let durationMs: Double? = (ttftMs != nil && streamingMs != nil) ? (ttftMs! + streamingMs!) : nil

        var contextUsed: Int? = nil
        var contextMax: Int? = nil
        if let startData = firstBytes(chat, 9),
           let start = decodeFields(startData),
           let ctxData = firstBytes(start, 10),
           let ctx = decodeFields(ctxData),
           let maxTok = firstInt(ctx, 4), maxTok > 0 {
            contextUsed = firstInt(ctx, 1)
            contextMax = maxTok
        }

        return GenerationSample(
            inputTokens: inputTokens,
            cacheReadTokens: cacheReadTokens,
            outputTokens: outputTokens,
            thinkingTokens: thinkingTokens,
            ttftMs: ttftMs,
            streamingMs: streamingMs,
            durationMs: durationMs,
            contextUsedTokens: contextUsed,
            contextWindowTokens: contextMax
        )
    }

    static func isBufferedTailFlush(outputTokens: Int, streamingMs: Double?, durationMs: Double?) -> Bool {
        guard let durationMs, durationMs > 0,
              let streamingMs, streamingMs < 1500.0,
              (streamingMs / durationMs) < 0.06,
              outputTokens >= 500 else { return false }
        return true
    }

    static func resolveSpeed(outputTokens: Int, ttftMs: Double?, streamingMs: Double?, durationMs: Double?) -> (tps: Double, durationSec: Double)? {
        guard outputTokens > 0 else { return nil }
        let resolvedDurationMs = durationMs ?? ((ttftMs != nil && streamingMs != nil) ? (ttftMs! + streamingMs!) : nil)
        let bufferedTail = isBufferedTailFlush(outputTokens: outputTokens, streamingMs: streamingMs, durationMs: resolvedDurationMs)
        let isStreamed = (streamingMs ?? 0) >= 500.0 && outputTokens >= 20 && !bufferedTail
        guard let tpsDurationMs = isStreamed ? streamingMs : resolvedDurationMs,
              tpsDurationMs > 0 else { return nil }
        let durationSec = tpsDurationMs / 1000.0
        let tps = Double(outputTokens) / durationSec
        guard tps.isFinite, tps >= 0.1, tps <= 5000.0 else { return nil }
        return (tps, durationSec)
    }

    static func summarize(blobs: [Data], updatedAt: Date = Date()) -> ThreadTelemetry? {
        let samples = blobs.compactMap(decodeGenerationBlob)
        return summarize(samples: samples, updatedAt: updatedAt)
    }

    static func summarize(samples: [GenerationSample], updatedAt: Date = Date()) -> ThreadTelemetry? {
        struct ValidStep {
            let sample: GenerationSample
            let tps: Double
            let durationSec: Double
        }

        let valid: [ValidStep] = samples.compactMap { sample in
            guard let speed = resolveSpeed(
                outputTokens: sample.outputTokens,
                ttftMs: sample.ttftMs,
                streamingMs: sample.streamingMs,
                durationMs: sample.durationMs
            ) else { return nil }
            return ValidStep(sample: sample, tps: speed.tps, durationSec: speed.durationSec)
        }
        guard let latest = valid.last else { return nil }

        let totalOut = valid.reduce(0) { $0 + $1.sample.outputTokens }
        let totalSec = valid.reduce(0.0) { $0 + $1.durationSec }
        let avg = totalSec > 0 ? (Double(totalOut) / totalSec) : latest.tps

        let robustCandidates = valid.filter { $0.sample.outputTokens >= 100 && $0.durationSec >= 1.5 }.map(\.tps)
        let peak = (robustCandidates.max() ?? valid.map(\.tps).max()) ?? latest.tps
        let recent = Array(valid.suffix(12).map(\.tps))

        let latestCtxSample = samples.reversed().first(where: { ($0.contextWindowTokens ?? 0) > 0 })
        let totalInput = latest.sample.inputTokens + latest.sample.cacheReadTokens
        let ctxUsed: Int? = latestCtxSample?.contextUsedTokens ?? (totalInput > 0 ? totalInput : nil)
        let ctxWindow: Int? = latestCtxSample?.contextWindowTokens
        let cached: Int? = latest.sample.cacheReadTokens > 0 ? latest.sample.cacheReadTokens : nil
        let inputDenom: Int? = totalInput > 0 ? totalInput : nil
        let reasoning: Int? = latest.sample.thinkingTokens > 0 ? latest.sample.thinkingTokens : nil

        return ThreadTelemetry(
            tokensPerSecond: latest.tps,
            averageTokensPerSecond: avg,
            peakTokensPerSecond: peak,
            lastOutputTokens: latest.sample.outputTokens,
            lastStepDuration: latest.durationSec,
            recentSpeeds: recent,
            contextUsedTokens: ctxUsed,
            contextWindowTokens: ctxWindow,
            cachedInputTokens: cached,
            totalInputTokens: inputDenom,
            reasoningOutputTokens: reasoning,
            updatedAt: updatedAt
        )
    }

    /// 兜底：若直接 SQLite 不可用，仅读取 agy-powertools 数值缓存中最近一次对话的纯数值记录。
    static func parseUsageHistoryCache(_ data: Data) -> ThreadTelemetry? {
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [JSONObject],
              !rows.isEmpty else { return nil }

        func num(_ v: Any?) -> Double? {
            guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
            return n.doubleValue
        }

        // 记录按 timestampMs 降序排列，找到最近一条有效请求及其所属 conversationId。
        var latestConvID: String?
        var latestTimestampMs: Double?
        for row in rows {
            if let out = num(row["outputTokens"]), out > 0,
               let conv = row["conversationId"] as? String, !conv.isEmpty {
                latestConvID = conv
                latestTimestampMs = num(row["timestampMs"])
                break
            }
        }
        guard let targetConv = latestConvID else { return nil }

        let matching = rows.filter { ($0["conversationId"] as? String) == targetConv }
            .prefix(24)
            .reversed()

        let samples: [GenerationSample] = matching.compactMap { row in
            let out = Int(num(row["outputTokens"]) ?? 0)
            let inp = Int(num(row["inputTokens"]) ?? 0)
            let cache = Int(num(row["cacheReadTokens"]) ?? 0)
            let think = Int(num(row["thinkingTokens"]) ?? 0)
            guard out > 0 else { return nil }
            return GenerationSample(
                inputTokens: inp,
                cacheReadTokens: cache,
                outputTokens: out,
                thinkingTokens: think,
                ttftMs: num(row["ttftMs"]),
                streamingMs: num(row["streamingMs"]),
                durationMs: num(row["durationMs"]),
                contextUsedTokens: (inp + cache) > 0 ? (inp + cache) : nil,
                contextWindowTokens: nil
            )
        }
        let updated = latestTimestampMs.map { Date(timeIntervalSince1970: $0 / 1000.0) } ?? Date()
        return summarize(samples: samples, updatedAt: updated)
    }
}
