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

/// 价格规则来源分层：内置默认 → 远端公开目录缓存 → 用户手改/自定义。
enum PricingRuleSource: String, Codable, Equatable, Sendable {
    case builtin
    case remote
    case custom

    var badgeText: String? {
        switch self {
        case .builtin: return nil
        case .remote: return "公开同步"
        case .custom: return "自定义"
        }
    }
}

/// 规则匹配精度：用于区分精确计价与新模型兜底估算，避免静默误导。
enum PricingMatchKind: String, Codable, Equatable, Sendable {
    case exact
    case prefix
    case tierFallback
    case familyFallback
    case defaultFallback

    var isFallback: Bool {
        switch self {
        case .exact, .prefix: return false
        case .tierFallback, .familyFallback, .defaultFallback: return true
        }
    }

    var badgeLabel: String? {
        switch self {
        case .exact, .prefix: return nil
        case .tierFallback: return "同档估算"
        case .familyFallback: return "同系估算"
        case .defaultFallback: return "兜底估算"
        }
    }
}

/// 单模型价格规则（USD / 百万 Token，输出单价含思考 Token）。
struct ModelPriceRule: Identifiable, Codable, Equatable, Sendable {
    let id: String
    var displayName: String
    var provider: String
    var inputPerMillion: Double
    var cachedInputPerMillion: Double
    var cacheWritePerMillion: Double
    var outputPerMillion: Double
    var isCustom: Bool
    var isUserOverride: Bool
    var source: PricingRuleSource
    var longContextThreshold: Int?
    var longContextInputMultiplier: Double?
    var longContextOutputMultiplier: Double?

    init(
        id: String,
        displayName: String,
        provider: String,
        inputPerMillion: Double,
        cachedInputPerMillion: Double,
        cacheWritePerMillion: Double,
        outputPerMillion: Double,
        isCustom: Bool,
        isUserOverride: Bool = false,
        source: PricingRuleSource? = nil,
        longContextThreshold: Int? = nil,
        longContextInputMultiplier: Double? = nil,
        longContextOutputMultiplier: Double? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.provider = provider
        self.inputPerMillion = inputPerMillion
        self.cachedInputPerMillion = cachedInputPerMillion
        self.cacheWritePerMillion = cacheWritePerMillion
        self.outputPerMillion = outputPerMillion
        self.isCustom = isCustom
        self.isUserOverride = isUserOverride
        self.source = source ?? (isCustom ? .custom : .builtin)
        self.longContextThreshold = longContextThreshold
        self.longContextInputMultiplier = longContextInputMultiplier
        self.longContextOutputMultiplier = longContextOutputMultiplier
    }

    private enum CodingKeys: String, CodingKey {
        case id, displayName, provider, inputPerMillion, cachedInputPerMillion, cacheWritePerMillion, outputPerMillion
        case isCustom, isUserOverride, source, longContextThreshold, longContextInputMultiplier, longContextOutputMultiplier
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? id
        provider = try c.decodeIfPresent(String.self, forKey: .provider) ?? "自定义"
        inputPerMillion = try c.decodeIfPresent(Double.self, forKey: .inputPerMillion) ?? 0
        cachedInputPerMillion = try c.decodeIfPresent(Double.self, forKey: .cachedInputPerMillion) ?? 0
        cacheWritePerMillion = try c.decodeIfPresent(Double.self, forKey: .cacheWritePerMillion) ?? 0
        outputPerMillion = try c.decodeIfPresent(Double.self, forKey: .outputPerMillion) ?? 0
        let customFlag = try c.decodeIfPresent(Bool.self, forKey: .isCustom) ?? false
        isCustom = customFlag
        isUserOverride = try c.decodeIfPresent(Bool.self, forKey: .isUserOverride) ?? false
        source = try c.decodeIfPresent(PricingRuleSource.self, forKey: .source) ?? (customFlag ? .custom : .builtin)
        longContextThreshold = try c.decodeIfPresent(Int.self, forKey: .longContextThreshold)
        longContextInputMultiplier = try c.decodeIfPresent(Double.self, forKey: .longContextInputMultiplier)
        longContextOutputMultiplier = try c.decodeIfPresent(Double.self, forKey: .longContextOutputMultiplier)
    }

    /// v1.3.1 历史默认价格指纹：用于兼容迁移旧版全量保存的 `usage-pricing.json`，避免过期内置价锁死更新。
    static let legacyBuiltinPriceSignatures: [String: (Double, Double, Double, Double)] = [
        "gpt-6.2": (2.50, 0.25, 0, 15.00),
        "gpt-5.4": (2.00, 0.20, 0, 14.00),
        "gpt-5.3-codex": (1.75, 0.175, 0, 14.00),
        "gpt-5-mini": (0.25, 0.025, 0, 2.00),
        "gpt-5": (1.25, 0.125, 0, 10.00),
        "o3": (2.00, 0.50, 0, 8.00),
        "gpt-oss-120b": (0.15, 0.04, 0, 0.60),
        "gemini-4-carbon": (4.00, 0.20, 0, 20.00),
        "gemini-4-argon": (4.00, 0.20, 0, 20.00),
        "gemini-4-neon": (3.00, 0.15, 0, 15.00),
        "gemini-4-hydrogen": (1.50, 0.075, 0, 7.50),
        "gemini-3.8-flash": (0.75, 0.075, 0, 3.75),
        "gemini-3.6-flash": (0.75, 0.075, 0, 3.75),
        "gemini-3.5-flash": (0.30, 0.03, 0, 2.50),
        "gemini-3.1-pro": (2.00, 0.20, 0, 12.00),
        "gemini-2.5-pro": (1.25, 0.125, 0, 10.00),
        "gemini-2.5-flash": (0.30, 0.03, 0, 2.50),
        "claude-opus-5-5": (4.00, 0.20, 5.00, 20.00),
        "claude-sonnet-5-5": (2.00, 0.10, 2.50, 10.00),
        "claude-haiku-5-5": (0.10, 0.01, 0.125, 0.50),
        "claude-opus-5": (5.00, 0.50, 6.25, 25.00),
        "claude-sonnet-5": (2.00, 0.20, 2.50, 10.00),
        "claude-opus-4": (5.00, 0.50, 6.25, 25.00),
        "claude-sonnet-4": (3.00, 0.30, 3.75, 15.00),
        "claude-haiku-4": (1.00, 0.10, 1.25, 5.00),
        "default": (2.00, 0.20, 0, 10.00),
    ]

    func matchesPrices(_ tuple: (Double, Double, Double, Double)) -> Bool {
        abs(inputPerMillion - tuple.0) < 1e-6 &&
        abs(cachedInputPerMillion - tuple.1) < 1e-6 &&
        abs(cacheWritePerMillion - tuple.2) < 1e-6 &&
        abs(outputPerMillion - tuple.3) < 1e-6
    }

