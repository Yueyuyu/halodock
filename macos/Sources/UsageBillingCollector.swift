import Foundation
#if canImport(SQLite3)
import SQLite3
#endif

/// 纯文本安全清洗：只保留简短状态/错误摘要，去除换行、控制符和可能包含长路径/令牌的片段。
enum UsageSanitizer {
    static func shortText(_ raw: String?, maxLength: Int = 160) -> String? {
        guard let raw else { return nil }
        let singleLine = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !singleLine.isEmpty else { return nil }
        // 避免带出类似 Bearer / sk- / eyJ 令牌片段
        let lower = singleLine.lowercased()
        if lower.contains("bearer ") || lower.contains("sk-") || lower.contains("eyj") || lower.contains("cookie") {
            return "已脱敏错误详情（含敏感字段标记）"
        }
        if singleLine.count <= maxLength { return singleLine }
        return String(singleLine.prefix(maxLength - 1)) + "…"
    }

    static func projectBasename(from path: String?) -> String? {
        guard let path = path?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else { return nil }
        let name = URL(fileURLWithPath: path).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != "/", name != "." else { return nil }
        return name.count <= 48 ? name : String(name.prefix(48))
    }

    static func classifyCodexLogTarget(_ target: String) -> String {
        let t = target.lowercased()
        if t.contains("rate_limit") { return "限流 / 重置告警" }
        if t.contains("http_retry") || t.contains("http_client") { return "HTTP 重试 / 路由波动" }
        if t.contains("websocket") || t.contains("remote_control") { return "连接断连 / 重连" }
        if t.contains("mcp") { return "MCP 连接异常" }
        if t.contains("plugin") { return "插件运行告警" }
        if t.contains("models_manager") { return "模型目录同步告警" }
        if t.contains("auth") || t.contains("account") { return "账户状态告警" }
        return "客户端运行告警"
    }

    static func formatCodexPlan(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else { return nil }
        switch raw {
        case "pro": return "ChatGPT Pro"
        case "prolite", "pro_lite", "pro-lite": return "ChatGPT Pro Lite"
        case "plus": return "ChatGPT Plus"
        case "team", "business": return "ChatGPT Team"
        case "enterprise": return "ChatGPT Enterprise"
        case "free": return "ChatGPT Free"
        default: return "ChatGPT \(raw.capitalized)"
        }
    }
}

/// 严格只读的 Codex / Antigravity / Claude Code 纯数值日志解析器（全部函数可离线单测）。
enum UsageLogParsers {
    private static let isoBasic: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parseISO(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        return isoFractional.date(from: raw) ?? isoBasic.date(from: raw)
    }

    private static func intVal(_ raw: Any?) -> Int? {
        guard let num = raw as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID() else { return nil }
        let v = num.doubleValue
        guard v.isFinite, v >= 0, v <= Double(Int.max / 2) else { return nil }
        return Int(v.rounded())
    }

    struct ParsedFileOutput: Equatable {
        let requests: [UsageRequestEvent]
        let errors: [UsageErrorEvent]
        let detectedPlan: String?
    }

    /// 解析单个 Codex JSONL 文件中的纯数值 Token、模型名、时间戳与中止错误（绝不解析对话正文）。
    static func parseCodexJSONL(data: Data, fileKey: String) -> ParsedFileOutput {
        let markers: [Data] = [
            "session_meta", "turn_context", "token_usage_record",
            "token_count", "turn_aborted", "task_complete", "task_started"
        ].map { Data($0.utf8) }

        var requests: [UsageRequestEvent] = []
        var errors: [UsageErrorEvent] = []
        var currentModel = "codex"
        var currentServiceTier: String? = nil
        var projectLabel: String? = nil
        var detectedPlan: String? = nil
        var stepStart: Date? = nil
        var sawTokenUsageRecord = false
        var awaitingPairedTokenCount = false
        var lastCumulativeTotal: Int = -1
        var rowIndex = 0

        let lines = data.split(separator: 10, omittingEmptySubsequences: true)
        for line in lines {
            rowIndex += 1
            guard line.count <= 262_144,
                  markers.contains(where: { line.range(of: $0) != nil }),
                  let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let recordType = obj["type"] as? String else { continue }

            let ts = parseISO(obj["timestamp"] as? String)
            let payload = obj["payload"] as? [String: Any]

            switch recordType {
            case "session_meta":
                if let cwd = payload?["cwd"] as? String, projectLabel == nil {
                    projectLabel = UsageSanitizer.projectBasename(from: cwd)
                }

            case "turn_context":
                if let model = payload?["model"] as? String, !model.isEmpty {
                    currentModel = model
                } else if let cm = payload?["collaboration_mode"] as? [String: Any],
                          let settings = cm["settings"] as? [String: Any],
                          let model = settings["model"] as? String, !model.isEmpty {
                    currentModel = model
                }
                if let tier = payload?["service_tier"] as? String {
                    let normTier = tier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    currentServiceTier = (normTier.isEmpty || normTier == "default") ? nil : normTier
                }
                if projectLabel == nil, let cwd = payload?["cwd"] as? String {
                    projectLabel = UsageSanitizer.projectBasename(from: cwd)
                }
                if let ts { stepStart = ts }
                awaitingPairedTokenCount = false

            case "token_usage_record":
                guard let ts, let usage = payload?["usage"] as? [String: Any] else { continue }
                let rawIn = intVal(usage["input_tokens"]) ?? 0
                let cached = intVal(usage["cached_input_tokens"]) ?? 0
                let cacheWrite = intVal(usage["cache_write_input_tokens"]) ?? 0
                let output = intVal(usage["output_tokens"]) ?? 0
                let reasoning = intVal(usage["reasoning_output_tokens"]) ?? 0
                let uncached = max(0, rawIn - cached)
                if uncached > 0 || cached > 0 || cacheWrite > 0 || output > 0 {
                    let (dur, tps) = resolveStepSpeed(output: output, start: stepStart, end: ts)
                    requests.append(UsageRequestEvent(
                        id: "codex:\(fileKey):\(rowIndex)",
                        appID: .codex,
                        timestamp: ts,
                        modelName: currentModel,
                        projectLabel: projectLabel,
                        uncachedInputTokens: uncached,
                        cachedInputTokens: cached,
                        cacheWriteTokens: cacheWrite,
                        outputTokens: output,
                        reasoningTokens: reasoning,
                        durationSeconds: dur,
                        tokensPerSecond: tps,
                        status: .success,
                        retries: 0,
                        errorSummary: nil,
                        serviceTier: currentServiceTier
                    ))
                }
                sawTokenUsageRecord = true
                awaitingPairedTokenCount = true
                stepStart = ts

            case "event_msg":
                guard let payload, let kind = payload["type"] as? String else { continue }
                switch kind {
                case "task_started":
                    if let ts { stepStart = ts }
                    awaitingPairedTokenCount = false

                case "token_count":
                    if let rl = payload["rate_limits"] as? [String: Any],
                       let p = UsageSanitizer.formatCodexPlan(rl["plan_type"] as? String) {
                        detectedPlan = p
                    }
                    if let ts, !sawTokenUsageRecord, !awaitingPairedTokenCount,
                       let info = payload["info"] as? [String: Any],
                       let lastUsage = info["last_token_usage"] as? [String: Any] {
                        let totalUsage = info["total_token_usage"] as? [String: Any]
                        let cumTotal = intVal(totalUsage?["total_tokens"]) ?? -1
                        if cumTotal < 0 || cumTotal != lastCumulativeTotal {
                            if cumTotal >= 0 { lastCumulativeTotal = cumTotal }
                            let rawIn = intVal(lastUsage["input_tokens"]) ?? 0
                            let cached = intVal(lastUsage["cached_input_tokens"]) ?? 0
                            let cacheWrite = intVal(lastUsage["cache_write_input_tokens"]) ?? 0
                            let output = intVal(lastUsage["output_tokens"]) ?? 0
                            let reasoning = intVal(lastUsage["reasoning_output_tokens"]) ?? 0
                            let uncached = max(0, rawIn - cached)
                            if uncached > 0 || cached > 0 || cacheWrite > 0 || output > 0 {
                                let (dur, tps) = resolveStepSpeed(output: output, start: stepStart, end: ts)
                                requests.append(UsageRequestEvent(
                                    id: "codex:\(fileKey):tc:\(rowIndex)",
                                    appID: .codex,
                                    timestamp: ts,
                                    modelName: currentModel,
                                    projectLabel: projectLabel,
                                    uncachedInputTokens: uncached,
                                    cachedInputTokens: cached,
                                    cacheWriteTokens: cacheWrite,
                                    outputTokens: output,
                                    reasoningTokens: reasoning,
                                    durationSeconds: dur,
                                    tokensPerSecond: tps,
                                    status: .success,
                                    retries: 0,
                                    errorSummary: nil,
                                    serviceTier: currentServiceTier
                                ))
                            }
                        }
                    }
                    if let ts { stepStart = ts }
                    awaitingPairedTokenCount = false

                case "turn_aborted":
                    if let ts {
                        let reason = UsageSanitizer.shortText(payload["reason"] as? String) ?? "用户或系统中止"
                        errors.append(UsageErrorEvent(
                            id: "codex:abort:\(fileKey):\(rowIndex)",
                            appID: .codex,
                            timestamp: ts,
                            source: "会话日志",
                            severity: .warning,
                            category: "任务中止",
                            modelName: currentModel,
                            detail: "原因：\(reason)"
                        ))
                    }
                    stepStart = nil
                    awaitingPairedTokenCount = false

                case "task_complete":
                    if let ts, let errRaw = payload["error"], !(errRaw is NSNull) {
                        let errStr = UsageSanitizer.shortText(String(describing: errRaw)) ?? "任务执行返回错误"
                        errors.append(UsageErrorEvent(
                            id: "codex:err:\(fileKey):\(rowIndex)",
                            appID: .codex,
                            timestamp: ts,
                            source: "会话日志",
                            severity: .error,
                            category: "任务执行失败",
                            modelName: currentModel,
                            detail: errStr
                        ))
                    }
                    stepStart = nil
                    awaitingPairedTokenCount = false

                default:
                    break
                }

            default:
                break
            }
        }

        return ParsedFileOutput(requests: requests, errors: errors, detectedPlan: detectedPlan)
    }

