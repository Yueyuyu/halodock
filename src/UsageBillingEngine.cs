using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using System.Web.Script.Serialization;

namespace CodexQuotaOverlay
{
    internal sealed class UsagePriceRule
    {
        public string id;
        public string displayName;
        public string provider;
        public double inputPerMillion;
        public double cachedInputPerMillion;
        public double cacheWritePerMillion;
        public double outputPerMillion;
        public bool isCustom;

        internal UsagePriceRule Clone()
        {
            return new UsagePriceRule
            {
                id = id,
                displayName = displayName,
                provider = provider,
                inputPerMillion = inputPerMillion,
                cachedInputPerMillion = cachedInputPerMillion,
                cacheWritePerMillion = cacheWritePerMillion,
                outputPerMillion = outputPerMillion,
                isCustom = isCustom
            };
        }
    }

    internal sealed class UsageRequestRecord
    {
        public string Id;
        public string AppId;
        public long TimestampMs;
        public string ModelName;
        public string ProjectLabel;
        public int UncachedInputTokens;
        public int CachedInputTokens;
        public int CacheWriteTokens;
        public int OutputTokens;
        public int ReasoningTokens;
        public double? DurationSeconds;
        public double? TokensPerSecond;
        public string Status; // "success" | "error" | "aborted"
        public int Retries;
        public string ErrorSummary;

        public int TotalTokens
        {
            get { return Math.Max(0, UncachedInputTokens) + Math.Max(0, CachedInputTokens) + Math.Max(0, CacheWriteTokens) + Math.Max(0, OutputTokens); }
        }
    }

    internal sealed class UsageErrorRecord
    {
        public string Id;
        public string AppId;
        public long TimestampMs;
        public string Source;
        public string Severity; // "error" | "warning"
        public string Category;
        public string ModelName;
        public string Detail;
    }

    internal sealed class UsageQuotaHistoryPoint
    {
        public long timestampMs;
        public string appID;
        public string windowID;
        public string windowLabel;
        public int remaining;
        public long? resetsAtMs;
    }

    internal sealed class UsageLiveWindowInfo
    {
        public string Id;
        public string Label;
        public string ShortTag;
        public string Group;
        public int Remaining;
        public double RemainingPercent;
        public long? ResetsAtMs;
    }

    internal sealed class UsageLiveQuotaInfo
    {
        public string AppId;
        public bool IsOpen;
        public string QuotaState;
        public string SourceLabel;
        public string Notice;
        public List<UsageLiveWindowInfo> Windows;
    }

    internal static class UsagePricingCatalog
    {
        internal static List<UsagePriceRule> CreateDefaults()
        {
            return new List<UsagePriceRule>
            {
                Rule("gpt-6.2", "GPT-6.2 / Astra", "OpenAI", 2.50, 0.25, 0, 15.00),
                Rule("gpt-5.4", "GPT-5.4", "OpenAI", 2.00, 0.20, 0, 14.00),
                Rule("gpt-5.3-codex", "GPT-5.3 Codex", "OpenAI", 1.75, 0.175, 0, 14.00),
                Rule("gpt-5-mini", "GPT-5 Mini", "OpenAI", 0.25, 0.025, 0, 2.00),
                Rule("gpt-5", "GPT-5 系列", "OpenAI", 1.25, 0.125, 0, 10.00),
                Rule("o3", "OpenAI o3", "OpenAI", 2.00, 0.50, 0, 8.00),
                Rule("gpt-oss-120b", "GPT-OSS 120B", "OpenAI", 0.15, 0.04, 0, 0.60),
                Rule("gemini-4-carbon", "Gemini 4 Carbon", "Google", 4.00, 0.20, 0, 20.00),
                Rule("gemini-4-argon", "Gemini 4 Argon", "Google", 4.00, 0.20, 0, 20.00),
                Rule("gemini-4-neon", "Gemini 4 Neon", "Google", 3.00, 0.15, 0, 15.00),
                Rule("gemini-4-hydrogen", "Gemini 4 Hydrogen", "Google", 1.50, 0.075, 0, 7.50),
                Rule("gemini-3.8-flash", "Gemini 3.8 Flash", "Google", 0.75, 0.075, 0, 3.75),
                Rule("gemini-3.6-flash", "Gemini 3.6 Flash", "Google", 0.75, 0.075, 0, 3.75),
                Rule("gemini-3.5-flash", "Gemini 3.5 Flash", "Google", 0.30, 0.03, 0, 2.50),
                Rule("gemini-3.1-pro", "Gemini 3.1 Pro", "Google", 2.00, 0.20, 0, 12.00),
                Rule("gemini-2.5-pro", "Gemini 2.5 Pro", "Google", 1.25, 0.125, 0, 10.00),
                Rule("gemini-2.5-flash", "Gemini 2.5 Flash", "Google", 0.30, 0.03, 0, 2.50),
                Rule("claude-opus-5-5", "Claude Opus 5.5", "Anthropic", 4.00, 0.20, 5.00, 20.00),
                Rule("claude-sonnet-5-5", "Claude Sonnet 5.5", "Anthropic", 2.00, 0.10, 2.50, 10.00),
                Rule("claude-haiku-5-5", "Claude Haiku 5.5", "Anthropic", 0.10, 0.01, 0.125, 0.50),
                Rule("claude-opus-5", "Claude Opus 5", "Anthropic", 5.00, 0.50, 6.25, 25.00),
                Rule("claude-sonnet-5", "Claude Sonnet 5", "Anthropic", 2.00, 0.20, 2.50, 10.00),
                Rule("claude-opus-4", "Claude Opus 4.x", "Anthropic", 5.00, 0.50, 6.25, 25.00),
                Rule("claude-sonnet-4", "Claude Sonnet 4.x", "Anthropic", 3.00, 0.30, 3.75, 15.00),
                Rule("claude-haiku-4", "Claude Haiku 4.x", "Anthropic", 1.00, 0.10, 1.25, 5.00),
                Rule("default", "默认兜底单价", "通用", 2.00, 0.20, 0, 10.00)
            };
        }

        private static UsagePriceRule Rule(string id, string name, string provider, double inp, double cache, double cw, double outp)
        {
            return new UsagePriceRule
            {
                id = id,
                displayName = name,
                provider = provider,
                inputPerMillion = inp,
                cachedInputPerMillion = cache,
                cacheWritePerMillion = cw,
                outputPerMillion = outp,
                isCustom = false
            };
        }

        internal static string NormalizeKey(string rawModel)
        {
            if (string.IsNullOrWhiteSpace(rawModel))
            {
                return "";
            }
            string lower = rawModel.Trim().ToLowerInvariant();
            if (lower.IndexOf("orchestrator", StringComparison.Ordinal) >= 0)
            {
                if (lower.IndexOf("hydrogen", StringComparison.Ordinal) >= 0) return "gemini-4-hydrogen";
                if (lower.IndexOf("neon", StringComparison.Ordinal) >= 0) return "gemini-4-neon";
                if (lower.IndexOf("argon", StringComparison.Ordinal) >= 0) return "gemini-4-argon";
                if (lower.IndexOf("carbon", StringComparison.Ordinal) >= 0) return "gemini-4-carbon";
                return "gemini-4-carbon";
            }
            StringBuilder cleaned = new StringBuilder(lower.Length);
            int depth = 0;
            for (int i = 0; i < lower.Length; i++)
            {
                char ch = lower[i];
                if (ch == '(') { depth++; continue; }
                if (ch == ')') { depth = Math.Max(0, depth - 1); continue; }
                if (depth == 0) cleaned.Append(ch);
            }
            string[] tokens = cleaned.ToString().Split(new char[] { ' ', '\t', '_', '/' }, StringSplitOptions.RemoveEmptyEntries);
            string joined = string.Join("-", tokens);
            if (joined.StartsWith("claude-", StringComparison.Ordinal))
            {
                joined = joined.Replace('.', '-');
            }
            return joined;
        }

        internal static UsagePriceRule ResolveRule(string rawModel, IList<UsagePriceRule> rules)
        {
            IList<UsagePriceRule> list = (rules != null && rules.Count > 0) ? rules : CreateDefaults();
            string key = NormalizeKey(rawModel);
            if (key.Length > 0)
            {
                for (int i = 0; i < list.Count; i++)
                {
                    if (string.Equals(list[i].id, key, StringComparison.OrdinalIgnoreCase))
                    {
                        return list[i];
                    }
                }
                UsagePriceRule best = null;
                for (int i = 0; i < list.Count; i++)
                {
                    UsagePriceRule r = list[i];
                    if (string.IsNullOrEmpty(r.id) || string.Equals(r.id, "default", StringComparison.OrdinalIgnoreCase))
                    {
                        continue;
                    }
                    string rid = r.id.ToLowerInvariant();
                    if (key == rid || key.StartsWith(rid + "-", StringComparison.Ordinal) || key.StartsWith(rid + ".", StringComparison.Ordinal) || key.StartsWith(rid, StringComparison.Ordinal))
                    {
                        if (best == null || rid.Length > best.id.Length)
                        {
                            best = r;
                        }
                    }
                }
                if (best != null) return best;

                if (key.IndexOf("gemini", StringComparison.Ordinal) >= 0)
                {
                    string target = key.IndexOf("flash", StringComparison.Ordinal) >= 0 ? "gemini-3.5-flash" : "gemini-4-neon";
                    UsagePriceRule fam = FindById(list, target);
                    if (fam != null) return fam;
                }
                else if (key.IndexOf("claude", StringComparison.Ordinal) >= 0)
                {
                    string target = key.IndexOf("opus", StringComparison.Ordinal) >= 0 ? "claude-opus-4" : (key.IndexOf("haiku", StringComparison.Ordinal) >= 0 ? "claude-haiku-4" : "claude-sonnet-4");
                    UsagePriceRule fam = FindById(list, target);
                    if (fam != null) return fam;
                }
                else if (key.IndexOf("gpt", StringComparison.Ordinal) >= 0 || key.IndexOf("codex", StringComparison.Ordinal) >= 0 || key.StartsWith("o3", StringComparison.Ordinal))
                {
                    UsagePriceRule fam = FindById(list, "gpt-5");
                    if (fam != null) return fam;
                }
            }
            UsagePriceRule def = FindById(list, "default");
            return def ?? CreateDefaults().Last();
        }

