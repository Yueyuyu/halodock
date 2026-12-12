import Foundation

/// 各应用在「多 AI 统一额度与账单视图」中的只读数据能力分级（严格零注入、零新增私有云端请求）。
enum UsageDataCapability: String, Codable, Equatable {
    case fullLocalAndQuota       // 本地纯数值请求日志 + 额度窗口（Codex / Antigravity）
    case localOptionalAndQuota   // 若本机存在本地日志则离线统计，否则仅复用用户授权额度（Claude）
    case quotaOnly               // 仅复用用户授权额度快照与本地历史趋势（Cursor / Grok Bot）
    case windowOnly              // 仅识别桌面窗口运行状态（ZCode / Kimi / 豆包工作 / WorkBuddy）

    var badgeText: String {
        switch self {
        case .fullLocalAndQuota: return "额度 + 本地日志"
        case .localOptionalAndQuota: return "额度 + 可选本地日志"
        case .quotaOnly: return "仅额度快照"
        case .windowOnly: return "仅窗口识别"
        }
    }

    var shortNote: String {
        switch self {
        case .fullLocalAndQuota:
            return "只读解析本机纯数值遥测日志并关联当前额度窗口，零新增联网请求。"
        case .localOptionalAndQuota:
            return "额度复用主动授权结果；若本机存在 Claude Code 本地日志则自动离线统计 Token 与估算费用。"
        case .quotaOnly:
            return "直接复用现有只读额度快照并记录本地趋势，不抓取私有账单接口，无本地逐次请求日志。"
        case .windowOnly:
            return "该应用暂未开放只读额度或本地数值日志源，当前仅识别运行状态。"
        }
    }
}

enum UsageTimeRange: String, CaseIterable, Identifiable, Codable {
    case today = "today"
    case sevenDays = "7d"
    case thirtyDays = "30d"
    case all = "all"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "今日"
        case .sevenDays: return "近 7 天"
        case .thirtyDays: return "近 30 天"
        case .all: return "全部"
        }
    }

    func cutoffDate(now: Date = Date(), calendar: Calendar = .current) -> Date? {
        switch self {
        case .today:
            return calendar.startOfDay(for: now)
        case .sevenDays:
            return now.addingTimeInterval(-7 * 86_400)
        case .thirtyDays:
            return now.addingTimeInterval(-30 * 86_400)
        case .all:
            return nil
        }
    }
}

enum UsageEventStatus: String, Codable, Equatable {
    case success
    case error
    case aborted

    var label: String {
        switch self {
        case .success: return "成功"
        case .error: return "错误"
        case .aborted: return "中止"
        }
    }
}

enum UsageErrorSeverity: String, Codable, Equatable {
    case error
    case warning

    var label: String {
        switch self {
        case .error: return "错误"
        case .warning: return "告警"
        }
    }
}

/// 单模型价格规则（USD / 百万 Token，输出单价含思考 Token）。
struct ModelPriceRule: Identifiable, Codable, Equatable {
    let id: String
    var displayName: String
    var provider: String
    var inputPerMillion: Double
    var cachedInputPerMillion: Double
    var cacheWritePerMillion: Double
    var outputPerMillion: Double
    var isCustom: Bool

