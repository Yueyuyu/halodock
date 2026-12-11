using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Web.Script.Serialization;

namespace CodexQuotaOverlay
{
    internal sealed class TokenTelemetrySnapshot
    {
        public double TokensPerSecond { get; private set; }
        public double? AverageTokensPerSecond { get; private set; }
        public double? PeakTokensPerSecond { get; private set; }
        public int LastOutputTokens { get; private set; }
        public double LastStepDurationSeconds { get; private set; }
        public double[] RecentSpeeds { get; private set; }
        public int? ContextUsedTokens { get; private set; }
        public int? ContextWindowTokens { get; private set; }
        public int? CachedInputTokens { get; private set; }
        public int? TotalInputTokens { get; private set; }
        public DateTimeOffset UpdatedAtUtc { get; private set; }

        public TokenTelemetrySnapshot(
            double tokensPerSecond,
            double? averageTokensPerSecond,
            double? peakTokensPerSecond,
            int lastOutputTokens,
            double lastStepDurationSeconds,
            double[] recentSpeeds,
            int? contextUsedTokens,
            int? contextWindowTokens,
            int? cachedInputTokens,
            int? totalInputTokens,
            DateTimeOffset updatedAtUtc)
        {
            TokensPerSecond = tokensPerSecond;
            AverageTokensPerSecond = averageTokensPerSecond;
            PeakTokensPerSecond = peakTokensPerSecond;
            LastOutputTokens = lastOutputTokens;
            LastStepDurationSeconds = lastStepDurationSeconds;
            RecentSpeeds = recentSpeeds ?? new double[0];
            ContextUsedTokens = contextUsedTokens;
            ContextWindowTokens = contextWindowTokens;
            CachedInputTokens = cachedInputTokens;
            TotalInputTokens = totalInputTokens;
            UpdatedAtUtc = updatedAtUtc;
        }

        public Dictionary<string, object> ToDto()
        {
            Dictionary<string, object> dto = new Dictionary<string, object>();
            dto["tokensPerSecond"] = Math.Round(TokensPerSecond, 1);
            dto["averageTokensPerSecond"] = AverageTokensPerSecond.HasValue ? (object)Math.Round(AverageTokensPerSecond.Value, 1) : null;
            dto["peakTokensPerSecond"] = PeakTokensPerSecond.HasValue ? (object)Math.Round(PeakTokensPerSecond.Value, 1) : null;
            dto["lastOutputTokens"] = LastOutputTokens;
            dto["lastStepDuration"] = Math.Round(LastStepDurationSeconds, 2);
            double[] rounded = new double[RecentSpeeds.Length];
            for (int i = 0; i < RecentSpeeds.Length; i++)
            {
                rounded[i] = Math.Round(RecentSpeeds[i], 1);
            }
            dto["recentSpeeds"] = rounded;
            dto["contextUsedTokens"] = ContextUsedTokens.HasValue ? (object)ContextUsedTokens.Value : null;
            dto["contextWindowTokens"] = ContextWindowTokens.HasValue ? (object)ContextWindowTokens.Value : null;
            dto["cachedInputTokens"] = CachedInputTokens.HasValue ? (object)CachedInputTokens.Value : null;
            dto["totalInputTokens"] = TotalInputTokens.HasValue ? (object)TotalInputTokens.Value : null;
            dto["updatedAtMs"] = (long)Math.Round((UpdatedAtUtc - new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero)).TotalMilliseconds);
            return dto;
        }