    private static func resolveStepSpeed(output: Int, start: Date?, end: Date) -> (Double?, Double?) {
        guard output > 0, let start else { return (nil, nil) }
        let dur = end.timeIntervalSince(start)
        guard dur >= 0.05, dur <= 3600 else { return (nil, nil) }
        let tps = Double(output) / dur
        guard tps.isFinite, tps > 0, tps <= 5000 else { return (nil, nil) }
        return (dur, tps)
    }

    /// 解析单个 Claude Code JSONL 文件的纯数值 `usage` 字段（绝不读取 `message.content` 对话正文）。
    static func parseClaudeJSONL(data: Data, fileKey: String, projectLabel: String?) -> ParsedFileOutput {
        let usageMarker = Data("\"usage\"".utf8)
        let inputMarker = Data("\"input_tokens\"".utf8)
        let outputMarker = Data("\"output_tokens\"".utf8)

        var byRequestID: [String: UsageRequestEvent] = [:]
        var orderedIDs: [String] = []
        var rowIndex = 0

        for line in data.split(separator: 10, omittingEmptySubsequences: true) {
            rowIndex += 1
            guard line.count <= 524_288,
                  line.range(of: usageMarker) != nil,
                  (line.range(of: inputMarker) != nil || line.range(of: outputMarker) != nil),
                  let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                  let ts = parseISO(obj["timestamp"] as? String) else { continue }

            let message = obj["message"] as? [String: Any]
            let usage = (message?["usage"] as? [String: Any]) ?? (obj["usage"] as? [String: Any])
            guard let usage else { continue }

            let uncached = intVal(usage["input_tokens"]) ?? 0
            let cached = intVal(usage["cache_read_input_tokens"]) ?? 0
            let cacheWrite = intVal(usage["cache_creation_input_tokens"]) ?? 0
            let output = intVal(usage["output_tokens"]) ?? 0
            guard uncached > 0 || cached > 0 || cacheWrite > 0 || output > 0 else { continue }

            let model = (message?["model"] as? String) ?? (obj["model"] as? String) ?? "claude"
            let reqKey = (obj["requestId"] as? String)
                ?? (message?["id"] as? String)
                ?? "claude:\(fileKey):\(rowIndex)"

            let event = UsageRequestEvent(
                id: "claude:\(reqKey)",
                appID: .claude,
                timestamp: ts,
                modelName: model,
                projectLabel: projectLabel,
                uncachedInputTokens: uncached,
                cachedInputTokens: cached,
                cacheWriteTokens: cacheWrite,
                outputTokens: output,
                reasoningTokens: 0,
                durationSeconds: nil,
                tokensPerSecond: nil,
                status: .success,
                retries: 0,
                errorSummary: nil
            )
            // 同一个 requestId 若流式写多条，保留输出更大的最终一条
            if let existing = byRequestID[reqKey] {
                if event.totalTokens >= existing.totalTokens {
                    byRequestID[reqKey] = event
                }
            } else {
                orderedIDs.append(reqKey)
                byRequestID[reqKey] = event
            }
        }

        let requests = orderedIDs.compactMap { byRequestID[$0] }
        return ParsedFileOutput(requests: requests, errors: [], detectedPlan: nil)
    }

    // MARK: - Antigravity Protobuf 扩展解码（含模型名、错误、重试、步骤索引与时间戳，零对话正文）

    private static let knownAgyModelEnums: [Int: String] = [
        342: "GPT-OSS 120B",
        1016: "Gemini 3.1 Pro (High)",
        1026: "Claude Opus 4.6 (Thinking)",
        1035: "Claude Sonnet 4.6 (Thinking)",
        1071: "Gemini 3.6 Flash (High)",
        1132: "Gemini 3.5 Flash (High)",
        1298: "Gemini 3.7 Flash",
        1318: "Gemini 3.8 Flash (High)",
        1319: "Gemini 3.8 Flash (Medium)",
        1320: "Gemini 3.8 Flash",
        1401: "Claude Opus 5.5 (Medium)",
        1402: "Claude Opus 5.5 (High)",
        1417: "Gemini 4 Argon (High)",
        1418: "Gemini 4 Argon (Medium)",
        1419: "Gemini 4 Argon (Low)",
        1427: "Gemini 4 Carbon (High)",
        1437: "Gemini 4 Carbon (Medium)",
        1525: "Gemini 4 Hydrogen (High)",
        1526: "Gemini 4 Hydrogen (Medium)",
        1527: "Gemini 4 Hydrogen (Low)",
        1528: "Gemini 4 Hydrogen (XHigh)",
        1530: "Gemini 4 Hydrogen (High)",
        1531: "Gemini 4 Hydrogen (XHigh)",
        1532: "Gemini 4 Neon (High)",
        1533: "Gemini 4 Neon (Medium)",
        1535: "Gemini 4 Neon (XHigh)",
        1537: "Orchestrator (Neon)",
        1667: "Orchestrator (Carbon)",
        1668: "Orchestrator (Argon)",
        1669: "Gemini 4 Hydrogen (Orchestrator)",
    ]

    private enum WireVal {
        case varint(UInt64)
        case bytes(Data)
    }