    static let defaultRules: [ModelPriceRule] = [
        // OpenAI / Codex
        ModelPriceRule(id: "gpt-6.2", displayName: "GPT-6.2 / Astra", provider: "OpenAI", inputPerMillion: 2.50, cachedInputPerMillion: 0.25, cacheWritePerMillion: 0, outputPerMillion: 15.00, isCustom: false),
        ModelPriceRule(id: "gpt-5.4", displayName: "GPT-5.4", provider: "OpenAI", inputPerMillion: 2.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 14.00, isCustom: false),
        ModelPriceRule(id: "gpt-5.3-codex", displayName: "GPT-5.3 Codex", provider: "OpenAI", inputPerMillion: 1.75, cachedInputPerMillion: 0.175, cacheWritePerMillion: 0, outputPerMillion: 14.00, isCustom: false),
        ModelPriceRule(id: "gpt-5-mini", displayName: "GPT-5 Mini", provider: "OpenAI", inputPerMillion: 0.25, cachedInputPerMillion: 0.025, cacheWritePerMillion: 0, outputPerMillion: 2.00, isCustom: false),
        ModelPriceRule(id: "gpt-5", displayName: "GPT-5 系列", provider: "OpenAI", inputPerMillion: 1.25, cachedInputPerMillion: 0.125, cacheWritePerMillion: 0, outputPerMillion: 10.00, isCustom: false),
        ModelPriceRule(id: "o3", displayName: "OpenAI o3", provider: "OpenAI", inputPerMillion: 2.00, cachedInputPerMillion: 0.50, cacheWritePerMillion: 0, outputPerMillion: 8.00, isCustom: false),
        ModelPriceRule(id: "gpt-oss-120b", displayName: "GPT-OSS 120B", provider: "OpenAI", inputPerMillion: 0.15, cachedInputPerMillion: 0.04, cacheWritePerMillion: 0, outputPerMillion: 0.60, isCustom: false),
        // Google / Antigravity
        ModelPriceRule(id: "gemini-4-carbon", displayName: "Gemini 4 Carbon", provider: "Google", inputPerMillion: 4.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 20.00, isCustom: false),
        ModelPriceRule(id: "gemini-4-argon", displayName: "Gemini 4 Argon", provider: "Google", inputPerMillion: 4.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 20.00, isCustom: false),
        ModelPriceRule(id: "gemini-4-neon", displayName: "Gemini 4 Neon", provider: "Google", inputPerMillion: 3.00, cachedInputPerMillion: 0.15, cacheWritePerMillion: 0, outputPerMillion: 15.00, isCustom: false),
        ModelPriceRule(id: "gemini-4-hydrogen", displayName: "Gemini 4 Hydrogen", provider: "Google", inputPerMillion: 1.50, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 7.50, isCustom: false),
        ModelPriceRule(id: "gemini-3.8-flash", displayName: "Gemini 3.8 Flash", provider: "Google", inputPerMillion: 0.75, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 3.75, isCustom: false),
        ModelPriceRule(id: "gemini-3.6-flash", displayName: "Gemini 3.6 Flash", provider: "Google", inputPerMillion: 0.75, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 3.75, isCustom: false),
        ModelPriceRule(id: "gemini-3.5-flash", displayName: "Gemini 3.5 Flash", provider: "Google", inputPerMillion: 0.30, cachedInputPerMillion: 0.03, cacheWritePerMillion: 0, outputPerMillion: 2.50, isCustom: false),
        ModelPriceRule(id: "gemini-3.1-pro", displayName: "Gemini 3.1 Pro", provider: "Google", inputPerMillion: 2.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 12.00, isCustom: false),
        ModelPriceRule(id: "gemini-2.5-pro", displayName: "Gemini 2.5 Pro", provider: "Google", inputPerMillion: 1.25, cachedInputPerMillion: 0.125, cacheWritePerMillion: 0, outputPerMillion: 10.00, isCustom: false),
        ModelPriceRule(id: "gemini-2.5-flash", displayName: "Gemini 2.5 Flash", provider: "Google", inputPerMillion: 0.30, cachedInputPerMillion: 0.03, cacheWritePerMillion: 0, outputPerMillion: 2.50, isCustom: false),
        // Anthropic / Claude
        ModelPriceRule(id: "claude-opus-5-5", displayName: "Claude Opus 5.5", provider: "Anthropic", inputPerMillion: 4.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 5.00, outputPerMillion: 20.00, isCustom: false),
        ModelPriceRule(id: "claude-sonnet-5-5", displayName: "Claude Sonnet 5.5", provider: "Anthropic", inputPerMillion: 2.00, cachedInputPerMillion: 0.10, cacheWritePerMillion: 2.50, outputPerMillion: 10.00, isCustom: false),
        ModelPriceRule(id: "claude-haiku-5-5", displayName: "Claude Haiku 5.5", provider: "Anthropic", inputPerMillion: 0.10, cachedInputPerMillion: 0.01, cacheWritePerMillion: 0.125, outputPerMillion: 0.50, isCustom: false),
        ModelPriceRule(id: "claude-opus-5", displayName: "Claude Opus 5", provider: "Anthropic", inputPerMillion: 5.00, cachedInputPerMillion: 0.50, cacheWritePerMillion: 6.25, outputPerMillion: 25.00, isCustom: false),
        ModelPriceRule(id: "claude-sonnet-5", displayName: "Claude Sonnet 5", provider: "Anthropic", inputPerMillion: 2.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 2.50, outputPerMillion: 10.00, isCustom: false),
        ModelPriceRule(id: "claude-opus-4", displayName: "Claude Opus 4.x", provider: "Anthropic", inputPerMillion: 5.00, cachedInputPerMillion: 0.50, cacheWritePerMillion: 6.25, outputPerMillion: 25.00, isCustom: false),
        ModelPriceRule(id: "claude-sonnet-4", displayName: "Claude Sonnet 4.x", provider: "Anthropic", inputPerMillion: 3.00, cachedInputPerMillion: 0.30, cacheWritePerMillion: 3.75, outputPerMillion: 15.00, isCustom: false),
        ModelPriceRule(id: "claude-haiku-4", displayName: "Claude Haiku 4.x", provider: "Anthropic", inputPerMillion: 1.00, cachedInputPerMillion: 0.10, cacheWritePerMillion: 1.25, outputPerMillion: 5.00, isCustom: false),
        // Fallback
        ModelPriceRule(id: "default", displayName: "默认兜底单价", provider: "通用", inputPerMillion: 2.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 10.00, isCustom: false),
    ]
}

enum ModelPricingEngine {
    /// 将原始模型名归一化为便于前缀匹配的键（移除 `(High)/(XHigh)/(Thinking)` 等尾注，并将 `claude-opus-5.5` 规范为 `claude-opus-5-5`）。
    static func normalizeKey(_ rawModel: String) -> String {
        let trimmed = rawModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let lower = trimmed.lowercased()
        if lower.contains("orchestrator") {
            if lower.contains("hydrogen") { return "gemini-4-hydrogen" }
            if lower.contains("neon") { return "gemini-4-neon" }
            if lower.contains("argon") { return "gemini-4-argon" }
            if lower.contains("carbon") { return "gemini-4-carbon" }
            return "gemini-4-carbon"
        }
        // 移除括号内档位说明
        var cleaned = ""
        var depth = 0
        for ch in lower {
            if ch == "(" { depth += 1; continue }
            if ch == ")" { depth = max(0, depth - 1); continue }
            if depth == 0 { cleaned.append(ch) }
        }
        let tokens = cleaned.split { $0.isWhitespace || $0 == "_" || $0 == "/" }.map(String.init)
        var joined = tokens.joined(separator: "-")
        // claude-opus-5.5 -> claude-opus-5-5
        if joined.hasPrefix("claude-") {
            joined = joined.replacingOccurrences(of: ".", with: "-")
        }
        return joined
    }

    static func resolveRule(for rawModel: String, rules: [ModelPriceRule]) -> ModelPriceRule {
        let key = normalizeKey(rawModel)
        let effectiveRules = rules.isEmpty ? ModelPriceRule.defaultRules : rules
        if !key.isEmpty {
            if let exact = effectiveRules.first(where: { $0.id.lowercased() == key }) {
                return exact
            }
            var bestPrefix: ModelPriceRule?
            for rule in effectiveRules where rule.id != "default" {
                let rid = rule.id.lowercased()
                if key == rid || key.hasPrefix(rid + "-") || key.hasPrefix(rid + ".") || key.hasPrefix(rid) {
                    if bestPrefix == nil || rid.count > bestPrefix!.id.count {
                        bestPrefix = rule
                    }
                }
            }
            if let bestPrefix { return bestPrefix }

            // 家族兜底
            if key.contains("gemini") {
                if key.contains("flash"), let r = effectiveRules.first(where: { $0.id == "gemini-3.5-flash" }) { return r }
                if let r = effectiveRules.first(where: { $0.id == "gemini-4-neon" }) { return r }
            } else if key.contains("claude") {
                if key.contains("opus"), let r = effectiveRules.first(where: { $0.id == "claude-opus-4" }) { return r }
                if key.contains("haiku"), let r = effectiveRules.first(where: { $0.id == "claude-haiku-4" }) { return r }
                if let r = effectiveRules.first(where: { $0.id == "claude-sonnet-4" }) { return r }
            } else if key.contains("gpt") || key.contains("codex") || key.hasPrefix("o3") {
                if let r = effectiveRules.first(where: { $0.id == "gpt-5" }) { return r }
            }
        }
        return effectiveRules.first(where: { $0.id == "default" }) ?? ModelPriceRule.defaultRules.last!
    }