    static let defaultRules: [ModelPriceRule] = [
        // OpenAI / Codex
        ModelPriceRule(id: "gpt-6.3-astra", displayName: "GPT-6.3 Astra", provider: "OpenAI", inputPerMillion: 8.00, cachedInputPerMillion: 0.40, cacheWritePerMillion: 0, outputPerMillion: 40.00, isCustom: false, longContextThreshold: 272_000, longContextInputMultiplier: 2.0, longContextOutputMultiplier: 1.5),
        ModelPriceRule(id: "gpt-6.2-astra", displayName: "GPT-6.2 Astra", provider: "OpenAI", inputPerMillion: 8.00, cachedInputPerMillion: 0.40, cacheWritePerMillion: 0, outputPerMillion: 40.00, isCustom: false, longContextThreshold: 272_000, longContextInputMultiplier: 2.0, longContextOutputMultiplier: 1.5),
        ModelPriceRule(id: "gpt-6.2-sol", displayName: "GPT-6.2 Sol", provider: "OpenAI", inputPerMillion: 2.00, cachedInputPerMillion: 0.10, cacheWritePerMillion: 0, outputPerMillion: 10.00, isCustom: false, longContextThreshold: 272_000, longContextInputMultiplier: 2.0, longContextOutputMultiplier: 1.5),
        ModelPriceRule(id: "gpt-6.1-terra", displayName: "GPT-6.1 Terra", provider: "OpenAI", inputPerMillion: 1.00, cachedInputPerMillion: 0.05, cacheWritePerMillion: 0, outputPerMillion: 5.00, isCustom: false, longContextThreshold: 272_000, longContextInputMultiplier: 2.0, longContextOutputMultiplier: 1.5),
        ModelPriceRule(id: "gpt-6.1-sol", displayName: "GPT-6.1 Sol", provider: "OpenAI", inputPerMillion: 2.00, cachedInputPerMillion: 0.10, cacheWritePerMillion: 0, outputPerMillion: 10.00, isCustom: false, longContextThreshold: 272_000, longContextInputMultiplier: 2.0, longContextOutputMultiplier: 1.5),
        ModelPriceRule(id: "gpt-6-astra", displayName: "GPT-6 Astra", provider: "OpenAI", inputPerMillion: 10.00, cachedInputPerMillion: 1.00, cacheWritePerMillion: 0, outputPerMillion: 50.00, isCustom: false, longContextThreshold: 272_000, longContextInputMultiplier: 2.0, longContextOutputMultiplier: 1.5),
        ModelPriceRule(id: "gpt-6-sol", displayName: "GPT-6 Sol", provider: "OpenAI", inputPerMillion: 2.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 10.00, isCustom: false),
        ModelPriceRule(id: "gpt-6-luna", displayName: "GPT-6 Luna", provider: "OpenAI", inputPerMillion: 0.10, cachedInputPerMillion: 0.01, cacheWritePerMillion: 0, outputPerMillion: 0.50, isCustom: false),
        ModelPriceRule(id: "gpt-5.4-pro", displayName: "GPT-5.4 Pro", provider: "OpenAI", inputPerMillion: 30.00, cachedInputPerMillion: 3.00, cacheWritePerMillion: 0, outputPerMillion: 180.00, isCustom: false),
        ModelPriceRule(id: "gpt-5.4-mini", displayName: "GPT-5.4 Mini", provider: "OpenAI", inputPerMillion: 0.75, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 4.50, isCustom: false),
        ModelPriceRule(id: "gpt-5.4-nano", displayName: "GPT-5.4 Nano", provider: "OpenAI", inputPerMillion: 0.20, cachedInputPerMillion: 0.02, cacheWritePerMillion: 0, outputPerMillion: 1.25, isCustom: false),
        ModelPriceRule(id: "gpt-5.4", displayName: "GPT-5.4", provider: "OpenAI", inputPerMillion: 2.50, cachedInputPerMillion: 0.25, cacheWritePerMillion: 0, outputPerMillion: 15.00, isCustom: false, longContextThreshold: 272_000, longContextInputMultiplier: 2.0, longContextOutputMultiplier: 1.5),
        ModelPriceRule(id: "gpt-5.3-codex", displayName: "GPT-5.3 Codex", provider: "OpenAI", inputPerMillion: 1.75, cachedInputPerMillion: 0.175, cacheWritePerMillion: 0, outputPerMillion: 14.00, isCustom: false),
        ModelPriceRule(id: "gpt-5-mini", displayName: "GPT-5 Mini", provider: "OpenAI", inputPerMillion: 0.25, cachedInputPerMillion: 0.025, cacheWritePerMillion: 0, outputPerMillion: 2.00, isCustom: false),
        ModelPriceRule(id: "gpt-5", displayName: "GPT-5 系列", provider: "OpenAI", inputPerMillion: 1.25, cachedInputPerMillion: 0.125, cacheWritePerMillion: 0, outputPerMillion: 10.00, isCustom: false),
        ModelPriceRule(id: "o3", displayName: "OpenAI o3", provider: "OpenAI", inputPerMillion: 2.00, cachedInputPerMillion: 0.50, cacheWritePerMillion: 0, outputPerMillion: 8.00, isCustom: false),
        ModelPriceRule(id: "gpt-oss-120b", displayName: "GPT-OSS 120B", provider: "OpenAI", inputPerMillion: 0.15, cachedInputPerMillion: 0.04, cacheWritePerMillion: 0, outputPerMillion: 0.60, isCustom: false),
        // Google / Antigravity
        ModelPriceRule(id: "gemini-carbon", displayName: "Gemini Carbon", provider: "Google", inputPerMillion: 4.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 20.00, isCustom: false),
        ModelPriceRule(id: "gemini-argon", displayName: "Gemini Argon", provider: "Google", inputPerMillion: 4.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 20.00, isCustom: false),
        ModelPriceRule(id: "gemini-neon", displayName: "Gemini Neon", provider: "Google", inputPerMillion: 3.00, cachedInputPerMillion: 0.15, cacheWritePerMillion: 0, outputPerMillion: 15.00, isCustom: false),
        ModelPriceRule(id: "gemini-helium", displayName: "Gemini Helium", provider: "Google", inputPerMillion: 1.50, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 7.50, isCustom: false),
        ModelPriceRule(id: "gemini-hydrogen", displayName: "Gemini Hydrogen", provider: "Google", inputPerMillion: 1.50, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 7.50, isCustom: false),
        ModelPriceRule(id: "gemini-4-carbon", displayName: "Gemini 4 Carbon", provider: "Google", inputPerMillion: 4.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 20.00, isCustom: false),
        ModelPriceRule(id: "gemini-4-argon", displayName: "Gemini 4 Argon", provider: "Google", inputPerMillion: 4.00, cachedInputPerMillion: 0.20, cacheWritePerMillion: 0, outputPerMillion: 20.00, isCustom: false),
        ModelPriceRule(id: "gemini-4-neon", displayName: "Gemini 4 Neon", provider: "Google", inputPerMillion: 3.00, cachedInputPerMillion: 0.15, cacheWritePerMillion: 0, outputPerMillion: 15.00, isCustom: false),
        ModelPriceRule(id: "gemini-4-hydrogen", displayName: "Gemini 4 Hydrogen", provider: "Google", inputPerMillion: 1.50, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 7.50, isCustom: false),
        ModelPriceRule(id: "gemini-3.8-flash", displayName: "Gemini 3.8 Flash", provider: "Google", inputPerMillion: 0.825, cachedInputPerMillion: 0.0825, cacheWritePerMillion: 0, outputPerMillion: 4.125, isCustom: false),
        ModelPriceRule(id: "gemini-3.7-flash", displayName: "Gemini 3.7 Flash", provider: "Google", inputPerMillion: 0.75, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 3.75, isCustom: false),
        ModelPriceRule(id: "gemini-3.6-flash", displayName: "Gemini 3.6 Flash", provider: "Google", inputPerMillion: 0.75, cachedInputPerMillion: 0.075, cacheWritePerMillion: 0, outputPerMillion: 3.75, isCustom: false),
        ModelPriceRule(id: "gemini-3.5-flash", displayName: "Gemini 3.5 Flash", provider: "Google", inputPerMillion: 1.50, cachedInputPerMillion: 0.15, cacheWritePerMillion: 0, outputPerMillion: 9.00, isCustom: false),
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

/// 远端公开价目目录的本地只读缓存结构（仅来自公开只读 GET，不含任何本地隐私数据）。
struct RemotePricingCatalogCache: Codable, Equatable, Sendable {
    let syncedAtMs: Int64
    let sources: [String]
    let rules: [ModelPriceRule]
    let agyModelEnums: [Int: String]

    var syncedAt: Date { Date(timeIntervalSince1970: Double(syncedAtMs) / 1000.0) }
}

/// 公开价目目录解析与三层合并器（纯函数，可 100% 离线单测）。
enum PricingCatalogParser {
    static let curatedCatalogURL = URL(string: "https://raw.githubusercontent.com/Yueyuyu/halodock/main/assets/pricing-catalog.json")!
    static let openRouterModelsURL = URL(string: "https://openrouter.ai/api/v1/models")!

    private struct CuratedCatalogPayload: Decodable {
        let rules: [ModelPriceRule]?
        let agyModelEnums: [String: String]?
    }

    static func parseCuratedCatalog(_ data: Data) -> (rules: [ModelPriceRule], agyEnums: [Int: String])? {
        guard !data.isEmpty, data.count <= 4 * 1024 * 1024,
              let decoded = try? JSONDecoder().decode(CuratedCatalogPayload.self, from: data),
              let rawRules = decoded.rules, !rawRules.isEmpty else {
            return nil
        }
        var validRules: [ModelPriceRule] = []
        var seen: Set<String> = []
        for var r in rawRules {
            let norm = ModelPricingEngine.normalizeKey(r.id)
            guard !norm.isEmpty, norm != "default", seen.insert(norm).inserted else { continue }
            guard isSanePrice(r.inputPerMillion), isSanePrice(r.cachedInputPerMillion),
                  isSanePrice(r.cacheWritePerMillion), isSanePrice(r.outputPerMillion),
                  (r.inputPerMillion > 0 || r.outputPerMillion > 0) else { continue }
            r = ModelPriceRule(
                id: norm,
                displayName: r.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? norm : r.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                provider: r.provider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ModelPricingEngine.inferProvider(for: norm) : r.provider.trimmingCharacters(in: .whitespacesAndNewlines),
                inputPerMillion: r.inputPerMillion,
                cachedInputPerMillion: r.cachedInputPerMillion,
                cacheWritePerMillion: r.cacheWritePerMillion,
                outputPerMillion: r.outputPerMillion,
                isCustom: false,
                isUserOverride: false,
                source: .remote,
                longContextThreshold: r.longContextThreshold,
                longContextInputMultiplier: r.longContextInputMultiplier,
                longContextOutputMultiplier: r.longContextOutputMultiplier
            )
            validRules.append(r)
        }
        var enums: [Int: String] = [:]
        if let rawEnums = decoded.agyModelEnums {
            for (k, v) in rawEnums {
                if let code = Int(k), code > 0 {
                    let trimmed = v.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty && trimmed.count <= 80 {
                        enums[code] = trimmed
                    }
                }
            }
        }
        return validRules.isEmpty ? nil : (validRules, enums)
    }

    /// 解析 OpenRouter 公开 `/api/v1/models` 响应（仅提取主流厂商标准文本/推理模型，过滤 `:batch`/`:free`/图片/语音衍生项）。
    static func parseOpenRouterModels(_ data: Data) -> [ModelPriceRule]? {
        guard !data.isEmpty, data.count <= 8 * 1024 * 1024,
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let items = root["data"] as? [[String: Any]] else {
            return nil
        }

        let excludedFragments = ["-image", "dall-e", "whisper", "tts", "embedding", "audio", "moderation", "realtime", "search-preview", "safeguard", "guard"]
        var result: [ModelPriceRule] = []
        var seen: Set<String> = []

        for item in items {
            guard let fullID = item["id"] as? String, !fullID.isEmpty, !fullID.contains(":") else { continue }
            let lowerID = fullID.lowercased()
            let provider: String
            let rawModelPart: String
            if lowerID.hasPrefix("openai/") {
                provider = "OpenAI"
                rawModelPart = String(fullID.dropFirst("openai/".count))
            } else if lowerID.hasPrefix("anthropic/") {
                provider = "Anthropic"
                rawModelPart = String(fullID.dropFirst("anthropic/".count))
            } else if lowerID.hasPrefix("google/") {
                provider = "Google"
                rawModelPart = String(fullID.dropFirst("google/".count))
            } else {
                continue
            }

            let lowerPart = rawModelPart.lowercased()
            if excludedFragments.contains(where: { lowerPart.contains($0) }) { continue }
            let norm = ModelPricingEngine.normalizeKey(rawModelPart)
            guard !norm.isEmpty, norm != "default", seen.insert(norm).inserted else { continue }

            guard let pricing = item["pricing"] as? [String: Any],
                  let promptPerTok = parseDecimal(pricing["prompt"]),
                  let completionPerTok = parseDecimal(pricing["completion"]) else {
                continue
            }
            let inp = roundPrice(promptPerTok * 1_000_000.0)
            let outp = roundPrice(completionPerTok * 1_000_000.0)
            guard isSanePrice(inp), isSanePrice(outp), (inp > 0 || outp > 0) else { continue }

            let cached: Double
            if let cr = parseDecimal(pricing["input_cache_read"]) {
                let cVal = roundPrice(cr * 1_000_000.0)
                cached = isSanePrice(cVal) ? cVal : roundPrice(inp * 0.1)
            } else {
                cached = roundPrice(inp * 0.1)
            }

            // 仅对 Anthropic 保留每百万 Token 缓存写单价（Google 的 input_cache_write 为每小时存储费，Codex 日志不拆分缓存写）
            var cacheWrite = 0.0
            if provider == "Anthropic", let cw = parseDecimal(pricing["input_cache_write"]) {
                let cwVal = roundPrice(cw * 1_000_000.0)
                if isSanePrice(cwVal) && cwVal >= inp * 0.5 {
                    cacheWrite = cwVal
                }
            }

            var display = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? norm
            for prefix in ["OpenAI: ", "Anthropic: ", "Google: "] {
                if display.hasPrefix(prefix) {
                    display = String(display.dropFirst(prefix.count))
                }
            }
            if display.isEmpty { display = norm }

            // OpenAI GPT-6.x / GPT-5.4 标准长上下文阈值（>272K：输入 2×、输出 1.5×）
            let hasOpenAILongContext = provider == "OpenAI" && (norm.hasPrefix("gpt-6") || norm == "gpt-5.4")
            result.append(ModelPriceRule(
                id: norm,
                displayName: display,
                provider: provider,
                inputPerMillion: inp,
                cachedInputPerMillion: cached,
                cacheWritePerMillion: cacheWrite,
                outputPerMillion: outp,
                isCustom: false,
                isUserOverride: false,
                source: .remote,
                longContextThreshold: hasOpenAILongContext ? 272_000 : nil,
                longContextInputMultiplier: hasOpenAILongContext ? 2.0 : nil,
                longContextOutputMultiplier: hasOpenAILongContext ? 1.5 : nil
            ))
        }
        return result.isEmpty ? nil : result
    }

    static func mergeRemoteCatalogs(curated: [ModelPriceRule], openRouter: [ModelPriceRule]) -> [ModelPriceRule] {
        var map: [String: ModelPriceRule] = [:]
        var order: [String] = []
        for r in curated {
            let k = r.id.lowercased()
            if map[k] == nil { order.append(k) }
            map[k] = r
        }
        for r in openRouter {
            let k = r.id.lowercased()
            if map[k] == nil {
                order.append(k)
                map[k] = r
            }
        }
        return order.compactMap { map[$0] }
    }

    /// 三层合并：内置默认（基线） → 远端公开目录（刷新已知价 + 补齐新模型） → 用户自定义/手改（最高优先级，永不被覆盖）。
    static func mergeAllLayers(
        builtin: [ModelPriceRule] = ModelPriceRule.defaultRules,
        remote: [ModelPriceRule] = [],
        userOverrides: [ModelPriceRule] = []
    ) -> [ModelPriceRule] {
        var map: [String: ModelPriceRule] = [:]
        var order: [String] = []

        func upsert(_ rule: ModelPriceRule, insertBeforeDefault: Bool = false) {
            let k = rule.id.lowercased()
            if map[k] == nil {
                if insertBeforeDefault, let defIdx = order.firstIndex(of: "default") {
                    order.insert(k, at: defIdx)
                } else {
                    order.append(k)
                }
            }
            map[k] = rule
        }

        // 1. 内置默认规则
        for r in builtin {
            var item = r
            item.source = .builtin
            item.isUserOverride = false
            upsert(item)
        }

        // 2. 远端公开目录覆盖（不覆盖 default；对已有内置条目保留其长上下文阶梯定义）
        for r in remote where r.id.lowercased() != "default" {
            let k = r.id.lowercased()
            var next = r
            next.isCustom = false
            next.isUserOverride = false
            next.source = .remote
            if let existing = map[k] {
                if next.longContextThreshold == nil {
                    next.longContextThreshold = existing.longContextThreshold
                    next.longContextInputMultiplier = existing.longContextInputMultiplier
                    next.longContextOutputMultiplier = existing.longContextOutputMultiplier
                }
                next.displayName = existing.displayName
            }
            upsert(next, insertBeforeDefault: true)
        }

        // 3. 用户手改与自定义规则（最高优先级）
        for r in userOverrides {
            let k = r.id.lowercased()
            var next = r
            if map[k] != nil && !r.isCustom {
                next.isUserOverride = true
                if next.longContextThreshold == nil, let base = map[k] {
                    next.longContextThreshold = base.longContextThreshold
                    next.longContextInputMultiplier = base.longContextInputMultiplier
                    next.longContextOutputMultiplier = base.longContextOutputMultiplier
                }
            } else if r.isCustom {
                next.source = .custom
            }
            upsert(next, insertBeforeDefault: k != "default")
        }

        return order.compactMap { map[$0] }
    }

    /// 从旧版全量保存或新版仅覆盖保存的 `usage-pricing.json` 中提取真正的用户自定义/手改项。
    static func extractUserOverrides(
        from saved: [ModelPriceRule],
        currentDefaults: [ModelPriceRule] = ModelPriceRule.defaultRules
    ) -> [ModelPriceRule] {
        let defaultByID = Dictionary(uniqueKeysWithValues: currentDefaults.map { ($0.id.lowercased(), $0) })
        var overrides: [ModelPriceRule] = []
        for rule in saved {
            let k = rule.id.lowercased()
            guard !k.isEmpty else { continue }
            if rule.isCustom || rule.isUserOverride {
                overrides.append(rule)
                continue
            }
            // 兼容旧版（v1.3.1）全量落盘：若与旧默认价或当前默认价完全一致，则视为未改动的内置项，不再锁死新价格。
            if let legacySig = ModelPriceRule.legacyBuiltinPriceSignatures[k], rule.matchesPrices(legacySig) {
                continue
            }
            if let cur = defaultByID[k],
               rule.matchesPrices((cur.inputPerMillion, cur.cachedInputPerMillion, cur.cacheWritePerMillion, cur.outputPerMillion)) {
                continue
            }
            var migrated = rule
            migrated.isUserOverride = true
            overrides.append(migrated)
        }
        return overrides
    }

    private static func parseDecimal(_ raw: Any?) -> Double? {
        if let num = raw as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID() {
            let v = num.doubleValue
            return v.isFinite ? v : nil
        }
        if let str = raw as? String, let v = Double(str.trimmingCharacters(in: .whitespacesAndNewlines)), v.isFinite {
            return v
        }
        return nil
    }

    private static func isSanePrice(_ v: Double) -> Bool {
        v.isFinite && v >= 0 && v <= 500.0
    }

    private static func roundPrice(_ v: Double) -> Double {
        (v * 10_000.0).rounded() / 10_000.0
    }
}

enum ModelPricingEngine {
    struct Resolution: Equatable, Sendable {
        let rule: ModelPriceRule
        let matchKind: PricingMatchKind
    }

    private enum ProviderFamily {
        case openai
        case anthropic
        case google
        case unknown

        var displayName: String {
            switch self {
            case .openai: return "OpenAI"
            case .anthropic: return "Anthropic"
            case .google: return "Google"
            case .unknown: return "自定义"
            }
        }
    }

    /// 将原始模型名归一化为便于前缀匹配的键（移除 `(High)/(XHigh)/(Thinking)` 等尾注，并将 `claude-opus-5.5` 规范为 `claude-opus-5-5`）。
    static func normalizeKey(_ rawModel: String) -> String {
        let trimmed = rawModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        var lower = trimmed.lowercased()
        for prefix in ["openai/", "anthropic/", "google/"] {
            if lower.hasPrefix(prefix) {
                lower = String(lower.dropFirst(prefix.count))
                break
            }
        }
        if lower.contains("orchestrator") {
            if lower.contains("helium") { return "gemini-helium" }
            if lower.contains("hydrogen") { return "gemini-hydrogen" }
            if lower.contains("neon") { return "gemini-neon" }
            if lower.contains("argon") { return "gemini-argon" }
            if lower.contains("carbon") { return "gemini-carbon" }
            return "gemini-carbon"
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

    static func isGenericPlaceholderModel(_ rawModel: String) -> Bool {
        let trimmed = rawModel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty { return true }
        if trimmed == "codex" || trimmed == "claude" || trimmed == "未知模型" || trimmed == "gemini / antigravity" {
            return true
        }
        if trimmed.hasPrefix("antigravity model #") { return true }
        return false
    }

    /// 归一化跨改名同系模型键（如 `Gemini 4 Neon` 与 `Gemini Neon` 归为 `gemini-neon`），避免改名被误判为主用模型切换。
    static func canonicalModelFamilyKey(_ rawModel: String) -> String {
        let key = normalizeKey(rawModel)
        switch key {
        case "gemini-4-carbon": return "gemini-carbon"
        case "gemini-4-argon": return "gemini-argon"
        case "gemini-4-neon": return "gemini-neon"
        case "gemini-4-hydrogen": return "gemini-hydrogen"
        default: return key
        }
    }

    static func friendlyModelDisplayName(for canonicalKey: String, rules: [ModelPriceRule], fallbackRaw: String) -> String {
        if let exact = rules.first(where: { $0.id.lowercased() == canonicalKey.lowercased() }) {
            return exact.displayName
        }
        switch canonicalKey.lowercased() {
        case "gemini-carbon": return "Gemini Carbon"
        case "gemini-argon": return "Gemini Argon"
        case "gemini-neon": return "Gemini Neon"
        case "gemini-helium": return "Gemini Helium"
        case "gemini-hydrogen": return "Gemini Hydrogen"
        default:
            let cleaned = fallbackRaw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let paren = cleaned.firstIndex(of: "(") {
                let prefix = cleaned[..<paren].trimmingCharacters(in: .whitespacesAndNewlines)
                if !prefix.isEmpty { return prefix }
            }
            return cleaned.isEmpty ? canonicalKey : cleaned
        }
    }

    static func inferProvider(for rawModel: String) -> String {
        inferFamily(for: normalizeKey(rawModel)).displayName
    }

    private static func inferFamily(for key: String) -> ProviderFamily {
        if key.contains("gemini") || key.contains("orchestrator") { return .google }
        if key.contains("claude") { return .anthropic }
        if key.contains("gpt") || key.contains("codex") || key.hasPrefix("o1") || key.hasPrefix("o3") || key.hasPrefix("o4") || key.contains("astra") || key.contains("chatgpt") {
            return .openai
        }
        return .unknown
    }

    private static func detectTier(for key: String, family: ProviderFamily) -> String? {
        switch family {
        case .openai:
            for tier in ["astra", "sol", "terra", "luna", "nano", "mini", "codex", "oss", "pro"] {
                if hasToken(key, tier) { return tier }
            }
            if key.hasPrefix("o3") || key.hasPrefix("o4") || key.hasPrefix("o1") { return "o3" }
            return nil
        case .anthropic:
            for tier in ["opus", "sonnet", "haiku"] {
                if hasToken(key, tier) { return tier }
            }
            return nil
        case .google:
            if key.contains("flash-lite") { return "flash-lite" }
            for tier in ["carbon", "argon", "neon", "helium", "hydrogen", "flash", "pro"] {
                if hasToken(key, tier) { return tier }
            }
            return nil
        case .unknown:
            return nil
        }
    }

    private static func hasToken(_ key: String, _ token: String) -> Bool {
        if key == token { return true }
        let parts = key.split(separator: "-").map(String.init)
        return parts.contains(token)
    }

    /// 提取规则 ID 中的语义版本号数组用于同类比较（如 `gpt-6.3-astra` -> `[6, 3]`，`claude-opus-5-5` -> `[5, 5]`）。
    private static func extractVersionTuple(_ id: String) -> [Int] {
        var nums: [Int] = []
        var buf = ""
        for ch in id {
            if ch.isNumber {
                buf.append(ch)
            } else if !buf.isEmpty {
                if let n = Int(buf), n < 1900 { // 跳过类似 2026 日期段
                    nums.append(n)
                }
                buf = ""
            }
        }
        if !buf.isEmpty, let n = Int(buf), n < 1900 {
            nums.append(n)
        }
        return nums
    }

    private static func compareVersion(_ a: [Int], _ b: [Int]) -> Int {
        let count = max(a.count, b.count)
        for i in 0..<count {
            let va = i < a.count ? a[i] : 0
            let vb = i < b.count ? b[i] : 0
            if va != vb { return va < vb ? -1 : 1 }
        }
        return 0
    }

    private static func latestRule(in candidates: [ModelPriceRule]) -> ModelPriceRule? {
        candidates.max { lhs, rhs in
            let cmp = compareVersion(extractVersionTuple(lhs.id), extractVersionTuple(rhs.id))
            if cmp != 0 { return cmp < 0 }
            if abs(lhs.inputPerMillion - rhs.inputPerMillion) > 1e-6 {
                return lhs.inputPerMillion < rhs.inputPerMillion
            }
            return lhs.id < rhs.id
        }
    }

    static func resolve(for rawModel: String, rules: [ModelPriceRule]) -> Resolution {
        let key = normalizeKey(rawModel)
        let effectiveRules = rules.isEmpty ? ModelPriceRule.defaultRules : rules
        if !key.isEmpty {
            // 1. 精确命中
            if let exact = effectiveRules.first(where: { $0.id.lowercased() == key }) {
                return Resolution(rule: exact, matchKind: .exact)
            }

            // 2. 严格分隔边界前缀匹配（避免 gpt-5 误匹配 gpt-50）
            var bestPrefix: ModelPriceRule?
            for rule in effectiveRules where rule.id.lowercased() != "default" {
                let rid = rule.id.lowercased()
                if key == rid || key.hasPrefix(rid + "-") || key.hasPrefix(rid + ".") || key.hasPrefix(rid + "_") {
                    if bestPrefix == nil || rid.count > bestPrefix!.id.count {
                        bestPrefix = rule
                    }
                }
            }
            if let bestPrefix {
                return Resolution(rule: bestPrefix, matchKind: .prefix)
            }

            // 3. 厂商 + 能力档位动态最新版本回退（未来发新模型断网时不再跌回旧代低价）
            let family = inferFamily(for: key)
            if family != .unknown {
                let familyRules = effectiveRules.filter { rule in
                    let rid = rule.id.lowercased()
                    guard rid != "default" else { return false }
                    return inferFamily(for: rid) == family
                }
                if let tier = detectTier(for: key, family: family) {
                    let tierMatches = familyRules.filter { detectTier(for: $0.id.lowercased(), family: family) == tier }
                    if let bestTier = latestRule(in: tierMatches) {
                        return Resolution(rule: bestTier, matchKind: .tierFallback)
                    }
                }
                // 4. 同厂商通用最新主力回退（排除 nano/mini/luna/oss/haiku/flash-lite 等超轻量档）
                let lightTiers: Set<String> = ["nano", "mini", "luna", "oss", "haiku", "flash-lite"]
                let mainRules = familyRules.filter { r in
                    guard let t = detectTier(for: r.id.lowercased(), family: family) else { return true }
                    return !lightTiers.contains(t)
                }
                if let bestFamily = latestRule(in: mainRules.isEmpty ? familyRules : mainRules) {
                    return Resolution(rule: bestFamily, matchKind: .familyFallback)
                }
            }
        }
        let fallback = effectiveRules.first(where: { $0.id.lowercased() == "default" }) ?? ModelPriceRule.defaultRules.last!
        return Resolution(rule: fallback, matchKind: .defaultFallback)
    }

    static func resolveRule(for rawModel: String, rules: [ModelPriceRule]) -> ModelPriceRule {
        resolve(for: rawModel, rules: rules).rule
    }

    static func estimateCostUSD(
        modelName: String,
        uncachedInput: Int,
        cachedInput: Int,
        cacheWrite: Int,
        output: Int,
        rules: [ModelPriceRule],
        serviceTier: String? = nil
    ) -> Double {
        let rule = resolve(for: modelName, rules: rules).rule
        let u = max(0, uncachedInput)
        let c = max(0, cachedInput)
        let w = max(0, cacheWrite)
        let o = max(0, output)
        let promptTotal = u + c + w

        var inputMult = 1.0
        var outputMult = 1.0
        if let threshold = rule.longContextThreshold, threshold > 0, promptTotal > threshold {
            inputMult *= max(1.0, rule.longContextInputMultiplier ?? 1.0)
            outputMult *= max(1.0, rule.longContextOutputMultiplier ?? 1.0)
        }
        if let tier = serviceTier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           tier == "priority" || tier == "fast" {
            inputMult *= 2.0
            outputMult *= 2.0
        }

        func subtotal(_ tokens: Int, _ pricePerMillion: Double, _ mult: Double) -> Double {
            Double(tokens) * max(0.0, pricePerMillion) * mult
        }
        let inputCost = subtotal(u, rule.inputPerMillion, inputMult)
        let cachedCost = subtotal(c, rule.cachedInputPerMillion, inputMult)
        let writeCost = subtotal(w, rule.cacheWritePerMillion, inputMult)
        let outputCost = subtotal(o, rule.outputPerMillion, outputMult)
        let cost = (inputCost + cachedCost + writeCost + outputCost) / 1_000_000.0
        return cost.isFinite && cost >= 0 ? cost : 0
    }

    static func estimateCacheSavingsUSD(
        modelName: String,
        cachedInput: Int,
        rules: [ModelPriceRule],
        totalPromptTokens: Int = 0,
        serviceTier: String? = nil
    ) -> Double {
        guard cachedInput > 0 else { return 0 }
        let rule = resolve(for: modelName, rules: rules).rule
        var inputMult = 1.0
        if let threshold = rule.longContextThreshold, threshold > 0, totalPromptTokens > threshold {
            inputMult *= max(1.0, rule.longContextInputMultiplier ?? 1.0)
        }
        if let tier = serviceTier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           tier == "priority" || tier == "fast" {
            inputMult *= 2.0
        }
        let delta = max(0, rule.inputPerMillion - rule.cachedInputPerMillion)
        let saved = Double(cachedInput) * delta * inputMult / 1_000_000.0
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
    let serviceTier: String?
    let precomputedCostUSD: Double?
    let precomputedCacheSavingsUSD: Double?
    let precomputedMatchKind: PricingMatchKind?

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
        serviceTier: String? = nil,
        precomputedCostUSD: Double? = nil,
        precomputedCacheSavingsUSD: Double? = nil,
        precomputedMatchKind: PricingMatchKind? = nil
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
        self.serviceTier = serviceTier
        self.precomputedCostUSD = precomputedCostUSD
        self.precomputedCacheSavingsUSD = precomputedCacheSavingsUSD
        self.precomputedMatchKind = precomputedMatchKind
    }

    func withPrecomputedCosts(rules: [ModelPriceRule]) -> UsageRequestEvent {
        let resolution = ModelPricingEngine.resolve(for: modelName, rules: rules)
        let cost = ModelPricingEngine.estimateCostUSD(
            modelName: modelName,
            uncachedInput: uncachedInputTokens,
            cachedInput: cachedInputTokens,
            cacheWrite: cacheWriteTokens,
            output: outputTokens,
            rules: rules,
            serviceTier: serviceTier
        )
        let saved = ModelPricingEngine.estimateCacheSavingsUSD(
            modelName: modelName,
            cachedInput: cachedInputTokens,
            rules: rules,
            totalPromptTokens: totalInputTokens,
            serviceTier: serviceTier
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
            serviceTier: serviceTier,
            precomputedCostUSD: cost,
            precomputedCacheSavingsUSD: saved,
            precomputedMatchKind: resolution.matchKind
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
            rules: rules,
            serviceTier: serviceTier
        )
    }

    func cacheSavingsUSD(rules: [ModelPriceRule]) -> Double {
        if let precomputedCacheSavingsUSD { return precomputedCacheSavingsUSD }
        return ModelPricingEngine.estimateCacheSavingsUSD(
            modelName: modelName,
            cachedInput: cachedInputTokens,
            rules: rules,
            totalPromptTokens: totalInputTokens,
            serviceTier: serviceTier
        )
    }

    func resolvedMatchKind(rules: [ModelPriceRule]) -> PricingMatchKind {
        if let precomputedMatchKind { return precomputedMatchKind }
        return ModelPricingEngine.resolve(for: modelName, rules: rules).matchKind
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
    let remainingPercent: Double?
    let resetsAtMs: Int64?

    init(
        timestampMs: Int64,
        appID: String,
        windowID: String,
        windowLabel: String,
        remaining: Int,
        remainingPercent: Double? = nil,
        resetsAtMs: Int64?
    ) {
        self.timestampMs = timestampMs
        self.appID = appID
        self.windowID = windowID
        self.windowLabel = windowLabel
        self.remaining = remaining
        self.remainingPercent = remainingPercent
        self.resetsAtMs = resetsAtMs
    }

    var effectiveRemainingPercent: Double {
        min(max(remainingPercent ?? Double(remaining), 0.0), 100.0)
    }

    var timestamp: Date { Date(timeIntervalSince1970: Double(timestampMs) / 1000.0) }
}

/// 共用额度池中单个模型族在本周期截至观测时刻的累计实耗切片（支持长期持久化与跨日边际差分）。
struct QuotaModelUsageSlice: Identifiable, Codable, Equatable, Sendable {
    let modelKey: String
    let modelName: String
    let usedTokens: Int
    let usedCostUSD: Double
    let requestCount: Int
    let share: Double

    var id: String { modelKey }
}

/// 共用额度池解算出的「单模型 100% 独立等效满额」（若满周期 100% 全用该模型预计可用的 Token 与折合美元）。
struct ModelQuotaCapacityEstimate: Identifiable, Codable, Equatable, Sendable {
    let modelKey: String
    let modelName: String
    let estimatedFullCostUSD: Double
    let estimatedFullTokens: Int
    let observedQuotaBurn: Double
    let isCalibrated: Bool

    var id: String { modelKey }
}

/// 每日记录的「100% 满周期预估周额度」快照，用于长期追踪官方周额度是否被动态调整或削减。
struct DailyWeeklyQuotaRecord: Identifiable, Codable, Equatable, Sendable {
    let dateKey: String             // yyyy-MM-dd (本地自然日)
    let appID: String               // PulseAppID.rawValue
    let seriesKey: String           // 规范化周额度序列键，如 codex::weekly / antigravity::gemini
    let windowLabel: String         // 展示标签，如 周限额 / Gemini 模型 · 周限额
    let modelGroupLabel: String?
    let estimatedFullTokens: Int
    let estimatedFullCostUSD: Double
    let usedTokens: Int
    let usedCostUSD: Double
    let usedPercent: Double         // 当日观测时本周期已用百分比 (0...100)
    let remainingPercent: Double    // 当日观测时本周期剩余百分比 (0...100)
    let requestCount: Int
    let resetsAtMs: Int64?          // 所属周周期的重置时间，用于区分周期内波动与跨周期调整
    let planLabel: String?
    let hasFallbackPricing: Bool
    let sampleSource: String        // "live" | "backfill"
    let recordedAtMs: Int64
    let dominantModel: String?      // 本周期内折合费用占比最高的模型名称（如 Gemini Neon / GPT-6.3 Astra）
    let dominantModelKey: String?   // 规范化同系模型键（如 gemini-neon / gemini-carbon / gpt-6.3-astra）
    let dominantModelShare: Double? // 主用模型占本周期折合费用的比例 (0...1)
    let modelSlices: [QuotaModelUsageSlice] // 本周期分模型累计实耗构成（用于解算单模型扣额权重与消除混用误报）

    init(
        dateKey: String,
        appID: String,
        seriesKey: String,
        windowLabel: String,
        modelGroupLabel: String?,
        estimatedFullTokens: Int,
        estimatedFullCostUSD: Double,
        usedTokens: Int,
        usedCostUSD: Double,
        usedPercent: Double,
        remainingPercent: Double,
        requestCount: Int,
        resetsAtMs: Int64?,
        planLabel: String?,
        hasFallbackPricing: Bool,
        sampleSource: String,
        recordedAtMs: Int64,
        dominantModel: String? = nil,
        dominantModelKey: String? = nil,
        dominantModelShare: Double? = nil,
        modelSlices: [QuotaModelUsageSlice] = []
    ) {
        self.dateKey = dateKey
        self.appID = appID
        self.seriesKey = seriesKey
        self.windowLabel = windowLabel
        self.modelGroupLabel = modelGroupLabel
        self.estimatedFullTokens = estimatedFullTokens
        self.estimatedFullCostUSD = estimatedFullCostUSD
        self.usedTokens = usedTokens
        self.usedCostUSD = usedCostUSD
        self.usedPercent = usedPercent
        self.remainingPercent = remainingPercent
        self.requestCount = requestCount
        self.resetsAtMs = resetsAtMs
        self.planLabel = planLabel
        self.hasFallbackPricing = hasFallbackPricing
        self.sampleSource = sampleSource
        self.recordedAtMs = recordedAtMs
        self.dominantModel = dominantModel
        self.dominantModelKey = dominantModelKey
        self.dominantModelShare = dominantModelShare
        self.modelSlices = modelSlices
    }

    private enum CodingKeys: String, CodingKey {
        case dateKey, appID, seriesKey, windowLabel, modelGroupLabel
        case estimatedFullTokens, estimatedFullCostUSD, usedTokens, usedCostUSD
        case usedPercent, remainingPercent, requestCount, resetsAtMs, planLabel
        case hasFallbackPricing, sampleSource, recordedAtMs
        case dominantModel, dominantModelKey, dominantModelShare, modelSlices
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dateKey = try c.decode(String.self, forKey: .dateKey)
        appID = try c.decode(String.self, forKey: .appID)
        seriesKey = try c.decode(String.self, forKey: .seriesKey)
        windowLabel = try c.decode(String.self, forKey: .windowLabel)
        modelGroupLabel = try c.decodeIfPresent(String.self, forKey: .modelGroupLabel)
        estimatedFullTokens = try c.decode(Int.self, forKey: .estimatedFullTokens)
        estimatedFullCostUSD = try c.decode(Double.self, forKey: .estimatedFullCostUSD)
        usedTokens = try c.decode(Int.self, forKey: .usedTokens)
        usedCostUSD = try c.decode(Double.self, forKey: .usedCostUSD)
        usedPercent = try c.decode(Double.self, forKey: .usedPercent)
        remainingPercent = try c.decode(Double.self, forKey: .remainingPercent)
        requestCount = try c.decode(Int.self, forKey: .requestCount)
        resetsAtMs = try c.decodeIfPresent(Int64.self, forKey: .resetsAtMs)
        planLabel = try c.decodeIfPresent(String.self, forKey: .planLabel)
        hasFallbackPricing = try c.decodeIfPresent(Bool.self, forKey: .hasFallbackPricing) ?? false
        sampleSource = try c.decodeIfPresent(String.self, forKey: .sampleSource) ?? "live"
        recordedAtMs = try c.decode(Int64.self, forKey: .recordedAtMs)
        dominantModel = try c.decodeIfPresent(String.self, forKey: .dominantModel)
        dominantModelKey = try c.decodeIfPresent(String.self, forKey: .dominantModelKey)
        dominantModelShare = try c.decodeIfPresent(Double.self, forKey: .dominantModelShare)
        modelSlices = try c.decodeIfPresent([QuotaModelUsageSlice].self, forKey: .modelSlices) ?? []
    }

    /// 优先返回精确分模型切片；对缺少 modelSlices 的旧历史记录，按 dominantModelShare 安全合成已知主模型切片。
    var effectiveModelSlices: [QuotaModelUsageSlice] {
        if !modelSlices.isEmpty { return modelSlices }
        guard let dk = dominantModelKey, !dk.isEmpty, usedCostUSD > 0 else { return [] }
        let sh = min(1.0, max(0.0, dominantModelShare ?? 1.0))
        guard sh > 0 else { return [] }
        return [QuotaModelUsageSlice(
            modelKey: dk,
            modelName: dominantModel ?? dk,
            usedTokens: Int((Double(usedTokens) * sh).rounded()),
            usedCostUSD: (usedCostUSD * sh * 10000.0).rounded() / 10000.0,
            requestCount: max(1, Int((Double(requestCount) * sh).rounded())),
            share: sh
        )]
    }

    var id: String { "\(dateKey)::\(seriesKey)" }

    /// 消耗不足 10% 或请求次数不足 10 次时，整数百分比舍入误差偏大（> ±5%），标记为低样本避免误报削减/上调。
    var isLowConfidence: Bool {
        usedPercent < 10.0 || requestCount < 10
    }

    /// 整数百分比来源在低消耗段的量化舍入半宽（如已用 7% 时 ±0.5/7 ≈ ±7.1%）；小数精度或 >=25% 时可忽略。
    var roundingUncertaintyPct: Double? {
        guard usedPercent >= 1.0, usedPercent < 25.0 else { return nil }
        let isIntegerGranularity = (sampleSource == "backfill") || abs(remainingPercent - remainingPercent.rounded()) < 0.05
        guard isIntegerGranularity else { return nil }
        let halfWidth = (0.5 / usedPercent) * 100.0
        guard halfWidth.isFinite, halfWidth >= 1.5 else { return nil }
        return (halfWidth * 10.0).rounded() / 10.0
    }

    var dateLabel: String {
        guard dateKey.count == 10 else { return dateKey }
        return String(dateKey.dropFirst(5)).replacingOccurrences(of: "-", with: "/")
    }
}

enum WeeklyQuotaShiftStatus: String, Equatable, Sendable {
    case collecting        // 记录天数不足 2 天
    case lowConfidence     // 最新一日已用比例 < 10%、请求偏少，或暂无高样本基线
    case unverifiedPricing // 含未收录精确单价的模型，暂不判定削减/上调
    case modelMixShift     // 共用池主用模型切换且缺少同模型高样本基线，暂不判定削减/上调
    case cut               // 相对基线显著下降（<= -15%）
    case raised            // 相对基线显著上调（>= +15%）
    case stable            // 相对基线波动在 ±15% 内
}

struct DailyWeeklyQuotaPointSummary: Identifiable, Equatable, Sendable {
    let record: DailyWeeklyQuotaRecord
    let deltaVsPreviousCostPct: Double?
    let deltaVsBaselineCostPct: Double?
    let deltaVsPreviousTokensPct: Double?
    let deltaVsBaselineTokensPct: Double?
    let isNewCycle: Bool
    let isQuotaRefill: Bool
    let isModelMixMismatch: Bool
    let costEfficiencyRatio: Double?
    let tokenEfficiencyRatio: Double?
    let calibratedCoverage: Double
    let marginalModelName: String?
    let marginalModelKey: String?
    let marginalModelShare: Double?

    var id: String { record.id }
}

struct ResolvedWeeklySeriesView: Equatable, Sendable {
    let referenceModelKey: String?
    let referenceModelName: String?
    let isMultiModelNormalized: Bool
    let baselineCostUSD: Double?
    let baselineTokens: Int?
    let latestCostUSD: Double?
    let latestTokens: Int?
    let pointCostByID: [String: Double]
    let pointTokensByID: [String: Int]
}

struct WeeklyQuotaSeriesSummary: Identifiable, Equatable, Sendable {
    let id: String                  // seriesKey
    let appID: PulseAppID
    let title: String               // 如「周限额」「Gemini 模型」「Claude / GPT 模型」
    let modelGroupLabel: String?
    let points: [DailyWeeklyQuotaPointSummary] // 按日期升序（旧 -> 新）
    let baselineCostUSD: Double?
    let baselineTokens: Int?
    let latestCostUSD: Double?
    let latestTokens: Int?
    let vsPreviousDayCostPct: Double?
    let vsBaselineCostPct: Double?
    let vsPreviousCycleCostPct: Double?
    let vsPreviousDayTokensPct: Double?
    let vsBaselineTokensPct: Double?
    let vsPreviousCycleTokensPct: Double?
    let status: WeeklyQuotaShiftStatus
    let baselineDominantModel: String?
    let baselineDominantModelKey: String?
    let latestDominantModel: String?
    let latestDominantModelKey: String?
    let latestDominantModelShare: Double?
    let baselineMatchedSameModel: Bool
    let modelCapacities: [ModelQuotaCapacityEstimate]
    let baselineModelCapacities: [ModelQuotaCapacityEstimate]
    let defaultReferenceModelKey: String?
    let defaultReferenceModelName: String?
    let distinctModelCount: Int

    var calibratedModels: [ModelQuotaCapacityEstimate] {
        modelCapacities.filter(\.isCalibrated)
    }

    var isMultiModelPool: Bool {
        distinctModelCount >= 2 && !calibratedModels.isEmpty
    }

    func resolvedView(selectedReferenceModelKey: String? = nil) -> ResolvedWeeklySeriesView {
        let calList = calibratedModels
        guard isMultiModelPool else {
            var cMap: [String: Double] = [:]
            var tMap: [String: Int] = [:]
            for pt in points {
                cMap[pt.id] = pt.record.estimatedFullCostUSD
                tMap[pt.id] = pt.record.estimatedFullTokens
            }
            return ResolvedWeeklySeriesView(
                referenceModelKey: defaultReferenceModelKey ?? baselineDominantModelKey,
                referenceModelName: defaultReferenceModelName ?? baselineDominantModel,
                isMultiModelNormalized: false,
                baselineCostUSD: baselineCostUSD,
                baselineTokens: baselineTokens,
                latestCostUSD: latestCostUSD,
                latestTokens: latestTokens,
                pointCostByID: cMap,
                pointTokensByID: tMap
            )
        }

        let chosenModel: ModelQuotaCapacityEstimate = {
            if let sel = selectedReferenceModelKey?.lowercased(),
               let matched = calList.first(where: { $0.modelKey.lowercased() == sel }) {
                return matched
            }
            if let def = defaultReferenceModelKey?.lowercased(),
               let matched = calList.first(where: { $0.modelKey.lowercased() == def }) {
                return matched
            }
            return calList[0]
        }()

        let priorCap = baselineModelCapacities.first {
            $0.modelKey.lowercased() == chosenModel.modelKey.lowercased() && $0.isCalibrated
        }
        let refBaseCost = priorCap?.estimatedFullCostUSD ?? chosenModel.estimatedFullCostUSD
        let refBaseTok = priorCap?.estimatedFullTokens ?? chosenModel.estimatedFullTokens

        var cMap: [String: Double] = [:]
        var tMap: [String: Int] = [:]
        for pt in points {
            if let etaC = pt.costEfficiencyRatio, refBaseCost > 0 {
                cMap[pt.id] = (etaC * refBaseCost * 10000.0).rounded() / 10000.0
                let etaT = pt.tokenEfficiencyRatio ?? etaC
                tMap[pt.id] = Int((etaT * Double(refBaseTok)).rounded())
            } else {
                cMap[pt.id] = pt.record.estimatedFullCostUSD
                tMap[pt.id] = pt.record.estimatedFullTokens
            }
        }
        let latestPt = points.last
        let resolvedLatestCost = latestPt.flatMap { cMap[$0.id] } ?? latestCostUSD
        let resolvedLatestTok = latestPt.flatMap { tMap[$0.id] } ?? latestTokens

        return ResolvedWeeklySeriesView(
            referenceModelKey: chosenModel.modelKey,
            referenceModelName: chosenModel.modelName,
            isMultiModelNormalized: true,
            baselineCostUSD: refBaseCost > 0 ? refBaseCost : baselineCostUSD,
            baselineTokens: refBaseTok > 0 ? refBaseTok : baselineTokens,
            latestCostUSD: resolvedLatestCost,
            latestTokens: resolvedLatestTok,
            pointCostByID: cMap,
            pointTokensByID: tMap
        )
    }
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
    let effectiveWindowStart: Date?
    let baseUsedFraction: Double
    /// 本周期内实际已消耗的 Token 与折合美元
    let totalTokens: Int
    let estimatedCostUSD: Double
    let cacheSavingsUSD: Double
    let requestCount: Int
    let hasLocalTokenData: Bool
    let isUnthrottledCompanion: Bool
    /// 按本周期已消耗反推的 100% 混合实测满额（用于事实归档与单模型直接展示）
    let estimatedFullTokens: Int?
    let estimatedFullCostUSD: Double?
    /// 结合当前剩余比例折算的混合实测剩余可用 Token / 美元
    let estimatedRemainingTokens: Int?
    let estimatedRemainingCostUSD: Double?
    /// 该窗口内使用了回退/兜底估算单价的模型名列表（用于透明提示，杜绝静默误导）
    let fallbackModels: [String]
    /// 本周期内折合费用占比最高的主用模型信息
    let dominantModel: String?
    let dominantModelKey: String?
    let dominantModelShare: Double?
    /// 本周期分模型累计实耗构成与池内已校准的单模型独立 100% 满额
    let modelSlices: [QuotaModelUsageSlice]
    let modelCapacities: [ModelQuotaCapacityEstimate]
    /// 本窗口最近活跃使用的模型及按该模型扣额权重折算的等效满额 / 预计剩余可用量
    let activeModelName: String?
    let activeModelKey: String?
    let activeModelFullCostUSD: Double?
    let activeModelFullTokens: Int?
    let activeModelRemainingCostUSD: Double?
    let activeModelRemainingTokens: Int?

    var hasFallbackPricing: Bool { !fallbackModels.isEmpty }

    var calibratedModelCapacities: [ModelQuotaCapacityEstimate] {
        modelCapacities.filter(\.isCalibrated)
    }

    /// 当前窗口是否发生了显著多模型混用（或最近切换到了不同于累计主导的模型），此时应优先展示按当前活跃模型校准的满额与剩余量。
    var hasMultiModelCalibration: Bool {
        guard activeModelFullCostUSD != nil else { return false }
        if calibratedModelCapacities.count >= 2 { return true }
        if modelSlices.count >= 2 && (dominantModelShare ?? 1.0) < 0.90 { return true }
        if let activeKey = activeModelKey, let domKey = dominantModelKey, activeKey != domKey { return true }
        return false
    }

    var usedFraction: Double {
        max(0.0, min(1.0, (100.0 - remainingPercent) / 100.0))
    }

    var effectiveUsedFraction: Double {
        let total = usedFraction
        return max(0.0, total - max(0.0, min(total, baseUsedFraction)))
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
        effectiveWindowStart: Date? = nil,
        baseUsedFraction: Double = 0.0,
        totalTokens: Int,
        estimatedCostUSD: Double,
        cacheSavingsUSD: Double,
        requestCount: Int,
        hasLocalTokenData: Bool,
        isUnthrottledCompanion: Bool = false,
        fallbackModels: [String] = [],
        dominantModel: String? = nil,
        dominantModelKey: String? = nil,
        dominantModelShare: Double? = nil,
        modelSlices: [QuotaModelUsageSlice] = [],
        modelCapacities: [ModelQuotaCapacityEstimate] = [],
        activeModelName: String? = nil,
        activeModelKey: String? = nil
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
        self.effectiveWindowStart = effectiveWindowStart
        let clampedBase = max(0.0, min(1.0, baseUsedFraction))
        self.baseUsedFraction = clampedBase
        self.totalTokens = totalTokens
        self.estimatedCostUSD = estimatedCostUSD
        self.cacheSavingsUSD = cacheSavingsUSD
        self.requestCount = requestCount
        self.hasLocalTokenData = hasLocalTokenData
        self.isUnthrottledCompanion = isUnthrottledCompanion
        self.fallbackModels = fallbackModels
        self.dominantModel = dominantModel
        self.dominantModelKey = dominantModelKey
        self.dominantModelShare = dominantModelShare
        self.modelSlices = modelSlices
        self.modelCapacities = modelCapacities
        let effActiveKey = activeModelKey ?? dominantModelKey
        let effActiveName = activeModelName ?? dominantModel
        self.activeModelKey = effActiveKey
        self.activeModelName = effActiveName

        let totalUsedFrac = max(0.0, min(1.0, (100.0 - resolvedPct) / 100.0))
        let usedFrac = max(0.0, totalUsedFrac - min(totalUsedFrac, clampedBase))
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

            // 若当前活跃模型在池内已有校准容量，按「各模型历史扣额率 × 本窗口实时效率倍率 η」折算当前活跃模型的满额与剩余可用量
            if let aKey = effActiveKey?.lowercased(),
               let activeCap = modelCapacities.first(where: { $0.modelKey.lowercased() == aKey && $0.isCalibrated }),
               activeCap.estimatedFullCostUSD > 0, activeCap.estimatedFullTokens > 0 {
                let capByKey = Dictionary(uniqueKeysWithValues: modelCapacities.map { ($0.modelKey.lowercased(), $0) })
                var expUsedCost = 0.0
                var expUsedTok = 0.0
                var coveredCost = 0.0
                for sl in modelSlices {
                    let sk = sl.modelKey.lowercased()
                    if let c = capByKey[sk], c.estimatedFullCostUSD > 0, c.estimatedFullTokens > 0 {
                        expUsedCost += sl.usedCostUSD / c.estimatedFullCostUSD
                        expUsedTok += Double(sl.usedTokens) / Double(c.estimatedFullTokens)
                        if c.isCalibrated { coveredCost += sl.usedCostUSD }
                    }
                }
                let totalSliceCost = modelSlices.reduce(0.0) { $0 + $1.usedCostUSD }
                let coverage = totalSliceCost > 0 ? (coveredCost / totalSliceCost) : 0.0
                let etaCost: Double = (coverage >= 0.80 && expUsedCost > 0.001)
                    ? min(2.5, max(0.25, expUsedCost / usedFrac))
                    : 1.0
                let etaTok: Double = (coverage >= 0.80 && expUsedTok > 0.001)
                    ? min(2.5, max(0.25, expUsedTok / usedFrac))
                    : etaCost
                let adjFullCost = activeCap.estimatedFullCostUSD * etaCost
                let adjFullTok = Double(activeCap.estimatedFullTokens) * etaTok
                self.activeModelFullCostUSD = adjFullCost
                self.activeModelFullTokens = Int(adjFullTok.rounded())
                self.activeModelRemainingCostUSD = adjFullCost * remFrac
                self.activeModelRemainingTokens = Int((adjFullTok * remFrac).rounded())
            } else {
                self.activeModelFullCostUSD = nil
                self.activeModelFullTokens = nil
                self.activeModelRemainingCostUSD = nil
                self.activeModelRemainingTokens = nil
            }
        } else {
            self.estimatedFullTokens = nil
            self.estimatedFullCostUSD = nil
            self.estimatedRemainingTokens = nil
            self.estimatedRemainingCostUSD = nil
            self.activeModelFullCostUSD = nil
            self.activeModelFullTokens = nil
            self.activeModelRemainingCostUSD = nil
            self.activeModelRemainingTokens = nil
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
    let matchedRuleID: String
    let matchedRuleName: String
    let matchKind: PricingMatchKind

    init(
        id: String,
        appID: PulseAppID,
        modelName: String,
        requestCount: Int,
        uncachedInputTokens: Int,
        cachedInputTokens: Int,
        cacheWriteTokens: Int,
        outputTokens: Int,
        reasoningTokens: Int,
        estimatedCostUSD: Double,
        cacheSavingsUSD: Double,
        averageSpeedTps: Double?,
        matchedRuleID: String = "",
        matchedRuleName: String = "",
        matchKind: PricingMatchKind = .exact
    ) {
        self.id = id
        self.appID = appID
        self.modelName = modelName
        self.requestCount = requestCount
        self.uncachedInputTokens = uncachedInputTokens
        self.cachedInputTokens = cachedInputTokens
        self.cacheWriteTokens = cacheWriteTokens
        self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens
        self.estimatedCostUSD = estimatedCostUSD
        self.cacheSavingsUSD = cacheSavingsUSD
        self.averageSpeedTps = averageSpeedTps
        self.matchedRuleID = matchedRuleID
        self.matchedRuleName = matchedRuleName
        self.matchKind = matchKind
    }

    var totalTokens: Int {
        uncachedInputTokens + cachedInputTokens + cacheWriteTokens + outputTokens
    }

    var cacheHitRatio: Double? {
        let denom = uncachedInputTokens + cachedInputTokens
        guard denom > 0 else { return nil }
        return min(1.0, Double(cachedInputTokens) / Double(denom))
    }
}

/// 在本机日志中发现的尚未收录精确单价的新模型，用于触发按需同步公开价目或在价格页一键建规。
struct UncataloguedModelInfo: Identifiable, Equatable, Sendable {
    let id: String          // normalized key
    let rawModelName: String
    let appID: PulseAppID
    let inferredProvider: String
    let requestCount: Int
    let totalTokens: Int
    let fallbackRule: ModelPriceRule
    let matchKind: PricingMatchKind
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
    let weeklyQuotaSeries: [WeeklyQuotaSeriesSummary]

    init(
        id: PulseAppID,
        capability: UsageDataCapability,
        planLabel: String?,
        hasLocalEvents: Bool,
        requestCount: Int,
        errorCount: Int,
        uncachedInputTokens: Int,
        cachedInputTokens: Int,
        cacheWriteTokens: Int,
        outputTokens: Int,
        reasoningTokens: Int,
        estimatedCostUSD: Double,
        cacheSavingsUSD: Double,
        averageSpeedTps: Double?,
        windowAttributions: [WindowUsageAttribution],
        quotaTrend: [Double],
        weeklyQuotaSeries: [WeeklyQuotaSeriesSummary] = []
    ) {
        self.id = id
        self.capability = capability
        self.planLabel = planLabel
        self.hasLocalEvents = hasLocalEvents
        self.requestCount = requestCount
        self.errorCount = errorCount
        self.uncachedInputTokens = uncachedInputTokens
        self.cachedInputTokens = cachedInputTokens
        self.cacheWriteTokens = cacheWriteTokens
        self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens
        self.estimatedCostUSD = estimatedCostUSD
        self.cacheSavingsUSD = cacheSavingsUSD
        self.averageSpeedTps = averageSpeedTps
        self.windowAttributions = windowAttributions
        self.quotaTrend = quotaTrend
        self.weeklyQuotaSeries = weeklyQuotaSeries
    }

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
    let dailyWeeklyRecords: [DailyWeeklyQuotaRecord]
    let detectedPlans: [PulseAppID: String]
    let pricingRules: [ModelPriceRule]
    let uncataloguedModels: [UncataloguedModelInfo]
    let remoteSyncedAt: Date?
    let remoteRuleCount: Int
    let remoteSources: [String]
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
        dailyWeeklyRecords: [DailyWeeklyQuotaRecord] = [],
        detectedPlans: [PulseAppID: String],
        pricingRules: [ModelPriceRule],
        uncataloguedModels: [UncataloguedModelInfo] = [],
        remoteSyncedAt: Date? = nil,
        remoteRuleCount: Int = 0,
        remoteSources: [String] = [],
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
        self.dailyWeeklyRecords = dailyWeeklyRecords
        self.detectedPlans = detectedPlans
        self.pricingRules = pricingRules
        self.uncataloguedModels = uncataloguedModels
        self.remoteSyncedAt = remoteSyncedAt
        self.remoteRuleCount = remoteRuleCount
        self.remoteSources = remoteSources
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

    static func detectUncataloguedModels(
        requests: [UsageRequestEvent],
        rules: [ModelPriceRule]
    ) -> [UncataloguedModelInfo] {
        struct Acc {
            let id: String
            let rawModel: String
            let appID: PulseAppID
            var count: Int
            var tokens: Int
            let resolution: ModelPricingEngine.Resolution
        }
        var map: [String: Acc] = [:]
        for r in requests {
            guard !ModelPricingEngine.isGenericPlaceholderModel(r.modelName) else { continue }
            let norm = ModelPricingEngine.normalizeKey(r.modelName)
            guard !norm.isEmpty else { continue }
            let res = ModelPricingEngine.resolve(for: r.modelName, rules: rules)
            guard res.matchKind.isFallback else { continue }
            if var acc = map[norm] {
                acc.count += 1
                acc.tokens += r.totalTokens
                map[norm] = acc
            } else {
                map[norm] = Acc(
                    id: norm,
                    rawModel: r.modelName,
                    appID: r.appID,
                    count: 1,
                    tokens: r.totalTokens,
                    resolution: res
                )
            }
        }
        return map.values.map { acc in
            UncataloguedModelInfo(
                id: acc.id,
                rawModelName: acc.rawModel,
                appID: acc.appID,
                inferredProvider: ModelPricingEngine.inferProvider(for: acc.id),
                requestCount: acc.count,
                totalTokens: acc.tokens,
                fallbackRule: acc.resolution.rule,
                matchKind: acc.resolution.matchKind
            )
        }.sorted { lhs, rhs in
            if lhs.totalTokens != rhs.totalTokens { return lhs.totalTokens > rhs.totalTokens }
            return lhs.id < rhs.id
        }
    }

    static func precomputeSnapshot(
        requests rawRequests: [UsageRequestEvent],
        errors: [UsageErrorEvent],
        quotaHistory: [QuotaHistoryPoint],
        dailyWeeklyRecords: [DailyWeeklyQuotaRecord] = [],
        detectedPlans: [PulseAppID: String],
        pricingRules: [ModelPriceRule],
        quotaSnapshots: [PulseAppID: AppQuotaSnapshot],
        remoteSyncedAt: Date? = nil,
        remoteRuleCount: Int = 0,
        remoteSources: [String] = [],
        now: Date = Date()
    ) -> UsageBillingSnapshot {
        // 1. 后台一次性预计算每条请求的费用与缓存节省（主线程从此零字符串匹配）
        let pricedRequests = rawRequests.map { $0.withPrecomputedCosts(rules: pricingRules) }
        let uncatalogued = detectUncataloguedModels(requests: pricedRequests, rules: pricingRules)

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
            dailyWeeklyRecords: dailyWeeklyRecords,
            detectedPlans: detectedPlans,
            pricingRules: pricingRules,
            uncataloguedModels: uncatalogued,
            remoteSyncedAt: remoteSyncedAt,
            remoteRuleCount: remoteRuleCount,
            remoteSources: remoteSources,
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
            dailyWeeklyRecords: dailyWeeklyRecords,
            detectedPlans: detectedPlans,
            pricingRules: pricingRules,
            uncataloguedModels: uncatalogued,
            remoteSyncedAt: remoteSyncedAt,
            remoteRuleCount: remoteRuleCount,
            remoteSources: remoteSources,
            precomputedAppSummaries: summariesByRange,
            precomputedOverview: overviewByKey,
            todayProjects: ProjectSpend.today(pricedRequests, now: now, prices: pricingRules),
            requestsByApp: reqsByApp,
            errorsByApp: errsByApp
        )
    }

    static func isWeeklyWindow(durationSeconds: TimeInterval) -> Bool {
        abs(durationSeconds - 7 * 86_400) <= 86_400
    }

    static func weeklySeriesKeyAndTitle(appID: PulseAppID, modelGroupLabel: String?) -> (key: String, title: String) {
        if let raw = modelGroupLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
            let lower = raw.lowercased()
            if lower.contains("gemini") && !lower.contains("claude") && !lower.contains("gpt") {
                return ("\(appID.rawValue)::gemini", "Gemini 模型")
            }
            if lower.contains("claude") || lower.contains("gpt") {
                return ("\(appID.rawValue)::claude-gpt", "Claude / GPT 模型")
            }
            let slug = lower
                .replacingOccurrences(of: " ", with: "-")
                .replacingOccurrences(of: "/", with: "-")
            return ("\(appID.rawValue)::\(slug)", raw)
        }
        return ("\(appID.rawValue)::weekly", "周限额")
    }

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 1970
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    /// 校验本机日志是否覆盖该周周期的起点，杜绝半截周期（前几日日志缺失）反推出失真的极低满周估值。
    static func hasCycleLogCoverage(
        windowStart: Date,
        earliestAppLog: Date?,
        quotaHistory: [QuotaHistoryPoint],
        appID: PulseAppID,
        groupLabel: String?,
        toleranceSeconds: TimeInterval = 6 * 3_600
    ) -> Bool {
        guard let earliestAppLog else { return false }
        if windowStart >= earliestAppLog.addingTimeInterval(-toleranceSeconds) {
            return true
        }
        // 例外：若本地额度历史在日志起始前/附近已明确观测到本周期仍为 ~100% 满额，说明周期前半段未发生消耗，不存在缺日志失真
        let upper = earliestAppLog.addingTimeInterval(toleranceSeconds)
        for pt in quotaHistory where pt.appID == appID.rawValue {
            let dur = inferWindowDurationSeconds(label: pt.windowLabel, shortTag: pt.windowID)
            guard isWeeklyWindow(durationSeconds: dur) else { continue }
            if appID == .antigravity {
                if !isSameAntigravityGroup(pt.windowLabel, groupLabel) { continue }
            }
            let ts = pt.timestamp
            if ts >= windowStart && ts <= upper && pt.effectiveRemainingPercent >= 99.5 {
                return true
            }
        }
        return false
    }

    private struct WindowModelBreakdownResult {
        let slices: [QuotaModelUsageSlice]
        let dominantName: String?
        let dominantKey: String?
        let dominantShare: Double?
        let activeName: String?
        let activeKey: String?
    }

    private static func analyzeWindowModels(
        requests: [UsageRequestEvent],
        rules: [ModelPriceRule]
    ) -> WindowModelBreakdownResult {
        struct Acc {
            var tokens: Int = 0
            var cost: Double = 0.0
            var count: Int = 0
            var rawName: String
        }
        var byKey: [String: Acc] = [:]
        var latestTimestamp: Date? = nil
        for r in requests {
            guard !ModelPricingEngine.isGenericPlaceholderModel(r.modelName) else { continue }
            let famKey = ModelPricingEngine.canonicalModelFamilyKey(r.modelName)
            guard !famKey.isEmpty else { continue }
            let c = r.estimatedCostUSD(rules: rules)
            var cur = byKey[famKey] ?? Acc(rawName: r.modelName)
            cur.tokens += r.totalTokens
            cur.cost += c
            cur.count += 1
            byKey[famKey] = cur
            if latestTimestamp == nil || r.timestamp > latestTimestamp! {
                latestTimestamp = r.timestamp
            }
        }
        let totalKnownCost = byKey.values.reduce(0.0) { $0 + $1.cost }
        guard totalKnownCost > 0, !byKey.isEmpty else {
            return WindowModelBreakdownResult(slices: [], dominantName: nil, dominantKey: nil, dominantShare: nil, activeName: nil, activeKey: nil)
        }

        let slices: [QuotaModelUsageSlice] = byKey.map { (key, acc) in
            let friendly = ModelPricingEngine.friendlyModelDisplayName(for: key, rules: rules, fallbackRaw: acc.rawName)
            let sh = min(1.0, max(0.0, (acc.cost / totalKnownCost * 10000.0).rounded() / 10000.0))
            return QuotaModelUsageSlice(
                modelKey: key,
                modelName: friendly,
                usedTokens: acc.tokens,
                usedCostUSD: (acc.cost * 10000.0).rounded() / 10000.0,
                requestCount: acc.count,
                share: sh
            )
        }.sorted { lhs, rhs in
            if abs(lhs.usedCostUSD - rhs.usedCostUSD) > 1e-6 { return lhs.usedCostUSD > rhs.usedCostUSD }
            if lhs.usedTokens != rhs.usedTokens { return lhs.usedTokens > rhs.usedTokens }
            return lhs.modelKey < rhs.modelKey
        }

        let top = slices.first
        let domShare = top.map { min(1.0, max(0.0, ($0.share * 100.0).rounded() / 100.0)) }

        // 取最近 15 分钟活跃时段内费用占比最高的模型作为「当前正在使用的模型」，避免偶发轻量子智能体请求干扰当前主模型识别
        var activeKey = top?.modelKey
        var activeName = top?.modelName
        if let latestTs = latestTimestamp {
            let recentCutoff = latestTs.addingTimeInterval(-15 * 60)
            var recentCostByKey: [String: (cost: Double, raw: String)] = [:]
            for r in requests where r.timestamp >= recentCutoff && !ModelPricingEngine.isGenericPlaceholderModel(r.modelName) {
                let fk = ModelPricingEngine.canonicalModelFamilyKey(r.modelName)
                guard !fk.isEmpty else { continue }
                let prev = recentCostByKey[fk]
                recentCostByKey[fk] = ((prev?.cost ?? 0) + r.estimatedCostUSD(rules: rules), prev?.raw ?? r.modelName)
            }
            if let bestRecent = recentCostByKey.max(by: { $0.value.cost < $1.value.cost }), bestRecent.value.cost > 0 {
                activeKey = bestRecent.key
                activeName = ModelPricingEngine.friendlyModelDisplayName(for: bestRecent.key, rules: rules, fallbackRaw: bestRecent.value.raw)
            }
        }

        return WindowModelBreakdownResult(
            slices: slices,
            dominantName: top?.modelName,
            dominantKey: top?.modelKey,
            dominantShare: domShare,
            activeName: activeName,
            activeKey: activeKey
        )
    }

    // MARK: - 通用共用池分模型 100% 独立满额解算器（Huber-IRLS + 物理先验正则非负坐标下降）

    struct PoolObservationSlice: Sendable {
        let cycleBucket: Int64
        let deltaUsedFraction: Double
        let modelCosts: [String: Double]
        let modelTokens: [String: Int]
        let modelNames: [String: String]
        let unattributedCostUSD: Double
    }

    private static let unattributedModelBucketKey = "__unattributed__"

    static func solvePoolModelCapacities(
        slices rawSlices: [PoolObservationSlice],
        minCalibratedBurn: Double = 0.05
    ) -> [ModelQuotaCapacityEstimate] {
        let slices = rawSlices.filter { s in
            guard s.deltaUsedFraction >= 0.02, s.deltaUsedFraction.isFinite else { return false }
            let sumC = s.modelCosts.values.reduce(0.0, +) + max(0.0, s.unattributedCostUSD)
            return sumC > 0.0001 && sumC.isFinite
        }
        guard !slices.isEmpty else { return [] }

        var realModelSet: Set<String> = []
        var nameByKey: [String: String] = [:]
        var hasUnattributed = false
        var totalU = 0.0
        var totalC = 0.0

        for s in slices {
            totalU += s.deltaUsedFraction
            for (k, v) in s.modelCosts where v > 0 && !k.isEmpty && k != unattributedModelBucketKey {
                realModelSet.insert(k)
                totalC += v
                if nameByKey[k] == nil, let nm = s.modelNames[k], !nm.isEmpty {
                    nameByKey[k] = nm
                }
            }
            if s.unattributedCostUSD > 0.0001 {
                hasUnattributed = true
                totalC += s.unattributedCostUSD
            }
        }
        let realModels = realModelSet.sorted()
        guard !realModels.isEmpty, totalU > 0.0001, totalC > 0.0001 else { return [] }

        var allCols = realModels
        if hasUnattributed { allCols.append(unattributedModelBucketKey) }

        let w0 = totalU / totalC
        var theta: [String: Double] = Dictionary(uniqueKeysWithValues: allCols.map { ($0, 1.0) })
        let priorMu = 0.015 * 0.015
        let huberDelta = 0.045

        func sliceCost(_ s: PoolObservationSlice, _ col: String) -> Double {
            if col == unattributedModelBucketKey { return max(0.0, s.unattributedCostUSD) }
            return max(0.0, s.modelCosts[col] ?? 0.0)
        }

        for _ in 0..<8 {
            var weights: [Double] = []
            weights.reserveCapacity(slices.count)
            for s in slices {
                var pred = 0.0
                for col in allCols {
                    pred += (theta[col] ?? 1.0) * w0 * sliceCost(s, col)
                }
                let err = abs(pred - s.deltaUsedFraction)
                weights.append(err <= huberDelta ? 1.0 : (huberDelta / max(err, 1e-6)))
            }
            for _ in 0..<36 {
                for col in allCols {
                    var num = 2.0 * priorMu * 1.0
                    var den = 2.0 * priorMu
                    for (idx, s) in slices.enumerated() {
                        let x = w0 * sliceCost(s, col)
                        guard x > 0 else { continue }
                        var otherSum = 0.0
                        for other in allCols where other != col {
                            otherSum += (theta[other] ?? 1.0) * w0 * sliceCost(s, other)
                        }
                        let rem = s.deltaUsedFraction - otherSum
                        let wk = weights[idx]
                        num += 2.0 * wk * x * rem
                        den += 2.0 * wk * x * x
                    }
                    let updated = den > 0 ? (num / den) : 1.0
                    theta[col] = min(10.0, max(0.10, updated))
                }
            }
        }

        var estimates: [ModelQuotaCapacityEstimate] = []
        for m in realModels {
            let mult = theta[m] ?? 1.0
            let burnPerUSD = mult * w0
            guard burnPerUSD > 0, burnPerUSD.isFinite else { continue }
            let fullUSD = 1.0 / burnPerUSD

            var sumModelCost = 0.0
            var sumModelTok = 0
            var maxShare = 0.0
            var minShare = 1.0
            for s in slices {
                let sTotalCost = s.modelCosts.values.reduce(0.0, +) + max(0.0, s.unattributedCostUSD)
                let cm = max(0.0, s.modelCosts[m] ?? 0.0)
                sumModelCost += cm
                sumModelTok += max(0, s.modelTokens[m] ?? 0)
                if sTotalCost > 0 {
                    let sh = cm / sTotalCost
                    if sh > maxShare { maxShare = sh }
                    if sh < minShare { minShare = sh }
                }
            }
            let tokPerUSD = sumModelCost > 0 ? (Double(sumModelTok) / sumModelCost) : 0.0
            let fullTokDouble = fullUSD * tokPerUSD
            let fullTok = (fullTokDouble.isFinite && fullTokDouble > 0 && fullTokDouble < Double(Int.max / 2))
                ? Int(fullTokDouble.rounded())
                : 0
            let observedBurn = sumModelCost / fullUSD
            // 可辨识度守卫：单模型池、存在高纯度切片 (>=65%)，或跨切片混用占比跨度 >=20% 打破共线性后才标为已独立校准
            let isIdentifiable = (allCols.count == 1 && maxShare >= 0.85)
                || (maxShare >= 0.65)
                || ((maxShare - minShare) >= 0.20 && maxShare >= 0.25)
            let calibrated = (observedBurn >= minCalibratedBurn) && isIdentifiable && fullTok > 0

            estimates.append(ModelQuotaCapacityEstimate(
                modelKey: m,
                modelName: nameByKey[m] ?? m,
                estimatedFullCostUSD: (fullUSD * 10000.0).rounded() / 10000.0,
                estimatedFullTokens: fullTok,
                observedQuotaBurn: (observedBurn * 1000.0).rounded() / 1000.0,
                isCalibrated: calibrated
            ))
        }

        return estimates.sorted { lhs, rhs in
            if lhs.isCalibrated != rhs.isCalibrated { return lhs.isCalibrated && !rhs.isCalibrated }
            if abs(lhs.observedQuotaBurn - rhs.observedQuotaBurn) > 1e-4 { return lhs.observedQuotaBurn > rhs.observedQuotaBurn }
            return lhs.modelKey < rhs.modelKey
        }
    }

    struct EffectiveWindowCycleAnchor: Equatable, Sendable {
        let start: Date
        let baseUsedFraction: Double
        let isMidCycleRefill: Bool
    }

    /// 识别额度窗口的真实有效起算锚点：
    /// 1. 常规/提前「日期+额度」双重置（如 GPT/Codex `resetsAt` 推进至 `now + 7d`）：将起点钳制到最后一次旧周期采样之后，避免 `resetsAt - 7d` 混入重置前几分钟的旧周期请求；
    /// 2. 周期内「重置日期未变、额度直接加满/回充」（如 Gemini `resetsAt` 保持不变但剩余比例从 `60.7%` 跳回 `100%`）：将有效起算点推进至回充时刻，彻底杜绝把回充前数日累计消耗除以回充后微小已用比例而算出数千/上万美元虚高值。
    static func resolveEffectiveWindowCycleAnchor(
        appID: PulseAppID,
        nominalStart: Date,
        obsTime: Date,
        obsResetMs: Int64?,
        obsRemainingPercent: Double? = nil,
        durationSeconds: TimeInterval,
        modelGroupLabel: String?,
        quotaHistory: [QuotaHistoryPoint]
    ) -> EffectiveWindowCycleAnchor {
        guard !quotaHistory.isEmpty else {
            return EffectiveWindowCycleAnchor(start: nominalStart, baseUsedFraction: 0.0, isMidCycleRefill: false)
        }
        let isWeekly = isWeeklyWindow(durationSeconds: durationSeconds)
        let lookbackStart = nominalStart.addingTimeInterval(-24 * 3_600)
        let upperObs = obsTime.addingTimeInterval(5)

        let pts = quotaHistory.filter { pt in
            guard pt.appID == appID.rawValue else { return false }
            guard !(pt.resetsAtMs == nil && pt.effectiveRemainingPercent >= 99.95) else { return false }
            let t = pt.timestamp
            guard t >= lookbackStart && t <= upperObs else { return false }
            let ptDur = inferWindowDurationSeconds(label: pt.windowLabel, shortTag: pt.windowID)
            if isWeekly {
                guard isWeeklyWindow(durationSeconds: ptDur) else { return false }
            } else {
                guard abs(ptDur - durationSeconds) <= max(1_800, durationSeconds * 0.25) else { return false }
            }
            if appID == .antigravity {
                guard isSameAntigravityGroup(pt.windowLabel, modelGroupLabel) else { return false }
            }
            return true
        }.sorted { $0.timestampMs < $1.timestampMs }

        guard !pts.isEmpty else {
            return EffectiveWindowCycleAnchor(start: nominalStart, baseUsedFraction: 0.0, isMidCycleRefill: false)
        }

        var effectiveStart = nominalStart
        var baseUsed = 0.0
        var midCycleRefill = false

        if pts.count >= 2 {
            for idx in 1..<pts.count {
                let prev = pts[idx - 1]
                let cur = pts[idx]
                let curTime = cur.timestamp
                guard curTime >= nominalStart.addingTimeInterval(-300) else { continue }
                let prevRem = prev.effectiveRemainingPercent
                let curRem = cur.effectiveRemainingPercent

                // 情况 A：重置时间戳跳变进入当前目标周期（日期与额度一并重置）
                if let targetRst = obsResetMs,
                   let prevRst = prev.resetsAtMs,
                   let curRst = cur.resetsAtMs,
                   abs(prevRst - targetRst) > 3_600_000,
                   abs(curRst - targetRst) <= 3_600_000 {
                    if curRem >= 99.5 {
                        effectiveStart = max(effectiveStart, curTime)
                    } else {
                        effectiveStart = max(effectiveStart, prev.timestamp)
                    }
                    baseUsed = 0.0
                    midCycleRefill = false
                    continue
                }

                // 情况 B：重置时间戳未变，但剩余额度显著跳升（周期内官方加满 / 回充）
                if let targetRst = obsResetMs {
                    if let curRst = cur.resetsAtMs, abs(curRst - targetRst) > 3_600_000 {
                        continue
                    }
                    if let prevRst = prev.resetsAtMs, let curRst = cur.resetsAtMs, abs(curRst - prevRst) > 3_600_000 {
                        continue
                    }
                }
                let deltaRem = curRem - prevRem
                let isRefillJump = (deltaRem >= 5.0) || (curRem >= 98.5 && deltaRem >= 2.5)
                if isRefillJump && curTime >= nominalStart {
                    effectiveStart = curTime
                    baseUsed = curRem >= 99.5 ? 0.0 : max(0.0, min(1.0, (100.0 - curRem) / 100.0))
                    midCycleRefill = true
                }
            }
        }

        // 兜底：最新实时快照刚发生回充、尚未落盘进 quotaHistory 时直接对比最后一条同周期历史点
        if let obsRem = obsRemainingPercent, let lastPt = pts.last, lastPt.timestamp < obsTime {
            let sameTargetSchedule: Bool = {
                guard let targetRst = obsResetMs, let lastRst = lastPt.resetsAtMs else { return true }
                return abs(lastRst - targetRst) <= 3_600_000
            }()
            if sameTargetSchedule && lastPt.timestamp >= nominalStart {
                let deltaToObs = obsRem - lastPt.effectiveRemainingPercent
                if (deltaToObs >= 5.0) || (obsRem >= 98.5 && deltaToObs >= 2.5) {
                    effectiveStart = obsRem >= 99.5 ? obsTime : lastPt.timestamp
                    baseUsed = obsRem >= 90.0 ? 0.0 : max(0.0, min(1.0, (100.0 - obsRem) / 100.0))
                    midCycleRefill = true
                }
            }
        }

        return EffectiveWindowCycleAnchor(
            start: effectiveStart,
            baseUsedFraction: baseUsed,
            isMidCycleRefill: midCycleRefill
        )
    }

    private static func isSameScheduleQuotaRefill(prev: DailyWeeklyQuotaRecord, cur: DailyWeeklyQuotaRecord) -> Bool {
        if let a = prev.resetsAtMs, let b = cur.resetsAtMs, abs(b - a) > 24 * 3_600 * 1000 {
            return false
        }
        if prev.usedPercent - cur.usedPercent >= 5.0 { return true }
        if cur.usedPercent <= 2.0 && prev.usedPercent - cur.usedPercent >= 2.5 { return true }
        if prev.usedCostUSD >= 5.0 && cur.usedCostUSD < prev.usedCostUSD * 0.65 && cur.usedPercent < prev.usedPercent - 1.5 {
            return true
        }
        return false
    }

    private static func extractHistoryMacroSlices(
        appID: PulseAppID,
        quotaHistory: [QuotaHistoryPoint],
        requests: [UsageRequestEvent],
        earliestAppLog: Date?,
        targetDurationSeconds: TimeInterval,
        modelGroupLabel: String?,
        beforeDateKey: String? = nil,
        rules: [ModelPriceRule],
        calendar: Calendar = .current
    ) -> [PoolObservationSlice] {
        guard !quotaHistory.isEmpty, !requests.isEmpty else { return [] }
        let isWeekly = isWeeklyWindow(durationSeconds: targetDurationSeconds)
        let minDeltaU = isWeekly ? 0.04 : 0.06
        let minSpanSec: TimeInterval = isWeekly ? (45 * 60) : (10 * 60)
        let coverageTol: TimeInterval = isWeekly ? (6 * 3_600) : 1_800

        let matchingPts = quotaHistory.filter { pt in
            guard pt.appID == appID.rawValue else { return false }
            guard !(pt.resetsAtMs == nil && pt.effectiveRemainingPercent >= 99.95) else { return false }
            if let beforeDateKey, dayKey(for: pt.timestamp, calendar: calendar) >= beforeDateKey {
                return false
            }
            let dur = inferWindowDurationSeconds(label: pt.windowLabel, shortTag: pt.windowID)
            if isWeekly {
                guard isWeeklyWindow(durationSeconds: dur) else { return false }
            } else {
                guard abs(dur - targetDurationSeconds) <= max(1_800, targetDurationSeconds * 0.25) else { return false }
            }
            if appID == .antigravity {
                guard isSameAntigravityGroup(pt.windowLabel, modelGroupLabel) else { return false }
            }
            return true
        }.sorted { $0.timestampMs < $1.timestampMs }

        guard !matchingPts.isEmpty else { return [] }
        let sortedReqs = requests.sorted { $0.timestamp < $1.timestamp }

        var out: [PoolObservationSlice] = []
        var anchorTime: Date? = nil
        var anchorUsed: Double = 0.0
        var anchorResetMs: Int64? = nil
        var anchoredAtCycleZero = false
        var prevPtTime: Date? = nil
        var subCycleOffset: Int64 = 0

        for pt in matchingPts {
            let ptTime = pt.timestamp
            defer { prevPtTime = ptTime }
            let rem = pt.effectiveRemainingPercent
            let u = max(0.0, min(1.0, (100.0 - rem) / 100.0))
            let rst = pt.resetsAtMs

            let isSameCycle: Bool = {
                guard let aTime = anchorTime else { return false }
                if ptTime < aTime { return false }
                if let aRst = anchorResetMs, let bRst = rst {
                    return abs(bRst - aRst) <= 3_600_000 && u >= anchorUsed - 0.015
                }
                return (ptTime.timeIntervalSince(aTime) <= targetDurationSeconds) && (u >= anchorUsed - 0.015)
            }()

            if !isSameCycle {
                let isSameScheduleRefill: Bool = {
                    guard let aRst = anchorResetMs, let bRst = rst else { return false }
                    return abs(bRst - aRst) <= 3_600_000 && u < anchorUsed - 0.015
                }()
                if isSameScheduleRefill {
                    // 周期内重置日期未变但额度回充：严禁倒退回 rst - 7d，必须从回充点重新起算并切分独立子周期桶
                    subCycleOffset += 1
                    anchorTime = ptTime
                    anchorUsed = u
                    anchorResetMs = rst
                    anchoredAtCycleZero = (u <= 0.005)
                    continue
                }
                subCycleOffset = 0
                if let rstMs = rst {
                    let rawWinStart = Date(timeIntervalSince1970: Double(rstMs) / 1000.0).addingTimeInterval(-targetDurationSeconds)
                    let clampedWinStart = prevPtTime.map { max(rawWinStart, $0) } ?? rawWinStart
                    if prevPtTime != nil && u <= 0.005 {
                        anchorTime = ptTime
                        anchorUsed = u
                        anchorResetMs = rstMs
                        anchoredAtCycleZero = true
                        continue
                    } else if let earliest = earliestAppLog, clampedWinStart >= earliest.addingTimeInterval(-coverageTol) {
                        anchorTime = clampedWinStart
                        anchorUsed = 0.0
                        anchorResetMs = rstMs
                        anchoredAtCycleZero = (clampedWinStart == rawWinStart)
                    } else {
                        anchorTime = ptTime
                        anchorUsed = u
                        anchorResetMs = rstMs
                        anchoredAtCycleZero = false
                        continue
                    }
                } else {
                    anchorTime = ptTime
                    anchorUsed = u
                    anchorResetMs = nil
                    anchoredAtCycleZero = false
                    continue
                }
            }

            guard let aTime = anchorTime else { continue }
            let du = u - anchorUsed
            guard du >= minDeltaU, ptTime.timeIntervalSince(aTime) >= minSpanSec else { continue }

            let upperTime = ptTime.addingTimeInterval(15)
            var mCosts: [String: Double] = [:]
            var mToks: [String: Int] = [:]
            var mNames: [String: String] = [:]
            var reqCount = 0
            var sawFallback = false

            for r in sortedReqs {
                if r.timestamp > upperTime { break }
                let afterStart = anchoredAtCycleZero ? (r.timestamp >= aTime) : (r.timestamp > aTime)
                guard afterStart else { continue }
                guard matchesModelGroup(modelName: r.modelName, groupLabel: modelGroupLabel) else { continue }
                guard !ModelPricingEngine.isGenericPlaceholderModel(r.modelName) else { continue }
                let fk = ModelPricingEngine.canonicalModelFamilyKey(r.modelName)
                guard !fk.isEmpty else { continue }
                if r.resolvedMatchKind(rules: rules).isFallback {
                    sawFallback = true
                }
                let c = r.estimatedCostUSD(rules: rules)
                mCosts[fk, default: 0.0] += c
                mToks[fk, default: 0] += r.totalTokens
                if mNames[fk] == nil {
                    mNames[fk] = ModelPricingEngine.friendlyModelDisplayName(for: fk, rules: rules, fallbackRaw: r.modelName)
                }
                reqCount += 1
            }

            if !sawFallback, reqCount >= 3, mCosts.values.reduce(0.0, +) > 0.0001 {
                let rawBucket = (rst ?? Int64(ptTime.timeIntervalSince1970 * 1000.0)) / (isWeekly ? (24 * 3_600_000) : 3_600_000)
                let bucket = rawBucket * 16 + subCycleOffset
                out.append(PoolObservationSlice(
                    cycleBucket: bucket,
                    deltaUsedFraction: du,
                    modelCosts: mCosts,
                    modelTokens: mToks,
                    modelNames: mNames,
                    unattributedCostUSD: 0.0
                ))
                anchorTime = ptTime
                anchorUsed = u
                anchoredAtCycleZero = false
            }
        }
        return out
    }

    private static func extractDailyRecordCycleSlices(
        records: [DailyWeeklyQuotaRecord]
    ) -> [PoolObservationSlice] {
        guard !records.isEmpty else { return [] }
        let sorted = records.sorted { $0.dateKey < $1.dateKey }
        var out: [PoolObservationSlice] = []

        var currentBucket: Int64? = nil
        var prevRecord: DailyWeeklyQuotaRecord? = nil
        var prevUsedFrac: Double = 0.0
        var prevCosts: [String: Double] = [:]
        var prevToks: [String: Int] = [:]
        var prevUnattr: Double = 0.0
        var syntheticCycleIndex: Int64 = 1
        var subCycleOffset: Int64 = 0

        for rec in sorted {
            let sameScheduleRefill = prevRecord.map { isSameScheduleQuotaRefill(prev: $0, cur: rec) } ?? false
            let isSameCycle: Bool = {
                guard currentBucket != nil, let prev = prevRecord else { return false }
                if sameScheduleRefill { return false }
                if let a = prev.resetsAtMs, let b = rec.resetsAtMs {
                    return abs(b - a) <= 24 * 3_600 * 1000
                }
                return (rec.usedPercent / 100.0) >= (prevUsedFrac - 0.01)
            }()

            if !isSameCycle {
                if sameScheduleRefill {
                    subCycleOffset += 1
                } else {
                    subCycleOffset = 0
                }
                syntheticCycleIndex += 1
                currentBucket = rec.resetsAtMs.map { ($0 / (24 * 3_600_000)) * 16 + subCycleOffset } ?? (-syntheticCycleIndex)
                prevUsedFrac = 0.0
                prevCosts = [:]
                prevToks = [:]
                prevUnattr = 0.0
            }
            prevRecord = rec

            guard !rec.hasFallbackPricing else { continue }
            let u = max(0.0, min(1.0, rec.usedPercent / 100.0))
            let du = u - prevUsedFrac
            guard du >= 0.025 else { continue }

            let effSlices = rec.effectiveModelSlices
            var curCosts: [String: Double] = [:]
            var curToks: [String: Int] = [:]
            var names: [String: String] = [:]
            for s in effSlices {
                curCosts[s.modelKey, default: 0.0] += s.usedCostUSD
                curToks[s.modelKey, default: 0] += s.usedTokens
                names[s.modelKey] = s.modelName
            }
            let sumKnown = curCosts.values.reduce(0.0, +)
            let curUnattr = max(0.0, rec.usedCostUSD - sumKnown)

            var dc: [String: Double] = [:]
            var dt: [String: Int] = [:]
            let allKeys = Set(curCosts.keys).union(prevCosts.keys)
            for k in allKeys {
                let diffC = max(0.0, (curCosts[k] ?? 0.0) - (prevCosts[k] ?? 0.0))
                let diffT = max(0, (curToks[k] ?? 0) - (prevToks[k] ?? 0))
                if diffC > 0 {
                    dc[k] = diffC
                    dt[k] = diffT
                }
            }
            let dUnattr = max(0.0, curUnattr - prevUnattr)
            if dc.values.reduce(0.0, +) + dUnattr > 0.0001 {
                out.append(PoolObservationSlice(
                    cycleBucket: currentBucket ?? 0,
                    deltaUsedFraction: du,
                    modelCosts: dc,
                    modelTokens: dt,
                    modelNames: names,
                    unattributedCostUSD: dUnattr
                ))
                prevUsedFrac = u
                prevCosts = curCosts
                prevToks = curToks
                prevUnattr = curUnattr
            }
        }
        return out
    }

    private static func combineWeeklyObservationSlices(
        dailySlices: [PoolObservationSlice],
        historySlices: [PoolObservationSlice]
    ) -> [PoolObservationSlice] {
        if historySlices.isEmpty { return dailySlices }
        if dailySlices.isEmpty { return historySlices }

        var dailyByBucket: [Int64: [PoolObservationSlice]] = [:]
        for s in dailySlices { dailyByBucket[s.cycleBucket, default: []].append(s) }
        var histByBucket: [Int64: [PoolObservationSlice]] = [:]
        for s in historySlices { histByBucket[s.cycleBucket, default: []].append(s) }

        let allBuckets = Set(dailyByBucket.keys).union(histByBucket.keys).sorted()
        var merged: [PoolObservationSlice] = []
        for b in allBuckets {
            let dList = dailyByBucket[b] ?? []
            let hList = histByBucket[b] ?? []
            if dList.isEmpty {
                merged.append(contentsOf: hList)
            } else if hList.isEmpty {
                merged.append(contentsOf: dList)
            } else {
                let dU = dList.reduce(0.0) { $0 + $1.deltaUsedFraction }
                let hU = hList.reduce(0.0) { $0 + $1.deltaUsedFraction }
                // 若本地快照历史在同周期提供了更细的日内多段模型切片且覆盖度相当，采用更细切片；否则采用按日归档切片（严格不重复计入同一周期）
                if hList.count > dList.count && hU >= dU * 0.85 {
                    merged.append(contentsOf: hList)
                } else {
                    merged.append(contentsOf: dList)
                }
            }
        }
        return merged
    }

    /// 为旧版本遗留的 live 每日周额度记录无损补齐本机日志中的分模型实耗切片（不改变原观测百分比与时间戳）。
    static func enrichLiveRecordsMissingSlices(
        existing: [DailyWeeklyQuotaRecord],
        requestsByApp: [PulseAppID: [UsageRequestEvent]],
        earliestAppLogByApp: [PulseAppID: Date],
        quotaHistory: [QuotaHistoryPoint],
        rules: [ModelPriceRule]
    ) -> [DailyWeeklyQuotaRecord] {
        existing.map { rec in
            guard rec.sampleSource == "live", rec.modelSlices.isEmpty,
                  let appID = PulseAppID(rawValue: rec.appID),
                  let resetsMs = rec.resetsAtMs,
                  let appReqs = requestsByApp[appID], !appReqs.isEmpty else {
                return rec
            }
            let resetsDate = Date(timeIntervalSince1970: Double(resetsMs) / 1000.0)
            let nominalStart = resetsDate.addingTimeInterval(-7 * 86_400)
            let recObsDate = Date(timeIntervalSince1970: Double(rec.recordedAtMs) / 1000.0)
            let anchor = resolveEffectiveWindowCycleAnchor(
                appID: appID,
                nominalStart: nominalStart,
                obsTime: recObsDate,
                obsResetMs: resetsMs,
                obsRemainingPercent: rec.remainingPercent,
                durationSeconds: 7 * 86_400,
                modelGroupLabel: rec.modelGroupLabel,
                quotaHistory: quotaHistory
            )
            let winStart = anchor.start
            guard hasCycleLogCoverage(
                windowStart: winStart,
                earliestAppLog: earliestAppLogByApp[appID],
                quotaHistory: quotaHistory,
                appID: appID,
                groupLabel: rec.modelGroupLabel
            ) else {
                return rec
            }
            let recEnd = recObsDate.addingTimeInterval(60)
            let matched = appReqs.filter {
                $0.timestamp >= winStart && $0.timestamp <= recEnd && matchesModelGroup(modelName: $0.modelName, groupLabel: rec.modelGroupLabel)
            }
            let analysis = analyzeWindowModels(requests: matched, rules: rules)
            guard !analysis.slices.isEmpty else { return rec }
            return DailyWeeklyQuotaRecord(
                dateKey: rec.dateKey,
                appID: rec.appID,
                seriesKey: rec.seriesKey,
                windowLabel: rec.windowLabel,
                modelGroupLabel: rec.modelGroupLabel,
                estimatedFullTokens: rec.estimatedFullTokens,
                estimatedFullCostUSD: rec.estimatedFullCostUSD,
                usedTokens: rec.usedTokens,
                usedCostUSD: rec.usedCostUSD,
                usedPercent: rec.usedPercent,
                remainingPercent: rec.remainingPercent,
                requestCount: rec.requestCount,
                resetsAtMs: rec.resetsAtMs,
                planLabel: rec.planLabel,
                hasFallbackPricing: rec.hasFallbackPricing,
                sampleSource: rec.sampleSource,
                recordedAtMs: rec.recordedAtMs,
                dominantModel: rec.dominantModel ?? analysis.dominantName,
                dominantModelKey: rec.dominantModelKey ?? analysis.dominantKey,
                dominantModelShare: rec.dominantModelShare ?? analysis.dominantShare,
                modelSlices: analysis.slices
            )
        }
    }

    /// 从当前实时窗口归因提取当日「预估周额度」记录（与额度卡 1:1 对齐）。
    static func extractLiveDailyWeeklyRecords(
        attributions: [WindowUsageAttribution],
        detectedPlans: [PulseAppID: String],
        earliestAppLogByApp: [PulseAppID: Date] = [:],
        quotaHistory: [QuotaHistoryPoint] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyWeeklyQuotaRecord] {
        let today = dayKey(for: now, calendar: calendar)
        let nowMs = Int64((now.timeIntervalSince1970 * 1000.0).rounded())
        var out: [DailyWeeklyQuotaRecord] = []
        for win in attributions {
            guard !win.isUnthrottledCompanion,
                  isWeeklyWindow(durationSeconds: win.durationSeconds),
                  let fullTok = win.estimatedFullTokens, fullTok > 0,
                  let fullUsd = win.estimatedFullCostUSD, fullUsd > 0 else { continue }
            if let resetsAt = win.resetsAt, let earliest = earliestAppLogByApp[win.appID] {
                let winStart = win.effectiveWindowStart ?? resetsAt.addingTimeInterval(-win.durationSeconds)
                guard hasCycleLogCoverage(
                    windowStart: winStart,
                    earliestAppLog: earliest,
                    quotaHistory: quotaHistory,
                    appID: win.appID,
                    groupLabel: win.modelGroupLabel
                ) else { continue }
            }
            let series = weeklySeriesKeyAndTitle(appID: win.appID, modelGroupLabel: win.modelGroupLabel)
            let label = win.modelGroupLabel != nil ? "\(series.title) · 周限额" : "周限额"
            out.append(DailyWeeklyQuotaRecord(
                dateKey: today,
                appID: win.appID.rawValue,
                seriesKey: series.key,
                windowLabel: label,
                modelGroupLabel: win.modelGroupLabel,
                estimatedFullTokens: fullTok,
                estimatedFullCostUSD: (fullUsd * 10000.0).rounded() / 10000.0,
                usedTokens: win.totalTokens,
                usedCostUSD: (win.estimatedCostUSD * 10000.0).rounded() / 10000.0,
                usedPercent: ((win.effectiveUsedFraction * 100.0) * 10.0).rounded() / 10.0,
                remainingPercent: (win.remainingPercent * 10.0).rounded() / 10.0,
                requestCount: win.requestCount,
                resetsAtMs: win.resetsAt.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) },
                planLabel: detectedPlans[win.appID],
                hasFallbackPricing: win.hasFallbackPricing,
                sampleSource: "live",
                recordedAtMs: nowMs,
                dominantModel: win.dominantModel,
                dominantModelKey: win.dominantModelKey,
                dominantModelShare: win.dominantModelShare,
                modelSlices: win.modelSlices
            ))
        }
        return out
    }

    /// 合并每日预估周额度记录：
    /// 1. 同日同序列中 live 优先于 backfill；
    /// 2. 同一周周期内以最新观测为准（可实时捕获盘中削减或定价校准）；
    /// 3. 若同日发生周周期重置，在新周期达到 >= 10% 已用前保留重置前的高置信度样本，避免重置首条低样本噪声覆盖当日数据。
    static func mergeDailyWeeklyRecords(
        existing: [DailyWeeklyQuotaRecord],
        incoming: [DailyWeeklyQuotaRecord]
    ) -> [DailyWeeklyQuotaRecord] {
        var map: [String: DailyWeeklyQuotaRecord] = [:]
        for r in existing { map[r.id] = r }

        for cand in incoming {
            guard let cur = map[cand.id] else {
                map[cand.id] = cand
                continue
            }
            if cur.sampleSource != "live" && cand.sampleSource == "live" {
                map[cand.id] = cand
                continue
            }
            if cur.sampleSource == "live" && cand.sampleSource != "live" {
                // 兼容升级迁移：若历史 live 记录缺少主用模型或分模型切片，保留原 live 实测值并无损补齐模型构成
                if (cur.dominantModelKey == nil && cand.dominantModelKey != nil) || (cur.modelSlices.isEmpty && !cand.modelSlices.isEmpty) {
                    map[cand.id] = DailyWeeklyQuotaRecord(
                        dateKey: cur.dateKey,
                        appID: cur.appID,
                        seriesKey: cur.seriesKey,
                        windowLabel: cur.windowLabel,
                        modelGroupLabel: cur.modelGroupLabel,
                        estimatedFullTokens: cur.estimatedFullTokens,
                        estimatedFullCostUSD: cur.estimatedFullCostUSD,
                        usedTokens: cur.usedTokens,
                        usedCostUSD: cur.usedCostUSD,
                        usedPercent: cur.usedPercent,
                        remainingPercent: cur.remainingPercent,
                        requestCount: cur.requestCount,
                        resetsAtMs: cur.resetsAtMs,
                        planLabel: cur.planLabel ?? cand.planLabel,
                        hasFallbackPricing: cur.hasFallbackPricing && cand.hasFallbackPricing,
                        sampleSource: cur.sampleSource,
                        recordedAtMs: cur.recordedAtMs,
                        dominantModel: cur.dominantModel ?? cand.dominantModel,
                        dominantModelKey: cur.dominantModelKey ?? cand.dominantModelKey,
                        dominantModelShare: cur.dominantModelShare ?? cand.dominantModelShare,
                        modelSlices: cur.modelSlices.isEmpty ? cand.modelSlices : cur.modelSlices
                    )
                }
                continue
            }
            if cur.sampleSource == "backfill" && cand.sampleSource == "backfill" {
                // 回填记录允许被最新价目重算覆盖
                map[cand.id] = cand
                continue
            }
            // 两条均为 live
            let sameSchedule: Bool = {
                guard let a = cur.resetsAtMs, let b = cand.resetsAtMs else { return true }
                return abs(a - b) <= 3_600_000
            }()
            if sameSchedule {
                if cand.recordedAtMs >= cur.recordedAtMs {
                    // 若同日内发生「日期未变、额度回满」，与跨周期重置对齐：待回充后已用 >= 10%（或原样本本身 < 10%）再切换，避免首条极低样本覆盖当日高置信度观测
                    if isSameScheduleQuotaRefill(prev: cur, cur: cand) {
                        if cand.usedPercent >= 10.0 || cur.usedPercent < 10.0 {
                            map[cand.id] = cand
                        }
                    } else {
                        map[cand.id] = cand
                    }
                }
            } else if let a = cur.resetsAtMs, let b = cand.resetsAtMs, b > a {
                // 新周期：新周期已用 >= 10% 或旧样本本身不足 10% 时切到新周期
                if cand.usedPercent >= 10.0 || cur.usedPercent < 10.0 {
                    map[cand.id] = cand
                }
            } else if cand.recordedAtMs >= cur.recordedAtMs {
                map[cand.id] = cand
            }
        }

        return map.values.sorted { lhs, rhs in
            if lhs.dateKey != rhs.dateKey { return lhs.dateKey < rhs.dateKey }
            return lhs.seriesKey < rhs.seriesKey
        }
    }

    /// 自动修复旧版本在「周期内日期未变、额度回充」场景下误把回充前累计消耗并入回充后记录的存量 live 归档。
    static func repairRefillContaminatedLiveRecord(
        _ rec: DailyWeeklyQuotaRecord,
        requestsByApp: [PulseAppID: [UsageRequestEvent]],
        earliestAppLogByApp: [PulseAppID: Date],
        quotaHistory: [QuotaHistoryPoint],
        rules: [ModelPriceRule]
    ) -> DailyWeeklyQuotaRecord? {
        guard rec.sampleSource == "live",
              let appID = PulseAppID(rawValue: rec.appID),
              let resetsMs = rec.resetsAtMs,
              let appReqs = requestsByApp[appID], !appReqs.isEmpty,
              !quotaHistory.isEmpty else {
            return rec
        }
        let nominalStart = Date(timeIntervalSince1970: Double(resetsMs) / 1000.0).addingTimeInterval(-7 * 86_400)
        let obsDate = Date(timeIntervalSince1970: Double(rec.recordedAtMs) / 1000.0)
        let anchor = resolveEffectiveWindowCycleAnchor(
            appID: appID,
            nominalStart: nominalStart,
            obsTime: obsDate,
            obsResetMs: resetsMs,
            obsRemainingPercent: rec.remainingPercent,
            durationSeconds: 7 * 86_400,
            modelGroupLabel: rec.modelGroupLabel,
            quotaHistory: quotaHistory
        )
        guard anchor.start > nominalStart.addingTimeInterval(300) else {
            return rec
        }
        guard hasCycleLogCoverage(
            windowStart: anchor.start,
            earliestAppLog: earliestAppLogByApp[appID],
            quotaHistory: quotaHistory,
            appID: appID,
            groupLabel: rec.modelGroupLabel
        ) else {
            return rec
        }

        let upperEnd = obsDate.addingTimeInterval(60)
        var actualTokens = 0
        var actualCost = 0.0
        var actualCount = 0
        var actualFallback = false
        var matched: [UsageRequestEvent] = []
        for r in appReqs where r.timestamp >= anchor.start && r.timestamp <= upperEnd {
            guard matchesModelGroup(modelName: r.modelName, groupLabel: rec.modelGroupLabel) else { continue }
            let c = r.estimatedCostUSD(rules: rules)
            actualTokens += r.totalTokens
            actualCost += c
            actualCount += 1
            matched.append(r)
            if !actualFallback, !ModelPricingEngine.isGenericPlaceholderModel(r.modelName), r.resolvedMatchKind(rules: rules).isFallback {
                actualFallback = true
            }
        }
        let contaminated = (rec.requestCount > actualCount + 5) || (rec.usedCostUSD > actualCost * 1.25 + 1.0)
        guard contaminated else { return rec }

        let totalUsedFrac = max(0.0, min(1.0, (100.0 - rec.remainingPercent) / 100.0))
        let effUsedFrac = max(0.0, totalUsedFrac - min(totalUsedFrac, anchor.baseUsedFraction))
        guard effUsedFrac >= 0.01, actualCount >= 3, actualTokens > 0, actualCost > 0 else {
            return nil
        }
        let fullTok = Double(actualTokens) / effUsedFrac
        let fullUsd = actualCost / effUsedFrac
        guard fullTok.isFinite, fullTok > 0, fullTok < Double(Int.max / 2), fullUsd.isFinite, fullUsd > 0 else {
            return nil
        }
        let analysis = analyzeWindowModels(requests: matched, rules: rules)
        return DailyWeeklyQuotaRecord(
            dateKey: rec.dateKey,
            appID: rec.appID,
            seriesKey: rec.seriesKey,
            windowLabel: rec.windowLabel,
            modelGroupLabel: rec.modelGroupLabel,
            estimatedFullTokens: Int(fullTok.rounded()),
            estimatedFullCostUSD: (fullUsd * 10000.0).rounded() / 10000.0,
            usedTokens: actualTokens,
            usedCostUSD: (actualCost * 10000.0).rounded() / 10000.0,
            usedPercent: ((effUsedFrac * 100.0) * 10.0).rounded() / 10.0,
            remainingPercent: rec.remainingPercent,
            requestCount: actualCount,
            resetsAtMs: rec.resetsAtMs,
            planLabel: rec.planLabel,
            hasFallbackPricing: actualFallback,
            sampleSource: rec.sampleSource,
            recordedAtMs: rec.recordedAtMs,
            dominantModel: analysis.dominantName,
            dominantModelKey: analysis.dominantKey,
            dominantModelShare: analysis.dominantShare,
            modelSlices: analysis.slices
        )
    }

    /// 对齐本轮重算的回填结果与历史持久化记录：
    /// 自动清理当前历史扫描范围内已失效的旧 backfill 脏点（如半截缺日志周期）并自愈周期内回充污染的存量 live 记录，同时完整保留正常 live 记录与超出 30 天历史视野的旧归档。
    static func reconcileDailyWeeklyRecords(
        existing: [DailyWeeklyQuotaRecord],
        liveIncoming: [DailyWeeklyQuotaRecord],
        backfillIncoming: [DailyWeeklyQuotaRecord],
        quotaHistory: [QuotaHistoryPoint],
        earliestAppLogByApp: [PulseAppID: Date],
        requestsByApp: [PulseAppID: [UsageRequestEvent]] = [:],
        rules: [ModelPriceRule] = ModelPriceRule.defaultRules,
        calendar: Calendar = .current
    ) -> [DailyWeeklyQuotaRecord] {
        var historyBoundsByApp: [String: (minKey: String, maxKey: String)] = [:]
        for pt in quotaHistory {
            let dk = dayKey(for: pt.timestamp, calendar: calendar)
            if let cur = historyBoundsByApp[pt.appID] {
                historyBoundsByApp[pt.appID] = (min(cur.minKey, dk), max(cur.maxKey, dk))
            } else {
                historyBoundsByApp[pt.appID] = (dk, dk)
            }
        }

        let retainedExisting: [DailyWeeklyQuotaRecord] = existing.compactMap { rec in
            if rec.sampleSource == "live" {
                return repairRefillContaminatedLiveRecord(
                    rec,
                    requestsByApp: requestsByApp,
                    earliestAppLogByApp: earliestAppLogByApp,
                    quotaHistory: quotaHistory,
                    rules: rules
                )
            }
            guard rec.sampleSource == "backfill" else { return rec }
            guard let appID = PulseAppID(rawValue: rec.appID),
                  let earliest = earliestAppLogByApp[appID] else {
                // 本次未扫到该应用本地日志时，保留既有历史归档不误删
                return rec
            }
            if let bounds = historyBoundsByApp[rec.appID],
               rec.dateKey >= bounds.minKey && rec.dateKey <= bounds.maxKey {
                // 该日处于本次 quotaHistory 覆盖范围内且具备本地日志，由最新 backfillIncoming 权威重建
                return nil
            }
            if let resetsMs = rec.resetsAtMs {
                let winStart = Date(timeIntervalSince1970: Double(resetsMs) / 1000.0).addingTimeInterval(-7 * 86_400)
                if !hasCycleLogCoverage(
                    windowStart: winStart,
                    earliestAppLog: earliest,
                    quotaHistory: quotaHistory,
                    appID: appID,
                    groupLabel: rec.modelGroupLabel
                ) {
                    return nil
                }
            }
            return rec
        }

        let sanitizedLiveIncoming: [DailyWeeklyQuotaRecord] = liveIncoming.compactMap { rec in
            repairRefillContaminatedLiveRecord(
                rec,
                requestsByApp: requestsByApp,
                earliestAppLogByApp: earliestAppLogByApp,
                quotaHistory: quotaHistory,
                rules: rules
            )
        }

        return mergeDailyWeeklyRecords(existing: retainedExisting, incoming: backfillIncoming + sanitizedLiveIncoming)
    }

    /// 结合已有 `quota-history.jsonl` 与本地请求日志，为缺失历史日自动回填每日预估周额度（仅回填完整 7 天周期被本机日志完整覆盖的日期）。
    static func backfillDailyWeeklyRecords(
        quotaHistory: [QuotaHistoryPoint],
        requests: [UsageRequestEvent],
        rules: [ModelPriceRule],
        detectedPlans: [PulseAppID: String],
        existingPersisted: [DailyWeeklyQuotaRecord],
        logHorizonStart: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [DailyWeeklyQuotaRecord] {
        guard !quotaHistory.isEmpty, !requests.isEmpty else { return [] }
        let liveIDs = Set(existingPersisted.filter {
            $0.sampleSource == "live" && $0.dominantModelKey != nil && !$0.modelSlices.isEmpty
        }.map(\.id))

        var reqsByApp: [PulseAppID: [UsageRequestEvent]] = [:]
        var earliestReqByApp: [PulseAppID: Date] = [:]
        for r in requests {
            reqsByApp[r.appID, default: []].append(r)
            if let cur = earliestReqByApp[r.appID] {
                if r.timestamp < cur { earliestReqByApp[r.appID] = r.timestamp }
            } else {
                earliestReqByApp[r.appID] = r.timestamp
            }
        }

        struct GroupBucketKey: Hashable {
            let dateKey: String
            let appID: PulseAppID
            let seriesKey: String
        }
        struct WeeklyHistoryCandidate {
            let point: QuotaHistoryPoint
            let groupLabel: String?
            let seriesTitle: String
        }

        var grouped: [GroupBucketKey: [WeeklyHistoryCandidate]] = [:]
        for pt in quotaHistory {
            guard let appID = PulseAppID(rawValue: pt.appID),
                  let appReqs = reqsByApp[appID], !appReqs.isEmpty else { continue }
            let dur = inferWindowDurationSeconds(label: pt.windowLabel, shortTag: pt.windowID)
            guard isWeeklyWindow(durationSeconds: dur) else { continue }
            guard let resetsMs = pt.resetsAtMs, resetsMs > pt.timestampMs else { continue }
            let remPct = pt.effectiveRemainingPercent
            let usedPct = max(0.0, min(100.0, 100.0 - remPct))
            guard usedPct >= 1.0 else { continue }

            let group: String? = appID == .antigravity ? inferAntigravityGroup(from: pt.windowLabel) : nil
            let series = weeklySeriesKeyAndTitle(appID: appID, modelGroupLabel: group)
            let dKey = dayKey(for: pt.timestamp, calendar: calendar)
            let recordID = "\(dKey)::\(series.key)"
            if liveIDs.contains(recordID) { continue }

            let key = GroupBucketKey(dateKey: dKey, appID: appID, seriesKey: series.key)
            grouped[key, default: []].append(WeeklyHistoryCandidate(
                point: pt,
                groupLabel: group,
                seriesTitle: series.title
            ))
        }

        var backfilled: [DailyWeeklyQuotaRecord] = []
        for (key, items) in grouped {
            let sorted = items.sorted { $0.point.timestampMs < $1.point.timestampMs }
            // 按周期（resetsAt 四舍五入到小时 + 同日回充子周期）归组，优先取当日最晚周期中已达 >=10% 消耗的最新点，其次 >=5%，否则取当日最新点
            var cycleOrder: [Int64] = []
            var byCycle: [Int64: [WeeklyHistoryCandidate]] = [:]
            var subEpoch: Int64 = 0
            var prevCand: WeeklyHistoryCandidate? = nil
            for item in sorted {
                if let prev = prevCand {
                    let prevRst = prev.point.resetsAtMs ?? 0
                    let curRst = item.point.resetsAtMs ?? 0
                    let dRem = item.point.effectiveRemainingPercent - prev.point.effectiveRemainingPercent
                    if abs(curRst - prevRst) <= 3_600_000 && (dRem >= 5.0 || (item.point.effectiveRemainingPercent >= 98.5 && dRem >= 2.5)) {
                        subEpoch += 1
                    } else if abs(curRst - prevRst) > 3_600_000 {
                        subEpoch = 0
                    }
                }
                prevCand = item
                let bucket = ((item.point.resetsAtMs ?? 0) / 3_600_000) * 16 + subEpoch
                if byCycle[bucket] == nil { cycleOrder.append(bucket) }
                byCycle[bucket, default: []].append(item)
            }
            var chosen: WeeklyHistoryCandidate?
            for threshold in [10.0, 5.0] {
                for bucket in cycleOrder.reversed() {
                    if let lastInCycle = byCycle[bucket]?.last {
                        let u = 100.0 - lastInCycle.point.effectiveRemainingPercent
                        if u >= threshold {
                            chosen = lastInCycle
                            break
                        }
                    }
                }
                if chosen != nil { break }
            }
            if chosen == nil {
                chosen = sorted.last
            }
            guard let picked = chosen, let resetsMs = picked.point.resetsAtMs else { continue }

            let ptDate = picked.point.timestamp
            let resetsDate = Date(timeIntervalSince1970: Double(resetsMs) / 1000.0)
            let nominalStart = resetsDate.addingTimeInterval(-7 * 86_400)
            let remPct = picked.point.effectiveRemainingPercent
            let anchor = resolveEffectiveWindowCycleAnchor(
                appID: key.appID,
                nominalStart: nominalStart,
                obsTime: ptDate,
                obsResetMs: resetsMs,
                obsRemainingPercent: remPct,
                durationSeconds: 7 * 86_400,
                modelGroupLabel: picked.groupLabel,
                quotaHistory: quotaHistory
            )
            let windowStart = anchor.start
            // 仅当有效周期起点落在日志扫描视野内且被该应用本机最早日志覆盖时才回填，杜绝缺日志半截周期产生极低假值
            guard windowStart >= logHorizonStart,
                  hasCycleLogCoverage(
                    windowStart: windowStart,
                    earliestAppLog: earliestReqByApp[key.appID],
                    quotaHistory: quotaHistory,
                    appID: key.appID,
                    groupLabel: picked.groupLabel
                  ) else { continue }

            let totalUsedFrac = max(0.0, min(1.0, (100.0 - remPct) / 100.0))
            let usedFrac = max(0.0, totalUsedFrac - min(totalUsedFrac, anchor.baseUsedFraction))
            guard usedFrac >= 0.01 else { continue }

            var wTokens = 0
            var wCost = 0.0
            var wCount = 0
            var hasFallback = false
            var matchedReqs: [UsageRequestEvent] = []
            for r in (reqsByApp[key.appID] ?? []) where r.timestamp >= windowStart && r.timestamp <= ptDate.addingTimeInterval(60) {
                guard matchesModelGroup(modelName: r.modelName, groupLabel: picked.groupLabel) else { continue }
                let reqCost = r.estimatedCostUSD(rules: rules)
                wTokens += r.totalTokens
                wCost += reqCost
                wCount += 1
                matchedReqs.append(r)
                if !hasFallback, !ModelPricingEngine.isGenericPlaceholderModel(r.modelName), r.resolvedMatchKind(rules: rules).isFallback {
                    hasFallback = true
                }
            }
            guard wCount >= 3, wTokens > 0, wCost > 0 else { continue }
            let fullTok = Double(wTokens) / usedFrac
            let fullUsd = wCost / usedFrac
            guard fullTok.isFinite, fullTok > 0, fullTok < Double(Int.max / 2), fullUsd.isFinite, fullUsd > 0 else { continue }

            let modelAnalysis = analyzeWindowModels(requests: matchedReqs, rules: rules)
            let label = picked.groupLabel != nil ? "\(picked.seriesTitle) · 周限额" : "周限额"
            backfilled.append(DailyWeeklyQuotaRecord(
                dateKey: key.dateKey,
                appID: key.appID.rawValue,
                seriesKey: key.seriesKey,
                windowLabel: label,
                modelGroupLabel: picked.groupLabel,
                estimatedFullTokens: Int(fullTok.rounded()),
                estimatedFullCostUSD: (fullUsd * 10000.0).rounded() / 10000.0,
                usedTokens: wTokens,
                usedCostUSD: (wCost * 10000.0).rounded() / 10000.0,
                usedPercent: ((usedFrac * 100.0) * 10.0).rounded() / 10.0,
                remainingPercent: (remPct * 10.0).rounded() / 10.0,
                requestCount: wCount,
                resetsAtMs: resetsMs,
                planLabel: detectedPlans[key.appID],
                hasFallbackPricing: hasFallback,
                sampleSource: "backfill",
                recordedAtMs: picked.point.timestampMs,
                dominantModel: modelAnalysis.dominantName,
                dominantModelKey: modelAnalysis.dominantKey,
                dominantModelShare: modelAnalysis.dominantShare,
                modelSlices: modelAnalysis.slices
            ))
        }

        return backfilled.sorted { lhs, rhs in
            if lhs.dateKey != rhs.dateKey { return lhs.dateKey < rhs.dateKey }
            return lhs.seriesKey < rhs.seriesKey
        }
    }

    private static func medianDouble(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 {
            return sorted[mid]
        }
        return (sorted[mid - 1] + sorted[mid]) / 2.0
    }

    private static func percentChange(current: Double, reference: Double?) -> Double? {
        guard let reference, reference > 0.0001 else { return nil }
        let pct = ((current - reference) / reference) * 100.0
        guard pct.isFinite else { return nil }
        return (pct * 10.0).rounded() / 10.0
    }

    private static func evaluateRecordEfficiency(
        record: DailyWeeklyQuotaRecord,
        capacitiesByKey: [String: ModelQuotaCapacityEstimate],
        fallbackAverageFullCost: Double?,
        fallbackAverageFullTokens: Double? = nil,
        allowAnonymousSingleModelFallback: Bool = false
    ) -> (etaCost: Double?, etaTok: Double?, coverage: Double) {
        let u = record.usedPercent / 100.0
        guard u >= 0.005 else { return (nil, nil, 0.0) }
        let slices = record.effectiveModelSlices
        if slices.isEmpty {
            if allowAnonymousSingleModelFallback, let avgCost = fallbackAverageFullCost, avgCost > 0 {
                let ec = record.estimatedFullCostUSD / avgCost
                let et: Double = {
                    if let avgTok = fallbackAverageFullTokens, avgTok > 0 {
                        return Double(record.estimatedFullTokens) / avgTok
                    }
                    return ec
                }()
                if ec.isFinite && ec > 0 {
                    return (ec, et.isFinite && et > 0 ? et : ec, 1.0)
                }
            }
            return (nil, nil, 0.0)
        }
        guard !capacitiesByKey.isEmpty else { return (nil, nil, 0.0) }

        var expCostU = 0.0
        var expTokU = 0.0
        var coveredCost = 0.0
        var knownCost = 0.0

        for s in slices {
            let k = s.modelKey.lowercased()
            knownCost += s.usedCostUSD
            if let cap = capacitiesByKey[k], cap.estimatedFullCostUSD > 0 {
                expCostU += s.usedCostUSD / cap.estimatedFullCostUSD
                if cap.estimatedFullTokens > 0 {
                    expTokU += Double(s.usedTokens) / Double(cap.estimatedFullTokens)
                }
                if cap.isCalibrated {
                    coveredCost += s.usedCostUSD
                }
            } else if let avgCost = fallbackAverageFullCost, avgCost > 0 {
                expCostU += s.usedCostUSD / avgCost
            }
        }

        let unattrCost = max(0.0, record.usedCostUSD - knownCost)
        if unattrCost > 0.0001, let avgCost = fallbackAverageFullCost, avgCost > 0 {
            expCostU += unattrCost / avgCost
        }

        let denomCost = max(record.usedCostUSD, knownCost)
        let coverage = denomCost > 0 ? min(1.0, max(0.0, coveredCost / denomCost)) : 0.0
        guard coverage >= 0.85, expCostU > 0.0001 else {
            return (nil, nil, coverage)
        }
        let etaC = expCostU / u
        let etaT = expTokU > 0.0001 ? (expTokU / u) : etaC
        guard etaC.isFinite, etaC > 0 else { return (nil, nil, coverage) }
        return (etaC, etaT.isFinite && etaT > 0 ? etaT : etaC, coverage)
    }

    static func buildWeeklyQuotaSeriesSummaries(
        records: [DailyWeeklyQuotaRecord],
        appID: PulseAppID,
        quotaHistory: [QuotaHistoryPoint] = [],
        requests: [UsageRequestEvent] = [],
        earliestAppLog: Date? = nil,
        rules: [ModelPriceRule] = ModelPriceRule.defaultRules,
        calendar: Calendar = .current
    ) -> [WeeklyQuotaSeriesSummary] {
        let appRecords = records.filter { $0.appID == appID.rawValue }
        guard !appRecords.isEmpty else { return [] }

        var bySeries: [String: [DailyWeeklyQuotaRecord]] = [:]
        for r in appRecords {
            bySeries[r.seriesKey, default: []].append(r)
        }

        return bySeries.keys.sorted().compactMap { key -> WeeklyQuotaSeriesSummary? in
            let sorted = (bySeries[key] ?? []).sorted { $0.dateKey < $1.dateKey }
            guard let latest = sorted.last else { return nil }

            let prior = Array(sorted.dropLast())
            let exactConfidentPrior = prior.filter { !$0.isLowConfidence && !$0.hasFallbackPricing }
            let anyConfidentPrior = prior.filter { !$0.isLowConfidence }
            let reliablePrior = exactConfidentPrior.isEmpty ? anyConfidentPrior : exactConfidentPrior
            let hasReliableBaseline = !reliablePrior.isEmpty
            let recentReliablePool = Array((reliablePrior.isEmpty ? prior : reliablePrior).suffix(14))

            // 统计序列中出现过的全部显著模型（占比 >= 5%）
            var distinctModels: Set<String> = []
            for rec in sorted {
                for s in rec.effectiveModelSlices where s.share >= 0.05 && !s.modelKey.isEmpty {
                    distinctModels.insert(s.modelKey.lowercased())
                }
            }

            // 1. 仅使用历史记录（< latest.dateKey）拟合各模型基线容量，杜绝最新一日真实削减反向污染基线
            let priorDailySlices = extractDailyRecordCycleSlices(records: prior)
            let priorHistSlices = extractHistoryMacroSlices(
                appID: appID,
                quotaHistory: quotaHistory,
                requests: requests,
                earliestAppLog: earliestAppLog,
                targetDurationSeconds: 7 * 86_400,
                modelGroupLabel: latest.modelGroupLabel,
                beforeDateKey: latest.dateKey,
                rules: rules,
                calendar: calendar
            )
            let priorCombinedSlices = combineWeeklyObservationSlices(dailySlices: priorDailySlices, historySlices: priorHistSlices)
            let rawPriorCaps = solvePoolModelCapacities(slices: priorCombinedSlices, minCalibratedBurn: 0.05)
            let rawPriorByKey = Dictionary(uniqueKeysWithValues: rawPriorCaps.map { ($0.modelKey.lowercased(), $0) })
            let rawAvgPriorCost = medianDouble(recentReliablePool.map(\.estimatedFullCostUSD))

            // 将基线分模型容量在近 14 个高置信度历史日上做中位数中心化对齐（单模型序列严格等价于 14 日中位数，多模型序列保留精确权重比并消除全局偏置）
            var centerEtasCost: [Double] = []
            var centerEtasTok: [Double] = []
            for rec in recentReliablePool where !rec.hasFallbackPricing {
                let ev = evaluateRecordEfficiency(record: rec, capacitiesByKey: rawPriorByKey, fallbackAverageFullCost: rawAvgPriorCost)
                if let ec = ev.etaCost { centerEtasCost.append(ec) }
                if let et = ev.etaTok { centerEtasTok.append(et) }
            }
            let scaleCost: Double = {
                if let m = medianDouble(centerEtasCost), m.isFinite, m > 0.1, m < 10.0 { return m }
                return 1.0
            }()
            let scaleTok: Double = {
                if let m = medianDouble(centerEtasTok), m.isFinite, m > 0.1, m < 10.0 { return m }
                return scaleCost
            }()

            let baselineModelCapacities: [ModelQuotaCapacityEstimate] = rawPriorCaps.map { cap in
                ModelQuotaCapacityEstimate(
                    modelKey: cap.modelKey,
                    modelName: cap.modelName,
                    estimatedFullCostUSD: (cap.estimatedFullCostUSD * scaleCost * 10000.0).rounded() / 10000.0,
                    estimatedFullTokens: max(1, Int((Double(cap.estimatedFullTokens) * scaleTok).rounded())),
                    observedQuotaBurn: cap.observedQuotaBurn,
                    isCalibrated: cap.isCalibrated
                )
            }
            let priorCapByKey = Dictionary(uniqueKeysWithValues: baselineModelCapacities.map { ($0.modelKey.lowercased(), $0) })
            let hasCalibratedPriorModels = baselineModelCapacities.contains(where: \.isCalibrated)

            // 2. 使用完整序列拟合全量最新单模型满周容量（用于分模型满周参考胶囊与标尺切换）
            let allDailySlices = extractDailyRecordCycleSlices(records: sorted)
            let allHistSlices = extractHistoryMacroSlices(
                appID: appID,
                quotaHistory: quotaHistory,
                requests: requests,
                earliestAppLog: earliestAppLog,
                targetDurationSeconds: 7 * 86_400,
                modelGroupLabel: latest.modelGroupLabel,
                beforeDateKey: nil,
                rules: rules,
                calendar: calendar
            )
            let allCombinedSlices = combineWeeklyObservationSlices(dailySlices: allDailySlices, historySlices: allHistSlices)
            let liveModelCapacities = solvePoolModelCapacities(slices: allCombinedSlices, minCalibratedBurn: 0.05)

            // 匿名池回退基线（兼容完全不含模型字段的纯数值记录）
            let rawFallbackBaseCost = medianDouble(recentReliablePool.map(\.estimatedFullCostUSD))
            let rawFallbackBaseTokD = medianDouble(recentReliablePool.map { Double($0.estimatedFullTokens) })

            let baselineTopCalibrated = baselineModelCapacities.first(where: \.isCalibrated)
            let baselineDomKey = baselineTopCalibrated?.modelKey ?? recentReliablePool.last?.dominantModelKey
            let baselineDomName = baselineTopCalibrated?.modelName ?? recentReliablePool.last?.dominantModel

            // 3. 逐日计算当日边际主导模型与扣额权重归一化效率比 η_d
            var points: [DailyWeeklyQuotaPointSummary] = []
            var pointCycleIndices: [Int] = []
            var runningCycleIndex = 0
            for idx in sorted.indices {
                let rec = sorted[idx]
                let prev = idx > 0 ? sorted[idx - 1] : nil
                let scheduleNewCycle: Bool = {
                    guard let prev, let a = prev.resetsAtMs, let b = rec.resetsAtMs else { return false }
                    return abs(b - a) > 24 * 3_600 * 1000
                }()
                let quotaRefilled: Bool = {
                    guard let prev, !scheduleNewCycle else { return false }
                    return isSameScheduleQuotaRefill(prev: prev, cur: rec)
                }()
                let isNewCycle = scheduleNewCycle || quotaRefilled
                if idx > 0 && isNewCycle {
                    runningCycleIndex += 1
                }
                pointCycleIndices.append(runningCycleIndex)

                // 计算同周期内的单日边际新增模型（识别今天刚切到新模型的情况）
                var margName = rec.dominantModel
                var margKey = rec.dominantModelKey
                var margShare = rec.dominantModelShare
                if let prev, !isNewCycle, (rec.usedPercent - prev.usedPercent) >= 1.5, !rec.effectiveModelSlices.isEmpty {
                    let prevMap = Dictionary(uniqueKeysWithValues: prev.effectiveModelSlices.map { ($0.modelKey.lowercased(), $0.usedCostUSD) })
                    var bestDeltaKey: String? = nil
                    var bestDeltaName: String? = nil
                    var bestDeltaCost = 0.0
                    var totalDeltaCost = 0.0
                    for s in rec.effectiveModelSlices {
                        let dc = max(0.0, s.usedCostUSD - (prevMap[s.modelKey.lowercased()] ?? 0.0))
                        totalDeltaCost += dc
                        if dc > bestDeltaCost {
                            bestDeltaCost = dc
                            bestDeltaKey = s.modelKey
                            bestDeltaName = s.modelName
                        }
                    }
                    if totalDeltaCost > 0.01, let bKey = bestDeltaKey {
                        margKey = bKey
                        margName = bestDeltaName ?? bKey
                        margShare = min(1.0, max(0.0, (bestDeltaCost / totalDeltaCost * 100.0).rounded() / 100.0))
                    }
                }

                let etaCost: Double?
                let etaTok: Double?
                let coverage: Double
                let mismatch: Bool

                if hasCalibratedPriorModels {
                    let ev = evaluateRecordEfficiency(
                        record: rec,
                        capacitiesByKey: priorCapByKey,
                        fallbackAverageFullCost: rawFallbackBaseCost,
                        fallbackAverageFullTokens: rawFallbackBaseTokD,
                        allowAnonymousSingleModelFallback: distinctModels.count <= 1
                    )
                    etaCost = ev.etaCost
                    etaTok = ev.etaTok
                    coverage = ev.coverage
                    mismatch = (ev.etaCost == nil) && !rec.effectiveModelSlices.isEmpty
                } else if distinctModels.isEmpty {
                    // 完全无模型归因的纯池记录：回退到原始满额直接对比
                    let ec = (rawFallbackBaseCost ?? 0) > 0 ? (rec.estimatedFullCostUSD / rawFallbackBaseCost!) : nil
                    let et = (rawFallbackBaseTokD ?? 0) > 0 ? (Double(rec.estimatedFullTokens) / rawFallbackBaseTokD!) : ec
                    etaCost = ec
                    etaTok = et
                    coverage = ec != nil ? 1.0 : 0.0
                    mismatch = false
                } else {
                    // 尚无高置信度校准历史基线（如首日或全部低样本）：使用全量模型容量做展示对齐，但不触发削减告警
                    let liveByKey = Dictionary(uniqueKeysWithValues: liveModelCapacities.map { ($0.modelKey.lowercased(), $0) })
                    let ev = evaluateRecordEfficiency(record: rec, capacitiesByKey: liveByKey, fallbackAverageFullCost: rec.estimatedFullCostUSD)
                    etaCost = ev.etaCost
                    etaTok = ev.etaTok
                    coverage = hasReliableBaseline ? 0.0 : ev.coverage
                    mismatch = hasReliableBaseline && !rec.effectiveModelSlices.isEmpty
                }

                let prevSummary = points.last
                let dBaseCost = etaCost.flatMap { percentChange(current: $0, reference: 1.0) }
                let dPrevCost: Double? = {
                    if let ec = etaCost, let pec = prevSummary?.costEfficiencyRatio {
                        return percentChange(current: ec, reference: pec)
                    }
                    if distinctModels.isEmpty, let prev {
                        return percentChange(current: rec.estimatedFullCostUSD, reference: prev.estimatedFullCostUSD)
                    }
                    return nil
                }()
                let dBaseTok = etaTok.flatMap { percentChange(current: $0, reference: 1.0) }
                let dPrevTok: Double? = {
                    if let et = etaTok, let pet = prevSummary?.tokenEfficiencyRatio {
                        return percentChange(current: et, reference: pet)
                    }
                    if distinctModels.isEmpty, let prev {
                        return percentChange(current: Double(rec.estimatedFullTokens), reference: Double(prev.estimatedFullTokens))
                    }
                    return nil
                }()

                points.append(DailyWeeklyQuotaPointSummary(
                    record: rec,
                    deltaVsPreviousCostPct: dPrevCost,
                    deltaVsBaselineCostPct: dBaseCost,
                    deltaVsPreviousTokensPct: dPrevTok,
                    deltaVsBaselineTokensPct: dBaseTok,
                    isNewCycle: isNewCycle,
                    isQuotaRefill: quotaRefilled,
                    isModelMixMismatch: mismatch,
                    costEfficiencyRatio: etaCost,
                    tokenEfficiencyRatio: etaTok,
                    calibratedCoverage: coverage,
                    marginalModelName: margName,
                    marginalModelKey: margKey,
                    marginalModelShare: margShare
                ))
            }

            let latestPt = points.last!
            let latestComparable = hasReliableBaseline && (
                (hasCalibratedPriorModels && latestPt.costEfficiencyRatio != nil) ||
                distinctModels.isEmpty
            )
            let isModelMixShift = hasReliableBaseline && !latestComparable && !distinctModels.isEmpty
            let baselineMatchedSameModel = hasReliableBaseline && latestComparable && !distinctModels.isEmpty

            // 选定默认对齐标尺模型：优先取最新一日边际活跃已校准模型，其次最新累计主用已校准模型，再次基线主用校准模型
            let allCalibrated = liveModelCapacities.filter(\.isCalibrated)
            let chosenRefModel: ModelQuotaCapacityEstimate? = {
                let candidates = [latestPt.marginalModelKey, latest.dominantModelKey, baselineDomKey].compactMap { $0?.lowercased() }
                for cKey in candidates {
                    if let m = allCalibrated.first(where: { $0.modelKey.lowercased() == cKey }) { return m }
                    if let m = baselineModelCapacities.first(where: { $0.modelKey.lowercased() == cKey && $0.isCalibrated }) { return m }
                }
                return allCalibrated.first ?? baselineModelCapacities.first(where: \.isCalibrated)
            }()

            let isMultiPool = distinctModels.count >= 2 && chosenRefModel != nil
            let refPriorCap = chosenRefModel.flatMap { ref in
                baselineModelCapacities.first(where: { $0.modelKey.lowercased() == ref.modelKey.lowercased() && $0.isCalibrated })
            }
            let summaryBaseCost: Double? = isMultiPool
                ? (refPriorCap?.estimatedFullCostUSD ?? chosenRefModel?.estimatedFullCostUSD)
                : (refPriorCap?.estimatedFullCostUSD ?? rawFallbackBaseCost)
            let summaryBaseTokens: Int? = isMultiPool
                ? (refPriorCap?.estimatedFullTokens ?? chosenRefModel?.estimatedFullTokens)
                : (refPriorCap?.estimatedFullTokens ?? rawFallbackBaseTokD.map { Int($0.rounded()) })
            let summaryLatestCost: Double = {
                if isMultiPool, let ec = latestPt.costEfficiencyRatio, let bc = summaryBaseCost, bc > 0 {
                    return (ec * bc * 10000.0).rounded() / 10000.0
                }
                return latest.estimatedFullCostUSD
            }()
            let summaryLatestTokens: Int = {
                if isMultiPool, let et = latestPt.tokenEfficiencyRatio, let bt = summaryBaseTokens, bt > 0 {
                    return Int((et * Double(bt)).rounded())
                }
                return latest.estimatedFullTokens
            }()

            // 上一周周期（或回充前上一子周期）对比：基于归一化扣额效率比 η 比较，彻底消除跨周期换模型产生的虚假暴涨/暴跌
            let (vsPrevCycleCost, vsPrevCycleTok): (Double?, Double?) = {
                let latestCycleIdx = pointCycleIndices.last ?? 0
                guard latestCycleIdx >= 1 else { return (nil, nil) }
                let targetPrevCycleIdx = latestCycleIdx - 1
                var samePrevCycle: [DailyWeeklyQuotaPointSummary] = []
                for (pIdx, pt) in points.enumerated() where pointCycleIndices[pIdx] == targetPrevCycleIdx {
                    samePrevCycle.append(pt)
                }
                let calibratedPrev = samePrevCycle.filter { !$0.record.isLowConfidence && $0.costEfficiencyRatio != nil }
                if let bestPrev = calibratedPrev.max(by: { $0.record.usedPercent < $1.record.usedPercent }),
                   let latestEC = latestPt.costEfficiencyRatio,
                   let prevEC = bestPrev.costEfficiencyRatio {
                    let cDelta = percentChange(current: latestEC, reference: prevEC)
                    let tDelta: Double? = {
                        if let lET = latestPt.tokenEfficiencyRatio, let pET = bestPrev.tokenEfficiencyRatio {
                            return percentChange(current: lET, reference: pET)
                        }
                        return cDelta
                    }()
                    return (cDelta, tDelta)
                }
                return (nil, nil)
            }()

            let vsPrevDayCost = latestPt.deltaVsPreviousCostPct
            let vsBaseCost = latestComparable ? latestPt.deltaVsBaselineCostPct : nil
            let vsPrevDayTok = latestPt.deltaVsPreviousTokensPct
            let vsBaseTok = latestComparable ? latestPt.deltaVsBaselineTokensPct : nil

            let status: WeeklyQuotaShiftStatus = {
                if sorted.count < 2 { return .collecting }
                if latest.isLowConfidence { return .lowConfidence }
                if latest.hasFallbackPricing { return .unverifiedPricing }
                if !hasReliableBaseline { return .lowConfidence }
                if isModelMixShift { return .modelMixShift }
                if let delta = vsBaseCost {
                    if delta <= -15.0 { return .cut }
                    if delta >= 15.0 { return .raised }
                }
                return .stable
            }()

            let title = weeklySeriesKeyAndTitle(appID: appID, modelGroupLabel: latest.modelGroupLabel).title
            return WeeklyQuotaSeriesSummary(
                id: key,
                appID: appID,
                title: title,
                modelGroupLabel: latest.modelGroupLabel,
                points: points,
                baselineCostUSD: summaryBaseCost,
                baselineTokens: summaryBaseTokens,
                latestCostUSD: summaryLatestCost,
                latestTokens: summaryLatestTokens,
                vsPreviousDayCostPct: vsPrevDayCost,
                vsBaselineCostPct: vsBaseCost,
                vsPreviousCycleCostPct: vsPrevCycleCost,
                vsPreviousDayTokensPct: vsPrevDayTok,
                vsBaselineTokensPct: vsBaseTok,
                vsPreviousCycleTokensPct: vsPrevCycleTok,
                status: status,
                baselineDominantModel: chosenRefModel?.modelName ?? baselineDomName,
                baselineDominantModelKey: chosenRefModel?.modelKey ?? baselineDomKey,
                latestDominantModel: latestPt.marginalModelName ?? latest.dominantModel,
                latestDominantModelKey: latestPt.marginalModelKey ?? latest.dominantModelKey,
                latestDominantModelShare: latestPt.marginalModelShare ?? latest.dominantModelShare,
                baselineMatchedSameModel: baselineMatchedSameModel,
                modelCapacities: liveModelCapacities,
                baselineModelCapacities: baselineModelCapacities,
                defaultReferenceModelKey: chosenRefModel?.modelKey,
                defaultReferenceModelName: chosenRefModel?.modelName,
                distinctModelCount: distinctModels.count
            )
        }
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

    static func isSameAntigravityGroup(_ lhs: String?, _ rhs: String?) -> Bool {
        let normL = lhs.flatMap { inferAntigravityGroup(from: $0) ?? $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let normR = rhs.flatMap { inferAntigravityGroup(from: $0) ?? $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let emptyL = (normL == nil || normL!.isEmpty)
        let emptyR = (normR == nil || normR!.isEmpty)
        if emptyL && emptyR { return true }
        guard let l = normL, let r = normR, !emptyL, !emptyR else { return false }
        return l.caseInsensitiveCompare(r) == .orderedSame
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
            let earliestAppLog = allAppRequests.min(by: { $0.timestamp < $1.timestamp })?.timestamp

            // 将当前实时额度窗口与本地 Token 消耗做时间窗对齐
            let liveQuota = quotaSnapshots[appID]
            let liveWindows = liveQuota?.current(at: now).windows ?? []
            var attributions: [WindowUsageAttribution] = []
            for win in liveWindows {
                let dur = inferWindowDurationSeconds(label: win.label, shortTag: win.shortTag)
                let isWeekly = isWeeklyWindow(durationSeconds: dur)
                let isFullUnticking = (win.remainingPercent >= 99.95 && win.reset == nil)
                let nominalStart: Date
                if let reset = win.reset, reset > now {
                    nominalStart = reset.addingTimeInterval(-dur)
                } else {
                    nominalStart = now.addingTimeInterval(-dur)
                }
                let group: String? = win.group ?? (appID == .antigravity ? Self.inferAntigravityGroup(from: win.label) : nil)
                let winResetMs = win.reset.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) }
                let cycleAnchor = resolveEffectiveWindowCycleAnchor(
                    appID: appID,
                    nominalStart: nominalStart,
                    obsTime: now,
                    obsResetMs: winResetMs,
                    obsRemainingPercent: win.remainingPercent,
                    durationSeconds: dur,
                    modelGroupLabel: group,
                    quotaHistory: snapshot.quotaHistory
                )
                let windowStart = cycleAnchor.start
                var wTokens = 0
                var wCost = 0.0
                var wSavings = 0.0
                var wCount = 0
                var wFallbackSet: Set<String> = []
                var matchedWindowReqs: [UsageRequestEvent] = []
                if hasLocal && !isFullUnticking {
                    for r in allAppRequests where r.timestamp >= windowStart && r.timestamp <= now.addingTimeInterval(60) {
                        guard matchesModelGroup(modelName: r.modelName, groupLabel: group) else { continue }
                        let reqCost = r.estimatedCostUSD(rules: rules)
                        wTokens += r.totalTokens
                        wCost += reqCost
                        wSavings += r.cacheSavingsUSD(rules: rules)
                        wCount += 1
                        matchedWindowReqs.append(r)
                        if !ModelPricingEngine.isGenericPlaceholderModel(r.modelName), r.resolvedMatchKind(rules: rules).isFallback {
                            wFallbackSet.insert(r.modelName)
                        }
                    }
                }
                let modelAnalysis = analyzeWindowModels(requests: matchedWindowReqs, rules: rules)

                // 解算该窗口池（5h / 周限额 / 模型分组）内各模型的 100% 独立等效满额
                var poolSlices = extractHistoryMacroSlices(
                    appID: appID,
                    quotaHistory: snapshot.quotaHistory,
                    requests: allAppRequests,
                    earliestAppLog: earliestAppLog,
                    targetDurationSeconds: dur,
                    modelGroupLabel: group,
                    beforeDateKey: nil,
                    rules: rules
                )
                if isWeekly {
                    let sKey = weeklySeriesKeyAndTitle(appID: appID, modelGroupLabel: group).key
                    let seriesRecords = snapshot.dailyWeeklyRecords.filter { $0.appID == appID.rawValue && $0.seriesKey == sKey }
                    let dailySlices = extractDailyRecordCycleSlices(records: seriesRecords)
                    poolSlices = combineWeeklyObservationSlices(dailySlices: dailySlices, historySlices: poolSlices)
                }
                let rawUsedFracNow = max(0.0, min(1.0, (100.0 - win.remainingPercent) / 100.0))
                let usedFracNow = max(0.0, rawUsedFracNow - min(rawUsedFracNow, cycleAnchor.baseUsedFraction))
                if poolSlices.isEmpty, !isFullUnticking, wFallbackSet.isEmpty, usedFracNow >= 0.03, !modelAnalysis.slices.isEmpty {
                    let covTol: TimeInterval = isWeekly ? (6 * 3_600) : 1_800
                    if let earliest = earliestAppLog, windowStart >= earliest.addingTimeInterval(-covTol) {
                        var mCosts: [String: Double] = [:]
                        var mToks: [String: Int] = [:]
                        var mNames: [String: String] = [:]
                        for s in modelAnalysis.slices {
                            mCosts[s.modelKey] = s.usedCostUSD
                            mToks[s.modelKey] = s.usedTokens
                            mNames[s.modelKey] = s.modelName
                        }
                        poolSlices.append(PoolObservationSlice(
                            cycleBucket: 0,
                            deltaUsedFraction: usedFracNow,
                            modelCosts: mCosts,
                            modelTokens: mToks,
                            modelNames: mNames,
                            unattributedCostUSD: 0.0
                        ))
                    }
                }
                let winCapacities = solvePoolModelCapacities(
                    slices: poolSlices,
                    minCalibratedBurn: isWeekly ? 0.05 : 0.08
                )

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
                    effectiveWindowStart: windowStart,
                    baseUsedFraction: cycleAnchor.baseUsedFraction,
                    totalTokens: wTokens,
                    estimatedCostUSD: wCost,
                    cacheSavingsUSD: wSavings,
                    requestCount: wCount,
                    hasLocalTokenData: hasLocal,
                    fallbackModels: wFallbackSet.sorted(),
                    dominantModel: modelAnalysis.dominantName,
                    dominantModelKey: modelAnalysis.dominantKey,
                    dominantModelShare: modelAnalysis.dominantShare,
                    modelSlices: modelAnalysis.slices,
                    modelCapacities: winCapacities,
                    activeModelName: modelAnalysis.activeName,
                    activeModelKey: modelAnalysis.activeKey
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
                var fallback5h: Set<String> = []
                for r in allAppRequests where r.timestamp >= start5h && r.timestamp <= now.addingTimeInterval(60) {
                    tok5h += r.totalTokens
                    cost5h += r.estimatedCostUSD(rules: rules)
                    save5h += r.cacheSavingsUSD(rules: rules)
                    cnt5h += 1
                    if !ModelPricingEngine.isGenericPlaceholderModel(r.modelName),
                       r.resolvedMatchKind(rules: rules).isFallback {
                        fallback5h.insert(r.modelName)
                    }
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
                    isUnthrottledCompanion: true,
                    fallbackModels: fallback5h.sorted()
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
            let weeklySeries = buildWeeklyQuotaSeriesSummaries(
                records: snapshot.dailyWeeklyRecords,
                appID: appID,
                quotaHistory: snapshot.quotaHistory,
                requests: allAppRequests,
                earliestAppLog: earliestAppLog,
                rules: rules
            )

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
                quotaTrend: trend,
                weeklyQuotaSeries: weeklySeries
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
            let res = ModelPricingEngine.resolve(for: acc.model, rules: rules)
            let effectiveKind: PricingMatchKind = ModelPricingEngine.isGenericPlaceholderModel(acc.model) ? .exact : res.matchKind
            return ModelUsageBreakdown(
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
                averageSpeedTps: acc.speedSec > 0.1 ? Double(acc.speedOut) / acc.speedSec : nil,
                matchedRuleID: res.rule.id,
                matchedRuleName: res.rule.displayName,
                matchKind: effectiveKind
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