        private static UsagePriceRule FindById(IList<UsagePriceRule> list, string id)
        {
            for (int i = 0; i < list.Count; i++)
            {
                if (string.Equals(list[i].id, id, StringComparison.OrdinalIgnoreCase))
                {
                    return list[i];
                }
            }
            return null;
        }

        internal static double EstimateCostUSD(string model, int uncachedIn, int cachedIn, int cacheWrite, int output, IList<UsagePriceRule> rules)
        {
            UsagePriceRule r = ResolveRule(model, rules);
            double cost = (
                Math.Max(0, uncachedIn) * Math.Max(0, r.inputPerMillion) +
                Math.Max(0, cachedIn) * Math.Max(0, r.cachedInputPerMillion) +
                Math.Max(0, cacheWrite) * Math.Max(0, r.cacheWritePerMillion) +
                Math.Max(0, output) * Math.Max(0, r.outputPerMillion)
            ) / 1000000.0;
            return (!double.IsNaN(cost) && !double.IsInfinity(cost) && cost >= 0) ? cost : 0;
        }

        internal static double EstimateCacheSavingsUSD(string model, int cachedIn, IList<UsagePriceRule> rules)
        {
            if (cachedIn <= 0) return 0;
            UsagePriceRule r = ResolveRule(model, rules);
            double delta = Math.Max(0, r.inputPerMillion - r.cachedInputPerMillion);
            double saved = cachedIn * delta / 1000000.0;
            return (!double.IsNaN(saved) && !double.IsInfinity(saved) && saved >= 0) ? saved : 0;
        }
    }

    internal static class UsageBillingSanitizer
    {
        internal static string ShortText(string raw, int maxLen)
        {
            if (string.IsNullOrWhiteSpace(raw)) return null;
            string line = raw.Replace('\r', ' ').Replace('\n', ' ').Replace('\t', ' ').Trim();
            if (line.Length == 0) return null;
            string lower = line.ToLowerInvariant();
            if (lower.IndexOf("bearer ", StringComparison.Ordinal) >= 0 ||
                lower.IndexOf("sk-", StringComparison.Ordinal) >= 0 ||
                lower.IndexOf("eyj", StringComparison.Ordinal) >= 0 ||
                lower.IndexOf("cookie", StringComparison.Ordinal) >= 0)
            {
                return "已脱敏错误详情（含敏感字段标记）";
            }
            if (line.Length <= maxLen) return line;
            return line.Substring(0, Math.Max(1, maxLen - 1)) + "…";
        }

        internal static string ProjectBasename(string path)
        {
            if (string.IsNullOrWhiteSpace(path)) return null;
            try
            {
                string trimmed = path.Trim().TrimEnd('\\', '/');
                string name = Path.GetFileName(trimmed);
                if (string.IsNullOrWhiteSpace(name)) return null;
                return name.Length <= 48 ? name : name.Substring(0, 48);
            }
            catch
            {
                return null;
            }
        }

        internal static string ClassifyCodexTarget(string target)
        {
            string t = (target ?? "").ToLowerInvariant();
            if (t.IndexOf("rate_limit", StringComparison.Ordinal) >= 0) return "限流 / 重置告警";
            if (t.IndexOf("http_retry", StringComparison.Ordinal) >= 0 || t.IndexOf("http_client", StringComparison.Ordinal) >= 0) return "HTTP 重试 / 路由波动";
            if (t.IndexOf("websocket", StringComparison.Ordinal) >= 0 || t.IndexOf("remote_control", StringComparison.Ordinal) >= 0) return "连接断连 / 重连";
            if (t.IndexOf("mcp", StringComparison.Ordinal) >= 0) return "MCP 连接异常";
            if (t.IndexOf("plugin", StringComparison.Ordinal) >= 0) return "插件运行告警";
            if (t.IndexOf("models_manager", StringComparison.Ordinal) >= 0) return "模型目录同步告警";
            if (t.IndexOf("auth", StringComparison.Ordinal) >= 0 || t.IndexOf("account", StringComparison.Ordinal) >= 0) return "账户状态告警";
            return "客户端运行告警";
        }

        internal static string FormatCodexPlan(string raw)
        {
            if (string.IsNullOrWhiteSpace(raw)) return null;
            string s = raw.Trim().ToLowerInvariant();
            if (s == "pro") return "ChatGPT Pro";
            if (s == "plus") return "ChatGPT Plus";
            if (s == "team" || s == "business") return "ChatGPT Team";
            if (s == "enterprise") return "ChatGPT Enterprise";
            if (s == "free") return "ChatGPT Free";
            return "ChatGPT " + char.ToUpperInvariant(s[0]) + s.Substring(1);
        }

        internal static void GetCapability(string appId, out string code, out string badge, out string note)
        {
            if (appId == "codex" || appId == "antigravity")
            {
                code = "fullLocalAndQuota";
                badge = "额度 + 本地日志";
                note = "只读解析本机纯数值遥测日志并关联当前额度窗口，零新增联网请求。";
            }
            else if (appId == "claude")
            {
                code = "localOptionalAndQuota";
                badge = "额度 + 可选本地日志";
                note = "额度复用主动授权结果；若本机存在 Claude Code 本地日志则自动离线统计 Token 与估算费用。";
            }
            else if (appId == "cursor" || appId == "grok-bot")
            {
                code = "quotaOnly";
                badge = "仅额度快照";
                note = "直接复用现有只读额度快照并记录本地趋势，不抓取私有账单接口，无本地逐次请求日志。";
            }
            else
            {
                code = "windowOnly";
                badge = "仅窗口识别";
                note = "该应用暂未开放只读额度或本地数值日志源，当前仅识别运行状态。";
            }
        }
    }

    /// <summary>
    /// 100% 只读、零新增网络请求的多 AI 统一额度与账单引擎（与 macOS UsageBillingCollector 保持完全一致口径）。
    /// </summary>
    internal sealed class UsageBillingEngine
    {
        private sealed class ParsedFile
        {
            public string Stamp;
            public List<UsageRequestRecord> Requests;
            public List<UsageErrorRecord> Errors;
            public string DetectedPlan;
        }

        private readonly string homeDirectory;
        private readonly string storageDirectory;
        private readonly object syncLock = new object();
        private readonly Dictionary<string, ParsedFile> fileCache = new Dictionary<string, ParsedFile>(StringComparer.OrdinalIgnoreCase);
        private readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = 8 * 1024 * 1024 };
        private List<UsagePriceRule> rules;
        private List<UsageQuotaHistoryPoint> quotaHistory = new List<UsageQuotaHistoryPoint>();
        private bool historyLoaded;
        private string codexLogStamp = "";
        private List<UsageErrorRecord> codexLogErrors = new List<UsageErrorRecord>();
        private List<UsageRequestRecord> lastRequests = new List<UsageRequestRecord>();
        private List<UsageErrorRecord> lastErrors = new List<UsageErrorRecord>();
        private Dictionary<string, string> lastPlans = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        private DateTimeOffset? lastUpdatedAtUtc;