    static func estimateCostUSD(
        modelName: String,
        uncachedInput: Int,
        cachedInput: Int,
        cacheWrite: Int,
        output: Int,
        rules: [ModelPriceRule]
    ) -> Double {
        let rule = resolveRule(for: modelName, rules: rules)
        func subtotal(_ tokens: Int, _ pricePerMillion: Double) -> Double {
            Double(max(0, tokens)) * max(0.0, pricePerMillion)
        }
        let inputCost = subtotal(uncachedInput, rule.inputPerMillion)
        let cachedCost = subtotal(cachedInput, rule.cachedInputPerMillion)
        let writeCost = subtotal(cacheWrite, rule.cacheWritePerMillion)
        let outputCost = subtotal(output, rule.outputPerMillion)
        let cost = (inputCost + cachedCost + writeCost + outputCost) / 1_000_000.0
        return cost.isFinite && cost >= 0 ? cost : 0
    }

    static func estimateCacheSavingsUSD(
        modelName: String,
        cachedInput: Int,
        rules: [ModelPriceRule]
    ) -> Double {
        guard cachedInput > 0 else { return 0 }
        let rule = resolveRule(for: modelName, rules: rules)
        let delta = max(0, rule.inputPerMillion - rule.cachedInputPerMillion)
        let saved = Double(cachedInput) * delta / 1_000_000.0
        return saved.isFinite && saved >= 0 ? saved : 0
    }
}

/// 纯数值单步模型请求记录（不含对话正文、提示词、路径隐私或任何凭据）。
struct UsageRequestEvent: Identifiable, Equatable {
    let id: String
    let appID: PulseAppID
    let timestamp: Date
    let modelName: String
    let projectLabel: String?
    let uncachedInputTokens: Int
    let cachedInputTokens: Int
    let cacheWriteTokens: Int
    let outputTokens: Int
    let reasoningTokens: Int
    let durationSeconds: Double?
    let tokensPerSecond: Double?
    let status: UsageEventStatus
    let retries: Int
    let errorSummary: String?
    let precomputedCostUSD: Double?
    let precomputedCacheSavingsUSD: Double?

    init(
        id: String,
        appID: PulseAppID,
        timestamp: Date,
        modelName: String,
        projectLabel: String?,
        uncachedInputTokens: Int,
        cachedInputTokens: Int,
        cacheWriteTokens: Int,
        outputTokens: Int,
        reasoningTokens: Int,
        durationSeconds: Double?,
        tokensPerSecond: Double?,
        status: UsageEventStatus,
        retries: Int,
        errorSummary: String?,
        precomputedCostUSD: Double? = nil,
        precomputedCacheSavingsUSD: Double? = nil
    ) {
        self.id = id
        self.appID = appID
        self.timestamp = timestamp
        self.modelName = modelName
        self.projectLabel = projectLabel
        self.uncachedInputTokens = uncachedInputTokens
        self.cachedInputTokens = cachedInputTokens
        self.cacheWriteTokens = cacheWriteTokens
        self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens
        self.durationSeconds = durationSeconds
        self.tokensPerSecond = tokensPerSecond
        self.status = status
        self.retries = retries
        self.errorSummary = errorSummary
        self.precomputedCostUSD = precomputedCostUSD
        self.precomputedCacheSavingsUSD = precomputedCacheSavingsUSD
    }

    func withPrecomputedCosts(rules: [ModelPriceRule]) -> UsageRequestEvent {
        let cost = ModelPricingEngine.estimateCostUSD(
            modelName: modelName,
            uncachedInput: uncachedInputTokens,
            cachedInput: cachedInputTokens,
            cacheWrite: cacheWriteTokens,
            output: outputTokens,
            rules: rules
        )
        let saved = ModelPricingEngine.estimateCacheSavingsUSD(
            modelName: modelName,
            cachedInput: cachedInputTokens,
            rules: rules
        )
        return UsageRequestEvent(
            id: id,
            appID: appID,
            timestamp: timestamp,
            modelName: modelName,
            projectLabel: projectLabel,
            uncachedInputTokens: uncachedInputTokens,
            cachedInputTokens: cachedInputTokens,
            cacheWriteTokens: cacheWriteTokens,
            outputTokens: outputTokens,
            reasoningTokens: reasoningTokens,
            durationSeconds: durationSeconds,
            tokensPerSecond: tokensPerSecond,
            status: status,
            retries: retries,
            errorSummary: errorSummary,
            precomputedCostUSD: cost,
            precomputedCacheSavingsUSD: saved
        )
    }

    var totalInputTokens: Int {
        max(0, uncachedInputTokens) + max(0, cachedInputTokens) + max(0, cacheWriteTokens)
    }

    var totalTokens: Int {
        totalInputTokens + max(0, outputTokens)
    }

    var cacheHitRatio: Double? {
        let denom = max(0, uncachedInputTokens) + max(0, cachedInputTokens)
        guard denom > 0 else { return nil }
        return min(1.0, Double(max(0, cachedInputTokens)) / Double(denom))
    }

    func estimatedCostUSD(rules: [ModelPriceRule]) -> Double {
        if let precomputedCostUSD { return precomputedCostUSD }
        return ModelPricingEngine.estimateCostUSD(
            modelName: modelName,
            uncachedInput: uncachedInputTokens,
            cachedInput: cachedInputTokens,
            cacheWrite: cacheWriteTokens,
            output: outputTokens,
            rules: rules
        )
    }

    func cacheSavingsUSD(rules: [ModelPriceRule]) -> Double {
        if let precomputedCacheSavingsUSD { return precomputedCacheSavingsUSD }
        return ModelPricingEngine.estimateCacheSavingsUSD(
            modelName: modelName,
            cachedInput: cachedInputTokens,
            rules: rules
        )
    }
}