    private static func decodeProtoFields(_ data: Data) -> [Int: [WireVal]]? {
        var result: [Int: [WireVal]] = [:]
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
                result[fieldNumber, default: []].append(.bytes(data.subdata(in: start..<(start + len))))
                offset += len
            case 5:
                guard offset + 4 <= count else { return nil }
                offset += 4
            default:
                return nil
            }
        }
        return result
    }

    private static func firstProtoInt(_ fields: [Int: [WireVal]], _ number: Int) -> Int? {
        guard case let .varint(raw)? = fields[number]?.first else { return nil }
        let signed = Int64(bitPattern: raw)
        guard signed >= 0, signed <= Int64(Int.max) else { return nil }
        return Int(signed)
    }

    private static func firstProtoBytes(_ fields: [Int: [WireVal]], _ number: Int) -> Data? {
        guard case let .bytes(raw)? = fields[number]?.first else { return nil }
        return raw
    }

    private static func firstProtoString(_ fields: [Int: [WireVal]], _ number: Int) -> String? {
        guard let bytes = firstProtoBytes(fields, number), !bytes.isEmpty else { return nil }
        return String(data: bytes, encoding: .utf8)
    }

    private static func decodeProtoMillis(_ data: Data?) -> Double? {
        guard let data, !data.isEmpty, let f = decodeProtoFields(data) else { return nil }
        let sec = Double(firstProtoInt(f, 1) ?? 0)
        let nanos = Double(firstProtoInt(f, 2) ?? 0)
        let ms = sec * 1000.0 + nanos / 1_000_000.0
        return ms.isFinite && ms > 0 ? ms : nil
    }

    /// 仅从 Antigravity `steps.metadata` 解码纯时间戳（毫秒），绝不读取 `step_payload` 对话内容。
    static func decodeAntigravityStepTimestampMs(_ data: Data) -> Double? {
        guard !data.isEmpty, data.count <= 65_536, let f = decodeProtoFields(data) else { return nil }
        for field in [7, 8, 6, 32, 1] {
            if let ms = decodeProtoMillis(firstProtoBytes(f, field)), ms > 1_577_836_800_000 {
                return ms
            }
        }
        return nil
    }

    struct AntigravityDetailedGeneration: Equatable {
        let modelName: String
        let inputTokens: Int
        let cacheReadTokens: Int
        let outputTokens: Int
        let thinkingTokens: Int
        let ttftMs: Double?
        let streamingMs: Double?
        let stepIndices: [Int]
        let retries: Int
        let errorText: String?
        let retryErrors: [String]
    }

    static func decodeAntigravityGeneration(_ data: Data, extraModelEnums: [Int: String] = [:]) -> AntigravityDetailedGeneration? {
        guard !data.isEmpty, data.count <= 262_144,
              let root = decodeProtoFields(data) else { return nil }
        let chat = firstProtoBytes(root, 1).flatMap(decodeProtoFields) ?? [:]
        let usage = firstProtoBytes(chat, 4).flatMap(decodeProtoFields) ?? [:]

        let inputTokens = firstProtoInt(usage, 2) ?? 0
        let outputTokens = firstProtoInt(usage, 3) ?? 0
        let cacheReadTokens = firstProtoInt(usage, 5) ?? 0
        let thinkingTokens = firstProtoInt(usage, 9) ?? 0
        let errorText = UsageSanitizer.shortText(firstProtoString(root, 5))
        let retries = firstProtoInt(chat, 14) ?? 0

        var retryErrors: [String] = []
        if let retryEntries = chat[17] {
            for item in retryEntries {
                if case let .bytes(raw) = item,
                   let f = decodeProtoFields(raw),
                   let msg = UsageSanitizer.shortText(firstProtoString(f, 3)) {
                    retryErrors.append(msg)
                }
            }
        }

        let modelEnum = firstProtoInt(chat, 3) ?? 0
        let modelName = firstProtoString(chat, 21)
            ?? firstProtoString(chat, 19)
            ?? extraModelEnums[modelEnum]
            ?? knownAgyModelEnums[modelEnum]
            ?? (modelEnum > 0 ? "Antigravity Model #\(modelEnum)" : "")

        guard inputTokens > 0 || outputTokens > 0 || cacheReadTokens > 0 || errorText != nil || !retryErrors.isEmpty else {
            return nil
        }

        var stepIndices: [Int] = []
        if let rawSteps = root[2] {
            for entry in rawSteps {
                switch entry {
                case .varint(let v):
                    if v <= UInt64(Int.max) { stepIndices.append(Int(v)) }
                case .bytes(let packed):
                    var off = 0
                    while off < packed.count {
                        var val: UInt64 = 0
                        var shift: UInt64 = 0
                        while off < packed.count && shift < 70 {
                            let b = packed[packed.startIndex + off]
                            off += 1
                            val |= UInt64(b & 0x7F) << shift
                            if (b & 0x80) == 0 { break }
                            shift += 7
                        }
                        if val <= UInt64(Int.max) { stepIndices.append(Int(val)) }
                    }
                }
            }
        }

        let ttftMs = decodeProtoMillis(firstProtoBytes(chat, 11))
        let streamingMs = decodeProtoMillis(firstProtoBytes(chat, 12))

        return AntigravityDetailedGeneration(
            modelName: modelName.isEmpty ? "Gemini / Antigravity" : modelName,
            inputTokens: inputTokens,
            cacheReadTokens: cacheReadTokens,
            outputTokens: outputTokens,
            thinkingTokens: thinkingTokens,
            ttftMs: ttftMs,
            streamingMs: streamingMs,
            stepIndices: stepIndices,
            retries: retries,
            errorText: errorText,
            retryErrors: retryErrors
        )
    }
}

// MARK: - 持久化存储（三层定价表 + 远端公开目录缓存 + 本地被动额度历史）

enum PricingSyncState: Equatable, Sendable {
    case idle
    case syncing
    case synced(ruleCount: Int, sources: [String], at: Date)
    case failed(String)
}

final class UsagePricingStore {
    let fileURL: URL
    let remoteCacheURL: URL

    init(
        fileURL: URL = UsagePricingStore.defaultFileURL(),
        remoteCacheURL: URL? = nil
    ) {
        self.fileURL = fileURL
        self.remoteCacheURL = remoteCacheURL
            ?? fileURL.deletingLastPathComponent().appendingPathComponent("usage-pricing-remote.json", isDirectory: false)
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("HaloDock/usage-pricing.json", isDirectory: false)
    }

    func loadRemoteCache() -> RemotePricingCatalogCache? {
        guard let data = try? Data(contentsOf: remoteCacheURL),
              let cache = try? JSONDecoder().decode(RemotePricingCatalogCache.self, from: data) else {
            return nil
        }
        return cache
    }

    @discardableResult
    func saveRemoteCache(_ cache: RemotePricingCatalogCache) -> Bool {
        writeAtomicJSON(cache, to: remoteCacheURL)
    }

    func loadUserOverrides() -> [ModelPriceRule] {
        guard let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode([ModelPriceRule].self, from: data),
              !saved.isEmpty else {
            return []
        }
        return PricingCatalogParser.extractUserOverrides(from: saved, currentDefaults: ModelPriceRule.defaultRules)
    }

    func load() -> [ModelPriceRule] {
        let remoteRules = loadRemoteCache()?.rules ?? []
        let userOverrides = loadUserOverrides()
        return PricingCatalogParser.mergeAllLayers(
            builtin: ModelPriceRule.defaultRules,
            remote: remoteRules,
            userOverrides: userOverrides
        )
    }

    @discardableResult
    func save(_ rules: [ModelPriceRule]) -> Bool {
        // 仅持久化用户新增（isCustom）与手动修改过（isUserOverride 或偏离内置+远端基线）的规则，
        // 避免未改动的内置/远端规则被历史文件锁死而无法随新版或公开同步更新。
        let baseRules = PricingCatalogParser.mergeAllLayers(
            builtin: ModelPriceRule.defaultRules,
            remote: loadRemoteCache()?.rules ?? [],
            userOverrides: []
        )
        let baseByID = Dictionary(uniqueKeysWithValues: baseRules.map { ($0.id.lowercased(), $0) })
        var overrides: [ModelPriceRule] = []
        for rule in rules {
            let k = rule.id.lowercased()
            if rule.isCustom {
                var item = rule
                item.source = .custom
                overrides.append(item)
            } else if rule.isUserOverride {
                overrides.append(rule)
            } else if let base = baseByID[k] {
                if !rule.matchesPrices((base.inputPerMillion, base.cachedInputPerMillion, base.cacheWritePerMillion, base.outputPerMillion)) {
                    var edited = rule
                    edited.isUserOverride = true
                    overrides.append(edited)
                }
            }
        }
        return writeAtomicJSON(overrides, to: fileURL)
    }