        public bool SameMetrics(TokenTelemetrySnapshot other)
        {
            if (other == null)
            {
                return false;
            }
            if (Math.Abs(TokensPerSecond - other.TokensPerSecond) > 0.05 ||
                LastOutputTokens != other.LastOutputTokens ||
                ContextUsedTokens != other.ContextUsedTokens ||
                ContextWindowTokens != other.ContextWindowTokens ||
                CachedInputTokens != other.CachedInputTokens ||
                TotalInputTokens != other.TotalInputTokens ||
                RecentSpeeds.Length != other.RecentSpeeds.Length)
            {
                return false;
            }
            return true;
        }
    }

    /// <summary>
    /// 仅解析 Codex 本地会话日志尾部的纯数值 Token 与时间戳字段，不读取对话正文、提示词或工具输出内容。
    /// </summary>
    internal static class CodexTelemetryParser
    {
        private const int MaxTailBytes = 512 * 1024;
        private const int MaxLineLength = 128 * 1024;

        public static TokenTelemetrySnapshot ReadTail(string path)
        {
            if (string.IsNullOrWhiteSpace(path) || !File.Exists(path))
            {
                return null;
            }

            try
            {
                byte[] bytes;
                bool truncatedHead;
                DateTime lastWriteUtc;
                using (FileStream stream = new FileStream(
                    path,
                    FileMode.Open,
                    FileAccess.Read,
                    FileShare.ReadWrite | FileShare.Delete,
                    64 * 1024,
                    FileOptions.SequentialScan))
                {
                    long len = stream.Length;
                    if (len <= 0)
                    {
                        return null;
                    }
                    long start = Math.Max(0, len - MaxTailBytes);
                    truncatedHead = start > 0;
                    int count = checked((int)(len - start));
                    bytes = new byte[count];
                    stream.Seek(start, SeekOrigin.Begin);
                    int offset = 0;
                    while (offset < count)
                    {
                        int read = stream.Read(bytes, offset, count - offset);
                        if (read <= 0)
                        {
                            break;
                        }
                        offset += read;
                    }
                    if (offset < count)
                    {
                        byte[] trimmed = new byte[offset];
                        Buffer.BlockCopy(bytes, 0, trimmed, 0, offset);
                        bytes = trimmed;
                    }
                    lastWriteUtc = File.GetLastWriteTimeUtc(path);
                }

                string text = Encoding.UTF8.GetString(bytes);
                return ParseTailText(text, truncatedHead, new DateTimeOffset(lastWriteUtc, TimeSpan.Zero));
            }
            catch (IOException)
            {
                return null;
            }
            catch (UnauthorizedAccessException)
            {
                return null;
            }
        }

        public static TokenTelemetrySnapshot ParseTailText(string text, bool dropFirstLine, DateTimeOffset fallbackUpdatedAt)
        {
            if (string.IsNullOrEmpty(text))
            {
                return null;
            }

            string[] lines = text.Split('\n');
            int startIndex = dropFirstLine && lines.Length > 1 ? 1 : 0;
            JavaScriptSerializer serializer = new JavaScriptSerializer { MaxJsonLength = MaxLineLength };

            DateTimeOffset stepAnchor = DateTimeOffset.MinValue;
            int? lastTotalOutput = null;
            int? lastTotalReasoning = null;
            int? contextUsed = null;
            int? contextWindow = null;
            int? cachedInput = null;
            int? totalInput = null;
            DateTimeOffset latestEventAt = DateTimeOffset.MinValue;

            List<double> speeds = new List<double>();
            long weightedOutput = 0;
            double weightedSeconds = 0.0;
            double latestSpeed = 0.0;
            int latestOutputTokens = 0;
            double latestDuration = 0.0;

            for (int i = startIndex; i < lines.Length; i++)
            {
                string line = lines[i].Trim();
                if (line.Length == 0 || line.Length > MaxLineLength)
                {
                    continue;
                }

                // 快速预筛：跳过绝大部分非遥测/对话正文行，保持只读与高性能。
                bool interesting =
                    line.IndexOf("\"token_count\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"token_usage_record\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"task_started\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"task_complete\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"turn_aborted\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"turn_context\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"function_call_output\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"custom_tool_call_output\"", StringComparison.Ordinal) >= 0;
                if (!interesting)
                {
                    continue;
                }

                Dictionary<string, object> obj;
                try
                {
                    obj = serializer.DeserializeObject(line) as Dictionary<string, object>;
                }
                catch (Exception)
                {
                    continue;
                }
                if (obj == null)
                {
                    continue;
                }

                DateTimeOffset ts = ParseIso(GetString(obj, "timestamp"));
                string rowType = GetString(obj, "type");
                Dictionary<string, object> payload = GetDict(obj, "payload");
                if (payload == null)
                {
                    continue;
                }

                if (rowType == "turn_context")
                {
                    int? win = GetInt(payload, "model_context_window");
                    if (win.HasValue && win.Value > 0)
                    {
                        contextWindow = win.Value;
                    }
                    continue;
                }

                if (rowType == "response_item")
                {
                    string pType = GetString(payload, "type");
                    if ((pType == "function_call_output" || pType == "custom_tool_call_output") && ts != DateTimeOffset.MinValue)
                    {
                        stepAnchor = ts;
                    }
                    continue;
                }

                if (rowType != "event_msg")
                {
                    continue;
                }

                string evType = GetString(payload, "type");
                if (evType == "task_started")
                {
                    if (ts != DateTimeOffset.MinValue)
                    {
                        stepAnchor = ts;
                    }
                    int? win = GetInt(payload, "model_context_window");
                    if (win.HasValue && win.Value > 0)
                    {
                        contextWindow = win.Value;
                    }
                    continue;
                }

                if (evType == "task_complete" || evType == "turn_aborted")
                {
                    stepAnchor = DateTimeOffset.MinValue;
                    continue;
                }

                if (evType == "token_count" || evType == "token_usage_record")
                {
                    Dictionary<string, object> info = GetDict(payload, "info");
                    Dictionary<string, object> lastUsage = info != null ? GetDict(info, "last_token_usage") : GetDict(payload, "usage");
                    Dictionary<string, object> totalUsage = info != null ? GetDict(info, "total_token_usage") : null;

                    if (info != null)
                    {
                        int? win = GetInt(info, "model_context_window");
                        if (win.HasValue && win.Value > 0)
                        {
                            contextWindow = win.Value;
                        }
                    }

                    int stepOut = 0;
                    if (lastUsage != null)
                    {
                        int outTok = GetInt(lastUsage, "output_tokens") ?? 0;
                        int reasonTok = GetInt(lastUsage, "reasoning_output_tokens") ?? 0;
                        stepOut = outTok > 0 ? outTok : reasonTok;

                        int inTok = GetInt(lastUsage, "input_tokens") ?? 0;
                        int cachedTok = GetInt(lastUsage, "cached_input_tokens") ?? 0;
                        int totalTok = GetInt(lastUsage, "total_tokens") ?? (inTok + outTok);
                        if (inTok > 0)
                        {
                            contextUsed = inTok;
                            totalInput = inTok;
                        }
                        else if (totalTok > 0)
                        {
                            contextUsed = totalTok;
                        }
                        if (cachedTok >= 0 && inTok > 0)
                        {
                            cachedInput = cachedTok;
                        }
                    }

                    if (totalUsage != null)
                    {
                        int? totOut = GetInt(totalUsage, "output_tokens");
                        int? totReason = GetInt(totalUsage, "reasoning_output_tokens");
                        if (totOut.HasValue)
                        {
                            if (stepOut <= 0 && lastTotalOutput.HasValue && totOut.Value > lastTotalOutput.Value)
                            {
                                stepOut = totOut.Value - lastTotalOutput.Value;
                            }
                            lastTotalOutput = totOut.Value;
                        }
                        if (totReason.HasValue)
                        {
                            if (stepOut <= 0 && lastTotalReasoning.HasValue && totReason.Value > lastTotalReasoning.Value)
                            {
                                stepOut = totReason.Value - lastTotalReasoning.Value;
                            }
                            lastTotalReasoning = totReason.Value;
                        }
                    }

                    if (ts != DateTimeOffset.MinValue && stepAnchor != DateTimeOffset.MinValue && stepOut >= 5)
                    {
                        double duration = (ts - stepAnchor).TotalSeconds;
                        if (duration >= 0.25 && duration <= 600.0)
                        {
                            double tps = stepOut / duration;
                            if (!double.IsNaN(tps) && !double.IsInfinity(tps) && tps >= 0.1 && tps <= 2000.0)
                            {
                                speeds.Add(tps);
                                weightedOutput += stepOut;
                                weightedSeconds += duration;
                                latestSpeed = tps;
                                latestOutputTokens = stepOut;
                                latestDuration = duration;
                                latestEventAt = ts;
                            }
                        }
                    }

                    if (ts != DateTimeOffset.MinValue)
                    {
                        stepAnchor = ts;
                    }
                }
            }

            if (speeds.Count == 0)
            {
                return null;
            }

            double avg = weightedSeconds > 0 ? (weightedOutput / weightedSeconds) : latestSpeed;
            double peak = latestSpeed;
            for (int i = 0; i < speeds.Count; i++)
            {
                if (speeds[i] > peak)
                {
                    peak = speeds[i];
                }
            }
            int recentCount = Math.Min(12, speeds.Count);
            double[] recent = new double[recentCount];
            for (int i = 0; i < recentCount; i++)
            {
                recent[i] = speeds[speeds.Count - recentCount + i];
            }

            return new TokenTelemetrySnapshot(
                latestSpeed,
                avg,
                peak,
                latestOutputTokens,
                latestDuration,
                recent,
                contextUsed,
                contextWindow,
                cachedInput,
                totalInput,
                latestEventAt != DateTimeOffset.MinValue ? latestEventAt : fallbackUpdatedAt);
        }

        private static Dictionary<string, object> GetDict(Dictionary<string, object> dict, string key)
        {
            object value;
            return dict != null && dict.TryGetValue(key, out value) ? value as Dictionary<string, object> : null;
        }

        private static string GetString(Dictionary<string, object> dict, string key)
        {
            object value;
            return dict != null && dict.TryGetValue(key, out value) ? value as string : null;
        }

        private static int? GetInt(Dictionary<string, object> dict, string key)
        {
            object value;
            if (dict == null || !dict.TryGetValue(key, out value) || value == null || value is bool)
            {
                return null;
            }
            if (value is int)
            {
                return (int)value;
            }
            if (value is long)
            {
                long l = (long)value;
                return l >= int.MinValue && l <= int.MaxValue ? (int?)((int)l) : null;
            }
            if (value is double || value is decimal)
            {
                double d = Convert.ToDouble(value, CultureInfo.InvariantCulture);
                if (!double.IsNaN(d) && !double.IsInfinity(d) && d >= int.MinValue && d <= int.MaxValue)
                {
                    return (int)Math.Round(d);
                }
            }
            return null;
        }

        private static DateTimeOffset ParseIso(string text)
        {
            DateTimeOffset parsed;
            if (!string.IsNullOrEmpty(text) &&
                DateTimeOffset.TryParse(text, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out parsed))
            {
                return parsed.ToUniversalTime();
            }
            return DateTimeOffset.MinValue;
        }
    }

    internal sealed class AntigravityGenerationSample
    {
        public int InputTokens;
        public int CacheReadTokens;
        public int OutputTokens;
        public int ThinkingTokens;
        public double? TtftMs;
        public double? StreamingMs;
        public double? DurationMs;
        public int? ContextUsedTokens;
        public int? ContextWindowTokens;
    }

    /// <summary>
    /// 仅解码 Antigravity 本地只读 gen_metadata 的纯数值 Protobuf 字段（不读对话正文、提示词或密钥）。
    /// </summary>
    internal static class AntigravityTelemetryParser
    {
        private sealed class WireItem
        {
            public bool IsBytes;
            public ulong Varint;
            public byte[] Bytes;
        }

        private static Dictionary<int, List<WireItem>> DecodeFields(byte[] data, int start, int length)
        {
            if (data == null || start < 0 || length < 0 || start + length > data.Length)
            {
                return null;
            }

            Dictionary<int, List<WireItem>> result = new Dictionary<int, List<WireItem>>();
            int offset = start;
            int end = start + length;

            while (offset < end)
            {
                ulong key;
                if (!ReadVarint(data, ref offset, end, out key))
                {
                    return null;
                }
                int fieldNumber = (int)(key >> 3);
                int wireType = (int)(key & 7UL);
                if (fieldNumber <= 0)
                {
                    return null;
                }

                List<WireItem> list;
                if (!result.TryGetValue(fieldNumber, out list))
                {
                    list = new List<WireItem>();
                    result[fieldNumber] = list;
                }

                if (wireType == 0)
                {
                    ulong val;
                    if (!ReadVarint(data, ref offset, end, out val))
                    {
                        return null;
                    }
                    list.Add(new WireItem { IsBytes = false, Varint = val });
                }
                else if (wireType == 1)
                {
                    if (offset + 8 > end)
                    {
                        return null;
                    }
                    offset += 8;
                }
                else if (wireType == 2)
                {
                    ulong rawLen;
                    if (!ReadVarint(data, ref offset, end, out rawLen) || rawLen > (ulong)(end - offset))
                    {
                        return null;
                    }
                    int len = (int)rawLen;
                    byte[] slice = new byte[len];
                    Buffer.BlockCopy(data, offset, slice, 0, len);
                    offset += len;
                    list.Add(new WireItem { IsBytes = true, Bytes = slice });
                }
                else if (wireType == 5)
                {
                    if (offset + 4 > end)
                    {
                        return null;
                    }
                    offset += 4;
                }
                else
                {
                    return null;
                }
            }

            return result;
        }

        private static bool ReadVarint(byte[] data, ref int offset, int end, out ulong value)
        {
            value = 0;
            int shift = 0;
            while (offset < end && shift < 70)
            {
                byte b = data[offset++];
                value |= ((ulong)(b & 0x7F)) << shift;
                if ((b & 0x80) == 0)
                {
                    return true;
                }
                shift += 7;
            }
            return false;
        }

        private static int? FirstInt(Dictionary<int, List<WireItem>> fields, int number)
        {
            List<WireItem> list;
            if (fields == null || !fields.TryGetValue(number, out list) || list.Count == 0 || list[0].IsBytes)
            {
                return null;
            }
            long signed = unchecked((long)list[0].Varint);
            if (signed < 0 || signed > int.MaxValue)
            {
                return null;
            }
            return (int)signed;
        }

        private static byte[] FirstBytes(Dictionary<int, List<WireItem>> fields, int number)
        {
            List<WireItem> list;
            if (fields == null || !fields.TryGetValue(number, out list) || list.Count == 0 || !list[0].IsBytes)
            {
                return null;
            }
            return list[0].Bytes;
        }

        private static double? DecodeDurationMs(byte[] bytes)
        {
            if (bytes == null || bytes.Length == 0)
            {
                return null;
            }
            Dictionary<int, List<WireItem>> fields = DecodeFields(bytes, 0, bytes.Length);
            if (fields == null)
            {
                return null;
            }
            double sec = FirstInt(fields, 1) ?? 0;
            double nanos = FirstInt(fields, 2) ?? 0;
            double ms = sec * 1000.0 + nanos / 1000000.0;
            return !double.IsNaN(ms) && !double.IsInfinity(ms) && ms >= 0 ? (double?)ms : null;
        }

        internal sealed class DetailedAntigravityGeneration
        {
            public string ModelName;
            public int InputTokens;
            public int CacheReadTokens;
            public int OutputTokens;
            public int ThinkingTokens;
            public double? TtftMs;
            public double? StreamingMs;
            public List<int> StepIndices;
            public int Retries;
            public string ErrorText;
            public List<string> RetryErrors;
        }

        private static readonly Dictionary<int, string> KnownModelEnums = new Dictionary<int, string>
        {
            { 342, "GPT-OSS 120B" },
            { 1016, "Gemini 3.1 Pro (High)" },
            { 1026, "Claude Opus 4.6 (Thinking)" },
            { 1035, "Claude Sonnet 4.6 (Thinking)" },
            { 1071, "Gemini 3.6 Flash (High)" },
            { 1132, "Gemini 3.5 Flash (High)" },
            { 1298, "Gemini 3.7 Flash" },
            { 1318, "Gemini 3.8 Flash (High)" },
            { 1319, "Gemini 3.8 Flash (Medium)" },
            { 1320, "Gemini 3.8 Flash" },
            { 1401, "Claude Opus 5.5 (Medium)" },
            { 1402, "Claude Opus 5.5 (High)" },
            { 1417, "Gemini 4 Argon (High)" },
            { 1418, "Gemini 4 Argon (Medium)" },
            { 1419, "Gemini 4 Argon (Low)" },
            { 1427, "Gemini 4 Carbon (High)" },
            { 1437, "Gemini 4 Carbon (Medium)" },
            { 1525, "Gemini 4 Hydrogen (High)" },
            { 1526, "Gemini 4 Hydrogen (Medium)" },
            { 1527, "Gemini 4 Hydrogen (Low)" },
            { 1528, "Gemini 4 Hydrogen (XHigh)" },
            { 1530, "Gemini 4 Hydrogen (High)" },
            { 1531, "Gemini 4 Hydrogen (XHigh)" },
            { 1532, "Gemini 4 Neon (High)" },
            { 1533, "Gemini 4 Neon (Medium)" },
            { 1535, "Gemini 4 Neon (XHigh)" },
            { 1537, "Orchestrator (Neon)" },
            { 1667, "Orchestrator (Carbon)" },
            { 1668, "Orchestrator (Argon)" },
            { 1669, "Gemini 4 Hydrogen (Orchestrator)" }
        };

        private static string FirstUtf8(Dictionary<int, List<WireItem>> fields, int number)
        {
            byte[] bytes = FirstBytes(fields, number);
            if (bytes == null || bytes.Length == 0)
            {
                return null;
            }
            try
            {
                return Encoding.UTF8.GetString(bytes);
            }
            catch
            {
                return null;
            }
        }

        public static double? DecodeStepTimestampMs(byte[] metadataBlob)
        {
            if (metadataBlob == null || metadataBlob.Length == 0 || metadataBlob.Length > 65536)
            {
                return null;
            }
            Dictionary<int, List<WireItem>> f = DecodeFields(metadataBlob, 0, metadataBlob.Length);
            if (f == null)
            {
                return null;
            }
            int[] candidateFields = new int[] { 7, 8, 6, 32, 1 };
            for (int i = 0; i < candidateFields.Length; i++)
            {
                double? ms = DecodeDurationMs(FirstBytes(f, candidateFields[i]));
                if (ms.HasValue && ms.Value > 1577836800000.0)
                {
                    return ms;
                }
            }
            return null;
        }

        internal static DetailedAntigravityGeneration DecodeDetailedGeneration(byte[] blob)
        {
            if (blob == null || blob.Length == 0 || blob.Length > 262144)
            {
                return null;
            }
            Dictionary<int, List<WireItem>> root = DecodeFields(blob, 0, blob.Length);
            if (root == null)
            {
                return null;
            }
            byte[] chatBytes = FirstBytes(root, 1);
            Dictionary<int, List<WireItem>> chat = chatBytes != null ? DecodeFields(chatBytes, 0, chatBytes.Length) : null;
            byte[] usageBytes = chat != null ? FirstBytes(chat, 4) : null;
            Dictionary<int, List<WireItem>> usage = usageBytes != null ? DecodeFields(usageBytes, 0, usageBytes.Length) : null;

            int inputTokens = FirstInt(usage, 2) ?? 0;
            int outputTokens = FirstInt(usage, 3) ?? 0;
            int cacheReadTokens = FirstInt(usage, 5) ?? 0;
            int thinkingTokens = FirstInt(usage, 9) ?? 0;
            string errorText = FirstUtf8(root, 5);
            int retries = chat != null ? (FirstInt(chat, 14) ?? 0) : 0;

            List<string> retryErrors = new List<string>();
            List<WireItem> retryItems;
            if (chat != null && chat.TryGetValue(17, out retryItems))
            {
                for (int i = 0; i < retryItems.Count; i++)
                {
                    if (retryItems[i].IsBytes && retryItems[i].Bytes != null)
                    {
                        Dictionary<int, List<WireItem>> rf = DecodeFields(retryItems[i].Bytes, 0, retryItems[i].Bytes.Length);
                        string msg = FirstUtf8(rf, 3);
                        if (!string.IsNullOrWhiteSpace(msg))
                        {
                            retryErrors.Add(msg);
                        }
                    }
                }
            }

            if (inputTokens <= 0 && outputTokens <= 0 && cacheReadTokens <= 0 && string.IsNullOrWhiteSpace(errorText) && retryErrors.Count == 0)
            {
                return null;
            }

            int modelEnum = chat != null ? (FirstInt(chat, 3) ?? 0) : 0;
            string modelName = (chat != null ? FirstUtf8(chat, 21) : null) ?? (chat != null ? FirstUtf8(chat, 19) : null);
            if (string.IsNullOrWhiteSpace(modelName) && modelEnum > 0)
            {
                string mapped;
                if (KnownModelEnums.TryGetValue(modelEnum, out mapped))
                {
                    modelName = mapped;
                }
                else
                {
                    modelName = "Antigravity Model #" + modelEnum.ToString(CultureInfo.InvariantCulture);
                }
            }
            if (string.IsNullOrWhiteSpace(modelName))
            {
                modelName = "Gemini / Antigravity";
            }

            List<int> stepIndices = new List<int>();
            List<WireItem> stepItems;
            if (root.TryGetValue(2, out stepItems))
            {
                for (int i = 0; i < stepItems.Count; i++)
                {
                    WireItem item = stepItems[i];
                    if (!item.IsBytes)
                    {
                        if (item.Varint <= (ulong)int.MaxValue)
                        {
                            stepIndices.Add((int)item.Varint);
                        }
                    }
                    else if (item.Bytes != null)
                    {
                        int off = 0;
                        int end = item.Bytes.Length;
                        while (off < end)
                        {
                            ulong val;
                            if (!ReadVarint(item.Bytes, ref off, end, out val))
                            {
                                break;
                            }
                            if (val <= (ulong)int.MaxValue)
                            {
                                stepIndices.Add((int)val);
                            }
                        }
                    }
                }
            }

            double? ttftMs = chat != null ? DecodeDurationMs(FirstBytes(chat, 11)) : null;
            double? streamingMs = chat != null ? DecodeDurationMs(FirstBytes(chat, 12)) : null;

            return new DetailedAntigravityGeneration
            {
                ModelName = modelName,
                InputTokens = inputTokens,
                CacheReadTokens = cacheReadTokens,
                OutputTokens = outputTokens,
                ThinkingTokens = thinkingTokens,
                TtftMs = ttftMs,
                StreamingMs = streamingMs,
                StepIndices = stepIndices,
                Retries = retries,
                ErrorText = errorText,
                RetryErrors = retryErrors
            };
        }

        public static AntigravityGenerationSample DecodeGenerationBlob(byte[] blob)
        {
            if (blob == null || blob.Length == 0 || blob.Length > 262144)
            {
                return null;
            }

            Dictionary<int, List<WireItem>> root = DecodeFields(blob, 0, blob.Length);
            byte[] chatBytes = FirstBytes(root, 1);
            if (chatBytes == null)
            {
                return null;
            }
            Dictionary<int, List<WireItem>> chat = DecodeFields(chatBytes, 0, chatBytes.Length);
            if (chat == null)
            {
                return null;
            }

            byte[] usageBytes = FirstBytes(chat, 4);
            Dictionary<int, List<WireItem>> usage = usageBytes != null ? DecodeFields(usageBytes, 0, usageBytes.Length) : null;
            int inputTokens = FirstInt(usage, 2) ?? 0;
            int outputTokens = FirstInt(usage, 3) ?? 0;
            int cacheReadTokens = FirstInt(usage, 5) ?? 0;
            int thinkingTokens = FirstInt(usage, 9) ?? 0;
            if (outputTokens <= 0 && inputTokens <= 0 && cacheReadTokens <= 0)
            {
                return null;
            }

            double? ttftMs = DecodeDurationMs(FirstBytes(chat, 11));
            double? streamingMs = DecodeDurationMs(FirstBytes(chat, 12));
            double? durationMs = ttftMs.HasValue && streamingMs.HasValue ? (double?)(ttftMs.Value + streamingMs.Value) : null;

            int? ctxUsed = null;
            int? ctxMax = null;
            byte[] startBytes = FirstBytes(chat, 9);
            if (startBytes != null)
            {
                Dictionary<int, List<WireItem>> start = DecodeFields(startBytes, 0, startBytes.Length);
                byte[] ctxBytes = FirstBytes(start, 10);
                if (ctxBytes != null)
                {
                    Dictionary<int, List<WireItem>> ctx = DecodeFields(ctxBytes, 0, ctxBytes.Length);
                    int? maxTok = FirstInt(ctx, 4);
                    if (maxTok.HasValue && maxTok.Value > 0)
                    {
                        ctxUsed = FirstInt(ctx, 1);
                        ctxMax = maxTok;
                    }
                }
            }

            return new AntigravityGenerationSample
            {
                InputTokens = inputTokens,
                CacheReadTokens = cacheReadTokens,
                OutputTokens = outputTokens,
                ThinkingTokens = thinkingTokens,
                TtftMs = ttftMs,
                StreamingMs = streamingMs,
                DurationMs = durationMs,
                ContextUsedTokens = ctxUsed,
                ContextWindowTokens = ctxMax
            };
        }

        public static bool IsBufferedTailFlush(int outputTokens, double? streamingMs, double? durationMs)
        {
            return durationMs.HasValue && durationMs.Value > 0 &&
                   streamingMs.HasValue && streamingMs.Value < 1500.0 &&
                   (streamingMs.Value / durationMs.Value) < 0.06 &&
                   outputTokens >= 500;
        }

        public static bool TryResolveSpeed(
            int outputTokens,
            double? ttftMs,
            double? streamingMs,
            double? durationMs,
            out double tps,
            out double durationSec)
        {
            tps = 0;
            durationSec = 0;
            if (outputTokens <= 0)
            {
                return false;
            }

            double? resolvedDuration = durationMs.HasValue
                ? durationMs
                : (ttftMs.HasValue && streamingMs.HasValue ? (double?)(ttftMs.Value + streamingMs.Value) : null);
            bool bufferedTail = IsBufferedTailFlush(outputTokens, streamingMs, resolvedDuration);
            bool isStreamed = streamingMs.HasValue && streamingMs.Value >= 500.0 && outputTokens >= 20 && !bufferedTail;
            double? tpsDurationMs = isStreamed ? streamingMs : resolvedDuration;
            if (!tpsDurationMs.HasValue || tpsDurationMs.Value <= 0)
            {
                return false;
            }

            durationSec = tpsDurationMs.Value / 1000.0;
            tps = outputTokens / durationSec;
            return !double.IsNaN(tps) && !double.IsInfinity(tps) && tps >= 0.1 && tps <= 5000.0;
        }

        public static TokenTelemetrySnapshot SummarizeBlobs(IList<byte[]> blobs, DateTimeOffset updatedAtUtc)
        {
            if (blobs == null || blobs.Count == 0)
            {
                return null;
            }

            List<AntigravityGenerationSample> samples = new List<AntigravityGenerationSample>();
            for (int i = 0; i < blobs.Count; i++)
            {
                AntigravityGenerationSample sample = DecodeGenerationBlob(blobs[i]);
                if (sample != null)
                {
                    samples.Add(sample);
                }
            }
            return Summarize(samples, updatedAtUtc);
        }

        public static TokenTelemetrySnapshot Summarize(IList<AntigravityGenerationSample> samples, DateTimeOffset updatedAtUtc)
        {
            if (samples == null || samples.Count == 0)
            {
                return null;
            }

            List<AntigravityGenerationSample> validSamples = new List<AntigravityGenerationSample>();
            List<double> speeds = new List<double>();
            List<double> durations = new List<double>();

            for (int i = 0; i < samples.Count; i++)
            {
                double tps;
                double durSec;
                if (TryResolveSpeed(samples[i].OutputTokens, samples[i].TtftMs, samples[i].StreamingMs, samples[i].DurationMs, out tps, out durSec))
                {
                    validSamples.Add(samples[i]);
                    speeds.Add(tps);
                    durations.Add(durSec);
                }
            }

            if (validSamples.Count == 0)
            {
                return null;
            }

            int lastIdx = validSamples.Count - 1;
            AntigravityGenerationSample latest = validSamples[lastIdx];
            double latestTps = speeds[lastIdx];
            double latestDur = durations[lastIdx];

            long totalOut = 0;
            double totalSec = 0;
            double robustPeak = 0;
            double anyPeak = 0;
            for (int i = 0; i < validSamples.Count; i++)
            {
                totalOut += validSamples[i].OutputTokens;
                totalSec += durations[i];
                if (speeds[i] > anyPeak)
                {
                    anyPeak = speeds[i];
                }
                if (validSamples[i].OutputTokens >= 100 && durations[i] >= 1.5 && speeds[i] > robustPeak)
                {
                    robustPeak = speeds[i];
                }
            }

            double avg = totalSec > 0 ? (totalOut / totalSec) : latestTps;
            double peak = robustPeak > 0 ? robustPeak : anyPeak;
            int recentCount = Math.Min(12, speeds.Count);
            double[] recent = new double[recentCount];
            for (int i = 0; i < recentCount; i++)
            {
                recent[i] = speeds[speeds.Count - recentCount + i];
            }

            int? ctxUsed = null;
            int? ctxWindow = null;
            for (int i = samples.Count - 1; i >= 0; i--)
            {
                if (samples[i].ContextWindowTokens.HasValue && samples[i].ContextWindowTokens.Value > 0)
                {
                    ctxUsed = samples[i].ContextUsedTokens;
                    ctxWindow = samples[i].ContextWindowTokens;
                    break;
                }
            }

            int totalInput = latest.InputTokens + latest.CacheReadTokens;
            if (!ctxUsed.HasValue && totalInput > 0)
            {
                ctxUsed = totalInput;
            }

            return new TokenTelemetrySnapshot(
                latestTps,
                avg,
                peak,
                latest.OutputTokens,
                latestDur,
                recent,
                ctxUsed,
                ctxWindow,
                latest.CacheReadTokens > 0 ? (int?)latest.CacheReadTokens : null,
                totalInput > 0 ? (int?)totalInput : null,
                updatedAtUtc);
        }

        public static TokenTelemetrySnapshot ParseUsageHistoryCache(string jsonText)
        {
            if (string.IsNullOrEmpty(jsonText))
            {
                return null;
            }

            object[] rows;
            try
            {
                rows = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 }.DeserializeObject(jsonText) as object[];
            }
            catch (Exception)
            {
                return null;
            }
            if (rows == null || rows.Length == 0)
            {
                return null;
            }

            string targetConv = null;
            double? latestTsMs = null;
            for (int i = 0; i < rows.Length; i++)
            {
                Dictionary<string, object> row = rows[i] as Dictionary<string, object>;
                if (row == null)
                {
                    continue;
                }
                double? outTok = AsDouble(row, "outputTokens");
                string conv = AsString(row, "conversationId");
                if (outTok.HasValue && outTok.Value > 0 && !string.IsNullOrEmpty(conv))
                {
                    targetConv = conv;
                    latestTsMs = AsDouble(row, "timestampMs");
                    break;
                }
            }

            if (string.IsNullOrEmpty(targetConv))
            {
                return null;
            }

            List<AntigravityGenerationSample> matched = new List<AntigravityGenerationSample>();
            for (int i = 0; i < rows.Length && matched.Count < 24; i++)
            {
                Dictionary<string, object> row = rows[i] as Dictionary<string, object>;
                if (row == null || !string.Equals(AsString(row, "conversationId"), targetConv, StringComparison.Ordinal))
                {
                    continue;
                }
                int outTok = (int)Math.Round(AsDouble(row, "outputTokens") ?? 0);
                if (outTok <= 0)
                {
                    continue;
                }
                int inTok = (int)Math.Round(AsDouble(row, "inputTokens") ?? 0);
                int cacheTok = (int)Math.Round(AsDouble(row, "cacheReadTokens") ?? 0);
                int thinkTok = (int)Math.Round(AsDouble(row, "thinkingTokens") ?? 0);
                matched.Add(new AntigravityGenerationSample
                {
                    InputTokens = inTok,
                    CacheReadTokens = cacheTok,
                    OutputTokens = outTok,
                    ThinkingTokens = thinkTok,
                    TtftMs = AsDouble(row, "ttftMs"),
                    StreamingMs = AsDouble(row, "streamingMs"),
                    DurationMs = AsDouble(row, "durationMs"),
                    ContextUsedTokens = (inTok + cacheTok) > 0 ? (int?)(inTok + cacheTok) : null,
                    ContextWindowTokens = null
                });
            }

            matched.Reverse();
            DateTimeOffset updatedAt = DateTimeOffset.UtcNow;
            if (latestTsMs.HasValue && latestTsMs.Value > 0 && latestTsMs.Value < 1e14)
            {
                try
                {
                    updatedAt = new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero).AddMilliseconds(latestTsMs.Value);
                }
                catch (ArgumentOutOfRangeException)
                {
                }
            }
            return Summarize(matched, updatedAt);
        }

        private static string AsString(Dictionary<string, object> dict, string key)
        {
            object v;
            return dict.TryGetValue(key, out v) ? v as string : null;
        }

        private static double? AsDouble(Dictionary<string, object> dict, string key)
        {
            object v;
            if (!dict.TryGetValue(key, out v) || v == null || v is bool)
            {
                return null;
            }
            if (v is int || v is long || v is double || v is decimal)
            {
                double d = Convert.ToDouble(v, CultureInfo.InvariantCulture);
                if (!double.IsNaN(d) && !double.IsInfinity(d))
                {
                    return d;
                }
            }
            return null;
        }
    }

    /// <summary>
    /// 零外部 DLL 的纯 C# 只读 SQLite3 + WAL 页扫描器，仅读取 gen_metadata 表的 data 二进制数值列。
    /// </summary>
    internal static class PureSqliteGenMetadataReader
    {
        private sealed class PageSource
        {
            private readonly Stream dbStream;
            private readonly Dictionary<uint, byte[]> walPages;
            public readonly int PageSize;
            public readonly int UsableSize;

            public PageSource(Stream dbStream, Dictionary<uint, byte[]> walPages, int pageSize, int usableSize)
            {
                this.dbStream = dbStream;
                this.walPages = walPages;
                PageSize = pageSize;
                UsableSize = usableSize;
            }

            public byte[] ReadPage(uint pageNumber)
            {
                if (pageNumber == 0)
                {
                    return null;
                }
                byte[] fromWal;
                if (walPages != null && walPages.TryGetValue(pageNumber, out fromWal))
                {
                    return fromWal;
                }
                long offset = (long)(pageNumber - 1) * PageSize;
                if (offset < 0 || offset + PageSize > dbStream.Length)
                {
                    return null;
                }
                byte[] buf = new byte[PageSize];
                dbStream.Seek(offset, SeekOrigin.Begin);
                int total = 0;
                while (total < PageSize)
                {
                    int read = dbStream.Read(buf, total, PageSize - total);
                    if (read <= 0)
                    {
                        break;
                    }
                    total += read;
                }
                return total == PageSize ? buf : null;
            }
        }

        internal sealed class SqliteRow
        {
            public long RowId;
            public object[] Columns;
        }

        internal static List<SqliteRow> ReadLatestTableRows(string dbPath, string tableName, int maxCols, int limit, out string createSql)
        {
            createSql = null;
            List<SqliteRow> empty = new List<SqliteRow>();
            if (string.IsNullOrWhiteSpace(dbPath) || string.IsNullOrWhiteSpace(tableName) || !File.Exists(dbPath))
            {
                return empty;
            }
            try
            {
                using (FileStream fs = new FileStream(dbPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                {
                    Dictionary<uint, byte[]> wal = TryReadWal(dbPath + "-wal");
                    return ReadLatestTableRowsFromStream(fs, wal, tableName, maxCols, limit, out createSql);
                }
            }
            catch (IOException)
            {
                return empty;
            }
            catch (UnauthorizedAccessException)
            {
                return empty;
            }
        }

        internal static List<SqliteRow> ReadLatestTableRowsFromStream(Stream dbStream, Dictionary<uint, byte[]> walPages, string tableName, int maxCols, int limit, out string createSql)
        {
            createSql = null;
            List<SqliteRow> empty = new List<SqliteRow>();
            if (dbStream == null || dbStream.Length < 100)
            {
                return empty;
            }
            byte[] header = new byte[100];
            dbStream.Seek(0, SeekOrigin.Begin);
            if (dbStream.Read(header, 0, 100) != 100)
            {
                return empty;
            }
            if (Encoding.ASCII.GetString(header, 0, 16) != "SQLite format 3\0")
            {
                return empty;
            }
            int rawPageSize = (header[16] << 8) | header[17];
            int pageSize = rawPageSize == 1 ? 65536 : rawPageSize;
            int reserved = header[20];
            int usableSize = pageSize - reserved;
            if (pageSize < 512 || pageSize > 65536 || usableSize < 480)
            {
                return empty;
            }
            PageSource source = new PageSource(dbStream, walPages, pageSize, usableSize);
            uint rootPage = 0;
            FindNamedTableRoot(source, 1, tableName, ref rootPage, ref createSql, 0);
            if (rootPage == 0)
            {
                return empty;
            }
            List<SqliteRow> rows = new List<SqliteRow>();
            CollectTableRowsReverse(source, rootPage, Math.Max(1, Math.Min(maxCols, 12)), Math.Max(1, Math.Min(limit, 5000)), rows, 0);
            rows.Reverse();
            return rows;
        }

        public static int FindColumnIndex(string createSql, string columnName, int fallbackIndex)
        {
            if (string.IsNullOrEmpty(createSql) || string.IsNullOrEmpty(columnName))
            {
                return fallbackIndex;
            }
            int open = createSql.IndexOf('(');
            int close = createSql.LastIndexOf(')');
            if (open < 0 || close <= open)
            {
                return fallbackIndex;
            }
            string[] parts = createSql.Substring(open + 1, close - open - 1).Split(',');
            for (int i = 0; i < parts.Length; i++)
            {
                string col = parts[i].Trim().Trim('"', '`', '[', ']');
                int sp = col.IndexOf(' ');
                string name = (sp > 0 ? col.Substring(0, sp) : col).Trim('"', '`', '[', ']');
                if (string.Equals(name, columnName, StringComparison.OrdinalIgnoreCase))
                {
                    return i;
                }
            }
            return fallbackIndex;
        }

        private static void FindNamedTableRoot(PageSource source, uint pageNum, string tableName, ref uint rootPage, ref string createSql, int depth)
        {
            if (rootPage != 0 || depth > 12)
            {
                return;
            }
            byte[] page = source.ReadPage(pageNum);
            if (page == null)
            {
                return;
            }
            int hdrOffset = pageNum == 1 ? 100 : 0;
            byte pageType = page[hdrOffset];
            int cellCount = ReadU16BE(page, hdrOffset + 3);
            int ptrArrayOffset = hdrOffset + (pageType == 0x05 ? 12 : 8);

            if (pageType == 0x05)
            {
                for (int i = 0; i < cellCount && rootPage == 0; i++)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    if (cellOff + 4 <= source.UsableSize)
                    {
                        uint child = ReadU32BE(page, cellOff);
                        FindNamedTableRoot(source, child, tableName, ref rootPage, ref createSql, depth + 1);
                    }
                }
                if (rootPage == 0)
                {
                    uint rightChild = ReadU32BE(page, hdrOffset + 8);
                    FindNamedTableRoot(source, rightChild, tableName, ref rootPage, ref createSql, depth + 1);
                }
            }
            else if (pageType == 0x0D)
            {
                for (int i = 0; i < cellCount && rootPage == 0; i++)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    byte[] payload = ReadTableLeafPayload(source, page, cellOff);
                    object[] cols = DecodeRecord(payload, 5);
                    if (cols != null && cols.Length >= 5 &&
                        string.Equals(cols[0] as string, "table", StringComparison.OrdinalIgnoreCase) &&
                        string.Equals(cols[1] as string, tableName, StringComparison.OrdinalIgnoreCase))
                    {
                        if (cols[3] is long)
                        {
                            long rp = (long)cols[3];
                            if (rp > 0 && rp <= uint.MaxValue)
                            {
                                rootPage = (uint)rp;
                                createSql = cols[4] as string;
                            }
                        }
                    }
                }
            }
        }

        private static void CollectTableRowsReverse(PageSource source, uint pageNum, int maxCols, int limit, List<SqliteRow> output, int depth)
        {
            if (output.Count >= limit || depth > 16)
            {
                return;
            }
            byte[] page = source.ReadPage(pageNum);
            if (page == null)
            {
                return;
            }
            int hdrOffset = pageNum == 1 ? 100 : 0;
            byte pageType = page[hdrOffset];
            int cellCount = ReadU16BE(page, hdrOffset + 3);
            int ptrArrayOffset = hdrOffset + (pageType == 0x05 ? 12 : 8);

            if (pageType == 0x05)
            {
                uint rightChild = ReadU32BE(page, hdrOffset + 8);
                CollectTableRowsReverse(source, rightChild, maxCols, limit, output, depth + 1);
                for (int i = cellCount - 1; i >= 0 && output.Count < limit; i--)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    if (cellOff + 4 <= source.UsableSize)
                    {
                        uint child = ReadU32BE(page, cellOff);
                        CollectTableRowsReverse(source, child, maxCols, limit, output, depth + 1);
                    }
                }
            }
            else if (pageType == 0x0D)
            {
                for (int i = cellCount - 1; i >= 0 && output.Count < limit; i--)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    long rowId;
                    byte[] payload = ReadTableLeafPayloadWithRowId(source, page, cellOff, out rowId);
                    object[] cols = DecodeRecord(payload, maxCols);
                    if (cols != null && cols.Length > 0)
                    {
                        output.Add(new SqliteRow { RowId = rowId, Columns = cols });
                    }
                }
            }
        }

        private static byte[] ReadTableLeafPayloadWithRowId(PageSource source, byte[] page, int cellOffset, out long rowId)
        {
            rowId = 0;
            if (cellOffset < 0 || cellOffset >= source.UsableSize)
            {
                return null;
            }
            int pos = cellOffset;
            long payloadLenLong;
            if (!ReadSqliteVarint(page, ref pos, source.UsableSize, out payloadLenLong) ||
                !ReadSqliteVarint(page, ref pos, source.UsableSize, out rowId))
            {
                return null;
            }
            return ReadTableLeafPayload(source, page, cellOffset);
        }

        public static List<byte[]> ReadLatestBlobs(string dbPath, int limit)
        {
            if (string.IsNullOrWhiteSpace(dbPath) || !File.Exists(dbPath))
            {
                return new List<byte[]>();
            }
            try
            {
                using (FileStream fs = new FileStream(dbPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                {
                    Dictionary<uint, byte[]> wal = TryReadWal(dbPath + "-wal");
                    return ReadLatestBlobsFromStream(fs, wal, limit);
                }
            }
            catch (IOException)
            {
                return new List<byte[]>();
            }
            catch (UnauthorizedAccessException)
            {
                return new List<byte[]>();
            }
        }

        public static List<byte[]> ReadLatestBlobsFromStream(Stream dbStream, Dictionary<uint, byte[]> walPages, int limit)
        {
            List<byte[]> empty = new List<byte[]>();
            if (dbStream == null || dbStream.Length < 100)
            {
                return empty;
            }

            byte[] header = new byte[100];
            dbStream.Seek(0, SeekOrigin.Begin);
            if (dbStream.Read(header, 0, 100) != 100)
            {
                return empty;
            }
            if (Encoding.ASCII.GetString(header, 0, 16) != "SQLite format 3\0")
            {
                return empty;
            }

            int rawPageSize = (header[16] << 8) | header[17];
            int pageSize = rawPageSize == 1 ? 65536 : rawPageSize;
            int reserved = header[20];
            int usableSize = pageSize - reserved;
            if (pageSize < 512 || pageSize > 65536 || usableSize < 480)
            {
                return empty;
            }

            if (walPages != null && walPages.Count > 0)
            {
                foreach (byte[] page in walPages.Values)
                {
                    if (page.Length != pageSize)
                    {
                        walPages = null;
                    }
                    break;
                }
            }

            PageSource source = new PageSource(dbStream, walPages, pageSize, usableSize);
            uint rootPage = 0;
            int dataColIndex = 1;
            FindGenMetadataRoot(source, 1, ref rootPage, ref dataColIndex, 0);
            if (rootPage == 0)
            {
                return empty;
            }

            List<byte[]> newestFirst = new List<byte[]>();
            CollectTableBlobsReverse(source, rootPage, dataColIndex, Math.Max(1, Math.Min(limit, 64)), newestFirst, 0);
            newestFirst.Reverse();
            return newestFirst;
        }

        private static Dictionary<uint, byte[]> TryReadWal(string walPath)
        {
            if (!File.Exists(walPath))
            {
                return null;
            }
            try
            {
                using (FileStream fs = new FileStream(walPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                {
                    if (fs.Length < 32 || fs.Length > 128 * 1024 * 1024)
                    {
                        return null;
                    }
                    byte[] hdr = new byte[32];
                    if (fs.Read(hdr, 0, 32) != 32)
                    {
                        return null;
                    }
                    uint magic = ReadU32BE(hdr, 0);
                    if (magic != 0x377F0682U && magic != 0x377F0683U)
                    {
                        return null;
                    }
                    int pageSize = (int)ReadU32BE(hdr, 8);
                    if (pageSize < 512 || pageSize > 65536)
                    {
                        return null;
                    }
                    uint salt1 = ReadU32BE(hdr, 16);
                    uint salt2 = ReadU32BE(hdr, 20);

                    Dictionary<uint, byte[]> committed = new Dictionary<uint, byte[]>();
                    List<KeyValuePair<uint, byte[]>> pending = new List<KeyValuePair<uint, byte[]>>();
                    byte[] frameHdr = new byte[24];
                    while (fs.Position + 24 + pageSize <= fs.Length)
                    {
                        if (fs.Read(frameHdr, 0, 24) != 24)
                        {
                            break;
                        }
                        uint pageNum = ReadU32BE(frameHdr, 0);
                        uint dbSizeAfterCommit = ReadU32BE(frameHdr, 4);
                        uint fSalt1 = ReadU32BE(frameHdr, 8);
                        uint fSalt2 = ReadU32BE(frameHdr, 12);
                        if (pageNum == 0 || fSalt1 != salt1 || fSalt2 != salt2)
                        {
                            break;
                        }
                        byte[] pageBuf = new byte[pageSize];
                        int total = 0;
                        while (total < pageSize)
                        {
                            int r = fs.Read(pageBuf, total, pageSize - total);
                            if (r <= 0)
                            {
                                break;
                            }
                            total += r;
                        }
                        if (total != pageSize)
                        {
                            break;
                        }
                        pending.Add(new KeyValuePair<uint, byte[]>(pageNum, pageBuf));
                        if (dbSizeAfterCommit > 0)
                        {
                            for (int i = 0; i < pending.Count; i++)
                            {
                                committed[pending[i].Key] = pending[i].Value;
                            }
                            pending.Clear();
                        }
                    }
                    return committed;
                }
            }
            catch (IOException)
            {
                return null;
            }
            catch (UnauthorizedAccessException)
            {
                return null;
            }
        }

        private static void FindGenMetadataRoot(PageSource source, uint pageNum, ref uint rootPage, ref int dataColIndex, int depth)
        {
            if (rootPage != 0 || depth > 12)
            {
                return;
            }
            byte[] page = source.ReadPage(pageNum);
            if (page == null)
            {
                return;
            }
            int hdrOffset = pageNum == 1 ? 100 : 0;
            byte pageType = page[hdrOffset];
            int cellCount = ReadU16BE(page, hdrOffset + 3);
            int ptrArrayOffset = hdrOffset + (pageType == 0x05 ? 12 : 8);

            if (pageType == 0x05)
            {
                for (int i = 0; i < cellCount && rootPage == 0; i++)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    if (cellOff + 4 <= source.UsableSize)
                    {
                        uint child = ReadU32BE(page, cellOff);
                        FindGenMetadataRoot(source, child, ref rootPage, ref dataColIndex, depth + 1);
                    }
                }
                if (rootPage == 0)
                {
                    uint rightChild = ReadU32BE(page, hdrOffset + 8);
                    FindGenMetadataRoot(source, rightChild, ref rootPage, ref dataColIndex, depth + 1);
                }
            }
            else if (pageType == 0x0D)
            {
                for (int i = 0; i < cellCount && rootPage == 0; i++)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    byte[] payload = ReadTableLeafPayload(source, page, cellOff);
                    object[] cols = DecodeRecord(payload, 5);
                    if (cols != null && cols.Length >= 5 &&
                        string.Equals(cols[0] as string, "table", StringComparison.OrdinalIgnoreCase) &&
                        string.Equals(cols[1] as string, "gen_metadata", StringComparison.OrdinalIgnoreCase))
                    {
                        if (cols[3] is long)
                        {
                            long rp = (long)cols[3];
                            if (rp > 0 && rp <= uint.MaxValue)
                            {
                                rootPage = (uint)rp;
                                dataColIndex = InferDataColumnIndex(cols[4] as string);
                            }
                        }
                    }
                }
            }
        }

        private static int InferDataColumnIndex(string createSql)
        {
            if (string.IsNullOrEmpty(createSql))
            {
                return 1;
            }
            int open = createSql.IndexOf('(');
            int close = createSql.LastIndexOf(')');
            if (open < 0 || close <= open)
            {
                return 1;
            }
            string[] parts = createSql.Substring(open + 1, close - open - 1).Split(',');
            for (int i = 0; i < parts.Length; i++)
            {
                string col = parts[i].Trim().Trim('"', '`', '[', ']');
                int sp = col.IndexOf(' ');
                string name = (sp > 0 ? col.Substring(0, sp) : col).Trim('"', '`', '[', ']');
                if (string.Equals(name, "data", StringComparison.OrdinalIgnoreCase))
                {
                    return i;
                }
            }
            return 1;
        }

        private static void CollectTableBlobsReverse(PageSource source, uint pageNum, int dataColIndex, int limit, List<byte[]> output, int depth)
        {
            if (output.Count >= limit || depth > 16)
            {
                return;
            }
            byte[] page = source.ReadPage(pageNum);
            if (page == null)
            {
                return;
            }
            int hdrOffset = pageNum == 1 ? 100 : 0;
            byte pageType = page[hdrOffset];
            int cellCount = ReadU16BE(page, hdrOffset + 3);
            int ptrArrayOffset = hdrOffset + (pageType == 0x05 ? 12 : 8);

            if (pageType == 0x05)
            {
                uint rightChild = ReadU32BE(page, hdrOffset + 8);
                CollectTableBlobsReverse(source, rightChild, dataColIndex, limit, output, depth + 1);
                for (int i = cellCount - 1; i >= 0 && output.Count < limit; i--)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    if (cellOff + 4 <= source.UsableSize)
                    {
                        uint child = ReadU32BE(page, cellOff);
                        CollectTableBlobsReverse(source, child, dataColIndex, limit, output, depth + 1);
                    }
                }
            }
            else if (pageType == 0x0D)
            {
                for (int i = cellCount - 1; i >= 0 && output.Count < limit; i--)
                {
                    int cellOff = ReadU16BE(page, ptrArrayOffset + i * 2);
                    byte[] payload = ReadTableLeafPayload(source, page, cellOff);
                    object[] cols = DecodeRecord(payload, dataColIndex + 1);
                    if (cols != null && cols.Length > dataColIndex)
                    {
                        byte[] blob = cols[dataColIndex] as byte[];
                        if (blob != null && blob.Length > 0 && blob.Length <= 262144)
                        {
                            output.Add(blob);
                        }
                    }
                }
            }
        }

        private static byte[] ReadTableLeafPayload(PageSource source, byte[] page, int cellOffset)
        {
            if (cellOffset < 0 || cellOffset >= source.UsableSize)
            {
                return null;
            }
            int pos = cellOffset;
            long payloadLenLong;
            long rowId;
            if (!ReadSqliteVarint(page, ref pos, source.UsableSize, out payloadLenLong) ||
                !ReadSqliteVarint(page, ref pos, source.UsableSize, out rowId))
            {
                return null;
            }
            if (payloadLenLong <= 0 || payloadLenLong > 262144)
            {
                return null;
            }

            int payloadLen = (int)payloadLenLong;
            int u = source.UsableSize;
            int maxLocal = u - 35;
            int minLocal = ((u - 12) * 32 / 255) - 23;
            int localLen;
            if (payloadLen <= maxLocal)
            {
                localLen = payloadLen;
            }
            else
            {
                int k = minLocal + ((payloadLen - minLocal) % (u - 4));
                localLen = k <= maxLocal ? k : minLocal;
            }
            if (localLen < 0 || pos + localLen > u)
            {
                return null;
            }

            byte[] result = new byte[payloadLen];
            Buffer.BlockCopy(page, pos, result, 0, localLen);
            int copied = localLen;

            if (copied < payloadLen)
            {
                if (pos + localLen + 4 > u)
                {
                    return null;
                }
                uint overflowPage = ReadU32BE(page, pos + localLen);
                int hops = 0;
                while (copied < payloadLen && overflowPage != 0 && hops < 64)
                {
                    hops++;
                    byte[] ov = source.ReadPage(overflowPage);
                    if (ov == null)
                    {
                        return null;
                    }
                    overflowPage = ReadU32BE(ov, 0);
                    int take = Math.Min(payloadLen - copied, u - 4);
                    Buffer.BlockCopy(ov, 4, result, copied, take);
                    copied += take;
                }
                if (copied < payloadLen)
                {
                    return null;
                }
            }
            return result;
        }

        private static object[] DecodeRecord(byte[] payload, int maxColumns)
        {
            if (payload == null || payload.Length < 2)
            {
                return null;
            }
            int pos = 0;
            long headerSizeLong;
            if (!ReadSqliteVarint(payload, ref pos, payload.Length, out headerSizeLong) ||
                headerSizeLong < 1 || headerSizeLong > payload.Length)
            {
                return null;
            }
            int headerEnd = (int)headerSizeLong;
            List<long> serialTypes = new List<long>();
            while (pos < headerEnd)
            {
                long st;
                if (!ReadSqliteVarint(payload, ref pos, headerEnd, out st))
                {
                    return null;
                }
                serialTypes.Add(st);
                if (serialTypes.Count >= 32)
                {
                    break;
                }
            }

            int colCount = Math.Min(serialTypes.Count, maxColumns);
            object[] values = new object[colCount];
            int dataPos = headerEnd;
            for (int i = 0; i < colCount; i++)
            {
                long st = serialTypes[i];
                if (st == 0)
                {
                    values[i] = null;
                }
                else if (st == 1)
                {
                    if (dataPos + 1 > payload.Length) return null;
                    values[i] = (long)(sbyte)payload[dataPos++];
                }
                else if (st == 2)
                {
                    if (dataPos + 2 > payload.Length) return null;
                    values[i] = (long)(short)((payload[dataPos] << 8) | payload[dataPos + 1]);
                    dataPos += 2;
                }
                else if (st == 3)
                {
                    if (dataPos + 3 > payload.Length) return null;
                    int v = (payload[dataPos] << 16) | (payload[dataPos + 1] << 8) | payload[dataPos + 2];
                    if ((v & 0x800000) != 0) v |= unchecked((int)0xFF000000);
                    values[i] = (long)v;
                    dataPos += 3;
                }
                else if (st == 4)
                {
                    if (dataPos + 4 > payload.Length) return null;
                    values[i] = (long)(int)ReadU32BE(payload, dataPos);
                    dataPos += 4;
                }
                else if (st == 5)
                {
                    if (dataPos + 6 > payload.Length) return null;
                    long v = 0;
                    for (int b = 0; b < 6; b++) v = (v << 8) | payload[dataPos + b];
                    if ((payload[dataPos] & 0x80) != 0) v |= unchecked((long)0xFFFF000000000000UL);
                    values[i] = v;
                    dataPos += 6;
                }
                else if (st == 6)
                {
                    if (dataPos + 8 > payload.Length) return null;
                    long v = 0;
                    for (int b = 0; b < 8; b++) v = (v << 8) | payload[dataPos + b];
                    values[i] = v;
                    dataPos += 8;
                }
                else if (st == 7)
                {
                    if (dataPos + 8 > payload.Length) return null;
                    dataPos += 8;
                    values[i] = null;
                }
                else if (st == 8)
                {
                    values[i] = 0L;
                }
                else if (st == 9)
                {
                    values[i] = 1L;
                }
                else if (st >= 12 && (st % 2) == 0)
                {
                    int len = (int)((st - 12) / 2);
                    if (len < 0 || dataPos + len > payload.Length) return null;
                    byte[] blob = new byte[len];
                    Buffer.BlockCopy(payload, dataPos, blob, 0, len);
                    dataPos += len;
                    values[i] = blob;
                }
                else if (st >= 13 && (st % 2) == 1)
                {
                    int len = (int)((st - 13) / 2);
                    if (len < 0 || dataPos + len > payload.Length) return null;
                    values[i] = Encoding.UTF8.GetString(payload, dataPos, len);
                    dataPos += len;
                }
                else
                {
                    return null;
                }
            }
            return values;
        }

        private static bool ReadSqliteVarint(byte[] data, ref int offset, int end, out long value)
        {
            ulong v = 0;
            for (int i = 0; i < 8; i++)
            {
                if (offset >= end)
                {
                    value = 0;
                    return false;
                }
                byte b = data[offset++];
                v = (v << 7) | (ulong)(b & 0x7F);
                if ((b & 0x80) == 0)
                {
                    value = unchecked((long)v);
                    return true;
                }
            }
            if (offset >= end)
            {
                value = 0;
                return false;
            }
            v = (v << 8) | data[offset++];
            value = unchecked((long)v);
            return true;
        }

        private static int ReadU16BE(byte[] b, int offset)
        {
            return (b[offset] << 8) | b[offset + 1];
        }

        private static uint ReadU32BE(byte[] b, int offset)
        {
            return ((uint)b[offset] << 24) | ((uint)b[offset + 1] << 16) | ((uint)b[offset + 2] << 8) | b[offset + 3];
        }
    }

    /// <summary>
    /// Windows 端 Antigravity 双兜底只读速率读取器：优先纯 C# 读取 conversations/*.db 的 gen_metadata，其次回退读取 agy-powertools 数值缓存。
    /// </summary>
    internal sealed class AntigravityTelemetryReader
    {
        private readonly string homeDirectory;
        private readonly object gate = new object();
        private string cachedStamp = string.Empty;
        private TokenTelemetrySnapshot cachedSnapshot;

        public AntigravityTelemetryReader(string homeDirectory = null)
        {
            this.homeDirectory = string.IsNullOrEmpty(homeDirectory)
                ? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)
                : homeDirectory;
        }

        public TokenTelemetrySnapshot ReadLatest(bool force = false)
        {
            lock (gate)
            {
                string baseDir = Path.Combine(homeDirectory, ".gemini", "antigravity");
                string convDir = Path.Combine(baseDir, "conversations");
                List<DbCandidate> candidates = new List<DbCandidate>();

                if (Directory.Exists(convDir))
                {
                    try
                    {
                        foreach (string file in Directory.GetFiles(convDir, "*.db"))
                        {
                            DateTime dbTime;
                            long dbLen;
                            FileMeta(file, out dbTime, out dbLen);
                            DateTime walTime;
                            long walLen;
                            FileMeta(file + "-wal", out walTime, out walLen);
                            DateTime mtime = walTime > dbTime ? walTime : dbTime;
                            candidates.Add(new DbCandidate
                            {
                                Path = file,
                                UpdatedUtc = mtime,
                                Stamp = Path.GetFileName(file) + ":" + dbTime.Ticks + ":" + dbLen + ":" + walTime.Ticks + ":" + walLen
                            });
                        }
                    }
                    catch (IOException)
                    {
                    }
                    catch (UnauthorizedAccessException)
                    {
                    }
                }

                candidates.Sort(delegate(DbCandidate a, DbCandidate b) { return b.UpdatedUtc.CompareTo(a.UpdatedUtc); });
                int topCount = Math.Min(5, candidates.Count);

                string cachePath = Path.Combine(baseDir, "plugin_data", "agy-powertools", "usage-history-cache.json");
                DateTime cacheTime;
                long cacheLen;
                FileMeta(cachePath, out cacheTime, out cacheLen);

                StringBuilder stampBuilder = new StringBuilder();
                for (int i = 0; i < topCount; i++)
                {
                    stampBuilder.Append(candidates[i].Stamp).Append('|');
                }
                stampBuilder.Append("#cache:").Append(cacheTime.Ticks).Append(':').Append(cacheLen);
                string stamp = stampBuilder.ToString();

                if (!force && string.Equals(stamp, cachedStamp, StringComparison.Ordinal))
                {
                    return cachedSnapshot;
                }

                TokenTelemetrySnapshot resolved = null;
                for (int i = 0; i < topCount; i++)
                {
                    List<byte[]> blobs = PureSqliteGenMetadataReader.ReadLatestBlobs(candidates[i].Path, 32);
                    if (blobs.Count > 0)
                    {
                        TokenTelemetrySnapshot summary = AntigravityTelemetryParser.SummarizeBlobs(
                            blobs,
                            new DateTimeOffset(candidates[i].UpdatedUtc, TimeSpan.Zero));
                        if (summary != null)
                        {
                            resolved = summary;
                            break;
                        }
                    }
                }

                if (resolved == null && cacheLen > 0 && cacheLen <= 4 * 1024 * 1024)
                {
                    try
                    {
                        resolved = AntigravityTelemetryParser.ParseUsageHistoryCache(File.ReadAllText(cachePath, Encoding.UTF8));
                    }
                    catch (IOException)
                    {
                    }
                    catch (UnauthorizedAccessException)
                    {
                    }
                }

                cachedStamp = stamp;
                cachedSnapshot = resolved;
                return resolved;
            }
        }

        private static void FileMeta(string path, out DateTime lastWriteUtc, out long length)
        {
            lastWriteUtc = DateTime.MinValue;
            length = 0;
            try
            {
                if (File.Exists(path))
                {
                    FileInfo info = new FileInfo(path);
                    lastWriteUtc = info.LastWriteTimeUtc;
                    length = info.Length;
                }
            }
            catch (IOException)
            {
            }
            catch (UnauthorizedAccessException)
            {
            }
        }

        private sealed class DbCandidate
        {
            public string Path;
            public DateTime UpdatedUtc;
            public string Stamp;
        }
    }

    internal static class TokenTelemetrySelfTest
    {
        public static void VerifyAll()
        {
            // 1. Codex rollout tail telemetry
            string jsonl =
                "{\"timestamp\":\"2026-11-29T08:00:00.000Z\",\"type\":\"event_msg\",\"payload\":{\"type\":\"task_started\",\"model_context_window\":258400}}\n" +
                "{\"timestamp\":\"2026-11-29T08:00:10.000Z\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"info\":{\"last_token_usage\":{\"input_tokens\":64000,\"cached_input_tokens\":60800,\"output_tokens\":630,\"total_tokens\":64630},\"model_context_window\":258400}}}\n" +
                "{\"timestamp\":\"2026-11-29T08:00:20.000Z\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"info\":{\"last_token_usage\":{\"input_tokens\":65000,\"cached_input_tokens\":61750,\"output_tokens\":800,\"total_tokens\":65800},\"model_context_window\":258400}}}\n";
            TokenTelemetrySnapshot codex = CodexTelemetryParser.ParseTailText(jsonl, false, DateTimeOffset.UtcNow);
            if (codex == null || Math.Abs(codex.TokensPerSecond - 80.0) > 0.2 || codex.ContextWindowTokens != 258400 || codex.CachedInputTokens != 61750 || codex.RecentSpeeds.Length != 2)
            {
                throw new Exception("Codex 只读速率遥测自测失败");
            }

            // 2. Antigravity Protobuf + buffered-tail flush + SQLite page reader + JSON cache fallback
            byte[] pb1 = BuildGenBlob(4000, 196000, 1000, 400, 5, 10, 200000, 500000);
            byte[] pb2 = BuildGenBlob(2000, 198000, 2400, 1200, 4, 20, 250000, 500000);
            TokenTelemetrySnapshot agy = AntigravityTelemetryParser.SummarizeBlobs(new List<byte[]> { pb1, pb2 }, DateTimeOffset.UtcNow);
            if (agy == null || Math.Abs(agy.TokensPerSecond - 120.0) > 0.2 || agy.ContextUsedTokens != 250000 || agy.ContextWindowTokens != 500000 || agy.TotalInputTokens != 200000)
            {
                throw new Exception("Antigravity Protobuf 速率解码自测失败");
            }

            double bufferedTps;
            double bufferedDur;
            if (!AntigravityTelemetryParser.TryResolveSpeed(1000, 19800, 200, 20000, out bufferedTps, out bufferedDur) || Math.Abs(bufferedTps - 50.0) > 0.2)
            {
                throw new Exception("Antigravity 尾包速率回退自测失败");
            }

            // 3. Minimal 2-page valid SQLite3 image in memory (page 1 = sqlite_master, page 2 = gen_metadata)
            byte[] dbBytes = BuildMinimalGenMetadataSqlite(pb2);
            using (MemoryStream ms = new MemoryStream(dbBytes))
            {
                List<byte[]> blobs = PureSqliteGenMetadataReader.ReadLatestBlobsFromStream(ms, null, 16);
                TokenTelemetrySnapshot fromDb = AntigravityTelemetryParser.SummarizeBlobs(blobs, DateTimeOffset.UtcNow);
                if (fromDb == null || Math.Abs(fromDb.TokensPerSecond - 120.0) > 0.2)
                {
                    throw new Exception("纯 C# SQLite3 gen_metadata 只读解析自测失败");
                }
            }

            // 4. usage-history-cache.json fallback
            string cacheJson = "[{\"conversationId\":\"c-new\",\"timestampMs\":1795943275000,\"inputTokens\":2500,\"cacheReadTokens\":197500,\"outputTokens\":1200,\"thinkingTokens\":500,\"ttftMs\":5000,\"streamingMs\":10000,\"durationMs\":15000}]";
            TokenTelemetrySnapshot fromCache = AntigravityTelemetryParser.ParseUsageHistoryCache(cacheJson);
            if (fromCache == null || Math.Abs(fromCache.TokensPerSecond - 120.0) > 0.2 || fromCache.TotalInputTokens != 200000)
            {
                throw new Exception("Antigravity 数值缓存兜底自测失败");
            }
        }

        private static byte[] BuildGenBlob(ulong inTok, ulong cacheTok, ulong outTok, ulong thinkTok, ulong ttftSec, ulong streamSec, ulong ctxUsed, ulong ctxMax)
        {
            MemoryStream usage = new MemoryStream();
            WritePbVarintField(usage, 2, inTok);
            WritePbVarintField(usage, 3, outTok);
            WritePbVarintField(usage, 5, cacheTok);
            WritePbVarintField(usage, 9, thinkTok);

            MemoryStream ctx = new MemoryStream();
            WritePbVarintField(ctx, 1, ctxUsed);
            WritePbVarintField(ctx, 4, ctxMax);

            MemoryStream start = new MemoryStream();
            WritePbBytesField(start, 10, ctx.ToArray());

            MemoryStream ttft = new MemoryStream();
            WritePbVarintField(ttft, 1, ttftSec);
            MemoryStream stream = new MemoryStream();
            WritePbVarintField(stream, 1, streamSec);

            MemoryStream chat = new MemoryStream();
            WritePbBytesField(chat, 4, usage.ToArray());
            WritePbBytesField(chat, 9, start.ToArray());
            WritePbBytesField(chat, 11, ttft.ToArray());
            WritePbBytesField(chat, 12, stream.ToArray());

            MemoryStream root = new MemoryStream();
            WritePbBytesField(root, 1, chat.ToArray());
            return root.ToArray();
        }

        private static void WritePbVarint(Stream s, ulong v)
        {
            do
            {
                byte b = (byte)(v & 0x7F);
                v >>= 7;
                if (v != 0) b |= 0x80;
                s.WriteByte(b);
            } while (v != 0);
        }

        private static void WritePbVarintField(Stream s, ulong num, ulong val)
        {
            WritePbVarint(s, (num << 3) | 0UL);
            WritePbVarint(s, val);
        }

        private static void WritePbBytesField(Stream s, ulong num, byte[] bytes)
        {
            WritePbVarint(s, (num << 3) | 2UL);
            WritePbVarint(s, (ulong)bytes.Length);
            s.Write(bytes, 0, bytes.Length);
        }

        private static byte[] BuildMinimalGenMetadataSqlite(byte[] genBlob)
        {
            const int pageSize = 4096;
            byte[] image = new byte[pageSize * 2];
            byte[] magic = Encoding.ASCII.GetBytes("SQLite format 3\0");
            Buffer.BlockCopy(magic, 0, image, 0, 16);
            image[16] = (byte)(pageSize >> 8);
            image[17] = (byte)(pageSize & 0xFF);
            image[18] = 1;
            image[19] = 1;
            image[21] = 64;
            image[22] = 32;
            image[23] = 32;
            image[31] = 2; // 2 pages

            // Page 1: sqlite_master leaf with 1 table row ("table", "gen_metadata", "gen_metadata", 2, "CREATE TABLE gen_metadata (idx INTEGER PRIMARY KEY, data BLOB)")
            byte[] masterRec = BuildSqliteRecord(new object[]
            {
                "table",
                "gen_metadata",
                "gen_metadata",
                2L,
                "CREATE TABLE gen_metadata (idx INTEGER PRIMARY KEY, data BLOB)"
            });
            WriteSingleLeafPage(image, 0, 100, pageSize, 1, masterRec);

            // Page 2: gen_metadata leaf with 1 row (NULL for integer primary key alias, genBlob)
            byte[] genRec = BuildSqliteRecord(new object[] { null, genBlob });
            WriteSingleLeafPage(image, pageSize, 0, pageSize, 1, genRec);
            return image;
        }

        private static void WriteSingleLeafPage(byte[] image, int pageStart, int headerOffset, int pageSize, int rowId, byte[] record)
        {
            MemoryStream cell = new MemoryStream();
            WriteSqliteVarint(cell, record.Length);
            WriteSqliteVarint(cell, rowId);
            cell.Write(record, 0, record.Length);
            byte[] cellBytes = cell.ToArray();

            int cellPos = pageSize - cellBytes.Length;
            Buffer.BlockCopy(cellBytes, 0, image, pageStart + cellPos, cellBytes.Length);

            int h = pageStart + headerOffset;
            image[h + 0] = 0x0D; // table leaf
            image[h + 3] = 0;
            image[h + 4] = 1; // 1 cell
            image[h + 5] = (byte)(cellPos >> 8);
            image[h + 6] = (byte)(cellPos & 0xFF);
            image[h + 8] = (byte)(cellPos >> 8);
            image[h + 9] = (byte)(cellPos & 0xFF);
        }

        private static byte[] BuildSqliteRecord(object[] cols)
        {
            MemoryStream types = new MemoryStream();
            MemoryStream body = new MemoryStream();
            for (int i = 0; i < cols.Length; i++)
            {
                object c = cols[i];
                if (c == null)
                {
                    WriteSqliteVarint(types, 0);
                }
                else if (c is long)
                {
                    WriteSqliteVarint(types, 1);
                    body.WriteByte((byte)(long)c);
                }
                else if (c is string)
                {
                    byte[] utf8 = Encoding.UTF8.GetBytes((string)c);
                    WriteSqliteVarint(types, utf8.Length * 2 + 13);
                    body.Write(utf8, 0, utf8.Length);
                }
                else if (c is byte[])
                {
                    byte[] b = (byte[])c;
                    WriteSqliteVarint(types, b.Length * 2 + 12);
                    body.Write(b, 0, b.Length);
                }
            }
            byte[] typeBytes = types.ToArray();
            int hdrSize = typeBytes.Length + 1;
            MemoryStream rec = new MemoryStream();
            WriteSqliteVarint(rec, hdrSize);
            rec.Write(typeBytes, 0, typeBytes.Length);
            byte[] bodyBytes = body.ToArray();
            rec.Write(bodyBytes, 0, bodyBytes.Length);
            return rec.ToArray();
        }

        private static void WriteSqliteVarint(Stream s, int value)
        {
            if (value < 0x80)
            {
                s.WriteByte((byte)value);
                return;
            }
            byte[] tmp = new byte[9];
            int idx = 8;
            uint v = (uint)value;
            tmp[idx--] = (byte)(v & 0x7F);
            v >>= 7;
            while (v > 0 && idx >= 0)
            {
                tmp[idx--] = (byte)((v & 0x7F) | 0x80);
                v >>= 7;
            }
            s.Write(tmp, idx + 1, 8 - idx);
        }
    }
}