/// 纯元信息错误 / 重试 / 中止事件（脱敏，绝不含提示词或凭据）。
struct UsageErrorEvent: Identifiable, Equatable {
    let id: String
    let appID: PulseAppID
    let timestamp: Date
    let source: String
    let severity: UsageErrorSeverity
    let category: String
    let modelName: String?
    let detail: String
}

/// 本地被动记录的多 AI 额度历史点（零新增云端请求，仅记录 HaloDock 已有快照）。
struct QuotaHistoryPoint: Codable, Equatable {
    let timestampMs: Int64
    let appID: String
    let windowID: String
    let windowLabel: String
    let remaining: Int
    let resetsAtMs: Int64?

    var timestamp: Date { Date(timeIntervalSince1970: Double(timestampMs) / 1000.0) }
}

/// 单个额度窗口（例如 5 小时限额 / 周限额 / Gemini 模型周限额）内的 Token 与折合美元归因及 100% 满额反推。
struct WindowUsageAttribution: Identifiable, Equatable {
    let id: String
    let appID: PulseAppID
    let windowLabel: String
    let shortTag: String
    let remaining: Int
    let remainingPercent: Double
    let resetsAt: Date?
    let durationSeconds: TimeInterval
    let modelGroupLabel: String?
    /// 本周期内实际已消耗的 Token 与折合美元
    let totalTokens: Int
    let estimatedCostUSD: Double
    let cacheSavingsUSD: Double
    let requestCount: Int
    let hasLocalTokenData: Bool
    let isUnthrottledCompanion: Bool
    /// 按本周期已消耗反推的 100% 满额估算（消耗满 1% 且 >= 3 次请求时计算，与 Powertools 保持一致）
    let estimatedFullTokens: Int?
    let estimatedFullCostUSD: Double?
    /// 结合当前剩余比例折算的预计剩余可用 Token / 美元
    let estimatedRemainingTokens: Int?
    let estimatedRemainingCostUSD: Double?

    var usedFraction: Double {
        max(0.0, min(1.0, (100.0 - remainingPercent) / 100.0))
    }

    init(
        id: String,
        appID: PulseAppID,
        windowLabel: String,
        shortTag: String,
        remaining: Int,
        remainingPercent: Double? = nil,
        resetsAt: Date?,
        durationSeconds: TimeInterval,
        modelGroupLabel: String?,
        totalTokens: Int,
        estimatedCostUSD: Double,
        cacheSavingsUSD: Double,
        requestCount: Int,
        hasLocalTokenData: Bool,
        isUnthrottledCompanion: Bool = false
    ) {
        self.id = id
        self.appID = appID
        self.windowLabel = windowLabel
        self.shortTag = shortTag
        self.remaining = remaining
        let resolvedPct = min(max(remainingPercent ?? Double(remaining), 0.0), 100.0)
        self.remainingPercent = resolvedPct
        self.resetsAt = resetsAt
        self.durationSeconds = durationSeconds
        self.modelGroupLabel = modelGroupLabel
        self.totalTokens = totalTokens
        self.estimatedCostUSD = estimatedCostUSD
        self.cacheSavingsUSD = cacheSavingsUSD
        self.requestCount = requestCount
        self.hasLocalTokenData = hasLocalTokenData
        self.isUnthrottledCompanion = isUnthrottledCompanion

        let usedFrac = max(0.0, min(1.0, (100.0 - resolvedPct) / 100.0))
        let remFrac = max(0.0, min(1.0, resolvedPct / 100.0))
        if !isUnthrottledCompanion && hasLocalTokenData && usedFrac >= 0.01 && requestCount >= 3 && totalTokens > 0 {
            let fullTok = Double(totalTokens) / usedFrac
            if fullTok.isFinite && fullTok > 0 && fullTok < Double(Int.max / 2) {
                self.estimatedFullTokens = Int(fullTok.rounded())
                self.estimatedRemainingTokens = Int((fullTok * remFrac).rounded())
            } else {
                self.estimatedFullTokens = nil
                self.estimatedRemainingTokens = nil
            }
            if estimatedCostUSD > 0 {
                let fullUsd = estimatedCostUSD / usedFrac
                if fullUsd.isFinite && fullUsd > 0 {
                    self.estimatedFullCostUSD = fullUsd
                    self.estimatedRemainingCostUSD = fullUsd * remFrac
                } else {
                    self.estimatedFullCostUSD = nil
                    self.estimatedRemainingCostUSD = nil
                }
            } else {
                self.estimatedFullCostUSD = nil
                self.estimatedRemainingCostUSD = nil
            }
        } else {
            self.estimatedFullTokens = nil
            self.estimatedFullCostUSD = nil
            self.estimatedRemainingTokens = nil
            self.estimatedRemainingCostUSD = nil
        }
    }
}

/// 后台线程预计算好的单视图总览指标，供 SwiftUI 主线程 O(1) 读取（避免渲染卡顿）。
struct UsageOverviewMetrics: Equatable {
    let totalTokens: Int
    let uncachedInputTokens: Int
    let cachedInputTokens: Int
    let outputTokens: Int
    let estimatedCostUSD: Double
    let cacheSavingsUSD: Double
    let requestCount: Int
    let errorCount: Int
    let cacheHitPercent: Int?
    let averageSpeedTps: Double?
    let dailyBuckets: [DailyUsageBucket]
    let modelBreakdown: [ModelUsageBreakdown]

    static let empty = UsageOverviewMetrics(
        totalTokens: 0,
        uncachedInputTokens: 0,
        cachedInputTokens: 0,
        outputTokens: 0,
        estimatedCostUSD: 0,
        cacheSavingsUSD: 0,
        requestCount: 0,
        errorCount: 0,
        cacheHitPercent: nil,
        averageSpeedTps: nil,
        dailyBuckets: [],
        modelBreakdown: []
    )
}

struct DailyUsageBucket: Identifiable, Equatable {
    let id: String   // yyyy-MM-dd
    let dateLabel: String // MM/dd
    let totalTokens: Int
    let estimatedCostUSD: Double
    let requestCount: Int
    let errorCount: Int
}