    @discardableResult
    func resetToDefaults() -> [ModelPriceRule] {
        _ = writeAtomicJSON([ModelPriceRule](), to: fileURL)
        return load()
    }

    private func writeAtomicJSON<T: Encodable>(_ value: T, to url: URL) -> Bool {
        do {
            let dir = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(value)
            let tmp = dir.appendingPathComponent(url.lastPathComponent + ".tmp")
            try data.write(to: tmp, options: .atomic)
            _ = try? FileManager.default.replaceItemAt(url, withItemAt: tmp)
            if !FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.moveItem(at: tmp, to: url)
            }
            return true
        } catch {
            return false
        }
    }
}

final class QuotaHistoryStore {
    let fileURL: URL
    private let maxAgeSeconds: TimeInterval = 30 * 86_400
    private let maxPoints = 4000
    private let dedupeWindowMs: Int64 = 10 * 60 * 1000
    private let lock = NSLock()
    private var points: [QuotaHistoryPoint] = []
    private var loaded = false

    init(fileURL: URL = QuotaHistoryStore.defaultFileURL()) {
        self.fileURL = fileURL
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("HaloDock/quota-history.jsonl", isDirectory: false)
    }

    func loadAll(now: Date = Date()) -> [QuotaHistoryPoint] {
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked(now: now)
        return points
    }

    @discardableResult
    func record(snapshots: [PulseAppID: AppQuotaSnapshot], now: Date = Date()) -> [QuotaHistoryPoint] {
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked(now: now)

        let nowMs = Int64((now.timeIntervalSince1970 * 1000.0).rounded())
        var appended: [QuotaHistoryPoint] = []

        for (appID, snap) in snapshots where snap.quotaState == .ready && !snap.windows.isEmpty {
            for win in snap.windows {
                let roundedPct = (win.remainingPercent * 10.0).rounded() / 10.0
                let lastSame = points.last(where: { $0.appID == appID.rawValue && $0.windowID == win.id })
                if let lastSame,
                   lastSame.remaining == win.remaining,
                   abs(lastSame.effectiveRemainingPercent - roundedPct) < 0.05,
                   (nowMs - lastSame.timestampMs) < dedupeWindowMs {
                    continue
                }
                let pt = QuotaHistoryPoint(
                    timestampMs: nowMs,
                    appID: appID.rawValue,
                    windowID: win.id,
                    windowLabel: win.label,
                    remaining: win.remaining,
                    remainingPercent: roundedPct,
                    resetsAtMs: win.reset.map { Int64(($0.timeIntervalSince1970 * 1000.0).rounded()) }
                )
                points.append(pt)
                appended.append(pt)
            }
        }

        if !appended.isEmpty {
            pruneLocked(now: now)
            persistLocked(appended: appended)
        }
        return points
    }

    private func ensureLoadedLocked(now: Date) {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return }
        let decoder = JSONDecoder()
        var parsed: [QuotaHistoryPoint] = []
        for line in data.split(separator: 10, omittingEmptySubsequences: true) {
            if let pt = try? decoder.decode(QuotaHistoryPoint.self, from: Data(line)) {
                parsed.append(pt)
            }
        }
        points = parsed
        pruneLocked(now: now)
    }

    private func pruneLocked(now: Date) {
        let cutoffMs = Int64((now.addingTimeInterval(-maxAgeSeconds).timeIntervalSince1970 * 1000.0).rounded())
        points.removeAll { $0.timestampMs < cutoffMs }
        if points.count > maxPoints {
            points = Array(points.suffix(maxPoints))
        }
    }

    private func persistLocked(appended: [QuotaHistoryPoint]) {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            if points.count >= maxPoints - 20 || !FileManager.default.fileExists(atPath: fileURL.path) {
                var out = Data()
                for pt in points {
                    if let line = try? encoder.encode(pt) {
                        out.append(line)
                        out.append(10)
                    }
                }
                try out.write(to: fileURL, options: .atomic)
            } else {
                var chunk = Data()
                for pt in appended {
                    if let line = try? encoder.encode(pt) {
                        chunk.append(line)
                        chunk.append(10)
                    }
                }
                let handle = try FileHandle(forWritingTo: fileURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: chunk)
            }
        } catch {
            // 历史记录属于增强项，写入失败不影响主流程。
        }
    }
}

/// 长期持久化每日「预估周额度」记录（保留 365 天，跨 30 天原始日志轮转仍可对比额度是否被调整/削减）。
final class DailyWeeklyQuotaStore {
    let fileURL: URL
    private let maxAgeDays: Int = 365
    private let maxRecords: Int = 2000
    private let lock = NSLock()
    private var records: [DailyWeeklyQuotaRecord] = []
    private var loaded = false

    init(fileURL: URL = DailyWeeklyQuotaStore.defaultFileURL()) {
        self.fileURL = fileURL
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent("HaloDock/daily-weekly-quota.json", isDirectory: false)
    }

    func loadAll(now: Date = Date()) -> [DailyWeeklyQuotaRecord] {
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked(now: now)
        return records
    }

    @discardableResult
    func upsert(_ incoming: [DailyWeeklyQuotaRecord], now: Date = Date()) -> [DailyWeeklyQuotaRecord] {
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked(now: now)
        guard !incoming.isEmpty else { return records }
        var merged = UsageBillingAggregator.mergeDailyWeeklyRecords(existing: records, incoming: incoming)
        prune(&merged, now: now)
        if merged != records {
            records = merged
            persistLocked()
        }
        return records
    }

    @discardableResult
    func reconcile(
        liveIncoming: [DailyWeeklyQuotaRecord],
        backfillIncoming: [DailyWeeklyQuotaRecord],
        quotaHistory: [QuotaHistoryPoint],
        earliestAppLogByApp: [PulseAppID: Date],
        requestsByApp: [PulseAppID: [UsageRequestEvent]] = [:],
        rules: [ModelPriceRule] = ModelPriceRule.defaultRules,
        now: Date = Date()
    ) -> [DailyWeeklyQuotaRecord] {
        lock.lock()
        defer { lock.unlock() }
        ensureLoadedLocked(now: now)
        var merged = UsageBillingAggregator.reconcileDailyWeeklyRecords(
            existing: records,
            liveIncoming: liveIncoming,
            backfillIncoming: backfillIncoming,
            quotaHistory: quotaHistory,
            earliestAppLogByApp: earliestAppLogByApp,
            requestsByApp: requestsByApp,
            rules: rules
        )
        prune(&merged, now: now)
        if merged != records {
            records = merged
            persistLocked()
        }
        return records
    }

    private func ensureLoadedLocked(now: Date) {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([DailyWeeklyQuotaRecord].self, from: data) else {
            return
        }
        var cleaned = decoded
        prune(&cleaned, now: now)
        records = cleaned
    }

    private func prune(_ list: inout [DailyWeeklyQuotaRecord], now: Date) {
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -maxAgeDays, to: now) ?? now.addingTimeInterval(-Double(maxAgeDays) * 86_400)
        let cutoffKey = UsageBillingAggregator.dayKey(for: cutoffDate)
        list.removeAll { $0.dateKey < cutoffKey }
        list.sort { lhs, rhs in
            if lhs.dateKey != rhs.dateKey { return lhs.dateKey < rhs.dateKey }
            return lhs.seriesKey < rhs.seriesKey
        }
        if list.count > maxRecords {
            list = Array(list.suffix(maxRecords))
        }
    }

    private func persistLocked() {
        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(records)
            let tmp = dir.appendingPathComponent(fileURL.lastPathComponent + ".tmp")
            try data.write(to: tmp, options: .atomic)
            _ = try? FileManager.default.replaceItemAt(fileURL, withItemAt: tmp)
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.moveItem(at: tmp, to: fileURL)
            }
        } catch {
            // 每日周额度记录属于增强项，写入失败不影响主流程。
        }
    }
}