        internal UsageBillingEngine(string homeDirectory = null, string storageDirectory = null)
        {
            this.homeDirectory = string.IsNullOrWhiteSpace(homeDirectory)
                ? Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)
                : homeDirectory;
            this.storageDirectory = string.IsNullOrWhiteSpace(storageDirectory)
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CodexQuotaOverlay")
                : storageDirectory;
            this.rules = LoadPricingRules();
        }

        private string PricingFilePath { get { return Path.Combine(storageDirectory, "usage-pricing.json"); } }
        private string HistoryFilePath { get { return Path.Combine(storageDirectory, "quota-history.jsonl"); } }

        internal List<UsagePriceRule> GetPricingRules()
        {
            lock (syncLock)
            {
                return rules.Select(delegate(UsagePriceRule r) { return r.Clone(); }).ToList();
            }
        }

        internal void UpsertPriceRule(UsagePriceRule rule)
        {
            if (rule == null || string.IsNullOrWhiteSpace(rule.id)) return;
            string normId = UsagePricingCatalog.NormalizeKey(rule.id);
            if (string.IsNullOrEmpty(normId)) return;
            lock (syncLock)
            {
                UsagePriceRule existing = null;
                for (int i = 0; i < rules.Count; i++)
                {
                    if (string.Equals(rules[i].id, normId, StringComparison.OrdinalIgnoreCase))
                    {
                        existing = rules[i];
                        break;
                    }
                }
                if (existing != null)
                {
                    existing.displayName = string.IsNullOrWhiteSpace(rule.displayName) ? existing.displayName : rule.displayName.Trim();
                    existing.provider = string.IsNullOrWhiteSpace(rule.provider) ? existing.provider : rule.provider.Trim();
                    existing.inputPerMillion = Math.Max(0, rule.inputPerMillion);
                    existing.cachedInputPerMillion = Math.Max(0, rule.cachedInputPerMillion);
                    existing.cacheWritePerMillion = Math.Max(0, rule.cacheWritePerMillion);
                    existing.outputPerMillion = Math.Max(0, rule.outputPerMillion);
                }
                else
                {
                    rules.Add(new UsagePriceRule
                    {
                        id = normId,
                        displayName = string.IsNullOrWhiteSpace(rule.displayName) ? normId : rule.displayName.Trim(),
                        provider = string.IsNullOrWhiteSpace(rule.provider) ? "自定义" : rule.provider.Trim(),
                        inputPerMillion = Math.Max(0, rule.inputPerMillion),
                        cachedInputPerMillion = Math.Max(0, rule.cachedInputPerMillion),
                        cacheWritePerMillion = Math.Max(0, rule.cacheWritePerMillion),
                        outputPerMillion = Math.Max(0, rule.outputPerMillion),
                        isCustom = true
                    });
                }
                SavePricingRulesLocked();
            }
        }

        internal void DeleteCustomPriceRule(string id)
        {
            if (string.IsNullOrWhiteSpace(id) || string.Equals(id, "default", StringComparison.OrdinalIgnoreCase)) return;
            lock (syncLock)
            {
                rules.RemoveAll(delegate(UsagePriceRule r) { return r.isCustom && string.Equals(r.id, id, StringComparison.OrdinalIgnoreCase); });
                SavePricingRulesLocked();
            }
        }

        internal void ResetPricingRules()
        {
            lock (syncLock)
            {
                rules = UsagePricingCatalog.CreateDefaults();
                SavePricingRulesLocked();
            }
        }

        private List<UsagePriceRule> LoadPricingRules()
        {
            try
            {
                if (File.Exists(PricingFilePath))
                {
                    List<UsagePriceRule> saved = json.Deserialize<List<UsagePriceRule>>(File.ReadAllText(PricingFilePath, Encoding.UTF8));
                    if (saved != null && saved.Count > 0)
                    {
                        HashSet<string> seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                        List<UsagePriceRule> merged = new List<UsagePriceRule>();
                        for (int i = 0; i < saved.Count; i++)
                        {
                            if (saved[i] != null && !string.IsNullOrWhiteSpace(saved[i].id) && seen.Add(saved[i].id))
                            {
                                merged.Add(saved[i]);
                            }
                        }
                        List<UsagePriceRule> defs = UsagePricingCatalog.CreateDefaults();
                        for (int i = 0; i < defs.Count; i++)
                        {
                            if (seen.Add(defs[i].id)) merged.Add(defs[i]);
                        }
                        return merged;
                    }
                }
            }
            catch
            {
            }
            return UsagePricingCatalog.CreateDefaults();
        }

        private void SavePricingRulesLocked()
        {
            try
            {
                Directory.CreateDirectory(storageDirectory);
                string tmp = PricingFilePath + ".tmp";
                File.WriteAllText(tmp, json.Serialize(rules), new UTF8Encoding(false));
                if (File.Exists(PricingFilePath)) File.Replace(tmp, PricingFilePath, null);
                else File.Move(tmp, PricingFilePath);
            }
            catch
            {
            }
        }

        internal void RecordQuotaSnapshots(Dictionary<string, UsageLiveQuotaInfo> liveQuotas)
        {
            if (liveQuotas == null || liveQuotas.Count == 0) return;
            long nowMs = ToUnixMs(DateTimeOffset.UtcNow);
            lock (syncLock)
            {
                EnsureHistoryLoadedLocked(nowMs);
                List<UsageQuotaHistoryPoint> added = new List<UsageQuotaHistoryPoint>();
                foreach (KeyValuePair<string, UsageLiveQuotaInfo> pair in liveQuotas)
                {
                    UsageLiveQuotaInfo info = pair.Value;
                    if (info == null || info.QuotaState != "ready" || info.Windows == null) continue;
                    for (int i = 0; i < info.Windows.Count; i++)
                    {
                        UsageLiveWindowInfo w = info.Windows[i];
                        UsageQuotaHistoryPoint lastSame = null;
                        for (int k = quotaHistory.Count - 1; k >= 0; k--)
                        {
                            if (quotaHistory[k].appID == info.AppId && quotaHistory[k].windowID == w.Id)
                            {
                                lastSame = quotaHistory[k];
                                break;
                            }
                        }
                        if (lastSame != null && lastSame.remaining == w.Remaining && (nowMs - lastSame.timestampMs) < 600000L)
                        {
                            continue;
                        }
                        UsageQuotaHistoryPoint pt = new UsageQuotaHistoryPoint
                        {
                            timestampMs = nowMs,
                            appID = info.AppId,
                            windowID = w.Id,
                            windowLabel = w.Label,
                            remaining = w.Remaining,
                            resetsAtMs = w.ResetsAtMs
                        };
                        quotaHistory.Add(pt);
                        added.Add(pt);
                    }
                }
                if (added.Count > 0)
                {
                    PruneHistoryLocked(nowMs);
                    PersistHistoryLocked(added);
                }
            }
        }

        private void EnsureHistoryLoadedLocked(long nowMs)
        {
            if (historyLoaded) return;
            historyLoaded = true;
            try
            {
                if (!File.Exists(HistoryFilePath)) return;
                string[] lines = File.ReadAllLines(HistoryFilePath, Encoding.UTF8);
                for (int i = 0; i < lines.Length; i++)
                {
                    string line = lines[i].Trim();
                    if (line.Length == 0) continue;
                    try
                    {
                        UsageQuotaHistoryPoint pt = json.Deserialize<UsageQuotaHistoryPoint>(line);
                        if (pt != null && !string.IsNullOrEmpty(pt.appID)) quotaHistory.Add(pt);
                    }
                    catch
                    {
                    }
                }
                PruneHistoryLocked(nowMs);
            }
            catch
            {
            }
        }

        private void PruneHistoryLocked(long nowMs)
        {
            long cutoff = nowMs - 30L * 86400L * 1000L;
            quotaHistory.RemoveAll(delegate(UsageQuotaHistoryPoint p) { return p.timestampMs < cutoff; });
            if (quotaHistory.Count > 4000)
            {
                quotaHistory = quotaHistory.Skip(quotaHistory.Count - 4000).ToList();
            }
        }

        private void PersistHistoryLocked(List<UsageQuotaHistoryPoint> added)
        {
            try
            {
                Directory.CreateDirectory(storageDirectory);
                if (quotaHistory.Count >= 3980 || !File.Exists(HistoryFilePath))
                {
                    StringBuilder sb = new StringBuilder();
                    for (int i = 0; i < quotaHistory.Count; i++)
                    {
                        sb.AppendLine(json.Serialize(quotaHistory[i]));
                    }
                    File.WriteAllText(HistoryFilePath, sb.ToString(), new UTF8Encoding(false));
                }
                else
                {
                    StringBuilder sb = new StringBuilder();
                    for (int i = 0; i < added.Count; i++)
                    {
                        sb.AppendLine(json.Serialize(added[i]));
                    }
                    File.AppendAllText(HistoryFilePath, sb.ToString(), new UTF8Encoding(false));
                }
            }
            catch
            {
            }
        }

        internal void ScanLocalLogsNow()
        {
            DateTimeOffset now = DateTimeOffset.UtcNow;
            DateTime cutoffUtc = now.UtcDateTime.AddDays(-31);
            List<UsageRequestRecord> allReqs = new List<UsageRequestRecord>();
            List<UsageErrorRecord> allErrs = new List<UsageErrorRecord>();
            Dictionary<string, string> plans = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);

            // 1. Codex JSONL + logs_2.sqlite (只读纯数值)
            string codexPlan;
            ScanCodex(cutoffUtc, allReqs, allErrs, out codexPlan);
            if (!string.IsNullOrEmpty(codexPlan)) plans["codex"] = codexPlan;

            // 2. Antigravity conversations/*.db (纯 C# SQLite 只读 gen_metadata + steps 时间戳)
            ScanAntigravity(cutoffUtc, allReqs, allErrs);

            // 3. Claude Code 可选本地日志
            ScanClaudeLocal(cutoffUtc, allReqs);

            allReqs.Sort(delegate(UsageRequestRecord a, UsageRequestRecord b) { return b.TimestampMs.CompareTo(a.TimestampMs); });
            allErrs.Sort(delegate(UsageErrorRecord a, UsageErrorRecord b) { return b.TimestampMs.CompareTo(a.TimestampMs); });
            if (allReqs.Count > 30000) allReqs = allReqs.Take(30000).ToList();
            if (allErrs.Count > 600) allErrs = allErrs.Take(600).ToList();

            lock (syncLock)
            {
                EnsureHistoryLoadedLocked(ToUnixMs(now));
                lastRequests = allReqs;
                lastErrors = allErrs;
                lastPlans = plans;
                lastUpdatedAtUtc = now;
            }
        }

        internal object BuildControlCenterDto(Dictionary<string, UsageLiveQuotaInfo> liveQuotas, string[] appOrder)
        {
            DateTimeOffset now = DateTimeOffset.UtcNow;
            long nowMs = ToUnixMs(now);
            List<UsageRequestRecord> reqs;
            List<UsageErrorRecord> errs;
            Dictionary<string, string> plans;
            List<UsagePriceRule> activeRules;
            List<UsageQuotaHistoryPoint> history;
            DateTimeOffset? updatedAt;

            lock (syncLock)
            {
                EnsureHistoryLoadedLocked(nowMs);
                reqs = new List<UsageRequestRecord>(lastRequests);
                errs = new List<UsageErrorRecord>(lastErrors);
                plans = new Dictionary<string, string>(lastPlans, StringComparer.OrdinalIgnoreCase);
                activeRules = rules.Select(delegate(UsagePriceRule r) { return r.Clone(); }).ToList();
                history = new List<UsageQuotaHistoryPoint>(quotaHistory);
                updatedAt = lastUpdatedAtUtc;
            }

            List<object> appSummaries = new List<object>();
            string[] order = (appOrder != null && appOrder.Length > 0)
                ? appOrder
                : new string[] { "codex", "cursor", "claude", "grok-bot", "zcode", "kimi", "doubao-work", "workbuddy", "antigravity" };

            for (int i = 0; i < order.Length; i++)
            {
                string appId = order[i];
                string capCode, capBadge, capNote;
                UsageBillingSanitizer.GetCapability(appId, out capCode, out capBadge, out capNote);

                List<UsageRequestRecord> appReqs = reqs.Where(delegate(UsageRequestRecord r) { return r.AppId == appId; }).ToList();
                bool hasLocal = appReqs.Count > 0;
                UsageLiveQuotaInfo live = null;
                if (liveQuotas != null) liveQuotas.TryGetValue(appId, out live);

                List<Dictionary<string, object>> winAttrs = new List<Dictionary<string, object>>();
                if (live != null && live.Windows != null)
                {
                    for (int w = 0; w < live.Windows.Count; w++)
                    {
                        UsageLiveWindowInfo win = live.Windows[w];
                        long durMs = InferWindowDurationMs(win.Label, win.ShortTag);
                        double remPct = win.RemainingPercent > 0 || win.Remaining == 0 ? win.RemainingPercent : (double)win.Remaining;
                        bool isFullUnticking = remPct >= 99.95 && !win.ResetsAtMs.HasValue;
                        long winStartMs = (win.ResetsAtMs.HasValue && win.ResetsAtMs.Value > nowMs)
                            ? (win.ResetsAtMs.Value - durMs)
                            : (nowMs - durMs);
                        string group = !string.IsNullOrEmpty(win.Group)
                            ? win.Group
                            : (appId == "antigravity" ? InferAntigravityGroup(win.Label) : null);
                        long wTokens = 0;
                        double wCost = 0;
                        int wCount = 0;
                        if (hasLocal && !isFullUnticking)
                        {
                            for (int k = 0; k < appReqs.Count; k++)
                            {
                                UsageRequestRecord r = appReqs[k];
                                if (r.TimestampMs < winStartMs || r.TimestampMs > nowMs + 60000L) continue;
                                if (!MatchesModelGroup(r.ModelName, group)) continue;
                                wTokens += r.TotalTokens;
                                wCost += UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules);
                                wCount++;
                            }
                        }
                        string friendlyTitle = FriendlyWindowTitle(win.Label, durMs, group);
                        double usedFrac = Math.Max(0.0, Math.Min(1.0, (100.0 - remPct) / 100.0));
                        double remFrac = Math.Max(0.0, Math.Min(1.0, remPct / 100.0));
                        object estFullTokens = null;
                        object estFullCost = null;
                        object estRemTokens = null;
                        object estRemCost = null;
                        if (hasLocal && !isFullUnticking && usedFrac >= 0.01 && wCount >= 3 && wTokens > 0)
                        {
                            double fullTok = (double)wTokens / usedFrac;
                            if (!double.IsNaN(fullTok) && !double.IsInfinity(fullTok) && fullTok > 0)
                            {
                                estFullTokens = (long)Math.Round(fullTok);
                                estRemTokens = (long)Math.Round(fullTok * remFrac);
                            }
                            if (wCost > 0)
                            {
                                double fullUsd = wCost / usedFrac;
                                if (!double.IsNaN(fullUsd) && !double.IsInfinity(fullUsd) && fullUsd > 0)
                                {
                                    estFullCost = Math.Round(fullUsd, 4);
                                    estRemCost = Math.Round(fullUsd * remFrac, 4);
                                }
                            }
                        }
                        var row = new Dictionary<string, object>();
                        row["id"] = appId + ":" + (win.Id ?? w.ToString(CultureInfo.InvariantCulture));
                        row["windowLabel"] = friendlyTitle;
                        row["shortTag"] = win.ShortTag ?? "";
                        row["remaining"] = win.Remaining;
                        row["remainingPercent"] = Math.Round(remPct, 1);
                        row["usedPercent"] = Math.Round(usedFrac * 100.0, 1);
                        row["resetsAtMs"] = win.ResetsAtMs;
                        row["durationMs"] = durMs;
                        row["modelGroupLabel"] = group;
                        row["totalTokens"] = wTokens;
                        row["estimatedCostUSD"] = Math.Round(wCost, 4);
                        row["estimatedFullTokens"] = estFullTokens;
                        row["estimatedFullCostUSD"] = estFullCost;
                        row["estimatedRemainingTokens"] = estRemTokens;
                        row["estimatedRemainingCostUSD"] = estRemCost;
                        row["requestCount"] = wCount;
                        row["hasLocalTokenData"] = hasLocal;
                        row["isUnthrottledCompanion"] = false;
                        winAttrs.Add(row);
                    }
                    // 同模型组内周限额在左、5 小时限额在右
                    winAttrs.Sort(delegate(Dictionary<string, object> a, Dictionary<string, object> b)
                    {
                        string ga = (a["modelGroupLabel"] as string) ?? "";
                        string gb = (b["modelGroupLabel"] as string) ?? "";
                        if (ga != gb) return 0;
                        return ((long)b["durationMs"]).CompareTo((long)a["durationMs"]);
                    });
                    // Codex Pro 套餐仅返回周限额时，补一张「近 5h 实耗」伴随卡
                    if (appId == "codex" && winAttrs.Count > 0 && !winAttrs.Any(delegate(Dictionary<string, object> x) { return (long)x["durationMs"] <= 6L * 3600L * 1000L; }))
                    {
                        long start5h = nowMs - 5L * 3600L * 1000L;
                        long t5 = 0; double c5 = 0; int cnt5 = 0;
                        for (int k = 0; k < appReqs.Count; k++)
                        {
                            UsageRequestRecord r = appReqs[k];
                            if (r.TimestampMs < start5h || r.TimestampMs > nowMs + 60000L) continue;
                            t5 += r.TotalTokens;
                            c5 += UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules);
                            cnt5++;
                        }
                        var comp = new Dictionary<string, object>();
                        comp["id"] = "codex:companion-5h";
                        comp["windowLabel"] = "5 小时限额";
                        comp["shortTag"] = "5h";
                        comp["remaining"] = 100;
                        comp["remainingPercent"] = 100.0;
                        comp["usedPercent"] = 0.0;
                        comp["resetsAtMs"] = null;
                        comp["durationMs"] = 5L * 3600L * 1000L;
                        comp["modelGroupLabel"] = null;
                        comp["totalTokens"] = t5;
                        comp["estimatedCostUSD"] = Math.Round(c5, 4);
                        comp["estimatedFullTokens"] = null;
                        comp["estimatedFullCostUSD"] = null;
                        comp["estimatedRemainingTokens"] = null;
                        comp["estimatedRemainingCostUSD"] = null;
                        comp["requestCount"] = cnt5;
                        comp["hasLocalTokenData"] = hasLocal;
                        comp["isUnthrottledCompanion"] = true;
                        winAttrs.Add(comp);
                    }
                }

                string primaryWinId = (live != null && live.Windows != null && live.Windows.Count > 0) ? live.Windows[0].Id : null;
                List<UsageQuotaHistoryPoint> appHist = history.Where(delegate(UsageQuotaHistoryPoint h) { return h.appID == appId; }).OrderBy(delegate(UsageQuotaHistoryPoint h) { return h.timestampMs; }).ToList();
                if (primaryWinId == null && appHist.Count > 0) primaryWinId = appHist[appHist.Count - 1].windowID;
                double[] trend = appHist
                    .Where(delegate(UsageQuotaHistoryPoint h) { return primaryWinId == null || h.windowID == primaryWinId; })
                    .Skip(Math.Max(0, appHist.Count - 24))
                    .Select(delegate(UsageQuotaHistoryPoint h) { return (double)h.remaining; })
                    .ToArray();

                string planLabel;
                plans.TryGetValue(appId, out planLabel);

                appSummaries.Add(new
                {
                    id = appId,
                    capability = capCode,
                    capabilityBadge = capBadge,
                    capabilityNote = capNote,
                    planLabel = planLabel,
                    hasLocalEvents = hasLocal,
                    windowAttributions = winAttrs.ToArray(),
                    quotaTrend = trend
                });
            }

            // 输出最多 3000 条请求事件（前端支持按应用/时间/搜索实时筛选）与 300 条错误事件
            List<object> reqDtos = new List<object>();
            int reqLimit = Math.Min(reqs.Count, 3000);
            for (int i = 0; i < reqLimit; i++)
            {
                UsageRequestRecord r = reqs[i];
                double cost = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules);
                double saved = UsagePricingCatalog.EstimateCacheSavingsUSD(r.ModelName, r.CachedInputTokens, activeRules);
                reqDtos.Add(new
                {
                    id = r.Id,
                    appId = r.AppId,
                    timestampMs = r.TimestampMs,
                    modelName = r.ModelName,
                    projectLabel = r.ProjectLabel,
                    uncachedInputTokens = r.UncachedInputTokens,
                    cachedInputTokens = r.CachedInputTokens,
                    cacheWriteTokens = r.CacheWriteTokens,
                    outputTokens = r.OutputTokens,
                    reasoningTokens = r.ReasoningTokens,
                    totalTokens = r.TotalTokens,
                    durationSeconds = r.DurationSeconds.HasValue ? (object)Math.Round(r.DurationSeconds.Value, 2) : null,
                    tokensPerSecond = r.TokensPerSecond.HasValue ? (object)Math.Round(r.TokensPerSecond.Value, 1) : null,
                    estimatedCostUSD = Math.Round(cost, 6),
                    cacheSavingsUSD = Math.Round(saved, 6),
                    status = r.Status,
                    retries = r.Retries,
                    errorSummary = r.ErrorSummary
                });
            }

            List<object> errDtos = new List<object>();
            int errLimit = Math.Min(errs.Count, 300);
            for (int i = 0; i < errLimit; i++)
            {
                UsageErrorRecord e = errs[i];
                errDtos.Add(new
                {
                    id = e.Id,
                    appId = e.AppId,
                    timestampMs = e.TimestampMs,
                    source = e.Source,
                    severity = e.Severity,
                    category = e.Category,
                    modelName = e.ModelName,
                    detail = e.Detail
                });
            }

            return new
            {
                updatedAtUtc = updatedAt.HasValue ? updatedAt.Value.ToString("o") : null,
                appSummaries = appSummaries.ToArray(),
                requests = reqDtos.ToArray(),
                errors = errDtos.ToArray(),
                pricingRules = activeRules.ToArray()
            };
        }

        // MARK: - Codex 只读扫描

        private void ScanCodex(DateTime cutoffUtc, List<UsageRequestRecord> outReqs, List<UsageErrorRecord> outErrs, out string plan)
        {
            plan = null;
            string codexDir = Path.Combine(homeDirectory, ".codex");
            string[] roots = new string[] { Path.Combine(codexDir, "sessions"), Path.Combine(codexDir, "archived_sessions") };
            List<FileInfo> files = RecentFiles(roots, "*.jsonl", cutoffUtc, 120);
            for (int i = 0; i < files.Count; i++)
            {
                FileInfo f = files[i];
                string stamp = f.LastWriteTimeUtc.Ticks.ToString(CultureInfo.InvariantCulture) + ":" + f.Length.ToString(CultureInfo.InvariantCulture);
                ParsedFile parsed = GetOrParse(f.FullName, stamp, delegate
                {
                    return ParseCodexJsonlFile(f.FullName, f.Name);
                });
                outReqs.AddRange(parsed.Requests);
                outErrs.AddRange(parsed.Errors);
                if (plan == null && !string.IsNullOrEmpty(parsed.DetectedPlan)) plan = parsed.DetectedPlan;
            }

            // 只读扫描 logs_2.sqlite 中 ERROR/WARN 的 id, ts, level, target（不读 feedback_log_body）
            string logDb = Path.Combine(codexDir, "logs_2.sqlite");
            ReadCodexLogErrors(logDb, cutoffUtc, outErrs);
        }

        internal static ParsedFile ParseCodexJsonlText(string text, string fileKey)
        {
            List<UsageRequestRecord> requests = new List<UsageRequestRecord>();
            List<UsageErrorRecord> errors = new List<UsageErrorRecord>();
            string detectedPlan = null;
            string currentModel = "codex";
            string projectLabel = null;
            long? stepStartMs = null;
            bool sawTokenUsageRecord = false;
            bool awaitingPairedTokenCount = false;
            int lastCumTotal = -1;

            if (string.IsNullOrEmpty(text))
            {
                return new ParsedFile { Requests = requests, Errors = errors, DetectedPlan = null };
            }

            JavaScriptSerializer ser = new JavaScriptSerializer { MaxJsonLength = 262144 };
            string[] lines = text.Split('\n');
            for (int i = 0; i < lines.Length; i++)
            {
                string line = lines[i].Trim();
                if (line.Length == 0 || line.Length > 262144) continue;
                bool relevant =
                    line.IndexOf("\"session_meta\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"turn_context\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"token_usage_record\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"token_count\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"turn_aborted\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"task_complete\"", StringComparison.Ordinal) >= 0 ||
                    line.IndexOf("\"task_started\"", StringComparison.Ordinal) >= 0;
                if (!relevant) continue;

                Dictionary<string, object> obj = null;
                try { obj = ser.DeserializeObject(line) as Dictionary<string, object>; }
                catch { continue; }
                if (obj == null) continue;

                string recordType = Str(obj, "type");
                long? tsMs = ParseIsoMs(Str(obj, "timestamp"));
                Dictionary<string, object> payload = Dict(obj, "payload");

                if (recordType == "session_meta")
                {
                    if (projectLabel == null && payload != null) projectLabel = UsageBillingSanitizer.ProjectBasename(Str(payload, "cwd"));
                }
                else if (recordType == "turn_context")
                {
                    if (payload != null)
                    {
                        string m = Str(payload, "model");
                        if (!string.IsNullOrEmpty(m)) currentModel = m;
                        if (projectLabel == null) projectLabel = UsageBillingSanitizer.ProjectBasename(Str(payload, "cwd"));
                    }
                    if (tsMs.HasValue) stepStartMs = tsMs;
                    awaitingPairedTokenCount = false;
                }
                else if (recordType == "token_usage_record")
                {
                    Dictionary<string, object> usage = payload != null ? Dict(payload, "usage") : null;
                    if (tsMs.HasValue && usage != null)
                    {
                        int rawIn = IntVal(usage, "input_tokens") ?? 0;
                        int cached = IntVal(usage, "cached_input_tokens") ?? 0;
                        int cw = IntVal(usage, "cache_write_input_tokens") ?? 0;
                        int outp = IntVal(usage, "output_tokens") ?? 0;
                        int reas = IntVal(usage, "reasoning_output_tokens") ?? 0;
                        int uncached = Math.Max(0, rawIn - cached);
                        if (uncached > 0 || cached > 0 || cw > 0 || outp > 0)
                        {
                            double? dur, tps;
                            ResolveSpeed(outp, stepStartMs, tsMs.Value, out dur, out tps);
                            requests.Add(new UsageRequestRecord
                            {
                                Id = "codex:" + fileKey + ":" + (i + 1).ToString(CultureInfo.InvariantCulture),
                                AppId = "codex",
                                TimestampMs = tsMs.Value,
                                ModelName = currentModel,
                                ProjectLabel = projectLabel,
                                UncachedInputTokens = uncached,
                                CachedInputTokens = cached,
                                CacheWriteTokens = cw,
                                OutputTokens = outp,
                                ReasoningTokens = reas,
                                DurationSeconds = dur,
                                TokensPerSecond = tps,
                                Status = "success"
                            });
                        }
                    }
                    sawTokenUsageRecord = true;
                    awaitingPairedTokenCount = true;
                    if (tsMs.HasValue) stepStartMs = tsMs;
                }
                else if (recordType == "event_msg" && payload != null)
                {
                    string kind = Str(payload, "type");
                    if (kind == "task_started")
                    {
                        if (tsMs.HasValue) stepStartMs = tsMs;
                        awaitingPairedTokenCount = false;
                    }
                    else if (kind == "token_count")
                    {
                        Dictionary<string, object> rl = Dict(payload, "rate_limits");
                        if (rl != null)
                        {
                            string p = UsageBillingSanitizer.FormatCodexPlan(Str(rl, "plan_type"));
                            if (!string.IsNullOrEmpty(p)) detectedPlan = p;
                        }
                        if (tsMs.HasValue && !sawTokenUsageRecord && !awaitingPairedTokenCount)
                        {
                            Dictionary<string, object> info = Dict(payload, "info");
                            Dictionary<string, object> lastUsage = info != null ? Dict(info, "last_token_usage") : null;
                            Dictionary<string, object> totalUsage = info != null ? Dict(info, "total_token_usage") : null;
                            if (lastUsage != null)
                            {
                                int cum = totalUsage != null ? (IntVal(totalUsage, "total_tokens") ?? -1) : -1;
                                if (cum < 0 || cum != lastCumTotal)
                                {
                                    if (cum >= 0) lastCumTotal = cum;
                                    int rawIn = IntVal(lastUsage, "input_tokens") ?? 0;
                                    int cached = IntVal(lastUsage, "cached_input_tokens") ?? 0;
                                    int cw = IntVal(lastUsage, "cache_write_input_tokens") ?? 0;
                                    int outp = IntVal(lastUsage, "output_tokens") ?? 0;
                                    int reas = IntVal(lastUsage, "reasoning_output_tokens") ?? 0;
                                    int uncached = Math.Max(0, rawIn - cached);
                                    if (uncached > 0 || cached > 0 || cw > 0 || outp > 0)
                                    {
                                        double? dur, tps;
                                        ResolveSpeed(outp, stepStartMs, tsMs.Value, out dur, out tps);
                                        requests.Add(new UsageRequestRecord
                                        {
                                            Id = "codex:" + fileKey + ":tc:" + (i + 1).ToString(CultureInfo.InvariantCulture),
                                            AppId = "codex",
                                            TimestampMs = tsMs.Value,
                                            ModelName = currentModel,
                                            ProjectLabel = projectLabel,
                                            UncachedInputTokens = uncached,
                                            CachedInputTokens = cached,
                                            CacheWriteTokens = cw,
                                            OutputTokens = outp,
                                            ReasoningTokens = reas,
                                            DurationSeconds = dur,
                                            TokensPerSecond = tps,
                                            Status = "success"
                                        });
                                    }
                                }
                            }
                        }
                        if (tsMs.HasValue) stepStartMs = tsMs;
                        awaitingPairedTokenCount = false;
                    }
                    else if (kind == "turn_aborted")
                    {
                        if (tsMs.HasValue)
                        {
                            string reason = UsageBillingSanitizer.ShortText(Str(payload, "reason"), 140) ?? "用户或系统中止";
                            errors.Add(new UsageErrorRecord
                            {
                                Id = "codex:abort:" + fileKey + ":" + (i + 1).ToString(CultureInfo.InvariantCulture),
                                AppId = "codex",
                                TimestampMs = tsMs.Value,
                                Source = "会话日志",
                                Severity = "warning",
                                Category = "任务中止",
                                ModelName = currentModel,
                                Detail = "原因：" + reason
                            });
                        }
                        stepStartMs = null;
                        awaitingPairedTokenCount = false;
                    }
                    else if (kind == "task_complete")
                    {
                        object errObj;
                        if (tsMs.HasValue && payload.TryGetValue("error", out errObj) && errObj != null)
                        {
                            string detail = UsageBillingSanitizer.ShortText(Convert.ToString(errObj, CultureInfo.InvariantCulture), 150) ?? "任务执行返回错误";
                            errors.Add(new UsageErrorRecord
                            {
                                Id = "codex:err:" + fileKey + ":" + (i + 1).ToString(CultureInfo.InvariantCulture),
                                AppId = "codex",
                                TimestampMs = tsMs.Value,
                                Source = "会话日志",
                                Severity = "error",
                                Category = "任务执行失败",
                                ModelName = currentModel,
                                Detail = detail
                            });
                        }
                        stepStartMs = null;
                        awaitingPairedTokenCount = false;
                    }
                }
            }
            return new ParsedFile { Requests = requests, Errors = errors, DetectedPlan = detectedPlan };
        }

        private ParsedFile ParseCodexJsonlFile(string path, string fileKey)
        {
            try
            {
                using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                using (StreamReader sr = new StreamReader(fs, Encoding.UTF8))
                {
                    return ParseCodexJsonlText(sr.ReadToEnd(), fileKey);
                }
            }
            catch
            {
                return new ParsedFile { Requests = new List<UsageRequestRecord>(), Errors = new List<UsageErrorRecord>() };
            }
        }

        private void ReadCodexLogErrors(string dbPath, DateTime cutoffUtc, List<UsageErrorRecord> outErrs)
        {
            try
            {
                if (!File.Exists(dbPath)) return;
                FileInfo dbInfo = new FileInfo(dbPath);
                string walPath = dbPath + "-wal";
                long walTicks = File.Exists(walPath) ? File.GetLastWriteTimeUtc(walPath).Ticks : 0;
                long walLen = File.Exists(walPath) ? new FileInfo(walPath).Length : 0;
                string stamp = dbInfo.LastWriteTimeUtc.Ticks.ToString(CultureInfo.InvariantCulture) + ":" + dbInfo.Length.ToString(CultureInfo.InvariantCulture) + ":" + walTicks.ToString(CultureInfo.InvariantCulture) + ":" + walLen.ToString(CultureInfo.InvariantCulture);

                lock (syncLock)
                {
                    if (codexLogStamp == stamp)
                    {
                        outErrs.AddRange(codexLogErrors);
                        return;
                    }
                }

                string createSql;
                // 只读取前 5 列（id, ts, ts_nanos, level, target），绝不读取 feedback_log_body
                List<PureSqliteGenMetadataReader.SqliteRow> rows = PureSqliteGenMetadataReader.ReadLatestTableRows(dbPath, "logs", 5, 1600, out createSql);
                int tsCol = PureSqliteGenMetadataReader.FindColumnIndex(createSql, "ts", 1);
                int lvlCol = PureSqliteGenMetadataReader.FindColumnIndex(createSql, "level", 3);
                int tgtCol = PureSqliteGenMetadataReader.FindColumnIndex(createSql, "target", 4);
                long cutoffSec = (long)(cutoffUtc - new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalSeconds;

                List<UsageErrorRecord> found = new List<UsageErrorRecord>();
                for (int i = rows.Count - 1; i >= 0 && found.Count < 120; i--)
                {
                    object[] cols = rows[i].Columns;
                    if (cols == null || cols.Length <= Math.Max(tsCol, Math.Max(lvlCol, tgtCol))) continue;
                    string level = cols[lvlCol] as string;
                    if (!string.Equals(level, "ERROR", StringComparison.OrdinalIgnoreCase) &&
                        !string.Equals(level, "WARN", StringComparison.OrdinalIgnoreCase)) continue;
                    long tsSec = cols[tsCol] is long ? (long)cols[tsCol] : 0;
                    if (tsSec < cutoffSec) continue;
                    string target = cols[tgtCol] as string ?? "codex";
                    found.Add(new UsageErrorRecord
                    {
                        Id = "codex:log:" + rows[i].RowId.ToString(CultureInfo.InvariantCulture),
                        AppId = "codex",
                        TimestampMs = tsSec * 1000L,
                        Source = "运行日志",
                        Severity = string.Equals(level, "ERROR", StringComparison.OrdinalIgnoreCase) ? "error" : "warning",
                        Category = UsageBillingSanitizer.ClassifyCodexTarget(target),
                        ModelName = null,
                        Detail = UsageBillingSanitizer.ShortText(target, 120) ?? "codex"
                    });
                }

                lock (syncLock)
                {
                    codexLogStamp = stamp;
                    codexLogErrors = found;
                }
                outErrs.AddRange(found);
            }
            catch
            {
            }
        }

        // MARK: - Antigravity 纯 C# SQLite 只读扫描

        private void ScanAntigravity(DateTime cutoffUtc, List<UsageRequestRecord> outReqs, List<UsageErrorRecord> outErrs)
        {
            string convDir = Path.Combine(homeDirectory, ".gemini", "antigravity", "conversations");
            List<FileInfo> dbs = RecentFiles(new string[] { convDir }, "*.db", cutoffUtc, 400, true);
            for (int i = 0; i < dbs.Count; i++)
            {
                FileInfo db = dbs[i];
                string walPath = db.FullName + "-wal";
                long walTicks = File.Exists(walPath) ? File.GetLastWriteTimeUtc(walPath).Ticks : 0;
                long walLen = File.Exists(walPath) ? new FileInfo(walPath).Length : 0;
                string stamp = db.LastWriteTimeUtc.Ticks.ToString(CultureInfo.InvariantCulture) + ":" + db.Length.ToString(CultureInfo.InvariantCulture) + ":" + walTicks.ToString(CultureInfo.InvariantCulture) + ":" + walLen.ToString(CultureInfo.InvariantCulture);
                long fallbackMs = ToUnixMs(new DateTimeOffset(db.LastWriteTimeUtc, TimeSpan.Zero));

                ParsedFile parsed = GetOrParse(db.FullName, stamp, delegate
                {
                    return ParseAntigravityDb(db.FullName, Path.GetFileNameWithoutExtension(db.Name), fallbackMs);
                });
                outReqs.AddRange(parsed.Requests);
                outErrs.AddRange(parsed.Errors);
            }
        }

        private static ParsedFile ParseAntigravityDb(string dbPath, string convKey, long fallbackMs)
        {
            List<UsageRequestRecord> requests = new List<UsageRequestRecord>();
            List<UsageErrorRecord> errors = new List<UsageErrorRecord>();
            try
            {
                // 1. 仅读取 steps.metadata 时间戳（绝不读 step_payload 正文）
                Dictionary<int, long> stepTimes = new Dictionary<int, long>();
                string stepsSql;
                List<PureSqliteGenMetadataReader.SqliteRow> stepRows = PureSqliteGenMetadataReader.ReadLatestTableRows(dbPath, "steps", 6, 5000, out stepsSql);
                int metaCol = PureSqliteGenMetadataReader.FindColumnIndex(stepsSql, "metadata", 4);
                for (int i = 0; i < stepRows.Count; i++)
                {
                    object[] cols = stepRows[i].Columns;
                    if (cols == null || cols.Length <= metaCol) continue;
                    byte[] metaBlob = cols[metaCol] as byte[];
                    if (metaBlob == null) continue;
                    double? ms = AntigravityTelemetryParser.DecodeStepTimestampMs(metaBlob);
                    if (ms.HasValue)
                    {
                        int stepIdx = (int)stepRows[i].RowId;
                        stepTimes[stepIdx] = (long)Math.Round(ms.Value);
                    }
                }

                // 2. 读取 gen_metadata.data 纯数值与状态字段
                string genSql;
                List<PureSqliteGenMetadataReader.SqliteRow> genRows = PureSqliteGenMetadataReader.ReadLatestTableRows(dbPath, "gen_metadata", 3, 3000, out genSql);
                int dataCol = PureSqliteGenMetadataReader.FindColumnIndex(genSql, "data", 1);
                for (int i = 0; i < genRows.Count; i++)
                {
                    object[] cols = genRows[i].Columns;
                    if (cols == null || cols.Length <= dataCol) continue;
                    byte[] blob = cols[dataCol] as byte[];
                    AntigravityTelemetryParser.DetailedAntigravityGeneration g = AntigravityTelemetryParser.DecodeDetailedGeneration(blob);
                    if (g == null) continue;

                    long tsMs = fallbackMs;
                    if (g.StepIndices != null)
                    {
                        for (int s = g.StepIndices.Count - 1; s >= 0; s--)
                        {
                            long foundMs;
                            if (stepTimes.TryGetValue(g.StepIndices[s], out foundMs))
                            {
                                tsMs = foundMs;
                                break;
                            }
                        }
                    }

                    double? totalDurMs = (g.TtftMs.HasValue && g.StreamingMs.HasValue)
                        ? (double?)(g.TtftMs.Value + g.StreamingMs.Value)
                        : (g.StreamingMs ?? g.TtftMs);
                    double tps, durSec;
                    bool hasSpeed = AntigravityTelemetryParser.TryResolveSpeed(g.OutputTokens, g.TtftMs, g.StreamingMs, totalDurMs, out tps, out durSec);
                    string errText = UsageBillingSanitizer.ShortText(g.ErrorText, 150);

                    if (g.InputTokens > 0 || g.CacheReadTokens > 0 || g.OutputTokens > 0 || errText != null)
                    {
                        requests.Add(new UsageRequestRecord
                        {
                            Id = "agy:" + convKey + ":" + genRows[i].RowId.ToString(CultureInfo.InvariantCulture),
                            AppId = "antigravity",
                            TimestampMs = tsMs,
                            ModelName = g.ModelName,
                            ProjectLabel = null,
                            UncachedInputTokens = g.InputTokens,
                            CachedInputTokens = g.CacheReadTokens,
                            CacheWriteTokens = 0,
                            OutputTokens = g.OutputTokens,
                            ReasoningTokens = g.ThinkingTokens,
                            DurationSeconds = hasSpeed ? (double?)durSec : (totalDurMs.HasValue ? (double?)(totalDurMs.Value / 1000.0) : null),
                            TokensPerSecond = hasSpeed ? (double?)tps : null,
                            Status = errText != null ? "error" : "success",
                            Retries = g.Retries,
                            ErrorSummary = errText
                        });
                    }

                    if (errText != null)
                    {
                        errors.Add(new UsageErrorRecord
                        {
                            Id = "agy:err:" + convKey + ":" + genRows[i].RowId.ToString(CultureInfo.InvariantCulture),
                            AppId = "antigravity",
                            TimestampMs = tsMs,
                            Source = "生成遥测",
                            Severity = "error",
                            Category = "模型生成失败",
                            ModelName = g.ModelName,
                            Detail = errText
                        });
                    }
                    if (g.RetryErrors != null)
                    {
                        for (int r = 0; r < g.RetryErrors.Count; r++)
                        {
                            string re = UsageBillingSanitizer.ShortText(g.RetryErrors[r], 150);
                            if (re != null && re != errText)
                            {
                                errors.Add(new UsageErrorRecord
                                {
                                    Id = "agy:retry:" + convKey + ":" + genRows[i].RowId.ToString(CultureInfo.InvariantCulture) + ":" + r.ToString(CultureInfo.InvariantCulture),
                                    AppId = "antigravity",
                                    TimestampMs = tsMs,
                                    Source = "生成遥测",
                                    Severity = "warning",
                                    Category = "请求重试",
                                    ModelName = g.ModelName,
                                    Detail = re
                                });
                            }
                        }
                    }
                }
            }
            catch
            {
            }
            return new ParsedFile { Requests = requests, Errors = errors };
        }

        // MARK: - Claude Code 可选本地只读扫描

        private void ScanClaudeLocal(DateTime cutoffUtc, List<UsageRequestRecord> outReqs)
        {
            string projDir = Path.Combine(homeDirectory, ".claude", "projects");
            if (!Directory.Exists(projDir)) return;
            List<FileInfo> files = RecentFiles(new string[] { projDir }, "*.jsonl", cutoffUtc, 80);
            for (int i = 0; i < files.Count; i++)
            {
                FileInfo f = files[i];
                string stamp = f.LastWriteTimeUtc.Ticks.ToString(CultureInfo.InvariantCulture) + ":" + f.Length.ToString(CultureInfo.InvariantCulture);
                string parentName = f.Directory != null ? f.Directory.Name : null;
                string cleanProject = (parentName == "projects" || string.IsNullOrWhiteSpace(parentName)) ? null : (parentName.Length <= 40 ? parentName : parentName.Substring(0, 40));
                ParsedFile parsed = GetOrParse(f.FullName, stamp, delegate
                {
                    try
                    {
                        using (FileStream fs = new FileStream(f.FullName, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                        using (StreamReader sr = new StreamReader(fs, Encoding.UTF8))
                        {
                            return ParseClaudeJsonlText(sr.ReadToEnd(), f.Name, cleanProject);
                        }
                    }
                    catch
                    {
                        return new ParsedFile { Requests = new List<UsageRequestRecord>(), Errors = new List<UsageErrorRecord>() };
                    }
                });
                outReqs.AddRange(parsed.Requests);
            }
        }

        internal static ParsedFile ParseClaudeJsonlText(string text, string fileKey, string projectLabel)
        {
            Dictionary<string, UsageRequestRecord> byReq = new Dictionary<string, UsageRequestRecord>(StringComparer.Ordinal);
            List<string> order = new List<string>();
            if (!string.IsNullOrEmpty(text))
            {
                JavaScriptSerializer ser = new JavaScriptSerializer { MaxJsonLength = 524288 };
                string[] lines = text.Split('\n');
                for (int i = 0; i < lines.Length; i++)
                {
                    string line = lines[i].Trim();
                    if (line.Length == 0 || line.Length > 524288) continue;
                    if (line.IndexOf("\"usage\"", StringComparison.Ordinal) < 0) continue;
                    if (line.IndexOf("\"input_tokens\"", StringComparison.Ordinal) < 0 && line.IndexOf("\"output_tokens\"", StringComparison.Ordinal) < 0) continue;

                    Dictionary<string, object> obj = null;
                    try { obj = ser.DeserializeObject(line) as Dictionary<string, object>; }
                    catch { continue; }
                    if (obj == null) continue;
                    long? tsMs = ParseIsoMs(Str(obj, "timestamp"));
                    if (!tsMs.HasValue) continue;

                    Dictionary<string, object> msg = Dict(obj, "message");
                    Dictionary<string, object> usage = (msg != null ? Dict(msg, "usage") : null) ?? Dict(obj, "usage");
                    if (usage == null) continue;

                    int uncached = IntVal(usage, "input_tokens") ?? 0;
                    int cached = IntVal(usage, "cache_read_input_tokens") ?? 0;
                    int cw = IntVal(usage, "cache_creation_input_tokens") ?? 0;
                    int outp = IntVal(usage, "output_tokens") ?? 0;
                    if (uncached <= 0 && cached <= 0 && cw <= 0 && outp <= 0) continue;

                    string model = (msg != null ? Str(msg, "model") : null) ?? Str(obj, "model") ?? "claude";
                    string reqKey = Str(obj, "requestId") ?? (msg != null ? Str(msg, "id") : null) ?? ("claude:" + fileKey + ":" + (i + 1).ToString(CultureInfo.InvariantCulture));
                    UsageRequestRecord rec = new UsageRequestRecord
                    {
                        Id = "claude:" + reqKey,
                        AppId = "claude",
                        TimestampMs = tsMs.Value,
                        ModelName = model,
                        ProjectLabel = projectLabel,
                        UncachedInputTokens = uncached,
                        CachedInputTokens = cached,
                        CacheWriteTokens = cw,
                        OutputTokens = outp,
                        ReasoningTokens = 0,
                        Status = "success"
                    };
                    UsageRequestRecord prev;
                    if (byReq.TryGetValue(reqKey, out prev))
                    {
                        if (rec.TotalTokens >= prev.TotalTokens) byReq[reqKey] = rec;
                    }
                    else
                    {
                        order.Add(reqKey);
                        byReq[reqKey] = rec;
                    }
                }
            }
            List<UsageRequestRecord> list = new List<UsageRequestRecord>();
            for (int i = 0; i < order.Count; i++) list.Add(byReq[order[i]]);
            return new ParsedFile { Requests = list, Errors = new List<UsageErrorRecord>() };
        }

        // MARK: - 辅助工具

        private ParsedFile GetOrParse(string path, string stamp, Func<ParsedFile> parser)
        {
            lock (syncLock)
            {
                ParsedFile cached;
                if (fileCache.TryGetValue(path, out cached) && cached.Stamp == stamp)
                {
                    return cached;
                }
            }
            ParsedFile parsed = parser();
            parsed.Stamp = stamp;
            lock (syncLock)
            {
                if (fileCache.Count > 400) fileCache.Clear();
                fileCache[path] = parsed;
            }
            return parsed;
        }

        private static List<FileInfo> RecentFiles(string[] dirs, string pattern, DateTime cutoffUtc, int limit, bool includeWal = false)
        {
            List<KeyValuePair<DateTime, FileInfo>> list = new List<KeyValuePair<DateTime, FileInfo>>();
            for (int d = 0; d < dirs.Length; d++)
            {
                if (string.IsNullOrEmpty(dirs[d]) || !Directory.Exists(dirs[d])) continue;
                try
                {
                    string[] paths = Directory.GetFiles(dirs[d], pattern, SearchOption.AllDirectories);
                    for (int i = 0; i < paths.Length; i++)
                    {
                        try
                        {
                            FileInfo fi = new FileInfo(paths[i]);
                            DateTime mtime = fi.LastWriteTimeUtc;
                            if (includeWal)
                            {
                                string wal = paths[i] + "-wal";
                                if (File.Exists(wal))
                                {
                                    DateTime wt = File.GetLastWriteTimeUtc(wal);
                                    if (wt > mtime) mtime = wt;
                                }
                            }
                            if (mtime >= cutoffUtc) list.Add(new KeyValuePair<DateTime, FileInfo>(mtime, fi));
                        }
                        catch
                        {
                        }
                    }
                }
                catch
                {
                }
            }
            list.Sort(delegate(KeyValuePair<DateTime, FileInfo> a, KeyValuePair<DateTime, FileInfo> b) { return b.Key.CompareTo(a.Key); });
            List<FileInfo> res = new List<FileInfo>();
            int take = Math.Min(limit, list.Count);
            for (int i = 0; i < take; i++) res.Add(list[i].Value);
            return res;
        }

        private static long InferWindowDurationMs(string label, string shortTag)
        {
            string s = ((label ?? "") + " " + (shortTag ?? "")).ToLowerInvariant();
            if (s.IndexOf("月", StringComparison.Ordinal) >= 0 || s.IndexOf("month", StringComparison.Ordinal) >= 0 || s.IndexOf("30d", StringComparison.Ordinal) >= 0) return 30L * 86400L * 1000L;
            if (s.IndexOf("周", StringComparison.Ordinal) >= 0 || s.IndexOf("week", StringComparison.Ordinal) >= 0 || s.IndexOf("7d", StringComparison.Ordinal) >= 0) return 7L * 86400L * 1000L;
            if (s.IndexOf("日", StringComparison.Ordinal) >= 0 || s.IndexOf("天", StringComparison.Ordinal) >= 0 || s.IndexOf("day", StringComparison.Ordinal) >= 0 || s.IndexOf("24h", StringComparison.Ordinal) >= 0) return 86400L * 1000L;
            if (s.IndexOf("5 小时", StringComparison.Ordinal) >= 0 || s.IndexOf("5h", StringComparison.Ordinal) >= 0) return 5L * 3600L * 1000L;
            return 7L * 86400L * 1000L;
        }

        private static string FriendlyWindowTitle(string raw, long durMs, string group)
        {
            if (!string.IsNullOrEmpty(group))
            {
                if (Math.Abs(durMs - 7L * 86400L * 1000L) < 3600000L) return "周限额";
                if (Math.Abs(durMs - 5L * 3600L * 1000L) < 600000L) return "5 小时限额";
                if (Math.Abs(durMs - 86400L * 1000L) < 600000L) return "每日限额";
            }
            if (raw == "周剩余额度") return "周限额";
            if (raw == "5 小时剩余额度") return "5 小时限额";
            return raw;
        }

        private static string InferAntigravityGroup(string label)
        {
            string s = (label ?? "").ToLowerInvariant();
            if (s.IndexOf("gemini", StringComparison.Ordinal) >= 0) return "Gemini 模型";
            if (s.IndexOf("claude", StringComparison.Ordinal) >= 0 || s.IndexOf("gpt", StringComparison.Ordinal) >= 0) return "Claude / GPT 模型";
            return null;
        }

        private static bool MatchesModelGroup(string modelName, string group)
        {
            if (string.IsNullOrWhiteSpace(group)) return true;
            string g = group.ToLowerInvariant();
            string m = (modelName ?? "").ToLowerInvariant();
            if (g.IndexOf("gemini", StringComparison.Ordinal) >= 0 && g.IndexOf("claude", StringComparison.Ordinal) < 0 && g.IndexOf("gpt", StringComparison.Ordinal) < 0)
            {
                return m.IndexOf("gemini", StringComparison.Ordinal) >= 0 || m.IndexOf("orchestrator", StringComparison.Ordinal) >= 0;
            }
            if (g.IndexOf("claude", StringComparison.Ordinal) >= 0 || g.IndexOf("gpt", StringComparison.Ordinal) >= 0)
            {
                return m.IndexOf("claude", StringComparison.Ordinal) >= 0 || m.IndexOf("gpt", StringComparison.Ordinal) >= 0 || m.IndexOf("o3", StringComparison.Ordinal) >= 0;
            }
            return true;
        }

        private static void ResolveSpeed(int output, long? startMs, long endMs, out double? durSec, out double? tps)
        {
            durSec = null;
            tps = null;
            if (output <= 0 || !startMs.HasValue) return;
            double d = (endMs - startMs.Value) / 1000.0;
            if (d < 0.05 || d > 3600.0) return;
            double rate = output / d;
            if (double.IsNaN(rate) || double.IsInfinity(rate) || rate <= 0 || rate > 5000.0) return;
            durSec = d;
            tps = rate;
        }

        private static long ToUnixMs(DateTimeOffset dto)
        {
            return (long)Math.Round((dto.ToUniversalTime() - new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero)).TotalMilliseconds);
        }

        private static long? ParseIsoMs(string raw)
        {
            if (string.IsNullOrWhiteSpace(raw)) return null;
            DateTimeOffset dto;
            if (DateTimeOffset.TryParse(raw, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal, out dto))
            {
                return ToUnixMs(dto);
            }
            return null;
        }

        private static Dictionary<string, object> Dict(Dictionary<string, object> obj, string key)
        {
            object val;
            return (obj != null && obj.TryGetValue(key, out val)) ? (val as Dictionary<string, object>) : null;
        }

        private static string Str(Dictionary<string, object> obj, string key)
        {
            object val;
            return (obj != null && obj.TryGetValue(key, out val)) ? (val as string) : null;
        }

        private static int? IntVal(Dictionary<string, object> obj, string key)
        {
            object val;
            if (obj == null || !obj.TryGetValue(key, out val) || val == null || val is bool) return null;
            if (val is int) return (int)val >= 0 ? (int?)((int)val) : null;
            if (val is long) { long l = (long)val; return (l >= 0 && l <= int.MaxValue) ? (int?)((int)l) : null; }
            if (val is double || val is decimal)
            {
                double d = Convert.ToDouble(val, CultureInfo.InvariantCulture);
                if (!double.IsNaN(d) && !double.IsInfinity(d) && d >= 0 && d <= int.MaxValue) return (int)Math.Round(d);
            }
            return null;
        }

        internal static void RunSelfTest()
        {
            // 1. 验证 Codex 成对 token_usage_record + token_count 去重
            string sampleCodex =
                "{\"timestamp\":\"2026-12-10T08:49:00.000Z\",\"type\":\"turn_context\",\"payload\":{\"model\":\"gpt-6.2-astra\",\"cwd\":\"C:\\\\work\\\\demo\"}}\n" +
                "{\"timestamp\":\"2026-12-10T08:49:05.000Z\",\"type\":\"token_usage_record\",\"payload\":{\"usage\":{\"input_tokens\":30000,\"cached_input_tokens\":10000,\"cache_write_input_tokens\":0,\"output_tokens\":500,\"reasoning_output_tokens\":100}}}\n" +
                "{\"timestamp\":\"2026-12-10T08:49:05.100Z\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"info\":{\"last_token_usage\":{\"input_tokens\":30000,\"cached_input_tokens\":10000,\"output_tokens\":500},\"total_token_usage\":{\"total_tokens\":30500}},\"rate_limits\":{\"plan_type\":\"pro\"}}}\n" +
                "{\"timestamp\":\"2026-12-10T08:49:10.000Z\",\"type\":\"event_msg\",\"payload\":{\"type\":\"turn_aborted\",\"reason\":\"interrupted\"}}\n";
            ParsedFile codexParsed = ParseCodexJsonlText(sampleCodex, "test.jsonl");
            if (codexParsed.Requests.Count != 1 || codexParsed.Requests[0].UncachedInputTokens != 20000 || codexParsed.Requests[0].CachedInputTokens != 10000 || codexParsed.DetectedPlan != "ChatGPT Pro" || codexParsed.Errors.Count != 1)
            {
                throw new Exception("UsageBillingEngine Codex 去重/解析自测失败");
            }

            // 2. 验证模型定价匹配与费用估算
            List<UsagePriceRule> defaults = UsagePricingCatalog.CreateDefaults();
            double cost = UsagePricingCatalog.EstimateCostUSD("gpt-6.2-astra", 20000, 10000, 0, 500, defaults);
            double expected = (20000 * 2.50 + 10000 * 0.25 + 500 * 15.0) / 1000000.0;
            if (Math.Abs(cost - expected) > 0.000001)
            {
                throw new Exception("UsageBillingEngine 费用计算自测失败");
            }

            // 3. 验证 Claude 本地 JSONL 去重
            string sampleClaude =
                "{\"timestamp\":\"2026-12-10T09:00:00Z\",\"requestId\":\"req-1\",\"message\":{\"model\":\"claude-sonnet-4-6\",\"usage\":{\"input_tokens\":1000,\"cache_read_input_tokens\":5000,\"output_tokens\":50}}}\n" +
                "{\"timestamp\":\"2026-12-10T09:00:02Z\",\"requestId\":\"req-1\",\"message\":{\"model\":\"claude-sonnet-4-6\",\"usage\":{\"input_tokens\":1000,\"cache_read_input_tokens\":5000,\"output_tokens\":400}}}\n";
            ParsedFile claudeParsed = ParseClaudeJsonlText(sampleClaude, "claude.jsonl", "proj");
            if (claudeParsed.Requests.Count != 1 || claudeParsed.Requests[0].OutputTokens != 400)
            {
                throw new Exception("UsageBillingEngine Claude 去重自测失败");
            }
        }
    }
}