struct ModelUsageBreakdown: Identifiable, Equatable {
    let id: String
    let appID: PulseAppID
    let modelName: String
    let requestCount: Int
    let uncachedInputTokens: Int
    let cachedInputTokens: Int
    let cacheWriteTokens: Int
    let outputTokens: Int
    let reasoningTokens: Int
    let estimatedCostUSD: Double
    let cacheSavingsUSD: Double
    let averageSpeedTps: Double?

    var totalTokens: Int {
        uncachedInputTokens + cachedInputTokens + cacheWriteTokens + outputTokens
    }

    var cacheHitRatio: Double? {
        let denom = uncachedInputTokens + cachedInputTokens
        guard denom > 0 else { return nil }
        return min(1.0, Double(cachedInputTokens) / Double(denom))
    }
}

struct AppUsageSummary: Identifiable, Equatable {
    let id: PulseAppID
    let capability: UsageDataCapability
    let planLabel: String?
    let hasLocalEvents: Bool
    let requestCount: Int
    let errorCount: Int
    let uncachedInputTokens: Int
    let cachedInputTokens: Int
    let cacheWriteTokens: Int
    let outputTokens: Int
    let reasoningTokens: Int
    let estimatedCostUSD: Double
    let cacheSavingsUSD: Double
    let averageSpeedTps: Double?
    let windowAttributions: [WindowUsageAttribution]
    let quotaTrend: [Double]

    var totalTokens: Int {
        uncachedInputTokens + cachedInputTokens + cacheWriteTokens + outputTokens
    }

    var cacheHitRatio: Double? {
        let denom = uncachedInputTokens + cachedInputTokens
        guard denom > 0 else { return nil }
        return min(1.0, Double(cachedInputTokens) / Double(denom))
    }
}

struct UsageBillingSnapshot: Equatable {
    let updatedAt: Date?
    let isScanning: Bool
    let requests: [UsageRequestEvent]
    let errors: [UsageErrorEvent]
    let quotaHistory: [QuotaHistoryPoint]
    let detectedPlans: [PulseAppID: String]
    let pricingRules: [ModelPriceRule]
    let precomputedAppSummaries: [UsageTimeRange: [PulseAppID: AppUsageSummary]]
    let precomputedOverview: [String: UsageOverviewMetrics]
    let todayProjects: [ProjectSpend]
    let requestsByApp: [PulseAppID: [UsageRequestEvent]]
    let errorsByApp: [PulseAppID: [UsageErrorEvent]]

    init(
        updatedAt: Date?,
        isScanning: Bool,
        requests: [UsageRequestEvent],
        errors: [UsageErrorEvent],
        quotaHistory: [QuotaHistoryPoint],
        detectedPlans: [PulseAppID: String],
        pricingRules: [ModelPriceRule],
        precomputedAppSummaries: [UsageTimeRange: [PulseAppID: AppUsageSummary]] = [:],
        precomputedOverview: [String: UsageOverviewMetrics] = [:],
        todayProjects: [ProjectSpend] = [],
        requestsByApp: [PulseAppID: [UsageRequestEvent]] = [:],
        errorsByApp: [PulseAppID: [UsageErrorEvent]] = [:]
    ) {
        self.updatedAt = updatedAt
        self.isScanning = isScanning
        self.requests = requests
        self.errors = errors
        self.quotaHistory = quotaHistory
        self.detectedPlans = detectedPlans
        self.pricingRules = pricingRules
        self.precomputedAppSummaries = precomputedAppSummaries
        self.precomputedOverview = precomputedOverview
        self.todayProjects = todayProjects
        self.requestsByApp = requestsByApp
        self.errorsByApp = errorsByApp
    }

    static func overviewCacheKey(appFilter: PulseAppID?, range: UsageTimeRange) -> String {
        "\(appFilter?.rawValue ?? "all")::\(range.rawValue)"
    }

    static let empty = UsageBillingSnapshot(
        updatedAt: nil,
        isScanning: false,
        requests: [],
        errors: [],
        quotaHistory: [],
        detectedPlans: [:],
        pricingRules: ModelPriceRule.defaultRules
    )
}

extension PulseAppID {
    var usageCapability: UsageDataCapability {
        switch self {
        case .codex, .antigravity:
            return .fullLocalAndQuota
        case .claude:
            return .localOptionalAndQuota
        case .cursor, .grokBot:
            return .quotaOnly
        case .zcode, .kimi, .doubaoWork, .workbuddy:
            return .windowOnly
        }
    }
}

