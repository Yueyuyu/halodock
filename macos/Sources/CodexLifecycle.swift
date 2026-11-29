import CoreFoundation
import Foundation

/// 独立的 app-server 不一定加载桌面线程。仅按 thread/list 给出的 UUID 和路径
/// 读取 Codex 自己的 rollout 尾部；不遍历目录、不解析/保存消息、工具内容或账户文件。
final class CodexLifecycle {
    private struct Entry {
        let path: String
        let size: Int
        let modified: Date
        let observation: RolloutObservation
    }
    private let root: URL
    private let byteLimit = 512 * 1024
    private let maxMetadataLineBytes = 64 * 1024
    private var cache: [UUID: Entry] = [:]
    private let iso = ISO8601DateFormatter()
    private let fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    init(sessions: URL) { root = sessions.standardizedFileURL.resolvingSymlinksInPath() }
    func clear() { cache.removeAll() }

    func event(id: UUID, path: String) -> LifecycleEvent? {
        observe(id: id, path: path).event
    }

    func observe(id: UUID, path: String) -> RolloutObservation {
        guard path.hasPrefix("/"), path.utf8.count < 4096 else { return .empty }
        let file = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
        let prefix = root.path + "/"
        guard file.path.hasPrefix(prefix) else { return .empty }
        let pieces = file.path.dropFirst(prefix.count).split(separator: "/")
        guard pieces.count == 4, pieces[0].count == 4, pieces[1].count == 2, pieces[2].count == 2,
              pieces.prefix(3).allSatisfy({ $0.utf8.allSatisfy({ (48...57).contains($0) }) }),
              file.lastPathComponent.hasPrefix("rollout-"),
              file.lastPathComponent.lowercased().hasSuffix("-" + id.uuidString.lowercased() + ".jsonl"),
              let props = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]),
              props.isRegularFile == true, let size = props.fileSize, size > 0,
              let modified = props.contentModificationDate else { return .empty }
        let prior = cache[id]
        if let prior, prior.path == file.path, prior.size == size, prior.modified == modified { return prior.observation }
        guard let handle = try? FileHandle(forReadingFrom: file) else { return .empty }
        defer { try? handle.close() }
        do {
            let start = max(0, size - byteLimit)
            try handle.seek(toOffset: UInt64(start))
            guard let data = try handle.read(upToCount: size - start) else { return .empty }
            let lines = data.split(separator: 10, omittingEmptySubsequences: false)
            // 尾块可能从上一条消息中间开始；不能将截断内容当作独立 JSON。
            let completeLines = lines.dropFirst(start == 0 ? 0 : 1)
            var parsed = scanTail(completeLines)
            let contiguousPrior = prior != nil && prior!.path == file.path && prior!.size < size && start < prior!.size
            if parsed.event == nil && contiguousPrior {
                // 未漏过追加区间才能沿用已知状态；存在空档时宁可返回未知。
                parsed = RolloutObservation(event: prior!.observation.event, telemetry: parsed.telemetry)
            }
            if parsed.telemetry == nil && contiguousPrior {
                parsed = RolloutObservation(event: parsed.event, telemetry: prior!.observation.telemetry)
            }
            if cache.count >= 160 && prior == nil { cache.removeAll(keepingCapacity: true) }
            cache[id] = Entry(path: file.path, size: size, modified: modified, observation: parsed)
            return parsed
        } catch { return .empty }
    }

    private static let markers = [
        "task_started", "task_complete", "turn_aborted",
        "token_usage_record", "token_count", "turn_context"
    ].map { Data($0.utf8) }

    private func intMetric(_ value: Any?) -> Int? {
        guard let num = value as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID() else { return nil }
        let raw = num.doubleValue
        guard raw.isFinite, raw >= 0, raw <= Double(Int.max / 2), raw.rounded() == raw else { return nil }
        return Int(raw)
    }

    private func scanTail<S: Sequence>(_ lines: S) -> RolloutObservation where S.Element == Data.SubSequence {
        var latestEvent: LifecycleEvent?
        var stepStart: Date?
        var sawTokenUsageRecord = false
        var awaitingPostUsageTokenCount = false
        var speeds: [Double] = []
        var totalOutputTokens = 0
        var totalDuration: TimeInterval = 0
        var lastOutputTokens: Int?
        var lastStepDuration: TimeInterval?
        var lastTelemetryDate: Date?
        var lastInputTokens: Int?
        var lastCachedInputTokens: Int?
        var lastReasoningOutputTokens: Int?
        var lastContextWindow: Int?

        func recordSpeed(outputTokens: Int, endDate: Date) {
            guard outputTokens > 0, let startDate = stepStart else { return }
            let duration = endDate.timeIntervalSince(startDate)
            guard duration >= 0.05, duration <= 3600 else { return }
            let rate = Double(outputTokens) / duration
            guard rate.isFinite, rate > 0, rate <= 5000 else { return }
            speeds.append(rate)
            totalOutputTokens += outputTokens
            totalDuration += duration
            lastOutputTokens = outputTokens
            lastStepDuration = duration
            lastTelemetryDate = endDate
        }

        for line in lines {
            guard !line.isEmpty, line.count <= maxMetadataLineBytes,
                  Self.markers.contains(where: { line.range(of: $0) != nil }),
                  let object = (try? JSONSerialization.jsonObject(with: line)) as? JSONObject,
                  let recordType = object["type"] as? String,
                  let stamp = object["timestamp"] as? String,
                  let date = fractional.date(from: stamp) ?? iso.date(from: stamp) else { continue }

            switch recordType {
            case "turn_context":
                stepStart = date
                awaitingPostUsageTokenCount = false

            case "token_usage_record":
                if let payload = object["payload"] as? JSONObject,
                   let usage = payload["usage"] as? JSONObject {
                    if let input = intMetric(usage["input_tokens"]) { lastInputTokens = input }
                    if let cached = intMetric(usage["cached_input_tokens"]) { lastCachedInputTokens = cached }
                    if let reasoning = intMetric(usage["reasoning_output_tokens"]) { lastReasoningOutputTokens = reasoning }
                    if let output = intMetric(usage["output_tokens"]) {
                        recordSpeed(outputTokens: output, endDate: date)
                    }
                }
                sawTokenUsageRecord = true
                awaitingPostUsageTokenCount = true
                stepStart = date

            case "event_msg":
                guard let payload = object["payload"] as? JSONObject,
                      let kind = payload["type"] as? String else { continue }
                switch kind {
                case "task_started":
                    latestEvent = LifecycleEvent(state: .running, date: date)
                    stepStart = date
                    awaitingPostUsageTokenCount = false
                case "task_complete":
                    let state: ThreadState = (payload["error"] == nil || payload["error"] is NSNull) ? .completed : .attention
                    latestEvent = LifecycleEvent(state: state, date: date)
                    stepStart = nil
                    awaitingPostUsageTokenCount = false
                case "turn_aborted":
                    latestEvent = LifecycleEvent(state: .stopped, date: date)
                    stepStart = nil
                    awaitingPostUsageTokenCount = false
                case "token_count":
                    if let info = payload["info"] as? JSONObject {
                        if let window = intMetric(info["model_context_window"]), window > 0 {
                            lastContextWindow = window
                        }
                        if let lastUsage = info["last_token_usage"] as? JSONObject {
                            if let input = intMetric(lastUsage["input_tokens"]) { lastInputTokens = input }
                            if let cached = intMetric(lastUsage["cached_input_tokens"]) { lastCachedInputTokens = cached }
                            if let reasoning = intMetric(lastUsage["reasoning_output_tokens"]) { lastReasoningOutputTokens = reasoning }
                            if !sawTokenUsageRecord && !awaitingPostUsageTokenCount,
                               let output = intMetric(lastUsage["output_tokens"]) {
                                recordSpeed(outputTokens: output, endDate: date)
                            }
                        }
                        // 本地工具执行完后会紧接写入 event_msg:token_count，此后开始下一步模型推理。
                        stepStart = date
                    }
                    awaitingPostUsageTokenCount = false
                default:
                    continue
                }

            default:
                continue
            }
        }

        let telemetry: ThreadTelemetry?
        if let latestSpeed = speeds.last, let output = lastOutputTokens,
           let duration = lastStepDuration, let updatedAt = lastTelemetryDate {
            let average = totalDuration >= 0.05 ? Double(totalOutputTokens) / totalDuration : latestSpeed
            telemetry = ThreadTelemetry(
                tokensPerSecond: latestSpeed,
                averageTokensPerSecond: average,
                peakTokensPerSecond: speeds.max(),
                lastOutputTokens: output,
                lastStepDuration: duration,
                recentSpeeds: Array(speeds.suffix(12)),
                contextUsedTokens: lastInputTokens,
                contextWindowTokens: lastContextWindow,
                cachedInputTokens: lastCachedInputTokens,
                reasoningOutputTokens: lastReasoningOutputTokens,
                updatedAt: updatedAt
            )
        } else {
            telemetry = nil
        }
        return RolloutObservation(event: latestEvent, telemetry: telemetry)
    }
}