// MARK: - 增量本地多 AI 遥测扫描协调器（零新增网络请求）

final class UsageBillingCollector: @unchecked Sendable {
    private struct FileCacheEntry {
        let stamp: String
        let output: UsageLogParsers.ParsedFileOutput
    }

    private let home: URL
    private let pricingStore: UsagePricingStore
    private let historyStore: QuotaHistoryStore
    private let dailyWeeklyStore: DailyWeeklyQuotaStore
    private let queue = DispatchQueue(label: "io.github.yueyuyu.halodock.usage-billing", qos: .utility)
    private let lock = NSLock()
    private var fileCache: [String: FileCacheEntry] = [:]
    private var codexLogCache: (stamp: String, errors: [UsageErrorEvent]) = ("", [])
    private var rules: [ModelPriceRule]
    private var remoteCache: RemotePricingCatalogCache?
    private var scanning = false
    private var syncingRemote = false
    private let onUpdate: @Sendable (UsageBillingSnapshot) -> Void

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        pricingStore: UsagePricingStore = UsagePricingStore(),
        historyStore: QuotaHistoryStore = QuotaHistoryStore(),
        dailyWeeklyStore: DailyWeeklyQuotaStore = DailyWeeklyQuotaStore(),
        onUpdate: @escaping @Sendable (UsageBillingSnapshot) -> Void
    ) {
        self.home = home
        self.pricingStore = pricingStore
        self.historyStore = historyStore
        self.dailyWeeklyStore = dailyWeeklyStore
        self.remoteCache = pricingStore.loadRemoteCache()
        self.rules = pricingStore.load()
        self.onUpdate = onUpdate
    }

    func currentRules() -> [ModelPriceRule] {
        lock.lock()
        defer { lock.unlock() }
        return rules
    }

    func currentRemoteCache() -> RemotePricingCatalogCache? {
        lock.lock()
        defer { lock.unlock() }
        return remoteCache
    }

    func updatePricingRules(_ next: [ModelPriceRule], quotaSnapshots: [PulseAppID: AppQuotaSnapshot] = [:]) {
        _ = pricingStore.save(next)
        let merged = pricingStore.load()
        lock.lock()
        rules = merged
        lock.unlock()
        refreshAsync(quotaSnapshots: quotaSnapshots, force: true)
    }

    func revertPricingRuleOverride(id: String, quotaSnapshots: [PulseAppID: AppQuotaSnapshot] = [:]) {
        let filtered = pricingStore.loadUserOverrides().filter { $0.id.lowercased() != id.lowercased() }
        _ = pricingStore.save(filtered)
        let merged = pricingStore.load()
        lock.lock()
        rules = merged
        lock.unlock()
        refreshAsync(quotaSnapshots: quotaSnapshots, force: true)
    }

    func resetPricingRules(quotaSnapshots: [PulseAppID: AppQuotaSnapshot] = [:]) {
        let defaults = pricingStore.resetToDefaults()
        lock.lock()
        rules = defaults
        lock.unlock()
        refreshAsync(quotaSnapshots: quotaSnapshots, force: true)
    }

    /// 拉取公开只读价目目录（HaloDock 仓库 pricing-catalog.json + OpenRouter 公开 /api/v1/models），绝不上传本地数据。
    func syncPublicPricingCatalog(
        quotaSnapshots: [PulseAppID: AppQuotaSnapshot] = [:],
        completion: @escaping @Sendable (PricingSyncState) -> Void
    ) {
        lock.lock()
        if syncingRemote {
            lock.unlock()
            return
        }
        syncingRemote = true
        lock.unlock()

        completion(.syncing)

        final class SyncAccumulator: @unchecked Sendable {
            private let boxLock = NSLock()
            private(set) var curatedRules: [ModelPriceRule] = []
            private(set) var curatedEnums: [Int: String] = [:]
            private(set) var openRouterRules: [ModelPriceRule] = []
            private(set) var sources: [String] = []
            private(set) var errors: [String] = []

            func setCurated(_ rules: [ModelPriceRule], enums: [Int: String]) {
                boxLock.lock()
                curatedRules = rules
                curatedEnums = enums
                sources.append("HaloDock 公开价目")
                boxLock.unlock()
            }

            func setOpenRouter(_ rules: [ModelPriceRule]) {
                boxLock.lock()
                openRouterRules = rules
                sources.append("OpenRouter 公开目录")
                boxLock.unlock()
            }

            func appendError(_ msg: String) {
                boxLock.lock()
                errors.append(msg)
                boxLock.unlock()
            }

            func snapshot() -> (curated: [ModelPriceRule], enums: [Int: String], openRouter: [ModelPriceRule], sources: [String], errors: [String]) {
                boxLock.lock()
                defer { boxLock.unlock() }
                return (curatedRules, curatedEnums, openRouterRules, sources, errors)
            }
        }

        let group = DispatchGroup()
        let acc = SyncAccumulator()

        func fetchURL(_ url: URL, timeout: TimeInterval, handle: @escaping @Sendable (Data) -> Void, onError: @escaping @Sendable (String) -> Void) {
            group.enter()
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
            req.setValue("HaloDock/pricing-sync", forHTTPHeaderField: "User-Agent")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            URLSession.shared.dataTask(with: req) { data, response, err in
                defer { group.leave() }
                if let err {
                    onError(err.localizedDescription)
                    return
                }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    onError("HTTP \(http.statusCode)")
                    return
                }
                guard let data, !data.isEmpty else {
                    onError("空响应")
                    return
                }
                handle(data)
            }.resume()
        }

        fetchURL(PricingCatalogParser.curatedCatalogURL, timeout: 10) { data in
            if let parsed = PricingCatalogParser.parseCuratedCatalog(data) {
                acc.setCurated(parsed.rules, enums: parsed.agyEnums)
            } else {
                acc.appendError("HaloDock 目录解析失败")
            }
        } onError: { msg in
            acc.appendError("HaloDock: \(msg)")
        }

        fetchURL(PricingCatalogParser.openRouterModelsURL, timeout: 12) { data in
            if let parsed = PricingCatalogParser.parseOpenRouterModels(data) {
                acc.setOpenRouter(parsed)
            } else {
                acc.appendError("OpenRouter 目录解析失败")
            }
        } onError: { msg in
            acc.appendError("OpenRouter: \(msg)")
        }

        group.notify(queue: queue) { [weak self] in
            guard let self else { return }
            let result = acc.snapshot()
            let mergedRemote = PricingCatalogParser.mergeRemoteCatalogs(curated: result.curated, openRouter: result.openRouter)
            if mergedRemote.isEmpty {
                self.lock.lock()
                self.syncingRemote = false
                self.lock.unlock()
                let reason = result.errors.first ?? "无法连接公开价目源，已继续使用本地价目"
                completion(.failed(reason))
                return
            }

            let now = Date()
            let cache = RemotePricingCatalogCache(
                syncedAtMs: Int64((now.timeIntervalSince1970 * 1000.0).rounded()),
                sources: result.sources,
                rules: mergedRemote,
                agyModelEnums: result.enums
            )
            _ = self.pricingStore.saveRemoteCache(cache)
            let mergedActive = self.pricingStore.load()

            self.lock.lock()
            let enumsChanged = self.remoteCache?.agyModelEnums != result.enums
            self.remoteCache = cache
            self.rules = mergedActive
            if enumsChanged {
                self.fileCache.removeAll(keepingCapacity: true)
            }
            self.syncingRemote = false
            self.lock.unlock()

            completion(.synced(ruleCount: mergedRemote.count, sources: result.sources, at: now))
            self.refreshAsync(quotaSnapshots: quotaSnapshots, force: true)
        }
    }

    func recordQuotaSnapshots(_ snapshots: [PulseAppID: AppQuotaSnapshot]) {
        queue.async { [weak self] in
            guard let self else { return }
            _ = self.historyStore.record(snapshots: snapshots)
        }
    }

    func refreshAsync(quotaSnapshots: [PulseAppID: AppQuotaSnapshot] = [:], force: Bool = false) {
        queue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            if self.scanning && !force {
                self.lock.unlock()
                return
            }
            self.scanning = true
            let activeRules = self.rules
            self.lock.unlock()

            let snapshot = self.scanAll(quotaSnapshots: quotaSnapshots, rules: activeRules)

            self.lock.lock()
            self.scanning = false
            self.lock.unlock()

            self.onUpdate(snapshot)
        }
    }

    /// 同步扫描入口（也供单元测试使用，绝不发任何网络请求）。
    func scanAll(quotaSnapshots: [PulseAppID: AppQuotaSnapshot] = [:], rules: [ModelPriceRule]? = nil, now: Date = Date()) -> UsageBillingSnapshot {
        let activeRules = rules ?? currentRules()
        // 向前扫描 38 天，确保近 30 天内任意一日的 7 天周周期回填都拥有完整日志覆盖
        let cutoff = now.addingTimeInterval(-38 * 86_400)

        var allRequests: [UsageRequestEvent] = []
        var allErrors: [UsageErrorEvent] = []
        var detectedPlans: [PulseAppID: String] = [:]

        // 1. Codex 本地只读 JSONL + 只读运行告警 SQLite
        let codex = scanCodex(cutoff: cutoff)
        allRequests.append(contentsOf: codex.requests)
        allErrors.append(contentsOf: codex.errors)
        if let plan = codex.plan { detectedPlans[.codex] = plan }

        // 2. Antigravity 本地只读 conversations/*.db（仅 gen_metadata 与 steps.metadata 时间戳）
        let agy = scanAntigravity(cutoff: cutoff)
        allRequests.append(contentsOf: agy.requests)
        allErrors.append(contentsOf: agy.errors)

        // 3. Claude Code 可选本地只读 JSONL（~/.claude/projects）
        let claude = scanClaudeLocal(cutoff: cutoff)
        allRequests.append(contentsOf: claude.requests)
        allErrors.append(contentsOf: claude.errors)

        // 4. 被动记录并读取多 AI 额度快照历史
        let history = quotaSnapshots.isEmpty
            ? historyStore.loadAll(now: now)
            : historyStore.record(snapshots: quotaSnapshots, now: now)

        allRequests.sort { $0.timestamp > $1.timestamp }
        allErrors.sort { $0.timestamp > $1.timestamp }

        // 裁剪超长列表保持内存可控（完整保留近期最新 60,000 条请求 / 600 条错误）
        if allRequests.count > 60_000 { allRequests = Array(allRequests.prefix(60_000)) }
        if allErrors.count > 600 { allErrors = Array(allErrors.prefix(600)) }

        // 5. 提取当日实时预估周额度 + 从已有本地历史回填缺失过去日期，并持久化到 365 天记录库
        let pricedRequests = allRequests.map { $0.withPrecomputedCosts(rules: activeRules) }
        var reqsByApp: [PulseAppID: [UsageRequestEvent]] = [:]
        var earliestAppLogByApp: [PulseAppID: Date] = [:]
        for r in pricedRequests {
            reqsByApp[r.appID, default: []].append(r)
            if let cur = earliestAppLogByApp[r.appID] {
                if r.timestamp < cur { earliestAppLogByApp[r.appID] = r.timestamp }
            } else {
                earliestAppLogByApp[r.appID] = r.timestamp
            }
        }
        let tempBase = UsageBillingSnapshot(
            updatedAt: now,
            isScanning: false,
            requests: pricedRequests,
            errors: allErrors,
            quotaHistory: history,
            detectedPlans: detectedPlans,
            pricingRules: activeRules,
            requestsByApp: reqsByApp
        )
        let liveSummaries = UsageBillingAggregator.buildAppSummaries(
            snapshot: tempBase,
            quotaSnapshots: quotaSnapshots,
            appOrder: PulseAppID.allCases,
            timeRange: .sevenDays,
            now: now
        )
        let liveAttributions = liveSummaries.flatMap(\.windowAttributions)
        let liveDailyRecords = UsageBillingAggregator.extractLiveDailyWeeklyRecords(
            attributions: liveAttributions,
            detectedPlans: detectedPlans,
            earliestAppLogByApp: earliestAppLogByApp,
            quotaHistory: history,
            now: now
        )
        let rawExistingDaily = dailyWeeklyStore.loadAll(now: now)
        let enrichedExistingLives = UsageBillingAggregator.enrichLiveRecordsMissingSlices(
            existing: rawExistingDaily,
            requestsByApp: reqsByApp,
            earliestAppLogByApp: earliestAppLogByApp,
            quotaHistory: history,
            rules: activeRules
        ).filter { $0.sampleSource == "live" && !$0.modelSlices.isEmpty }
        let combinedLiveIncoming = UsageBillingAggregator.mergeDailyWeeklyRecords(
            existing: enrichedExistingLives,
            incoming: liveDailyRecords
        )
        let backfilledDaily = UsageBillingAggregator.backfillDailyWeeklyRecords(
            quotaHistory: history,
            requests: pricedRequests,
            rules: activeRules,
            detectedPlans: detectedPlans,
            existingPersisted: UsageBillingAggregator.mergeDailyWeeklyRecords(existing: rawExistingDaily, incoming: combinedLiveIncoming),
            logHorizonStart: cutoff,
            now: now
        )
        let persistedDaily = dailyWeeklyStore.reconcile(
            liveIncoming: combinedLiveIncoming,
            backfillIncoming: backfilledDaily,
            quotaHistory: history,
            earliestAppLogByApp: earliestAppLogByApp,
            requestsByApp: reqsByApp,
            rules: activeRules,
            now: now
        )

        let cacheSnap = currentRemoteCache()
        return UsageBillingAggregator.precomputeSnapshot(
            requests: pricedRequests,
            errors: allErrors,
            quotaHistory: history,
            dailyWeeklyRecords: persistedDaily,
            detectedPlans: detectedPlans,
            pricingRules: activeRules,
            quotaSnapshots: quotaSnapshots,
            remoteSyncedAt: cacheSnap?.syncedAt,
            remoteRuleCount: cacheSnap?.rules.count ?? 0,
            remoteSources: cacheSnap?.sources ?? [],
            now: now
        )
    }

    // MARK: - Codex 只读扫描

    private func scanCodex(cutoff: Date) -> (requests: [UsageRequestEvent], errors: [UsageErrorEvent], plan: String?) {
        let codexRoot = home.appendingPathComponent(".codex", isDirectory: true)
        let dirs = [
            codexRoot.appendingPathComponent("sessions", isDirectory: true),
            codexRoot.appendingPathComponent("archived_sessions", isDirectory: true),
        ]

        let candidates = recentFiles(in: dirs, pathExtension: "jsonl", cutoff: cutoff, limit: 120)
        var requests: [UsageRequestEvent] = []
        var errors: [UsageErrorEvent] = []
        var plan: String? = nil

        for file in candidates {
            let output = cachedParse(url: file.url, stamp: file.stamp) {
                guard let data = try? Data(contentsOf: file.url, options: [.mappedIfSafe]) else {
                    return UsageLogParsers.ParsedFileOutput(requests: [], errors: [], detectedPlan: nil)
                }
                return UsageLogParsers.parseCodexJSONL(data: data, fileKey: file.url.lastPathComponent)
            }
            requests.append(contentsOf: output.requests)
            errors.append(contentsOf: output.errors)
            if plan == nil, let p = output.detectedPlan { plan = p }
        }

        // 只读扫描 logs_2.sqlite 中的 ERROR/WARN 元信息（不读 feedback_log_body 正文）
        let dbURL = codexRoot.appendingPathComponent("logs_2.sqlite")
        errors.append(contentsOf: readCodexLogErrors(dbURL: dbURL, cutoff: cutoff))
        return (requests, errors, plan)
    }

    private func readCodexLogErrors(dbURL: URL, cutoff: Date) -> [UsageErrorEvent] {
        #if canImport(SQLite3)
        let dbMeta = fileMeta(dbURL)
        guard dbMeta.size > 0 else { return [] }
        let walMeta = fileMeta(URL(fileURLWithPath: dbURL.path + "-wal"))
        let stamp = "\(dbMeta.mtime):\(dbMeta.size):\(walMeta.mtime):\(walMeta.size)"

        lock.lock()
        if codexLogCache.stamp == stamp {
            let cached = codexLogCache.errors
            lock.unlock()
            return cached
        }
        lock.unlock()

        guard let opened = Self.openSQLiteReadOnly(at: dbURL) else {
            return []
        }
        let db = opened.db
        defer {
            sqlite3_close(db)
            if let dir = opened.cleanupDir {
                try? FileManager.default.removeItem(at: dir)
            }
        }
        sqlite3_busy_timeout(db, 250)
        sqlite3_exec(db, "PRAGMA query_only = ON;", nil, nil, nil)

        let cutoffSec = Int64(cutoff.timeIntervalSince1970)
        let sql = "SELECT id, ts, level, target FROM logs WHERE level IN ('ERROR','WARN') AND ts >= ? ORDER BY ts DESC LIMIT 120;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_int64(stmt, 1, cutoffSec)

        var list: [UsageErrorEvent] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let id = sqlite3_column_int64(stmt, 0)
            let tsSec = sqlite3_column_int64(stmt, 1)
            let level = sqlite3_column_text(stmt, 2).map { String(cString: $0) } ?? "WARN"
            let target = sqlite3_column_text(stmt, 3).map { String(cString: $0) } ?? "codex"
            let date = Date(timeIntervalSince1970: TimeInterval(tsSec))
            list.append(UsageErrorEvent(
                id: "codex:log:\(id)",
                appID: .codex,
                timestamp: date,
                source: "运行日志",
                severity: level.uppercased() == "ERROR" ? .error : .warning,
                category: UsageSanitizer.classifyCodexLogTarget(target),
                modelName: nil,
                detail: UsageSanitizer.shortText(target, maxLength: 120) ?? "codex"
            ))
        }

        lock.lock()
        codexLogCache = (stamp, list)
        lock.unlock()
        return list
        #else
        return []
        #endif
    }

    // MARK: - Antigravity 只读扫描

    private func scanAntigravity(cutoff: Date) -> (requests: [UsageRequestEvent], errors: [UsageErrorEvent]) {
        #if canImport(SQLite3)
        let convDir = home.appendingPathComponent(".gemini/antigravity/conversations", isDirectory: true)
        let candidates = recentFiles(in: [convDir], pathExtension: "db", cutoff: cutoff, limit: 400, includeWalInStamp: true)
        var requests: [UsageRequestEvent] = []
        var errors: [UsageErrorEvent] = []

        for file in candidates {
            let output = cachedParse(url: file.url, stamp: file.stamp) {
                self.parseAntigravityDB(dbURL: file.url, fallbackDate: Date(timeIntervalSince1970: file.mtime))
            }
            requests.append(contentsOf: output.requests)
            errors.append(contentsOf: output.errors)
        }
        return (requests, errors)
        #else
        return ([], [])
        #endif
    }

    #if canImport(SQLite3)
    /// 安全只读打开 SQLite 库（兼容无 `-shm` 的 WAL 模式库，绝不向目标目录写入任何 `-shm`/`-wal` 副作用文件）：
    /// 1. 若无活跃 `-wal` 文件（缺失或 0 字节），使用 `file:...?mode=ro&immutable=1` 直接只读打开（解决 WAL 库只读打开报 `SQLITE_CANTOPEN` 漏库问题）；
    /// 2. 若存在非空 `-wal`，先尝试直接 `SQLITE_OPEN_READONLY` 并探活；若因缺少 `-shm` 失败，则将 `.db` 与 `.db-wal` 限额（≤64MB）复制到临时目录后读取并在退出时立即清理。
    static func openSQLiteReadOnly(at dbURL: URL) -> (db: OpaquePointer, cleanupDir: URL?)? {
        let fm = FileManager.default
        let walPath = dbURL.path + "-wal"
        let walSize = (try? fm.attributesOfItem(atPath: walPath)[.size] as? NSNumber)?.uint64Value ?? 0

        if walSize == 0 {
            let encoded = dbURL.absoluteString
            let sep = encoded.contains("?") ? "&" : "?"
            let uri = encoded + sep + "mode=ro&immutable=1"
            var db: OpaquePointer?
            if sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db {
                if probeSQLiteReadable(db) {
                    return (db, nil)
                }
                sqlite3_close(db)
            } else if let db {
                sqlite3_close(db)
            }
        }

        // 存在活跃 WAL 或 immutable 回退：先直接只读打开（宿主进程持有 -shm 时零拷贝成功）
        var directDB: OpaquePointer?
        if sqlite3_open_v2(dbURL.path, &directDB, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let directDB {
            sqlite3_busy_timeout(directDB, 200)
            if probeSQLiteReadable(directDB) {
                return (directDB, nil)
            }
            sqlite3_close(directDB)
        } else if let directDB {
            sqlite3_close(directDB)
        }

        // 最后兜底：有非空 -wal 但缺少 -shm 时，复制到临时沙箱目录读取（绝不污染原目录）
        let dbSize = (try? fm.attributesOfItem(atPath: dbURL.path)[.size] as? NSNumber)?.uint64Value ?? 0
        guard dbSize > 0, dbSize + walSize <= 64 * 1024 * 1024 else { return nil }
        let stageDir = fm.temporaryDirectory.appendingPathComponent("halodock-ro-sqlite-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
            let stagedDB = stageDir.appendingPathComponent("snapshot.db", isDirectory: false)
            try fm.copyItem(at: dbURL, to: stagedDB)
            if walSize > 0, fm.fileExists(atPath: walPath) {
                try? fm.copyItem(atPath: walPath, toPath: stagedDB.path + "-wal")
            }
            var stagedPtr: OpaquePointer?
            if sqlite3_open_v2(stagedDB.path, &stagedPtr, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let stagedPtr {
                sqlite3_busy_timeout(stagedPtr, 200)
                if probeSQLiteReadable(stagedPtr) {
                    return (stagedPtr, stageDir)
                }
                sqlite3_close(stagedPtr)
            } else if let stagedPtr {
                sqlite3_close(stagedPtr)
            }
            try? fm.removeItem(at: stageDir)
        } catch {
            try? fm.removeItem(at: stageDir)
        }
        return nil
    }

    private static func probeSQLiteReadable(_ db: OpaquePointer) -> Bool {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM sqlite_master LIMIT 1;", -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return false
        }
        defer { sqlite3_finalize(stmt) }
        let rc = sqlite3_step(stmt)
        return rc == SQLITE_ROW || rc == SQLITE_DONE
    }

    private func parseAntigravityDB(dbURL: URL, fallbackDate: Date) -> UsageLogParsers.ParsedFileOutput {
        guard let opened = Self.openSQLiteReadOnly(at: dbURL) else {
            return UsageLogParsers.ParsedFileOutput(requests: [], errors: [], detectedPlan: nil)
        }
        let db = opened.db
        defer {
            sqlite3_close(db)
            if let dir = opened.cleanupDir {
                try? FileManager.default.removeItem(at: dir)
            }
        }
        sqlite3_busy_timeout(db, 200)
        sqlite3_exec(db, "PRAGMA query_only = ON;", nil, nil, nil)

        // 1. 仅从 steps.metadata 读取纯时间戳（不读 step_payload）
        var stepTimesMs: [Int: Double] = [:]
        var stepStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT idx, metadata FROM steps ORDER BY idx;", -1, &stepStmt, nil) == SQLITE_OK, let stepStmt {
            defer { sqlite3_finalize(stepStmt) }
            while sqlite3_step(stepStmt) == SQLITE_ROW {
                let idx = Int(sqlite3_column_int64(stepStmt, 0))
                if let ptr = sqlite3_column_blob(stepStmt, 1) {
                    let len = Int(sqlite3_column_bytes(stepStmt, 1))
                    if len > 0 && len <= 65_536 {
                        let blob = Data(bytes: ptr, count: len)
                        if let ms = UsageLogParsers.decodeAntigravityStepTimestampMs(blob) {
                            stepTimesMs[idx] = ms
                        }
                    }
                }
            }
        }

        // 2. 仅从 gen_metadata 读取纯数值与状态字段
        var requests: [UsageRequestEvent] = []
        var errors: [UsageErrorEvent] = []
        let convKey = dbURL.deletingPathExtension().lastPathComponent
        var genStmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT idx, data FROM gen_metadata ORDER BY idx;", -1, &genStmt, nil) == SQLITE_OK, let genStmt {
            defer { sqlite3_finalize(genStmt) }
            while sqlite3_step(genStmt) == SQLITE_ROW {
                let idx = Int(sqlite3_column_int64(genStmt, 0))
                guard let ptr = sqlite3_column_blob(genStmt, 1) else { continue }
                let len = Int(sqlite3_column_bytes(genStmt, 1))
                guard len > 0 && len <= 262_144 else { continue }
                let blob = Data(bytes: ptr, count: len)
                let extraEnums = currentRemoteCache()?.agyModelEnums ?? [:]
                guard let g = UsageLogParsers.decodeAntigravityGeneration(blob, extraModelEnums: extraEnums) else { continue }

                var resolvedDate = fallbackDate
                for stepIdx in g.stepIndices.reversed() {
                    if let ms = stepTimesMs[stepIdx] {
                        resolvedDate = Date(timeIntervalSince1970: ms / 1000.0)
                        break
                    }
                }

                let totalDurationMs: Double? = (g.ttftMs != nil && g.streamingMs != nil)
                    ? (g.ttftMs! + g.streamingMs!)
                    : (g.streamingMs ?? g.ttftMs)
                let speed = AntigravityTelemetryParser.resolveSpeed(
                    outputTokens: g.outputTokens,
                    ttftMs: g.ttftMs,
                    streamingMs: g.streamingMs,
                    durationMs: totalDurationMs
                )

                if g.inputTokens > 0 || g.cacheReadTokens > 0 || g.outputTokens > 0 || g.errorText != nil {
                    requests.append(UsageRequestEvent(
                        id: "agy:\(convKey):\(idx)",
                        appID: .antigravity,
                        timestamp: resolvedDate,
                        modelName: g.modelName,
                        projectLabel: nil,
                        uncachedInputTokens: g.inputTokens,
                        cachedInputTokens: g.cacheReadTokens,
                        cacheWriteTokens: 0,
                        outputTokens: g.outputTokens,
                        reasoningTokens: g.thinkingTokens,
                        durationSeconds: speed?.durationSec ?? totalDurationMs.map { $0 / 1000.0 },
                        tokensPerSecond: speed?.tps,
                        status: g.errorText != nil ? .error : .success,
                        retries: g.retries,
                        errorSummary: g.errorText
                    ))
                }

                if let err = g.errorText {
                    errors.append(UsageErrorEvent(
                        id: "agy:err:\(convKey):\(idx)",
                        appID: .antigravity,
                        timestamp: resolvedDate,
                        source: "生成遥测",
                        severity: .error,
                        category: "模型生成失败",
                        modelName: g.modelName,
                        detail: err
                    ))
                }
                for (rIdx, rErr) in g.retryErrors.enumerated() where rErr != g.errorText {
                    errors.append(UsageErrorEvent(
                        id: "agy:retry:\(convKey):\(idx):\(rIdx)",
                        appID: .antigravity,
                        timestamp: resolvedDate,
                        source: "生成遥测",
                        severity: .warning,
                        category: "请求重试",
                        modelName: g.modelName,
                        detail: rErr
                    ))
                }
            }
        }

        return UsageLogParsers.ParsedFileOutput(requests: requests, errors: errors, detectedPlan: nil)
    }
    #endif

    // MARK: - Claude Code 可选本地只读扫描

    private func scanClaudeLocal(cutoff: Date) -> (requests: [UsageRequestEvent], errors: [UsageErrorEvent]) {
        let projectsDir = home.appendingPathComponent(".claude/projects", isDirectory: true)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: projectsDir.path, isDirectory: &isDir), isDir.boolValue else {
            return ([], [])
        }
        let candidates = recentFiles(in: [projectsDir], pathExtension: "jsonl", cutoff: cutoff, limit: 80)
        var requests: [UsageRequestEvent] = []
        for file in candidates {
            let projectName = file.url.deletingLastPathComponent().lastPathComponent
            let cleanProject = projectName == "projects" ? nil : String(projectName.prefix(40))
            let output = cachedParse(url: file.url, stamp: file.stamp) {
                guard let data = try? Data(contentsOf: file.url, options: [.mappedIfSafe]) else {
                    return UsageLogParsers.ParsedFileOutput(requests: [], errors: [], detectedPlan: nil)
                }
                return UsageLogParsers.parseClaudeJSONL(data: data, fileKey: file.url.lastPathComponent, projectLabel: cleanProject)
            }
            requests.append(contentsOf: output.requests)
        }
        return (requests, [])
    }

    // MARK: - 文件发现与增量缓存

    private struct CandidateFile {
        let url: URL
        let mtime: TimeInterval
        let stamp: String
    }

    private func recentFiles(
        in directories: [URL],
        pathExtension: String,
        cutoff: Date,
        limit: Int,
        includeWalInStamp: Bool = false
    ) -> [CandidateFile] {
        let fm = FileManager.default
        let cutoffSec = cutoff.timeIntervalSince1970
        var results: [CandidateFile] = []

        for dir in directories {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else { continue }
            guard let enumerator = fm.enumerator(
                at: dir,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
                options: [.skipsPackageDescendants]
            ) else { continue }

            for case let url as URL in enumerator {
                guard url.pathExtension.lowercased() == pathExtension else { continue }
                let meta = fileMeta(url)
                var mtime = meta.mtime
                var stamp = "\(meta.mtime):\(meta.size)"
                if includeWalInStamp {
                    let wal = fileMeta(URL(fileURLWithPath: url.path + "-wal"))
                    mtime = max(mtime, wal.mtime)
                    stamp += ":\(wal.mtime):\(wal.size)"
                }
                guard mtime >= cutoffSec else { continue }
                results.append(CandidateFile(url: url, mtime: mtime, stamp: stamp))
            }
        }

        results.sort { $0.mtime > $1.mtime }
        if results.count > limit {
            return Array(results.prefix(limit))
        }
        return results
    }

    private func cachedParse(
        url: URL,
        stamp: String,
        parse: () -> UsageLogParsers.ParsedFileOutput
    ) -> UsageLogParsers.ParsedFileOutput {
        let key = url.path
        lock.lock()
        if let entry = fileCache[key], entry.stamp == stamp {
            lock.unlock()
            return entry.output
        }
        lock.unlock()

        let parsed = parse()

        lock.lock()
        if fileCache.count > 400 {
            fileCache.removeAll(keepingCapacity: true)
        }
        fileCache[key] = FileCacheEntry(stamp: stamp, output: parsed)
        lock.unlock()
        return parsed
    }

    private func fileMeta(_ url: URL) -> (mtime: TimeInterval, size: UInt64) {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else { return (0, 0) }
        let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let size = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
        return (mtime, size)
    }
}