/// 纯函数聚合器（支持 macOS 核心单测与后台预计算直接复用）。
enum UsageBillingAggregator {
    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MM/dd"
        return f
    }()

    static func buildOverviewMetrics(
        requests: [UsageRequestEvent],
        errors: [UsageErrorEvent],
        rules: [ModelPriceRule],
        range: UsageTimeRange,
        now: Date = Date()
    ) -> UsageOverviewMetrics {
        var totalTokens = 0, uncached = 0, cached = 0, output = 0
        var totalCost = 0.0, totalSavings = 0.0
        var speedOut = 0, speedSec = 0.0

        for r in requests {
            totalTokens += r.totalTokens
            uncached += r.uncachedInputTokens
            cached += r.cachedInputTokens
            output += r.outputTokens
            totalCost += r.estimatedCostUSD(rules: rules)
            totalSavings += r.cacheSavingsUSD(rules: rules)
            if let dur = r.durationSeconds, dur > 0.05, r.outputTokens > 0 {
                speedOut += r.outputTokens
                speedSec += dur
            }
        }
        let cacheDenom = uncached + cached
        let cacheHitPct: Int? = cacheDenom > 0 ? Int((Double(cached) / Double(cacheDenom) * 100.0).rounded()) : nil
        let avgTps: Double? = speedSec > 0.1 ? (Double(speedOut) / speedSec) : nil
        let days = range == .thirtyDays ? 30 : 14
        let daily = buildDailyBuckets(requests: requests, errors: errors, rules: rules, days: days, now: now)
        let breakdown = Array(buildModelBreakdown(requests: requests, rules: rules).prefix(20))

        return UsageOverviewMetrics(
            totalTokens: totalTokens,
            uncachedInputTokens: uncached,
            cachedInputTokens: cached,
            outputTokens: output,
            estimatedCostUSD: totalCost,
            cacheSavingsUSD: totalSavings,
            requestCount: requests.count,
            errorCount: errors.count,
            cacheHitPercent: cacheHitPct,
            averageSpeedTps: avgTps,
            dailyBuckets: daily,
            modelBreakdown: breakdown
        )
    }

    static func precomputeSnapshot(
        requests rawRequests: [UsageRequestEvent],
        errors: [UsageErrorEvent],
        quotaHistory: [QuotaHistoryPoint],
        detectedPlans: [PulseAppID: String],
        pricingRules: [ModelPriceRule],
        quotaSnapshots: [PulseAppID: AppQuotaSnapshot],
        now: Date = Date()
    ) -> UsageBillingSnapshot {
        // 1. 后台一次性预计算每条请求的费用与缓存节省（主线程从此零字符串匹配）
        let pricedRequests = rawRequests.map { $0.withPrecomputedCosts(rules: pricingRules) }

        var reqsByApp: [PulseAppID: [UsageRequestEvent]] = [:]
        var errsByApp: [PulseAppID: [UsageErrorEvent]] = [:]
        for r in pricedRequests { reqsByApp[r.appID, default: []].append(r) }
        for e in errors { errsByApp[e.appID, default: []].append(e) }

        let base = UsageBillingSnapshot(
            updatedAt: now,
            isScanning: false,
            requests: pricedRequests,
            errors: errors,
            quotaHistory: quotaHistory,
            detectedPlans: detectedPlans,
            pricingRules: pricingRules,
            requestsByApp: reqsByApp,
            errorsByApp: errsByApp
        )

        var summariesByRange: [UsageTimeRange: [PulseAppID: AppUsageSummary]] = [:]
        var overviewByKey: [String: UsageOverviewMetrics] = [:]

        for range in UsageTimeRange.allCases {
            let cutoff = range.cutoffDate(now: now)
            let rangeReqs = cutoff == nil ? pricedRequests : pricedRequests.filter { $0.timestamp >= cutoff! }
            let rangeErrs = cutoff == nil ? errors : errors.filter { $0.timestamp >= cutoff! }

            // 全部 AI 概览
            overviewByKey[UsageBillingSnapshot.overviewCacheKey(appFilter: nil, range: range)] = buildOverviewMetrics(
                requests: rangeReqs,
                errors: rangeErrs,
                rules: pricingRules,
                range: range,
                now: now
            )

            // 各应用汇总与单应用概览
            let list = buildAppSummaries(
                snapshot: base,
                quotaSnapshots: quotaSnapshots,
                appOrder: PulseAppID.allCases,
                timeRange: range,
                now: now
            )
            var byApp: [PulseAppID: AppUsageSummary] = [:]
            for s in list {
                byApp[s.id] = s
                let appReqs = (reqsByApp[s.id] ?? []).filter { cutoff == nil || $0.timestamp >= cutoff! }
                let appErrs = (errsByApp[s.id] ?? []).filter { cutoff == nil || $0.timestamp >= cutoff! }
                overviewByKey[UsageBillingSnapshot.overviewCacheKey(appFilter: s.id, range: range)] = buildOverviewMetrics(
                    requests: appReqs,
                    errors: appErrs,
                    rules: pricingRules,
                    range: range,
                    now: now
                )
            }
            summariesByRange[range] = byApp
        }

        return UsageBillingSnapshot(
            updatedAt: now,
            isScanning: false,
            requests: pricedRequests,
            errors: errors,
            quotaHistory: quotaHistory,
            detectedPlans: detectedPlans,
            pricingRules: pricingRules,
            precomputedAppSummaries: summariesByRange,
            precomputedOverview: overviewByKey,
            todayProjects: ProjectSpend.today(pricedRequests, now: now, prices: pricingRules),
            requestsByApp: reqsByApp,
            errorsByApp: errsByApp
        )
    }

    static func inferWindowDurationSeconds(label: String, shortTag: String) -> TimeInterval {
        let combined = (label + " " + shortTag).lowercased()
        if combined.contains("月") || combined.contains("month") || combined.contains("30d") {
            return 30 * 86_400
        }
        if combined.contains("周") || combined.contains("week") || combined.contains("7d") {
            return 7 * 86_400
        }
        if combined.contains("日") || combined.contains("天") || combined.contains("day") || combined.contains("24h") {
            return 86_400
        }
        if combined.contains("5 小时") || combined.contains("5h") {
            return 5 * 3_600
        }
        // 提取 "<N> 小时" / "<N>h"
        if let range = combined.range(of: #"\d+\s*(?:小时|h)"#, options: .regularExpression) {
            let digits = combined[range].filter(\.isNumber)
            if let h = Double(digits), h >= 1, h <= 720 {
                return h * 3_600
            }
        }
        return 7 * 86_400
    }

    static func inferAntigravityGroup(from label: String) -> String? {
        let lower = label.lowercased()
        if lower.contains("gemini") { return "Gemini 模型" }
        if lower.contains("claude") || lower.contains("gpt") { return "Claude / GPT 模型" }
        return nil
    }

    static func matchesModelGroup(modelName: String, groupLabel: String?) -> Bool {
        guard let group = groupLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !group.isEmpty else {
            return true
        }
        let g = group.lowercased()
        let m = modelName.lowercased()
        if g.contains("gemini") && !g.contains("claude") && !g.contains("gpt") {
            return m.contains("gemini") || m.contains("orchestrator")
        }
        if g.contains("claude") || g.contains("gpt") {
            return m.contains("claude") || m.contains("gpt") || m.contains("o3") || m.contains("o4")
        }
        return true
    }

    static func filteredRequests(
        from snapshot: UsageBillingSnapshot,
        appFilter: PulseAppID?,
        timeRange: UsageTimeRange,
        now: Date = Date()
    ) -> [UsageRequestEvent] {
        let base: [UsageRequestEvent]
        if let appFilter {
            base = snapshot.requestsByApp[appFilter] ?? snapshot.requests.filter { $0.appID == appFilter }
        } else {
            base = snapshot.requests
        }
        guard let cutoff = timeRange.cutoffDate(now: now) else { return base }
        return base.filter { $0.timestamp >= cutoff }
    }

    static func filteredErrors(
        from snapshot: UsageBillingSnapshot,
        appFilter: PulseAppID?,
        timeRange: UsageTimeRange,
        now: Date = Date()
    ) -> [UsageErrorEvent] {
        let base: [UsageErrorEvent]
        if let appFilter {
            base = snapshot.errorsByApp[appFilter] ?? snapshot.errors.filter { $0.appID == appFilter }
        } else {
            base = snapshot.errors
        }
        guard let cutoff = timeRange.cutoffDate(now: now) else { return base }
        return base.filter { $0.timestamp >= cutoff }
    }

    static func buildAppSummaries(
        snapshot: UsageBillingSnapshot,
        quotaSnapshots: [PulseAppID: AppQuotaSnapshot],
        appOrder: [PulseAppID] = PulseAppID.allCases,
        timeRange: UsageTimeRange = .sevenDays,
        now: Date = Date()
    ) -> [AppUsageSummary] {
        let cutoff = timeRange.cutoffDate(now: now)
        let rules = snapshot.pricingRules

        return appOrder.map { appID in
            let allAppRequests = snapshot.requestsByApp[appID] ?? snapshot.requests.filter { $0.appID == appID }
            let allAppErrors = snapshot.errorsByApp[appID] ?? snapshot.errors.filter { $0.appID == appID }
            let rangedRequests = cutoff == nil ? allAppRequests : allAppRequests.filter { $0.timestamp >= cutoff! }
            let rangedErrors = cutoff == nil ? allAppErrors : allAppErrors.filter { $0.timestamp >= cutoff! }

            var uncached = 0, cached = 0, cacheWrite = 0, output = 0, reasoning = 0
            var totalCost = 0.0, totalSavings = 0.0
            var speedOut = 0, speedSec = 0.0

            for r in rangedRequests {
                uncached += r.uncachedInputTokens
                cached += r.cachedInputTokens
                cacheWrite += r.cacheWriteTokens
                output += r.outputTokens
                reasoning += r.reasoningTokens
                totalCost += r.estimatedCostUSD(rules: rules)
                totalSavings += r.cacheSavingsUSD(rules: rules)
                if let dur = r.durationSeconds, dur > 0.05, r.outputTokens > 0 {
                    speedOut += r.outputTokens
                    speedSec += dur
                }
            }

            let avgTps: Double? = speedSec > 0.1 ? (Double(speedOut) / speedSec) : nil
            let hasLocal = !allAppRequests.isEmpty

            // 将当前实时额度窗口与本地 Token 消耗做时间窗对齐
            let liveQuota = quotaSnapshots[appID]
            let liveWindows = liveQuota?.current(at: now).windows ?? []
            var attributions: [WindowUsageAttribution] = []
            for win in liveWindows {
                let dur = inferWindowDurationSeconds(label: win.label, shortTag: win.shortTag)
                let isFullUnticking = (win.remainingPercent >= 99.95 && win.reset == nil)
                let windowStart: Date
                if let reset = win.reset, reset > now {
                    windowStart = reset.addingTimeInterval(-dur)
                } else {
                    windowStart = now.addingTimeInterval(-dur)
                }
                let group: String? = win.group ?? (appID == .antigravity ? Self.inferAntigravityGroup(from: win.label) : nil)
                var wTokens = 0
                var wCost = 0.0
                var wSavings = 0.0
                var wCount = 0
                if hasLocal && !isFullUnticking {
                    for r in allAppRequests where r.timestamp >= windowStart && r.timestamp <= now.addingTimeInterval(60) {
                        guard matchesModelGroup(modelName: r.modelName, groupLabel: group) else { continue }
                        wTokens += r.totalTokens
                        wCost += r.estimatedCostUSD(rules: rules)
                        wSavings += r.cacheSavingsUSD(rules: rules)
                        wCount += 1
                    }
                }
                attributions.append(WindowUsageAttribution(
                    id: "\(appID.rawValue):\(win.id)",
                    appID: appID,
                    windowLabel: friendlyWindowTitle(win.label, durSeconds: dur, group: group),
                    shortTag: win.shortTag,
                    remaining: win.remaining,
                    remainingPercent: win.remainingPercent,
                    resetsAt: win.reset,
                    durationSeconds: dur,
                    modelGroupLabel: group,
                    totalTokens: wTokens,
                    estimatedCostUSD: wCost,
                    cacheSavingsUSD: wSavings,
                    requestCount: wCount,
                    hasLocalTokenData: hasLocal
                ))
            }

            // 对齐 Powertools：同模型组内周限额在左、5 小时限额在右
            attributions.sort { lhs, rhs in
                if lhs.modelGroupLabel == rhs.modelGroupLabel {
                    return lhs.durationSeconds > rhs.durationSeconds
                }
                return false
            }

            // Codex Pro 套餐官方仅返回周限额、无 5h 限流窗口：自动补一张「近 5 小时实耗」伴随卡，方便同时对比周与 5h 节奏
            if appID == .codex && !attributions.isEmpty && !attributions.contains(where: { $0.durationSeconds <= 6 * 3600 }) {
                let start5h = now.addingTimeInterval(-5 * 3_600)
                var tok5h = 0, cost5h = 0.0, save5h = 0.0, cnt5h = 0
                for r in allAppRequests where r.timestamp >= start5h && r.timestamp <= now.addingTimeInterval(60) {
                    tok5h += r.totalTokens
                    cost5h += r.estimatedCostUSD(rules: rules)
                    save5h += r.cacheSavingsUSD(rules: rules)
                    cnt5h += 1
                }
                attributions.append(WindowUsageAttribution(
                    id: "codex:companion-5h",
                    appID: .codex,
                    windowLabel: "5 小时限额",
                    shortTag: "5h",
                    remaining: 100,
                    remainingPercent: 100.0,
                    resetsAt: nil,
                    durationSeconds: 5 * 3_600,
                    modelGroupLabel: nil,
                    totalTokens: tok5h,
                    estimatedCostUSD: cost5h,
                    cacheSavingsUSD: save5h,
                    requestCount: cnt5h,
                    hasLocalTokenData: hasLocal,
                    isUnthrottledCompanion: true
                ))
            }

            // 本地额度快照趋势（取该应用主窗口近 24 点）
            let appHist = snapshot.quotaHistory
                .filter { $0.appID == appID.rawValue }
                .sorted { $0.timestampMs < $1.timestampMs }
            let primaryWindowID = liveWindows.first?.id ?? appHist.last?.windowID
            let trend = appHist
                .filter { primaryWindowID == nil || $0.windowID == primaryWindowID }
                .suffix(24)
                .map { Double($0.remaining) }

            return AppUsageSummary(
                id: appID,
                capability: appID.usageCapability,
                planLabel: snapshot.detectedPlans[appID],
                hasLocalEvents: hasLocal,
                requestCount: rangedRequests.count,
                errorCount: rangedErrors.count,
                uncachedInputTokens: uncached,
                cachedInputTokens: cached,
                cacheWriteTokens: cacheWrite,
                outputTokens: output,
                reasoningTokens: reasoning,
                estimatedCostUSD: totalCost,
                cacheSavingsUSD: totalSavings,
                averageSpeedTps: avgTps,
                windowAttributions: attributions,
                quotaTrend: trend
            )
        }
    }

    private static func friendlyWindowTitle(_ raw: String, durSeconds: TimeInterval, group: String?) -> String {
        if group != nil {
            if abs(durSeconds - 7 * 86_400) < 3600 { return "周限额" }
            if abs(durSeconds - 5 * 3_600) < 600 { return "5 小时限额" }
            if abs(durSeconds - 86_400) < 600 { return "每日限额" }
        }
        if raw == "周剩余额度" { return "周限额" }
        if raw == "5 小时剩余额度" { return "5 小时限额" }
        return raw
    }

    static func buildDailyBuckets(
        requests: [UsageRequestEvent],
        errors: [UsageErrorEvent],
        rules: [ModelPriceRule],
        days: Int = 14,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyUsageBucket] {
        let clampedDays = max(1, min(days, 60))
        let dayFmt = dayKeyFormatter
        let shortFmt = shortDateFormatter

        var map: [String: (label: String, tokens: Int, cost: Double, reqs: Int, errs: Int)] = [:]
        var orderedKeys: [String] = []
        let startOfToday = calendar.startOfDay(for: now)
        for offset in stride(from: -(clampedDays - 1), through: 0, by: 1) {
            guard let d = calendar.date(byAdding: .day, value: offset, to: startOfToday) else { continue }
            let k = dayFmt.string(from: d)
            orderedKeys.append(k)
            map[k] = (shortFmt.string(from: d), 0, 0, 0, 0)
        }

        for r in requests {
            let k = dayFmt.string(from: r.timestamp)
            guard var bucket = map[k] else { continue }
            bucket.tokens += r.totalTokens
            bucket.cost += r.estimatedCostUSD(rules: rules)
            bucket.reqs += 1
            map[k] = bucket
        }
        for e in errors {
            let k = dayFmt.string(from: e.timestamp)
            guard var bucket = map[k] else { continue }
            bucket.errs += 1
            map[k] = bucket
        }

        return orderedKeys.compactMap { k in
            guard let b = map[k] else { return nil }
            return DailyUsageBucket(
                id: k,
                dateLabel: b.label,
                totalTokens: b.tokens,
                estimatedCostUSD: b.cost,
                requestCount: b.reqs,
                errorCount: b.errs
            )
        }
    }

    static func buildModelBreakdown(
        requests: [UsageRequestEvent],
        rules: [ModelPriceRule]
    ) -> [ModelUsageBreakdown] {
        struct Acc {
            let appID: PulseAppID
            let model: String
            var count = 0
            var uncached = 0
            var cached = 0
            var cacheWrite = 0
            var output = 0
            var reasoning = 0
            var cost = 0.0
            var savings = 0.0
            var speedOut = 0
            var speedSec = 0.0
        }
        var dict: [String: Acc] = [:]
        for r in requests {
            let cleanModel = r.modelName.isEmpty ? "未知模型" : r.modelName
            let key = "\(r.appID.rawValue)::\(cleanModel)"
            var acc = dict[key] ?? Acc(appID: r.appID, model: cleanModel)
            acc.count += 1
            acc.uncached += r.uncachedInputTokens
            acc.cached += r.cachedInputTokens
            acc.cacheWrite += r.cacheWriteTokens
            acc.output += r.outputTokens
            acc.reasoning += r.reasoningTokens
            acc.cost += r.estimatedCostUSD(rules: rules)
            acc.savings += r.cacheSavingsUSD(rules: rules)
            if let dur = r.durationSeconds, dur > 0.05, r.outputTokens > 0 {
                acc.speedOut += r.outputTokens
                acc.speedSec += dur
            }
            dict[key] = acc
        }
        return dict.values.map { acc in
            ModelUsageBreakdown(
                id: "\(acc.appID.rawValue)::\(acc.model)",
                appID: acc.appID,
                modelName: acc.model,
                requestCount: acc.count,
                uncachedInputTokens: acc.uncached,
                cachedInputTokens: acc.cached,
                cacheWriteTokens: acc.cacheWrite,
                outputTokens: acc.output,
                reasoningTokens: acc.reasoning,
                estimatedCostUSD: acc.cost,
                cacheSavingsUSD: acc.savings,
                averageSpeedTps: acc.speedSec > 0.1 ? Double(acc.speedOut) / acc.speedSec : nil
            )
        }.sorted { lhs, rhs in
            if abs(lhs.estimatedCostUSD - rhs.estimatedCostUSD) > 0.0001 {
                return lhs.estimatedCostUSD > rhs.estimatedCostUSD
            }
            return lhs.totalTokens > rhs.totalTokens
        }
    }

    static func formatTokenCount(_ count: Int) -> String {
        let absVal = abs(Double(count))
        if absVal >= 1_000_000_000 { return String(format: "%.2fB", Double(count) / 1_000_000_000.0) }
        if absVal >= 1_000_000 { return String(format: "%.2fM", Double(count) / 1_000_000.0) }
        if absVal >= 1_000 { return String(format: "%.1fK", Double(count) / 1_000.0) }
        return "\(count)"
    }

    static func formatUSD(_ usd: Double) -> String {
        if usd >= 1000 { return String(format: "$%.0f", usd) }
        if usd >= 10 { return String(format: "$%.2f", usd) }
        if usd >= 0.01 { return String(format: "$%.2f", usd) }
        if usd > 0 { return String(format: "$%.4f", usd) }
        return "$0.00"
    }
}
