using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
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
        public bool isUserOverride;
        public string source; // "builtin" | "remote" | "custom"
        public int? longContextThreshold;
        public double? longContextInputMultiplier;
        public double? longContextOutputMultiplier;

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
                isCustom = isCustom,
                isUserOverride = isUserOverride,
                source = string.IsNullOrEmpty(source) ? (isCustom ? "custom" : "builtin") : source,
                longContextThreshold = longContextThreshold,
                longContextInputMultiplier = longContextInputMultiplier,
                longContextOutputMultiplier = longContextOutputMultiplier
            };
        }

        internal bool MatchesPrices(double inp, double cac, double cw, double outp)
        {
            return Math.Abs(inputPerMillion - inp) < 1e-6 &&
                   Math.Abs(cachedInputPerMillion - cac) < 1e-6 &&
                   Math.Abs(cacheWritePerMillion - cw) < 1e-6 &&
                   Math.Abs(outputPerMillion - outp) < 1e-6;
        }
    }

    internal sealed class UsagePriceResolution
    {
        public UsagePriceRule Rule;
        public string MatchKind; // "exact" | "prefix" | "tierFallback" | "familyFallback" | "defaultFallback"

        public bool IsFallback
        {
            get { return MatchKind != "exact" && MatchKind != "prefix"; }
        }
    }

    internal sealed class UsageRemotePricingCache
    {
        public long syncedAtMs;
        public string[] sources;
        public List<UsagePriceRule> rules;
        public Dictionary<string, string> agyModelEnums;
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
        public string ServiceTier;

        public int TotalInputTokens
        {
            get { return Math.Max(0, UncachedInputTokens) + Math.Max(0, CachedInputTokens) + Math.Max(0, CacheWriteTokens); }
        }

        public int TotalTokens
        {
            get { return TotalInputTokens + Math.Max(0, OutputTokens); }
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
        public double? remainingPercent;
        public long? resetsAtMs;

        internal double EffectiveRemainingPercent
        {
            get
            {
                double val = remainingPercent.HasValue ? remainingPercent.Value : (double)remaining;
                return Math.Max(0.0, Math.Min(100.0, val));
            }
        }
    }

    internal sealed class UsageQuotaModelSlice
    {
        public string modelKey;
        public string modelName;
        public long usedTokens;
        public double usedCostUSD;
        public int requestCount;
        public double share;
    }

    internal sealed class UsageModelQuotaCapacityEstimate
    {
        public string modelKey;
        public string modelName;
        public double estimatedFullCostUSD;
        public long estimatedFullTokens;
        public double observedQuotaBurn;
        public bool isCalibrated;
    }

    internal sealed class UsageDailyWeeklyQuotaRecord
    {
        public string dateKey;
        public string appID;
        public string seriesKey;
        public string windowLabel;
        public string modelGroupLabel;
        public long estimatedFullTokens;
        public double estimatedFullCostUSD;
        public long usedTokens;
        public double usedCostUSD;
        public double usedPercent;
        public double remainingPercent;
        public int requestCount;
        public long? resetsAtMs;
        public string planLabel;
        public bool hasFallbackPricing;
        public string sampleSource;
        public long recordedAtMs;
        public string dominantModel;
        public string dominantModelKey;
        public double? dominantModelShare;
        public UsageQuotaModelSlice[] modelSlices;

        internal List<UsageQuotaModelSlice> EffectiveModelSlices()
        {
            if (modelSlices != null && modelSlices.Length > 0)
            {
                List<UsageQuotaModelSlice> res = new List<UsageQuotaModelSlice>(modelSlices.Length);
                for (int i = 0; i < modelSlices.Length; i++)
                {
                    if (modelSlices[i] != null && !string.IsNullOrEmpty(modelSlices[i].modelKey))
                    {
                        res.Add(modelSlices[i]);
                    }
                }
                if (res.Count > 0) return res;
            }
            List<UsageQuotaModelSlice> fallback = new List<UsageQuotaModelSlice>();
            if (!string.IsNullOrEmpty(dominantModelKey) && usedCostUSD > 0)
            {
                double sh = Math.Max(0.0, Math.Min(1.0, dominantModelShare.HasValue ? dominantModelShare.Value : 1.0));
                if (sh > 0)
                {
                    fallback.Add(new UsageQuotaModelSlice
                    {
                        modelKey = dominantModelKey,
                        modelName = string.IsNullOrEmpty(dominantModel) ? dominantModelKey : dominantModel,
                        usedTokens = (long)Math.Round(usedTokens * sh),
                        usedCostUSD = Math.Round(usedCostUSD * sh, 4),
                        requestCount = Math.Max(1, (int)Math.Round(requestCount * sh)),
                        share = sh
                    });
                }
            }
            return fallback;
        }

        internal string RecordId { get { return (dateKey ?? "") + "::" + (seriesKey ?? ""); } }
        internal bool IsLowConfidence { get { return usedPercent < 10.0 || requestCount < 10; } }
        internal double? RoundingUncertaintyPct
        {
            get
            {
                if (usedPercent < 1.0 || usedPercent >= 25.0) return null;
                bool isInteger = string.Equals(sampleSource, "backfill", StringComparison.Ordinal) ||
                    Math.Abs(remainingPercent - Math.Round(remainingPercent)) < 0.05;
                if (!isInteger) return null;
                double half = (0.5 / usedPercent) * 100.0;
                if (double.IsNaN(half) || double.IsInfinity(half) || half < 1.5) return null;
                return Math.Round(half, 1);
            }
        }
        internal string DateLabel
        {
            get
            {
                if (!string.IsNullOrEmpty(dateKey) && dateKey.Length == 10)
                {
                    return dateKey.Substring(5).Replace('-', '/');
                }
                return dateKey ?? "";
            }
        }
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
        internal const string CuratedCatalogUrl = "https://raw.githubusercontent.com/Yueyuyu/halodock/main/assets/pricing-catalog.json";
        internal const string OpenRouterModelsUrl = "https://openrouter.ai/api/v1/models";

        private static readonly Dictionary<string, double[]> LegacyBuiltinSignatures = new Dictionary<string, double[]>(StringComparer.OrdinalIgnoreCase)
        {
            { "gpt-6.2", new double[] { 2.50, 0.25, 0, 15.00 } },
            { "gpt-5.4", new double[] { 2.00, 0.20, 0, 14.00 } },
            { "gpt-5.3-codex", new double[] { 1.75, 0.175, 0, 14.00 } },
            { "gpt-5-mini", new double[] { 0.25, 0.025, 0, 2.00 } },
            { "gpt-5", new double[] { 1.25, 0.125, 0, 10.00 } },
            { "o3", new double[] { 2.00, 0.50, 0, 8.00 } },
            { "gpt-oss-120b", new double[] { 0.15, 0.04, 0, 0.60 } },
            { "gemini-4-carbon", new double[] { 4.00, 0.20, 0, 20.00 } },
            { "gemini-4-argon", new double[] { 4.00, 0.20, 0, 20.00 } },
            { "gemini-4-neon", new double[] { 3.00, 0.15, 0, 15.00 } },
            { "gemini-4-hydrogen", new double[] { 1.50, 0.075, 0, 7.50 } },
            { "gemini-3.8-flash", new double[] { 0.75, 0.075, 0, 3.75 } },
            { "gemini-3.6-flash", new double[] { 0.75, 0.075, 0, 3.75 } },
            { "gemini-3.5-flash", new double[] { 0.30, 0.03, 0, 2.50 } },
            { "gemini-3.1-pro", new double[] { 2.00, 0.20, 0, 12.00 } },
            { "gemini-2.5-pro", new double[] { 1.25, 0.125, 0, 10.00 } },
            { "gemini-2.5-flash", new double[] { 0.30, 0.03, 0, 2.50 } },
            { "claude-opus-5-5", new double[] { 4.00, 0.20, 5.00, 20.00 } },
            { "claude-sonnet-5-5", new double[] { 2.00, 0.10, 2.50, 10.00 } },
            { "claude-haiku-5-5", new double[] { 0.10, 0.01, 0.125, 0.50 } },
            { "claude-opus-5", new double[] { 5.00, 0.50, 6.25, 25.00 } },
            { "claude-sonnet-5", new double[] { 2.00, 0.20, 2.50, 10.00 } },
            { "claude-opus-4", new double[] { 5.00, 0.50, 6.25, 25.00 } },
            { "claude-sonnet-4", new double[] { 3.00, 0.30, 3.75, 15.00 } },
            { "claude-haiku-4", new double[] { 1.00, 0.10, 1.25, 5.00 } },
            { "default", new double[] { 2.00, 0.20, 0, 10.00 } }
        };

        internal static List<UsagePriceRule> CreateDefaults()
        {
            return new List<UsagePriceRule>
            {
                Rule("gpt-6.3-astra", "GPT-6.3 Astra", "OpenAI", 8.00, 0.40, 0, 40.00, 272000, 2.0, 1.5),
                Rule("gpt-6.2-astra", "GPT-6.2 Astra", "OpenAI", 8.00, 0.40, 0, 40.00, 272000, 2.0, 1.5),
                Rule("gpt-6.2-sol", "GPT-6.2 Sol", "OpenAI", 2.00, 0.10, 0, 10.00, 272000, 2.0, 1.5),
                Rule("gpt-6.1-terra", "GPT-6.1 Terra", "OpenAI", 1.00, 0.05, 0, 5.00, 272000, 2.0, 1.5),
                Rule("gpt-6.1-sol", "GPT-6.1 Sol", "OpenAI", 2.00, 0.10, 0, 10.00, 272000, 2.0, 1.5),
                Rule("gpt-6-astra", "GPT-6 Astra", "OpenAI", 10.00, 1.00, 0, 50.00, 272000, 2.0, 1.5),
                Rule("gpt-6-sol", "GPT-6 Sol", "OpenAI", 2.00, 0.20, 0, 10.00),
                Rule("gpt-6-luna", "GPT-6 Luna", "OpenAI", 0.10, 0.01, 0, 0.50),
                Rule("gpt-5.4-pro", "GPT-5.4 Pro", "OpenAI", 30.00, 3.00, 0, 180.00),
                Rule("gpt-5.4-mini", "GPT-5.4 Mini", "OpenAI", 0.75, 0.075, 0, 4.50),
                Rule("gpt-5.4-nano", "GPT-5.4 Nano", "OpenAI", 0.20, 0.02, 0, 1.25),
                Rule("gpt-5.4", "GPT-5.4", "OpenAI", 2.50, 0.25, 0, 15.00, 272000, 2.0, 1.5),
                Rule("gpt-5.3-codex", "GPT-5.3 Codex", "OpenAI", 1.75, 0.175, 0, 14.00),
                Rule("gpt-5-mini", "GPT-5 Mini", "OpenAI", 0.25, 0.025, 0, 2.00),
                Rule("gpt-5", "GPT-5 系列", "OpenAI", 1.25, 0.125, 0, 10.00),
                Rule("o3", "OpenAI o3", "OpenAI", 2.00, 0.50, 0, 8.00),
                Rule("gpt-oss-120b", "GPT-OSS 120B", "OpenAI", 0.15, 0.04, 0, 0.60),
                Rule("gemini-carbon", "Gemini Carbon", "Google", 4.00, 0.20, 0, 20.00),
                Rule("gemini-argon", "Gemini Argon", "Google", 4.00, 0.20, 0, 20.00),
                Rule("gemini-neon", "Gemini Neon", "Google", 3.00, 0.15, 0, 15.00),
                Rule("gemini-helium", "Gemini Helium", "Google", 1.50, 0.075, 0, 7.50),
                Rule("gemini-hydrogen", "Gemini Hydrogen", "Google", 1.50, 0.075, 0, 7.50),
                Rule("gemini-4-carbon", "Gemini 4 Carbon", "Google", 4.00, 0.20, 0, 20.00),
                Rule("gemini-4-argon", "Gemini 4 Argon", "Google", 4.00, 0.20, 0, 20.00),
                Rule("gemini-4-neon", "Gemini 4 Neon", "Google", 3.00, 0.15, 0, 15.00),
                Rule("gemini-4-hydrogen", "Gemini 4 Hydrogen", "Google", 1.50, 0.075, 0, 7.50),
                Rule("gemini-3.8-flash", "Gemini 3.8 Flash", "Google", 0.825, 0.0825, 0, 4.125),
                Rule("gemini-3.7-flash", "Gemini 3.7 Flash", "Google", 0.75, 0.075, 0, 3.75),
                Rule("gemini-3.6-flash", "Gemini 3.6 Flash", "Google", 0.75, 0.075, 0, 3.75),
                Rule("gemini-3.5-flash", "Gemini 3.5 Flash", "Google", 1.50, 0.15, 0, 9.00),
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

        private static UsagePriceRule Rule(string id, string name, string provider, double inp, double cache, double cw, double outp, int? longCtxThreshold = null, double? longCtxInMult = null, double? longCtxOutMult = null)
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
                isCustom = false,
                isUserOverride = false,
                source = "builtin",
                longContextThreshold = longCtxThreshold,
                longContextInputMultiplier = longCtxInMult,
                longContextOutputMultiplier = longCtxOutMult
            };
        }

        internal static string NormalizeKey(string rawModel)
        {
            if (string.IsNullOrWhiteSpace(rawModel))
            {
                return "";
            }
            string lower = rawModel.Trim().ToLowerInvariant();
            if (lower.StartsWith("openai/", StringComparison.Ordinal)) lower = lower.Substring(7);
            else if (lower.StartsWith("anthropic/", StringComparison.Ordinal)) lower = lower.Substring(10);
            else if (lower.StartsWith("google/", StringComparison.Ordinal)) lower = lower.Substring(7);

            if (lower.IndexOf("orchestrator", StringComparison.Ordinal) >= 0)
            {
                if (lower.IndexOf("helium", StringComparison.Ordinal) >= 0) return "gemini-helium";
                if (lower.IndexOf("hydrogen", StringComparison.Ordinal) >= 0) return "gemini-hydrogen";
                if (lower.IndexOf("neon", StringComparison.Ordinal) >= 0) return "gemini-neon";
                if (lower.IndexOf("argon", StringComparison.Ordinal) >= 0) return "gemini-argon";
                if (lower.IndexOf("carbon", StringComparison.Ordinal) >= 0) return "gemini-carbon";
                return "gemini-carbon";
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

        internal static bool IsGenericPlaceholderModel(string rawModel)
        {
            if (string.IsNullOrWhiteSpace(rawModel)) return true;
            string s = rawModel.Trim().ToLowerInvariant();
            if (s == "codex" || s == "claude" || s == "未知模型" || s == "gemini / antigravity") return true;
            if (s.StartsWith("antigravity model #", StringComparison.Ordinal)) return true;
            return false;
        }

        internal static string CanonicalModelFamilyKey(string rawModel)
        {
            string key = NormalizeKey(rawModel);
            if (key == "gemini-4-carbon") return "gemini-carbon";
            if (key == "gemini-4-argon") return "gemini-argon";
            if (key == "gemini-4-neon") return "gemini-neon";
            if (key == "gemini-4-hydrogen") return "gemini-hydrogen";
            return key;
        }

        internal static string FriendlyModelDisplayName(string canonicalKey, IList<UsagePriceRule> rules, string fallbackRaw)
        {
            if (rules != null && !string.IsNullOrEmpty(canonicalKey))
            {
                for (int i = 0; i < rules.Count; i++)
                {
                    if (string.Equals(rules[i].id, canonicalKey, StringComparison.OrdinalIgnoreCase))
                    {
                        return rules[i].displayName;
                    }
                }
            }
            string lower = (canonicalKey ?? "").ToLowerInvariant();
            if (lower == "gemini-carbon") return "Gemini Carbon";
            if (lower == "gemini-argon") return "Gemini Argon";
            if (lower == "gemini-neon") return "Gemini Neon";
            if (lower == "gemini-helium") return "Gemini Helium";
            if (lower == "gemini-hydrogen") return "Gemini Hydrogen";
            string cleaned = (fallbackRaw ?? "").Trim();
            int paren = cleaned.IndexOf('(');
            if (paren > 0)
            {
                string prefix = cleaned.Substring(0, paren).Trim();
                if (prefix.Length > 0) return prefix;
            }
            return cleaned.Length > 0 ? cleaned : (canonicalKey ?? "");
        }

        internal static string InferProvider(string rawModel)
        {
            string fam = InferFamily(NormalizeKey(rawModel));
            if (fam == "openai") return "OpenAI";
            if (fam == "anthropic") return "Anthropic";
            if (fam == "google") return "Google";
            return "自定义";
        }

        private static string InferFamily(string key)
        {
            if (string.IsNullOrEmpty(key)) return "";
            if (key.IndexOf("gemini", StringComparison.Ordinal) >= 0 || key.IndexOf("orchestrator", StringComparison.Ordinal) >= 0) return "google";
            if (key.IndexOf("claude", StringComparison.Ordinal) >= 0) return "anthropic";
            if (key.IndexOf("gpt", StringComparison.Ordinal) >= 0 || key.IndexOf("codex", StringComparison.Ordinal) >= 0 ||
                key.StartsWith("o1", StringComparison.Ordinal) || key.StartsWith("o3", StringComparison.Ordinal) ||
                key.StartsWith("o4", StringComparison.Ordinal) || key.IndexOf("astra", StringComparison.Ordinal) >= 0 ||
                key.IndexOf("chatgpt", StringComparison.Ordinal) >= 0)
            {
                return "openai";
            }
            return "";
        }

        private static bool HasToken(string key, string token)
        {
            if (key == token) return true;
            string[] parts = key.Split('-');
            for (int i = 0; i < parts.Length; i++)
            {
                if (parts[i] == token) return true;
            }
            return false;
        }

        private static string DetectTier(string key, string family)
        {
            if (family == "openai")
            {
                string[] tiers = new string[] { "astra", "sol", "terra", "luna", "nano", "mini", "codex", "oss", "pro" };
                for (int i = 0; i < tiers.Length; i++)
                {
                    if (HasToken(key, tiers[i])) return tiers[i];
                }
                if (key.StartsWith("o3", StringComparison.Ordinal) || key.StartsWith("o4", StringComparison.Ordinal) || key.StartsWith("o1", StringComparison.Ordinal)) return "o3";
                return null;
            }
            if (family == "anthropic")
            {
                string[] tiers = new string[] { "opus", "sonnet", "haiku" };
                for (int i = 0; i < tiers.Length; i++)
                {
                    if (HasToken(key, tiers[i])) return tiers[i];
                }
                return null;
            }
            if (family == "google")
            {
                if (key.IndexOf("flash-lite", StringComparison.Ordinal) >= 0) return "flash-lite";
                string[] tiers = new string[] { "carbon", "argon", "neon", "helium", "hydrogen", "flash", "pro" };
                for (int i = 0; i < tiers.Length; i++)
                {
                    if (HasToken(key, tiers[i])) return tiers[i];
                }
                return null;
            }
            return null;
        }

        private static List<int> ExtractVersionTuple(string id)
        {
            List<int> nums = new List<int>();
            if (string.IsNullOrEmpty(id)) return nums;
            StringBuilder buf = new StringBuilder();
            for (int i = 0; i < id.Length; i++)
            {
                char ch = id[i];
                if (ch >= '0' && ch <= '9')
                {
                    buf.Append(ch);
                }
                else if (buf.Length > 0)
                {
                    int n;
                    if (int.TryParse(buf.ToString(), NumberStyles.Integer, CultureInfo.InvariantCulture, out n) && n < 1900) nums.Add(n);
                    buf.Length = 0;
                }
            }
            if (buf.Length > 0)
            {
                int n;
                if (int.TryParse(buf.ToString(), NumberStyles.Integer, CultureInfo.InvariantCulture, out n) && n < 1900) nums.Add(n);
            }
            return nums;
        }

        private static int CompareVersion(List<int> a, List<int> b)
        {
            int count = Math.Max(a.Count, b.Count);
            for (int i = 0; i < count; i++)
            {
                int va = i < a.Count ? a[i] : 0;
                int vb = i < b.Count ? b[i] : 0;
                if (va != vb) return va < vb ? -1 : 1;
            }
            return 0;
        }

        private static UsagePriceRule PickLatestRule(List<UsagePriceRule> candidates)
        {
            UsagePriceRule best = null;
            List<int> bestVer = null;
            for (int i = 0; i < candidates.Count; i++)
            {
                UsagePriceRule c = candidates[i];
                List<int> ver = ExtractVersionTuple(c.id);
                if (best == null)
                {
                    best = c;
                    bestVer = ver;
                    continue;
                }
                int cmp = CompareVersion(ver, bestVer);
                if (cmp > 0 || (cmp == 0 && (c.inputPerMillion > best.inputPerMillion + 1e-6 || (Math.Abs(c.inputPerMillion - best.inputPerMillion) <= 1e-6 && string.Compare(c.id, best.id, StringComparison.Ordinal) > 0))))
                {
                    best = c;
                    bestVer = ver;
                }
            }
            return best;
        }

        internal static UsagePriceResolution Resolve(string rawModel, IList<UsagePriceRule> rules)
        {
            IList<UsagePriceRule> list = (rules != null && rules.Count > 0) ? rules : CreateDefaults();
            string key = NormalizeKey(rawModel);
            if (key.Length > 0)
            {
                for (int i = 0; i < list.Count; i++)
                {
                    if (string.Equals(list[i].id, key, StringComparison.OrdinalIgnoreCase))
                    {
                        return new UsagePriceResolution { Rule = list[i], MatchKind = "exact" };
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
                    if (key == rid || key.StartsWith(rid + "-", StringComparison.Ordinal) || key.StartsWith(rid + ".", StringComparison.Ordinal) || key.StartsWith(rid + "_", StringComparison.Ordinal))
                    {
                        if (best == null || rid.Length > best.id.Length)
                        {
                            best = r;
                        }
                    }
                }
                if (best != null) return new UsagePriceResolution { Rule = best, MatchKind = "prefix" };

                string family = InferFamily(key);
                if (!string.IsNullOrEmpty(family))
                {
                    List<UsagePriceRule> famRules = new List<UsagePriceRule>();
                    for (int i = 0; i < list.Count; i++)
                    {
                        UsagePriceRule r = list[i];
                        if (string.IsNullOrEmpty(r.id) || string.Equals(r.id, "default", StringComparison.OrdinalIgnoreCase)) continue;
                        if (InferFamily(r.id.ToLowerInvariant()) == family) famRules.Add(r);
                    }
                    string tier = DetectTier(key, family);
                    if (!string.IsNullOrEmpty(tier))
                    {
                        List<UsagePriceRule> tierRules = new List<UsagePriceRule>();
                        for (int i = 0; i < famRules.Count; i++)
                        {
                            if (DetectTier(famRules[i].id.ToLowerInvariant(), family) == tier) tierRules.Add(famRules[i]);
                        }
                        UsagePriceRule bestTier = PickLatestRule(tierRules);
                        if (bestTier != null) return new UsagePriceResolution { Rule = bestTier, MatchKind = "tierFallback" };
                    }
                    List<UsagePriceRule> mainRules = new List<UsagePriceRule>();
                    for (int i = 0; i < famRules.Count; i++)
                    {
                        string t = DetectTier(famRules[i].id.ToLowerInvariant(), family);
                        if (t != "nano" && t != "mini" && t != "luna" && t != "oss" && t != "haiku" && t != "flash-lite") mainRules.Add(famRules[i]);
                    }
                    UsagePriceRule bestFam = PickLatestRule(mainRules.Count > 0 ? mainRules : famRules);
                    if (bestFam != null) return new UsagePriceResolution { Rule = bestFam, MatchKind = "familyFallback" };
                }
            }
            UsagePriceRule def = FindById(list, "default") ?? CreateDefaults().Last();
            return new UsagePriceResolution { Rule = def, MatchKind = "defaultFallback" };
        }

        internal static UsagePriceRule ResolveRule(string rawModel, IList<UsagePriceRule> rules)
        {
            return Resolve(rawModel, rules).Rule;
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

        internal static double EstimateCostUSD(string model, int uncachedIn, int cachedIn, int cacheWrite, int output, IList<UsagePriceRule> rules, string serviceTier = null)
        {
            UsagePriceRule r = Resolve(model, rules).Rule;
            int u = Math.Max(0, uncachedIn);
            int c = Math.Max(0, cachedIn);
            int w = Math.Max(0, cacheWrite);
            int o = Math.Max(0, output);
            int promptTotal = u + c + w;

            double inMult = 1.0;
            double outMult = 1.0;
            if (r.longContextThreshold.HasValue && r.longContextThreshold.Value > 0 && promptTotal > r.longContextThreshold.Value)
            {
                inMult *= Math.Max(1.0, r.longContextInputMultiplier ?? 1.0);
                outMult *= Math.Max(1.0, r.longContextOutputMultiplier ?? 1.0);
            }
            if (!string.IsNullOrWhiteSpace(serviceTier))
            {
                string st = serviceTier.Trim().ToLowerInvariant();
                if (st == "priority" || st == "fast")
                {
                    inMult *= 2.0;
                    outMult *= 2.0;
                }
            }

            double cost = (
                u * Math.Max(0, r.inputPerMillion) * inMult +
                c * Math.Max(0, r.cachedInputPerMillion) * inMult +
                w * Math.Max(0, r.cacheWritePerMillion) * inMult +
                o * Math.Max(0, r.outputPerMillion) * outMult
            ) / 1000000.0;
            return (!double.IsNaN(cost) && !double.IsInfinity(cost) && cost >= 0) ? cost : 0;
        }

        internal static double EstimateCacheSavingsUSD(string model, int cachedIn, IList<UsagePriceRule> rules, int totalPromptTokens = 0, string serviceTier = null)
        {
            if (cachedIn <= 0) return 0;
            UsagePriceRule r = Resolve(model, rules).Rule;
            double inMult = 1.0;
            if (r.longContextThreshold.HasValue && r.longContextThreshold.Value > 0 && totalPromptTokens > r.longContextThreshold.Value)
            {
                inMult *= Math.Max(1.0, r.longContextInputMultiplier ?? 1.0);
            }
            if (!string.IsNullOrWhiteSpace(serviceTier))
            {
                string st = serviceTier.Trim().ToLowerInvariant();
                if (st == "priority" || st == "fast") inMult *= 2.0;
            }
            double delta = Math.Max(0, r.inputPerMillion - r.cachedInputPerMillion);
            double saved = cachedIn * delta * inMult / 1000000.0;
            return (!double.IsNaN(saved) && !double.IsInfinity(saved) && saved >= 0) ? saved : 0;
        }

        private static bool IsSanePrice(double v)
        {
            return !double.IsNaN(v) && !double.IsInfinity(v) && v >= 0 && v <= 500.0;
        }

        private static double RoundPrice(double v)
        {
            return Math.Round(v, 4);
        }

        private static bool TryParseDouble(object raw, out double val)
        {
            val = 0;
            if (raw == null || raw is bool) return false;
            if (raw is double || raw is float || raw is decimal || raw is int || raw is long)
            {
                val = Convert.ToDouble(raw, CultureInfo.InvariantCulture);
                return !double.IsNaN(val) && !double.IsInfinity(val);
            }
            string s = raw as string;
            if (!string.IsNullOrWhiteSpace(s) && double.TryParse(s.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out val))
            {
                return !double.IsNaN(val) && !double.IsInfinity(val);
            }
            return false;
        }

        internal static List<UsagePriceRule> ParseCuratedCatalogJson(string jsonText, out Dictionary<string, string> agyEnums)
        {
            agyEnums = new Dictionary<string, string>(StringComparer.Ordinal);
            if (string.IsNullOrWhiteSpace(jsonText) || jsonText.Length > 4 * 1024 * 1024) return null;
            try
            {
                JavaScriptSerializer ser = new JavaScriptSerializer { MaxJsonLength = 4 * 1024 * 1024 };
                Dictionary<string, object> root = ser.DeserializeObject(jsonText) as Dictionary<string, object>;
                if (root == null) return null;
                object rawRulesObj;
                if (!root.TryGetValue("rules", out rawRulesObj)) return null;
                object[] arr = rawRulesObj as object[];
                if (arr == null || arr.Length == 0) return null;

                List<UsagePriceRule> list = new List<UsagePriceRule>();
                HashSet<string> seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                for (int i = 0; i < arr.Length; i++)
                {
                    Dictionary<string, object> item = arr[i] as Dictionary<string, object>;
                    if (item == null) continue;
                    object v;
                    string rawId = item.TryGetValue("id", out v) ? (v as string) : null;
                    string norm = NormalizeKey(rawId);
                    if (string.IsNullOrEmpty(norm) || string.Equals(norm, "default", StringComparison.OrdinalIgnoreCase) || !seen.Add(norm)) continue;
                    double inp, cac, cw, outp;
                    if (!item.TryGetValue("inputPerMillion", out v) || !TryParseDouble(v, out inp)) continue;
                    if (!item.TryGetValue("outputPerMillion", out v) || !TryParseDouble(v, out outp)) continue;
                    if (!item.TryGetValue("cachedInputPerMillion", out v) || !TryParseDouble(v, out cac)) cac = RoundPrice(inp * 0.1);
                    if (!item.TryGetValue("cacheWritePerMillion", out v) || !TryParseDouble(v, out cw)) cw = 0;
                    if (!IsSanePrice(inp) || !IsSanePrice(cac) || !IsSanePrice(cw) || !IsSanePrice(outp) || (inp <= 0 && outp <= 0)) continue;

                    string dn = item.TryGetValue("displayName", out v) ? (v as string) : null;
                    string prov = item.TryGetValue("provider", out v) ? (v as string) : null;
                    int? th = null;
                    double? inM = null;
                    double? outM = null;
                    double tmpD;
                    if (item.TryGetValue("longContextThreshold", out v) && TryParseDouble(v, out tmpD) && tmpD > 0) th = (int)Math.Round(tmpD);
                    if (item.TryGetValue("longContextInputMultiplier", out v) && TryParseDouble(v, out tmpD) && tmpD >= 1.0) inM = tmpD;
                    if (item.TryGetValue("longContextOutputMultiplier", out v) && TryParseDouble(v, out tmpD) && tmpD >= 1.0) outM = tmpD;

                    list.Add(new UsagePriceRule
                    {
                        id = norm,
                        displayName = string.IsNullOrWhiteSpace(dn) ? norm : dn.Trim(),
                        provider = string.IsNullOrWhiteSpace(prov) ? InferProvider(norm) : prov.Trim(),
                        inputPerMillion = inp,
                        cachedInputPerMillion = cac,
                        cacheWritePerMillion = cw,
                        outputPerMillion = outp,
                        isCustom = false,
                        isUserOverride = false,
                        source = "remote",
                        longContextThreshold = th,
                        longContextInputMultiplier = inM,
                        longContextOutputMultiplier = outM
                    });
                }

                object rawEnumsObj;
                if (root.TryGetValue("agyModelEnums", out rawEnumsObj))
                {
                    Dictionary<string, object> enumDict = rawEnumsObj as Dictionary<string, object>;
                    if (enumDict != null)
                    {
                        foreach (KeyValuePair<string, object> kv in enumDict)
                        {
                            int code;
                            string label = kv.Value as string;
                            if (int.TryParse(kv.Key, NumberStyles.Integer, CultureInfo.InvariantCulture, out code) && code > 0 && !string.IsNullOrWhiteSpace(label) && label.Length <= 80)
                            {
                                agyEnums[kv.Key] = label.Trim();
                            }
                        }
                    }
                }
                return list.Count > 0 ? list : null;
            }
            catch
            {
                return null;
            }
        }

        internal static List<UsagePriceRule> ParseOpenRouterModelsJson(string jsonText)
        {
            if (string.IsNullOrWhiteSpace(jsonText) || jsonText.Length > 8 * 1024 * 1024) return null;
            try
            {
                JavaScriptSerializer ser = new JavaScriptSerializer { MaxJsonLength = 8 * 1024 * 1024 };
                Dictionary<string, object> root = ser.DeserializeObject(jsonText) as Dictionary<string, object>;
                if (root == null) return null;
                object dataObj;
                if (!root.TryGetValue("data", out dataObj)) return null;
                object[] items = dataObj as object[];
                if (items == null) return null;

                string[] excluded = new string[] { "-image", "dall-e", "whisper", "tts", "embedding", "audio", "moderation", "realtime", "search-preview", "safeguard", "guard" };
                List<UsagePriceRule> list = new List<UsagePriceRule>();
                HashSet<string> seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

                for (int i = 0; i < items.Length; i++)
                {
                    Dictionary<string, object> item = items[i] as Dictionary<string, object>;
                    if (item == null) continue;
                    object v;
                    string fullId = item.TryGetValue("id", out v) ? (v as string) : null;
                    if (string.IsNullOrWhiteSpace(fullId) || fullId.IndexOf(':') >= 0) continue;
                    string lowerId = fullId.ToLowerInvariant();
                    string provider, rawPart;
                    if (lowerId.StartsWith("openai/", StringComparison.Ordinal)) { provider = "OpenAI"; rawPart = fullId.Substring(7); }
                    else if (lowerId.StartsWith("anthropic/", StringComparison.Ordinal)) { provider = "Anthropic"; rawPart = fullId.Substring(10); }
                    else if (lowerId.StartsWith("google/", StringComparison.Ordinal)) { provider = "Google"; rawPart = fullId.Substring(7); }
                    else continue;

                    string lowerPart = rawPart.ToLowerInvariant();
                    bool skip = false;
                    for (int e = 0; e < excluded.Length; e++)
                    {
                        if (lowerPart.IndexOf(excluded[e], StringComparison.Ordinal) >= 0) { skip = true; break; }
                    }
                    if (skip) continue;

                    string norm = NormalizeKey(rawPart);
                    if (string.IsNullOrEmpty(norm) || string.Equals(norm, "default", StringComparison.OrdinalIgnoreCase) || !seen.Add(norm)) continue;

                    Dictionary<string, object> pricing = item.TryGetValue("pricing", out v) ? (v as Dictionary<string, object>) : null;
                    if (pricing == null) continue;
                    double pTok, cTok;
                    if (!pricing.TryGetValue("prompt", out v) || !TryParseDouble(v, out pTok)) continue;
                    if (!pricing.TryGetValue("completion", out v) || !TryParseDouble(v, out cTok)) continue;
                    double inp = RoundPrice(pTok * 1000000.0);
                    double outp = RoundPrice(cTok * 1000000.0);
                    if (!IsSanePrice(inp) || !IsSanePrice(outp) || (inp <= 0 && outp <= 0)) continue;

                    double cac;
                    double crTok;
                    if (pricing.TryGetValue("input_cache_read", out v) && TryParseDouble(v, out crTok) && IsSanePrice(RoundPrice(crTok * 1000000.0)))
                    {
                        cac = RoundPrice(crTok * 1000000.0);
                    }
                    else
                    {
                        cac = RoundPrice(inp * 0.1);
                    }

                    double cw = 0;
                    double cwTok;
                    if (provider == "Anthropic" && pricing.TryGetValue("input_cache_write", out v) && TryParseDouble(v, out cwTok))
                    {
                        double cwVal = RoundPrice(cwTok * 1000000.0);
                        if (IsSanePrice(cwVal) && cwVal >= inp * 0.5) cw = cwVal;
                    }

                    string name = item.TryGetValue("name", out v) ? (v as string) : null;
                    string display = string.IsNullOrWhiteSpace(name) ? norm : name.Trim();
                    if (display.StartsWith("OpenAI: ", StringComparison.Ordinal)) display = display.Substring(8);
                    else if (display.StartsWith("Anthropic: ", StringComparison.Ordinal)) display = display.Substring(11);
                    else if (display.StartsWith("Google: ", StringComparison.Ordinal)) display = display.Substring(8);
                    if (string.IsNullOrWhiteSpace(display)) display = norm;

                    bool hasLongCtx = provider == "OpenAI" && (norm.StartsWith("gpt-6", StringComparison.Ordinal) || norm == "gpt-5.4");
                    list.Add(new UsagePriceRule
                    {
                        id = norm,
                        displayName = display,
                        provider = provider,
                        inputPerMillion = inp,
                        cachedInputPerMillion = cac,
                        cacheWritePerMillion = cw,
                        outputPerMillion = outp,
                        isCustom = false,
                        isUserOverride = false,
                        source = "remote",
                        longContextThreshold = hasLongCtx ? (int?)272000 : null,
                        longContextInputMultiplier = hasLongCtx ? (double?)2.0 : null,
                        longContextOutputMultiplier = hasLongCtx ? (double?)1.5 : null
                    });
                }
                return list.Count > 0 ? list : null;
            }
            catch
            {
                return null;
            }
        }

        internal static List<UsagePriceRule> MergeRemoteCatalogs(IList<UsagePriceRule> curated, IList<UsagePriceRule> openRouter)
        {
            Dictionary<string, UsagePriceRule> map = new Dictionary<string, UsagePriceRule>(StringComparer.OrdinalIgnoreCase);
            List<string> order = new List<string>();
            if (curated != null)
            {
                for (int i = 0; i < curated.Count; i++)
                {
                    UsagePriceRule r = curated[i];
                    if (r == null || string.IsNullOrWhiteSpace(r.id)) continue;
                    if (!map.ContainsKey(r.id)) order.Add(r.id);
                    map[r.id] = r.Clone();
                }
            }
            if (openRouter != null)
            {
                for (int i = 0; i < openRouter.Count; i++)
                {
                    UsagePriceRule r = openRouter[i];
                    if (r == null || string.IsNullOrWhiteSpace(r.id)) continue;
                    if (!map.ContainsKey(r.id))
                    {
                        order.Add(r.id);
                        map[r.id] = r.Clone();
                    }
                }
            }
            List<UsagePriceRule> res = new List<UsagePriceRule>(order.Count);
            for (int i = 0; i < order.Count; i++) res.Add(map[order[i]]);
            return res;
        }

        internal static List<UsagePriceRule> MergeAllLayers(IList<UsagePriceRule> builtin, IList<UsagePriceRule> remote, IList<UsagePriceRule> userOverrides)
        {
            Dictionary<string, UsagePriceRule> map = new Dictionary<string, UsagePriceRule>(StringComparer.OrdinalIgnoreCase);
            List<string> order = new List<string>();

            Action<UsagePriceRule, bool> upsert = delegate(UsagePriceRule item, bool beforeDefault)
            {
                if (!map.ContainsKey(item.id))
                {
                    if (beforeDefault)
                    {
                        int defIdx = order.FindIndex(delegate(string x) { return string.Equals(x, "default", StringComparison.OrdinalIgnoreCase); });
                        if (defIdx >= 0) order.Insert(defIdx, item.id);
                        else order.Add(item.id);
                    }
                    else
                    {
                        order.Add(item.id);
                    }
                }
                map[item.id] = item;
            };

            IList<UsagePriceRule> defs = builtin ?? CreateDefaults();
            for (int i = 0; i < defs.Count; i++)
            {
                UsagePriceRule r = defs[i].Clone();
                r.source = "builtin";
                r.isUserOverride = false;
                upsert(r, false);
            }

            if (remote != null)
            {
                for (int i = 0; i < remote.Count; i++)
                {
                    UsagePriceRule raw = remote[i];
                    if (raw == null || string.IsNullOrWhiteSpace(raw.id) || string.Equals(raw.id, "default", StringComparison.OrdinalIgnoreCase)) continue;
                    UsagePriceRule r = raw.Clone();
                    r.isCustom = false;
                    r.isUserOverride = false;
                    r.source = "remote";
                    UsagePriceRule existing;
                    if (map.TryGetValue(r.id, out existing))
                    {
                        if (!r.longContextThreshold.HasValue)
                        {
                            r.longContextThreshold = existing.longContextThreshold;
                            r.longContextInputMultiplier = existing.longContextInputMultiplier;
                            r.longContextOutputMultiplier = existing.longContextOutputMultiplier;
                        }
                        r.displayName = existing.displayName;
                    }
                    upsert(r, true);
                }
            }

            if (userOverrides != null)
            {
                for (int i = 0; i < userOverrides.Count; i++)
                {
                    UsagePriceRule raw = userOverrides[i];
                    if (raw == null || string.IsNullOrWhiteSpace(raw.id)) continue;
                    UsagePriceRule r = raw.Clone();
                    UsagePriceRule baseRule;
                    if (map.TryGetValue(r.id, out baseRule) && !r.isCustom)
                    {
                        r.isUserOverride = true;
                        if (!r.longContextThreshold.HasValue)
                        {
                            r.longContextThreshold = baseRule.longContextThreshold;
                            r.longContextInputMultiplier = baseRule.longContextInputMultiplier;
                            r.longContextOutputMultiplier = baseRule.longContextOutputMultiplier;
                        }
                    }
                    else if (r.isCustom)
                    {
                        r.source = "custom";
                    }
                    upsert(r, !string.Equals(r.id, "default", StringComparison.OrdinalIgnoreCase));
                }
            }

            List<UsagePriceRule> res = new List<UsagePriceRule>(order.Count);
            for (int i = 0; i < order.Count; i++) res.Add(map[order[i]]);
            return res;
        }

        internal static List<UsagePriceRule> ExtractUserOverrides(IList<UsagePriceRule> saved, IList<UsagePriceRule> currentDefaults)
        {
            List<UsagePriceRule> overrides = new List<UsagePriceRule>();
            if (saved == null || saved.Count == 0) return overrides;
            Dictionary<string, UsagePriceRule> defById = new Dictionary<string, UsagePriceRule>(StringComparer.OrdinalIgnoreCase);
            IList<UsagePriceRule> defs = currentDefaults ?? CreateDefaults();
            for (int i = 0; i < defs.Count; i++) defById[defs[i].id] = defs[i];

            for (int i = 0; i < saved.Count; i++)
            {
                UsagePriceRule r = saved[i];
                if (r == null || string.IsNullOrWhiteSpace(r.id)) continue;
                if (r.isCustom || r.isUserOverride)
                {
                    overrides.Add(r.Clone());
                    continue;
                }
                double[] legacy;
                if (LegacyBuiltinSignatures.TryGetValue(r.id, out legacy) && r.MatchesPrices(legacy[0], legacy[1], legacy[2], legacy[3]))
                {
                    continue;
                }
                UsagePriceRule cur;
                if (defById.TryGetValue(r.id, out cur) && r.MatchesPrices(cur.inputPerMillion, cur.cachedInputPerMillion, cur.cacheWritePerMillion, cur.outputPerMillion))
                {
                    continue;
                }
                UsagePriceRule migrated = r.Clone();
                migrated.isUserOverride = true;
                overrides.Add(migrated);
            }
            return overrides;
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
            if (s == "prolite" || s == "pro_lite" || s == "pro-lite") return "ChatGPT Pro Lite";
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
        private UsageRemotePricingCache remoteCache;
        private List<UsageQuotaHistoryPoint> quotaHistory = new List<UsageQuotaHistoryPoint>();
        private bool historyLoaded;
        private List<UsageDailyWeeklyQuotaRecord> dailyWeeklyRecords = new List<UsageDailyWeeklyQuotaRecord>();
        private bool dailyWeeklyLoaded;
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
            this.remoteCache = LoadRemoteCache();
            this.rules = LoadPricingRules();
        }

        private string PricingFilePath { get { return Path.Combine(storageDirectory, "usage-pricing.json"); } }
        private string RemotePricingFilePath { get { return Path.Combine(storageDirectory, "usage-pricing-remote.json"); } }
        private string HistoryFilePath { get { return Path.Combine(storageDirectory, "quota-history.jsonl"); } }
        private string DailyWeeklyFilePath { get { return Path.Combine(storageDirectory, "daily-weekly-quota.json"); } }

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
                    if (!existing.isCustom) existing.isUserOverride = true;
                }
                else
                {
                    rules.Add(new UsagePriceRule
                    {
                        id = normId,
                        displayName = string.IsNullOrWhiteSpace(rule.displayName) ? normId : rule.displayName.Trim(),
                        provider = string.IsNullOrWhiteSpace(rule.provider) ? UsagePricingCatalog.InferProvider(normId) : rule.provider.Trim(),
                        inputPerMillion = Math.Max(0, rule.inputPerMillion),
                        cachedInputPerMillion = Math.Max(0, rule.cachedInputPerMillion),
                        cacheWritePerMillion = Math.Max(0, rule.cacheWritePerMillion),
                        outputPerMillion = Math.Max(0, rule.outputPerMillion),
                        isCustom = true,
                        isUserOverride = false,
                        source = "custom"
                    });
                }
                SavePricingRulesLocked();
                rules = LoadPricingRulesLocked();
            }
        }

        internal void DeleteCustomPriceRule(string id)
        {
            if (string.IsNullOrWhiteSpace(id) || string.Equals(id, "default", StringComparison.OrdinalIgnoreCase)) return;
            lock (syncLock)
            {
                rules.RemoveAll(delegate(UsagePriceRule r) { return r.isCustom && string.Equals(r.id, id, StringComparison.OrdinalIgnoreCase); });
                SavePricingRulesLocked();
                rules = LoadPricingRulesLocked();
            }
        }

        internal void RevertUserOverride(string id)
        {
            if (string.IsNullOrWhiteSpace(id)) return;
            lock (syncLock)
            {
                List<UsagePriceRule> overrides = LoadUserOverridesLocked();
                overrides.RemoveAll(delegate(UsagePriceRule r) { return string.Equals(r.id, id, StringComparison.OrdinalIgnoreCase); });
                WriteOverridesLocked(overrides);
                rules = LoadPricingRulesLocked();
            }
        }

        internal void ResetPricingRules()
        {
            lock (syncLock)
            {
                WriteOverridesLocked(new List<UsagePriceRule>());
                rules = LoadPricingRulesLocked();
            }
        }

        internal bool HasUncataloguedModels()
        {
            lock (syncLock)
            {
                for (int i = 0; i < lastRequests.Count; i++)
                {
                    string m = lastRequests[i].ModelName;
                    if (UsagePricingCatalog.IsGenericPlaceholderModel(m)) continue;
                    if (UsagePricingCatalog.Resolve(m, rules).IsFallback) return true;
                }
                return false;
            }
        }

        /// 纯只读 GET 拉取公开价目目录（HaloDock 仓内目录 + OpenRouter 公开接口），绝不上传本地日志或凭据。
        internal bool SyncPublicPricingCatalog(out string statusMessage, out int syncedRuleCount, out string[] syncedSources)
        {
            statusMessage = "";
            syncedRuleCount = 0;
            syncedSources = new string[0];
            try
            {
                ServicePointManager.SecurityProtocol |= (SecurityProtocolType)3072; // TLS 1.2
            }
            catch
            {
            }

            List<UsagePriceRule> curated = null;
            Dictionary<string, string> agyEnums = new Dictionary<string, string>(StringComparer.Ordinal);
            List<UsagePriceRule> openRouter = null;
            List<string> sources = new List<string>();
            List<string> errors = new List<string>();

            string curatedJson, curatedErr;
            if (TryHttpGetText(UsagePricingCatalog.CuratedCatalogUrl, 10000, out curatedJson, out curatedErr))
            {
                Dictionary<string, string> parsedEnums;
                curated = UsagePricingCatalog.ParseCuratedCatalogJson(curatedJson, out parsedEnums);
                if (curated != null && curated.Count > 0)
                {
                    agyEnums = parsedEnums;
                    sources.Add("HaloDock 公开价目");
                }
                else
                {
                    errors.Add("HaloDock 目录解析失败");
                }
            }
            else if (!string.IsNullOrEmpty(curatedErr))
            {
                errors.Add("HaloDock: " + curatedErr);
            }

            string orJson, orErr;
            if (TryHttpGetText(UsagePricingCatalog.OpenRouterModelsUrl, 12000, out orJson, out orErr))
            {
                openRouter = UsagePricingCatalog.ParseOpenRouterModelsJson(orJson);
                if (openRouter != null && openRouter.Count > 0)
                {
                    sources.Add("OpenRouter 公开目录");
                }
                else
                {
                    errors.Add("OpenRouter 目录解析失败");
                }
            }
            else if (!string.IsNullOrEmpty(orErr))
            {
                errors.Add("OpenRouter: " + orErr);
            }

            List<UsagePriceRule> mergedRemote = UsagePricingCatalog.MergeRemoteCatalogs(curated, openRouter);
            if (mergedRemote == null || mergedRemote.Count == 0)
            {
                statusMessage = errors.Count > 0 ? errors[0] : "无法连接公开价目源，已继续使用本地价目";
                return false;
            }

            UsageRemotePricingCache nextCache = new UsageRemotePricingCache
            {
                syncedAtMs = ToUnixMs(DateTimeOffset.UtcNow),
                sources = sources.ToArray(),
                rules = mergedRemote,
                agyModelEnums = agyEnums
            };
            lock (syncLock)
            {
                remoteCache = nextCache;
                SaveRemoteCacheLocked(nextCache);
                rules = LoadPricingRulesLocked();
            }
            syncedRuleCount = mergedRemote.Count;
            syncedSources = nextCache.sources;
            statusMessage = "已同步 " + syncedRuleCount.ToString(CultureInfo.InvariantCulture) + " 条公开单价（" + string.Join(" + ", syncedSources) + "）";
            return true;
        }

        private static bool TryHttpGetText(string url, int timeoutMs, out string body, out string error)
        {
            body = null;
            error = null;
            try
            {
                HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
                req.Method = "GET";
                req.Timeout = timeoutMs;
                req.ReadWriteTimeout = timeoutMs;
                req.UserAgent = "HaloDock/pricing-sync";
                req.Accept = "application/json";
                req.AutomaticDecompression = DecompressionMethods.GZip | DecompressionMethods.Deflate;
                using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
                {
                    int code = (int)resp.StatusCode;
                    if (code < 200 || code >= 300)
                    {
                        error = "HTTP " + code.ToString(CultureInfo.InvariantCulture);
                        return false;
                    }
                    using (Stream stream = resp.GetResponseStream())
                    using (StreamReader reader = new StreamReader(stream, Encoding.UTF8))
                    {
                        body = reader.ReadToEnd();
                        return !string.IsNullOrEmpty(body);
                    }
                }
            }
            catch (Exception ex)
            {
                error = ex.Message;
                return false;
            }
        }

        private UsageRemotePricingCache LoadRemoteCache()
        {
            try
            {
                if (File.Exists(RemotePricingFilePath))
                {
                    return json.Deserialize<UsageRemotePricingCache>(File.ReadAllText(RemotePricingFilePath, Encoding.UTF8));
                }
            }
            catch
            {
            }
            return null;
        }

        private void SaveRemoteCacheLocked(UsageRemotePricingCache cache)
        {
            try
            {
                Directory.CreateDirectory(storageDirectory);
                string tmp = RemotePricingFilePath + ".tmp";
                File.WriteAllText(tmp, json.Serialize(cache), new UTF8Encoding(false));
                if (File.Exists(RemotePricingFilePath)) File.Replace(tmp, RemotePricingFilePath, null);
                else File.Move(tmp, RemotePricingFilePath);
            }
            catch
            {
            }
        }

        private List<UsagePriceRule> LoadUserOverridesLocked()
        {
            try
            {
                if (File.Exists(PricingFilePath))
                {
                    List<UsagePriceRule> saved = json.Deserialize<List<UsagePriceRule>>(File.ReadAllText(PricingFilePath, Encoding.UTF8));
                    if (saved != null && saved.Count > 0)
                    {
                        return UsagePricingCatalog.ExtractUserOverrides(saved, UsagePricingCatalog.CreateDefaults());
                    }
                }
            }
            catch
            {
            }
            return new List<UsagePriceRule>();
        }

        private List<UsagePriceRule> LoadPricingRules()
        {
            lock (syncLock)
            {
                return LoadPricingRulesLocked();
            }
        }

        private List<UsagePriceRule> LoadPricingRulesLocked()
        {
            IList<UsagePriceRule> remoteRules = (remoteCache != null && remoteCache.rules != null) ? remoteCache.rules : null;
            List<UsagePriceRule> userOverrides = LoadUserOverridesLocked();
            return UsagePricingCatalog.MergeAllLayers(UsagePricingCatalog.CreateDefaults(), remoteRules, userOverrides);
        }

        private void SavePricingRulesLocked()
        {
            IList<UsagePriceRule> remoteRules = (remoteCache != null && remoteCache.rules != null) ? remoteCache.rules : null;
            List<UsagePriceRule> baseRules = UsagePricingCatalog.MergeAllLayers(UsagePricingCatalog.CreateDefaults(), remoteRules, null);
            Dictionary<string, UsagePriceRule> baseById = new Dictionary<string, UsagePriceRule>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < baseRules.Count; i++) baseById[baseRules[i].id] = baseRules[i];

            List<UsagePriceRule> overrides = new List<UsagePriceRule>();
            for (int i = 0; i < rules.Count; i++)
            {
                UsagePriceRule r = rules[i];
                if (r == null || string.IsNullOrWhiteSpace(r.id)) continue;
                if (r.isCustom)
                {
                    UsagePriceRule item = r.Clone();
                    item.source = "custom";
                    overrides.Add(item);
                }
                else if (r.isUserOverride)
                {
                    overrides.Add(r.Clone());
                }
                else
                {
                    UsagePriceRule baseRule;
                    if (baseById.TryGetValue(r.id, out baseRule) && !r.MatchesPrices(baseRule.inputPerMillion, baseRule.cachedInputPerMillion, baseRule.cacheWritePerMillion, baseRule.outputPerMillion))
                    {
                        UsagePriceRule edited = r.Clone();
                        edited.isUserOverride = true;
                        overrides.Add(edited);
                    }
                }
            }
            WriteOverridesLocked(overrides);
        }

        private void WriteOverridesLocked(List<UsagePriceRule> overrides)
        {
            try
            {
                Directory.CreateDirectory(storageDirectory);
                string tmp = PricingFilePath + ".tmp";
                File.WriteAllText(tmp, json.Serialize(overrides), new UTF8Encoding(false));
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
                        double roundedPct = Math.Round((w.RemainingPercent > 0 || w.Remaining == 0 ? w.RemainingPercent : (double)w.Remaining), 1);
                        if (lastSame != null && lastSame.remaining == w.Remaining && Math.Abs(lastSame.EffectiveRemainingPercent - roundedPct) < 0.05 && (nowMs - lastSame.timestampMs) < 600000L)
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
                            remainingPercent = roundedPct,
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
            DateTime cutoffUtc = now.UtcDateTime.AddDays(-38);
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
            List<UsageDailyWeeklyQuotaRecord> existingDaily;
            DateTimeOffset? updatedAt;
            UsageRemotePricingCache remoteSnap;

            lock (syncLock)
            {
                EnsureHistoryLoadedLocked(nowMs);
                EnsureDailyWeeklyLoadedLocked(now);
                reqs = new List<UsageRequestRecord>(lastRequests);
                errs = new List<UsageErrorRecord>(lastErrors);
                plans = new Dictionary<string, string>(lastPlans, StringComparer.OrdinalIgnoreCase);
                activeRules = rules.Select(delegate(UsagePriceRule r) { return r.Clone(); }).ToList();
                history = new List<UsageQuotaHistoryPoint>(quotaHistory);
                existingDaily = new List<UsageDailyWeeklyQuotaRecord>(dailyWeeklyRecords);
                updatedAt = lastUpdatedAtUtc;
                remoteSnap = remoteCache;
            }

            List<Dictionary<string, object>> appSummaries = new List<Dictionary<string, object>>();
            List<UsageDailyWeeklyQuotaRecord> liveDailyRecords = new List<UsageDailyWeeklyQuotaRecord>();
            Dictionary<string, long> earliestAppLogByApp = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < reqs.Count; i++)
            {
                UsageRequestRecord rr = reqs[i];
                long curMin;
                if (!earliestAppLogByApp.TryGetValue(rr.AppId, out curMin) || rr.TimestampMs < curMin)
                {
                    earliestAppLogByApp[rr.AppId] = rr.TimestampMs;
                }
            }
            string todayKey = FormatLocalDayKey(now);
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
                        long nominalStartMs = (win.ResetsAtMs.HasValue && win.ResetsAtMs.Value > nowMs)
                            ? (win.ResetsAtMs.Value - durMs)
                            : (nowMs - durMs);
                        string group = !string.IsNullOrEmpty(win.Group)
                            ? win.Group
                            : (appId == "antigravity" ? InferAntigravityGroup(win.Label) : null);
                        long winStartMs;
                        double baseUsedFrac;
                        bool isMidCycleRefill;
                        ResolveEffectiveWindowCycleAnchor(
                            appId,
                            nominalStartMs,
                            nowMs,
                            win.ResetsAtMs,
                            (double?)remPct,
                            durMs,
                            group,
                            history,
                            out winStartMs,
                            out baseUsedFrac,
                            out isMidCycleRefill);
                        long wTokens = 0;
                        double wCost = 0;
                        int wCount = 0;
                        HashSet<string> wFallbacks = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                        List<UsageRequestRecord> matchedWinReqs = new List<UsageRequestRecord>();
                        if (hasLocal && !isFullUnticking)
                        {
                            for (int k = 0; k < appReqs.Count; k++)
                            {
                                UsageRequestRecord r = appReqs[k];
                                if (r.TimestampMs < winStartMs || r.TimestampMs > nowMs + 60000L) continue;
                                if (!MatchesModelGroup(r.ModelName, group)) continue;
                                double reqCost = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules, r.ServiceTier);
                                wTokens += r.TotalTokens;
                                wCost += reqCost;
                                wCount++;
                                matchedWinReqs.Add(r);
                                if (!UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName) && UsagePricingCatalog.Resolve(r.ModelName, activeRules).IsFallback)
                                {
                                    wFallbacks.Add(r.ModelName);
                                }
                            }
                        }
                        WindowModelBreakdown winModels = AnalyzeWindowModels(matchedWinReqs, activeRules);
                        bool isWeeklyWin = IsWeeklyDurationMs(durMs);
                        long? appEarliestMs = null;
                        long tmpEarliest;
                        if (earliestAppLogByApp.TryGetValue(appId, out tmpEarliest)) appEarliestMs = tmpEarliest;

                        List<PoolObservationSlice> poolSlices = ExtractHistoryMacroSlices(appId, history, appReqs, appEarliestMs, durMs, group, null, activeRules);
                        if (isWeeklyWin)
                        {
                            string sKeyForWin, sTitleForWin;
                            ResolveWeeklySeriesKeyAndTitle(appId, group, out sKeyForWin, out sTitleForWin);
                            List<UsageDailyWeeklyQuotaRecord> existingSeries = existingDaily.Where(delegate(UsageDailyWeeklyQuotaRecord x)
                            {
                                return x != null && string.Equals(x.appID, appId, StringComparison.OrdinalIgnoreCase) && string.Equals(x.seriesKey, sKeyForWin, StringComparison.Ordinal);
                            }).ToList();
                            List<PoolObservationSlice> dailySlices = ExtractDailyRecordCycleSlices(existingSeries);
                            poolSlices = CombineWeeklyObservationSlices(dailySlices, poolSlices);
                        }
                        string friendlyTitle = FriendlyWindowTitle(win.Label, durMs, group);
                        double totalUsedFrac = Math.Max(0.0, Math.Min(1.0, (100.0 - remPct) / 100.0));
                        double usedFrac = Math.Max(0.0, totalUsedFrac - Math.Min(totalUsedFrac, baseUsedFrac));
                        double remFrac = Math.Max(0.0, Math.Min(1.0, remPct / 100.0));
                        if (poolSlices.Count == 0 && !isFullUnticking && wFallbacks.Count == 0 && usedFrac >= 0.03 && winModels.Slices.Length > 0 && appEarliestMs.HasValue)
                        {
                            long covTolMs = isWeeklyWin ? (6L * 3600L * 1000L) : (1800L * 1000L);
                            if (winStartMs >= appEarliestMs.Value - covTolMs)
                            {
                                PoolObservationSlice curSlice = new PoolObservationSlice
                                {
                                    CycleBucket = 0L,
                                    DeltaUsedFraction = usedFrac,
                                    ModelCosts = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase),
                                    ModelTokens = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase),
                                    ModelNames = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase),
                                    UnattributedCostUSD = 0.0
                                };
                                for (int sIdx = 0; sIdx < winModels.Slices.Length; sIdx++)
                                {
                                    UsageQuotaModelSlice sl = winModels.Slices[sIdx];
                                    curSlice.ModelCosts[sl.modelKey] = sl.usedCostUSD;
                                    curSlice.ModelTokens[sl.modelKey] = sl.usedTokens;
                                    curSlice.ModelNames[sl.modelKey] = sl.modelName;
                                }
                                poolSlices.Add(curSlice);
                            }
                        }
                        List<UsageModelQuotaCapacityEstimate> winCapacities = SolvePoolModelCapacities(poolSlices, isWeeklyWin ? 0.05 : 0.08);

                        object estFullTokens = null;
                        object estFullCost = null;
                        object estRemTokens = null;
                        object estRemCost = null;
                        object actFullTokens = null;
                        object actFullCost = null;
                        object actRemTokens = null;
                        object actRemCost = null;
                        bool hasMultiModelCalibration = false;
                        string effActiveKey = !string.IsNullOrEmpty(winModels.ActiveKey) ? winModels.ActiveKey : winModels.DominantKey;
                        string effActiveName = !string.IsNullOrEmpty(winModels.ActiveName) ? winModels.ActiveName : winModels.DominantName;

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

                            if (!string.IsNullOrEmpty(effActiveKey) && winCapacities.Count > 0)
                            {
                                UsageModelQuotaCapacityEstimate activeCap = null;
                                int calCount = 0;
                                Dictionary<string, UsageModelQuotaCapacityEstimate> capMap = new Dictionary<string, UsageModelQuotaCapacityEstimate>(StringComparer.OrdinalIgnoreCase);
                                for (int cIdx = 0; cIdx < winCapacities.Count; cIdx++)
                                {
                                    UsageModelQuotaCapacityEstimate cp = winCapacities[cIdx];
                                    capMap[cp.modelKey] = cp;
                                    if (cp.isCalibrated) calCount++;
                                    if (cp.isCalibrated && string.Equals(cp.modelKey, effActiveKey, StringComparison.OrdinalIgnoreCase))
                                    {
                                        activeCap = cp;
                                    }
                                }
                                if (activeCap != null && activeCap.estimatedFullCostUSD > 0 && activeCap.estimatedFullTokens > 0)
                                {
                                    double expUsedCost = 0.0;
                                    double expUsedTok = 0.0;
                                    double coveredCost = 0.0;
                                    double totalSliceCost = 0.0;
                                    for (int sIdx = 0; sIdx < winModels.Slices.Length; sIdx++)
                                    {
                                        UsageQuotaModelSlice sl = winModels.Slices[sIdx];
                                        totalSliceCost += sl.usedCostUSD;
                                        UsageModelQuotaCapacityEstimate cEst;
                                        if (capMap.TryGetValue(sl.modelKey, out cEst) && cEst.estimatedFullCostUSD > 0 && cEst.estimatedFullTokens > 0)
                                        {
                                            expUsedCost += sl.usedCostUSD / cEst.estimatedFullCostUSD;
                                            expUsedTok += (double)sl.usedTokens / (double)cEst.estimatedFullTokens;
                                            if (cEst.isCalibrated) coveredCost += sl.usedCostUSD;
                                        }
                                    }
                                    double cov = totalSliceCost > 0 ? (coveredCost / totalSliceCost) : 0.0;
                                    double etaCost = (cov >= 0.80 && expUsedCost > 0.001) ? Math.Min(2.5, Math.Max(0.25, expUsedCost / usedFrac)) : 1.0;
                                    double etaTok = (cov >= 0.80 && expUsedTok > 0.001) ? Math.Min(2.5, Math.Max(0.25, expUsedTok / usedFrac)) : etaCost;
                                    double adjFullCost = activeCap.estimatedFullCostUSD * etaCost;
                                    double adjFullTok = (double)activeCap.estimatedFullTokens * etaTok;
                                    actFullCost = Math.Round(adjFullCost, 4);
                                    actFullTokens = (long)Math.Round(adjFullTok);
                                    actRemCost = Math.Round(adjFullCost * remFrac, 4);
                                    actRemTokens = (long)Math.Round(adjFullTok * remFrac);
                                    hasMultiModelCalibration = (calCount >= 2) ||
                                        (winModels.Slices.Length >= 2 && (winModels.DominantShare ?? 1.0) < 0.90) ||
                                        (!string.IsNullOrEmpty(winModels.DominantKey) && !string.Equals(effActiveKey, winModels.DominantKey, StringComparison.OrdinalIgnoreCase));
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
                        row["effectiveWindowStartMs"] = winStartMs;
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
                        row["fallbackModels"] = wFallbacks.OrderBy(delegate(string x) { return x; }, StringComparer.OrdinalIgnoreCase).ToArray();
                        row["dominantModel"] = winModels.DominantName;
                        row["dominantModelKey"] = winModels.DominantKey;
                        row["dominantModelShare"] = winModels.DominantShare;
                        row["modelSlices"] = winModels.Slices;
                        row["modelCapacities"] = winCapacities.ToArray();
                        row["activeModelName"] = effActiveName;
                        row["activeModelKey"] = effActiveKey;
                        row["activeModelFullTokens"] = actFullTokens;
                        row["activeModelFullCostUSD"] = actFullCost;
                        row["activeModelRemainingTokens"] = actRemTokens;
                        row["activeModelRemainingCostUSD"] = actRemCost;
                        row["hasMultiModelCalibration"] = hasMultiModelCalibration;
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
                        HashSet<string> fb5 = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                        for (int k = 0; k < appReqs.Count; k++)
                        {
                            UsageRequestRecord r = appReqs[k];
                            if (r.TimestampMs < start5h || r.TimestampMs > nowMs + 60000L) continue;
                            t5 += r.TotalTokens;
                            c5 += UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules, r.ServiceTier);
                            cnt5++;
                            if (!UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName) && UsagePricingCatalog.Resolve(r.ModelName, activeRules).IsFallback)
                            {
                                fb5.Add(r.ModelName);
                            }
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
                        comp["fallbackModels"] = fb5.OrderBy(delegate(string x) { return x; }, StringComparer.OrdinalIgnoreCase).ToArray();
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

                for (int w = 0; w < winAttrs.Count; w++)
                {
                    Dictionary<string, object> wa = winAttrs[w];
                    bool isComp = wa.ContainsKey("isUnthrottledCompanion") && wa["isUnthrottledCompanion"] is bool && (bool)wa["isUnthrottledCompanion"];
                    long durMsVal = wa.ContainsKey("durationMs") && wa["durationMs"] is long ? (long)wa["durationMs"] : 0L;
                    if (isComp || !IsWeeklyDurationMs(durMsVal)) continue;
                    if (wa["estimatedFullTokens"] == null || wa["estimatedFullCostUSD"] == null) continue;
                    long fullTokVal = Convert.ToInt64(wa["estimatedFullTokens"], CultureInfo.InvariantCulture);
                    double fullUsdVal = Convert.ToDouble(wa["estimatedFullCostUSD"], CultureInfo.InvariantCulture);
                    if (fullTokVal <= 0 || fullUsdVal <= 0) continue;
                    long? resetsVal = wa["resetsAtMs"] is long ? (long?)((long)wa["resetsAtMs"]) : null;
                    string grpLabel = wa["modelGroupLabel"] as string;
                    long earliestAppMs;
                    if (resetsVal.HasValue && earliestAppLogByApp.TryGetValue(appId, out earliestAppMs))
                    {
                        long effStartMs = (wa.ContainsKey("effectiveWindowStartMs") && wa["effectiveWindowStartMs"] is long)
                            ? (long)wa["effectiveWindowStartMs"]
                            : (resetsVal.Value - durMsVal);
                        if (!HasCycleLogCoverage(effStartMs, earliestAppMs, history, appId, grpLabel))
                        {
                            continue;
                        }
                    }
                    string sKey, sTitle;
                    ResolveWeeklySeriesKeyAndTitle(appId, grpLabel, out sKey, out sTitle);
                    string[] fbs = wa["fallbackModels"] as string[];
                    liveDailyRecords.Add(new UsageDailyWeeklyQuotaRecord
                    {
                        dateKey = todayKey,
                        appID = appId,
                        seriesKey = sKey,
                        windowLabel = string.IsNullOrEmpty(grpLabel) ? "周限额" : (sTitle + " · 周限额"),
                        modelGroupLabel = grpLabel,
                        estimatedFullTokens = fullTokVal,
                        estimatedFullCostUSD = Math.Round(fullUsdVal, 4),
                        usedTokens = Convert.ToInt64(wa["totalTokens"], CultureInfo.InvariantCulture),
                        usedCostUSD = Math.Round(Convert.ToDouble(wa["estimatedCostUSD"], CultureInfo.InvariantCulture), 4),
                        usedPercent = Math.Round(Convert.ToDouble(wa["usedPercent"], CultureInfo.InvariantCulture), 1),
                        remainingPercent = Math.Round(Convert.ToDouble(wa["remainingPercent"], CultureInfo.InvariantCulture), 1),
                        requestCount = Convert.ToInt32(wa["requestCount"], CultureInfo.InvariantCulture),
                        resetsAtMs = resetsVal,
                        planLabel = planLabel,
                        hasFallbackPricing = fbs != null && fbs.Length > 0,
                        sampleSource = "live",
                        recordedAtMs = nowMs,
                        dominantModel = wa.ContainsKey("dominantModel") ? (wa["dominantModel"] as string) : null,
                        dominantModelKey = wa.ContainsKey("dominantModelKey") ? (wa["dominantModelKey"] as string) : null,
                        dominantModelShare = wa.ContainsKey("dominantModelShare") && wa["dominantModelShare"] != null
                            ? (double?)Convert.ToDouble(wa["dominantModelShare"], CultureInfo.InvariantCulture)
                            : null,
                        modelSlices = wa.ContainsKey("modelSlices") ? (wa["modelSlices"] as UsageQuotaModelSlice[]) : null
                    });
                }

                Dictionary<string, object> summaryObj = new Dictionary<string, object>();
                summaryObj["id"] = appId;
                summaryObj["capability"] = capCode;
                summaryObj["capabilityBadge"] = capBadge;
                summaryObj["capabilityNote"] = capNote;
                summaryObj["planLabel"] = planLabel;
                summaryObj["hasLocalEvents"] = hasLocal;
                summaryObj["windowAttributions"] = winAttrs.ToArray();
                summaryObj["quotaTrend"] = trend;
                summaryObj["weeklyQuotaSeries"] = new object[0];
                appSummaries.Add(summaryObj);
            }

            long logHorizonStartMs = nowMs - 38L * 86400L * 1000L;
            List<UsageDailyWeeklyQuotaRecord> enrichedLives = EnrichLiveRecordsMissingSlices(existingDaily, reqs, earliestAppLogByApp, history, activeRules);
            List<UsageDailyWeeklyQuotaRecord> combinedLiveIncoming = MergeDailyWeeklyRecords(enrichedLives, liveDailyRecords);
            List<UsageDailyWeeklyQuotaRecord> preMerged = MergeDailyWeeklyRecords(existingDaily, combinedLiveIncoming);
            List<UsageDailyWeeklyQuotaRecord> backfilledDaily = BackfillDailyWeeklyRecords(history, reqs, activeRules, plans, preMerged, logHorizonStartMs);
            List<UsageDailyWeeklyQuotaRecord> persistedDaily;
            lock (syncLock)
            {
                persistedDaily = ReconcileDailyWeeklyLocked(combinedLiveIncoming, backfilledDaily, history, earliestAppLogByApp, reqs, activeRules, now);
            }
            for (int i = 0; i < appSummaries.Count; i++)
            {
                string aid = appSummaries[i]["id"] as string;
                List<UsageRequestRecord> aidReqs = reqs.Where(delegate(UsageRequestRecord r) { return string.Equals(r.AppId, aid, StringComparison.OrdinalIgnoreCase); }).ToList();
                long? aidEarliest = null;
                long tmpE;
                if (earliestAppLogByApp.TryGetValue(aid, out tmpE)) aidEarliest = tmpE;
                appSummaries[i]["weeklyQuotaSeries"] = BuildWeeklyQuotaSeriesDtos(persistedDaily, aid, history, aidReqs, aidEarliest, activeRules);
            }

            // 汇总本机日志中尚未收录精确单价的模型
            Dictionary<string, Dictionary<string, object>> uncatMap = new Dictionary<string, Dictionary<string, object>>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < reqs.Count; i++)
            {
                UsageRequestRecord r = reqs[i];
                if (UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName)) continue;
                string norm = UsagePricingCatalog.NormalizeKey(r.ModelName);
                if (string.IsNullOrEmpty(norm)) continue;
                UsagePriceResolution res = UsagePricingCatalog.Resolve(r.ModelName, activeRules);
                if (!res.IsFallback) continue;
                Dictionary<string, object> acc;
                if (!uncatMap.TryGetValue(norm, out acc))
                {
                    acc = new Dictionary<string, object>();
                    acc["id"] = norm;
                    acc["rawModelName"] = r.ModelName;
                    acc["appId"] = r.AppId;
                    acc["inferredProvider"] = UsagePricingCatalog.InferProvider(norm);
                    acc["requestCount"] = 0;
                    acc["totalTokens"] = 0L;
                    acc["matchKind"] = res.MatchKind;
                    acc["fallbackRule"] = res.Rule;
                    uncatMap[norm] = acc;
                }
                acc["requestCount"] = (int)acc["requestCount"] + 1;
                acc["totalTokens"] = (long)acc["totalTokens"] + r.TotalTokens;
            }
            List<Dictionary<string, object>> uncatList = uncatMap.Values.ToList();
            uncatList.Sort(delegate(Dictionary<string, object> a, Dictionary<string, object> b)
            {
                int cmp = ((long)b["totalTokens"]).CompareTo((long)a["totalTokens"]);
                return cmp != 0 ? cmp : string.Compare((string)a["id"], (string)b["id"], StringComparison.OrdinalIgnoreCase);
            });

            // 输出最多 3000 条请求事件（前端支持按应用/时间/搜索实时筛选）与 300 条错误事件
            List<object> reqDtos = new List<object>();
            int reqLimit = Math.Min(reqs.Count, 3000);
            for (int i = 0; i < reqLimit; i++)
            {
                UsageRequestRecord r = reqs[i];
                UsagePriceResolution res = UsagePricingCatalog.Resolve(r.ModelName, activeRules);
                bool isGeneric = UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName);
                double cost = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules, r.ServiceTier);
                double saved = UsagePricingCatalog.EstimateCacheSavingsUSD(r.ModelName, r.CachedInputTokens, activeRules, r.TotalInputTokens, r.ServiceTier);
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
                    matchKind = isGeneric ? "exact" : res.MatchKind,
                    matchedRuleName = res.Rule.displayName,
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
                pricingRules = activeRules.ToArray(),
                uncataloguedModels = uncatList.ToArray(),
                remoteSyncedAtMs = (remoteSnap != null && remoteSnap.syncedAtMs > 0) ? (object)remoteSnap.syncedAtMs : null,
                remoteRuleCount = (remoteSnap != null && remoteSnap.rules != null) ? remoteSnap.rules.Count : 0,
                remoteSources = (remoteSnap != null && remoteSnap.sources != null) ? remoteSnap.sources : new string[0]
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

        private static ParsedFile ParseCodexJsonlText(string text, string fileKey)
        {
            List<UsageRequestRecord> requests = new List<UsageRequestRecord>();
            List<UsageErrorRecord> errors = new List<UsageErrorRecord>();
            string detectedPlan = null;
            string currentModel = "codex";
            string currentServiceTier = null;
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
                        if (string.IsNullOrEmpty(m))
                        {
                            Dictionary<string, object> cm = Dict(payload, "collaboration_mode");
                            Dictionary<string, object> settings = cm != null ? Dict(cm, "settings") : null;
                            if (settings != null) m = Str(settings, "model");
                        }
                        if (!string.IsNullOrEmpty(m)) currentModel = m;
                        string tier = Str(payload, "service_tier");
                        if (tier != null)
                        {
                            string normTier = tier.Trim().ToLowerInvariant();
                            currentServiceTier = (normTier.Length == 0 || normTier == "default") ? null : normTier;
                        }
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
                                Status = "success",
                                ServiceTier = currentServiceTier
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
                                            Status = "success",
                                            ServiceTier = currentServiceTier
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

        private static ParsedFile ParseClaudeJsonlText(string text, string fileKey, string projectLabel)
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

        private static bool IsSameAntigravityGroup(string lhs, string rhs)
        {
            string normL = InferAntigravityGroup(lhs);
            if (normL == null && lhs != null) normL = lhs.Trim();
            string normR = InferAntigravityGroup(rhs);
            if (normR == null && rhs != null) normR = rhs.Trim();
            bool emptyL = string.IsNullOrEmpty(normL);
            bool emptyR = string.IsNullOrEmpty(normR);
            if (emptyL && emptyR) return true;
            if (emptyL || emptyR) return false;
            return string.Equals(normL, normR, StringComparison.OrdinalIgnoreCase);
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

        private static bool IsWeeklyDurationMs(long durationMs)
        {
            long weekMs = 7L * 86400L * 1000L;
            return Math.Abs(durationMs - weekMs) <= 86400L * 1000L;
        }

        private static string FormatLocalDayKey(DateTimeOffset dto)
        {
            return dto.ToLocalTime().ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        }

        private static string FormatLocalDayKeyFromMs(long timestampMs)
        {
            DateTimeOffset dto = new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero).AddMilliseconds(timestampMs);
            return FormatLocalDayKey(dto);
        }

        private static void ResolveWeeklySeriesKeyAndTitle(string appId, string modelGroupLabel, out string key, out string title)
        {
            string raw = (modelGroupLabel ?? "").Trim();
            if (raw.Length > 0)
            {
                string lower = raw.ToLowerInvariant();
                if (lower.IndexOf("gemini", StringComparison.Ordinal) >= 0 &&
                    lower.IndexOf("claude", StringComparison.Ordinal) < 0 &&
                    lower.IndexOf("gpt", StringComparison.Ordinal) < 0)
                {
                    key = appId + "::gemini";
                    title = "Gemini 模型";
                    return;
                }
                if (lower.IndexOf("claude", StringComparison.Ordinal) >= 0 ||
                    lower.IndexOf("gpt", StringComparison.Ordinal) >= 0)
                {
                    key = appId + "::claude-gpt";
                    title = "Claude / GPT 模型";
                    return;
                }
                string slug = lower.Replace(' ', '-').Replace('/', '-');
                key = appId + "::" + slug;
                title = raw;
                return;
            }
            key = appId + "::weekly";
            title = "周限额";
        }

        private void EnsureDailyWeeklyLoadedLocked(DateTimeOffset now)
        {
            if (dailyWeeklyLoaded) return;
            dailyWeeklyLoaded = true;
            try
            {
                if (!File.Exists(DailyWeeklyFilePath)) return;
                List<UsageDailyWeeklyQuotaRecord> loaded = json.Deserialize<List<UsageDailyWeeklyQuotaRecord>>(File.ReadAllText(DailyWeeklyFilePath, Encoding.UTF8));
                if (loaded != null)
                {
                    dailyWeeklyRecords = PruneDailyWeeklyList(loaded, now);
                }
            }
            catch
            {
            }
        }

        private sealed class WindowModelBreakdown
        {
            public UsageQuotaModelSlice[] Slices = new UsageQuotaModelSlice[0];
            public string DominantName;
            public string DominantKey;
            public double? DominantShare;
            public string ActiveName;
            public string ActiveKey;
        }

        private sealed class ModelSliceAcc
        {
            public long Tokens;
            public double Cost;
            public int Count;
            public string RawName;
        }

        private static WindowModelBreakdown AnalyzeWindowModels(IList<UsageRequestRecord> requests, IList<UsagePriceRule> rules)
        {
            WindowModelBreakdown res = new WindowModelBreakdown();
            if (requests == null || requests.Count == 0) return res;

            Dictionary<string, ModelSliceAcc> byKey = new Dictionary<string, ModelSliceAcc>(StringComparer.OrdinalIgnoreCase);
            long latestTs = long.MinValue;
            for (int i = 0; i < requests.Count; i++)
            {
                UsageRequestRecord r = requests[i];
                if (r == null || UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName)) continue;
                string fk = UsagePricingCatalog.CanonicalModelFamilyKey(r.ModelName);
                if (string.IsNullOrEmpty(fk)) continue;
                double c = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, rules, r.ServiceTier);
                ModelSliceAcc acc;
                if (!byKey.TryGetValue(fk, out acc))
                {
                    acc = new ModelSliceAcc { RawName = r.ModelName };
                    byKey[fk] = acc;
                }
                acc.Tokens += r.TotalTokens;
                acc.Cost += c;
                acc.Count++;
                if (r.TimestampMs > latestTs) latestTs = r.TimestampMs;
            }

            double totalKnownCost = 0.0;
            foreach (KeyValuePair<string, ModelSliceAcc> kv in byKey) totalKnownCost += kv.Value.Cost;
            if (totalKnownCost <= 0 || byKey.Count == 0) return res;

            List<UsageQuotaModelSlice> list = new List<UsageQuotaModelSlice>(byKey.Count);
            foreach (KeyValuePair<string, ModelSliceAcc> kv in byKey)
            {
                double sh = Math.Max(0.0, Math.Min(1.0, Math.Round(kv.Value.Cost / totalKnownCost, 4)));
                list.Add(new UsageQuotaModelSlice
                {
                    modelKey = kv.Key.ToLowerInvariant(),
                    modelName = UsagePricingCatalog.FriendlyModelDisplayName(kv.Key, rules, kv.Value.RawName),
                    usedTokens = kv.Value.Tokens,
                    usedCostUSD = Math.Round(kv.Value.Cost, 4),
                    requestCount = kv.Value.Count,
                    share = sh
                });
            }
            list.Sort(delegate(UsageQuotaModelSlice a, UsageQuotaModelSlice b)
            {
                if (Math.Abs(a.usedCostUSD - b.usedCostUSD) > 1e-6) return b.usedCostUSD.CompareTo(a.usedCostUSD);
                if (a.usedTokens != b.usedTokens) return b.usedTokens.CompareTo(a.usedTokens);
                return string.Compare(a.modelKey, b.modelKey, StringComparison.Ordinal);
            });

            res.Slices = list.ToArray();
            res.DominantKey = list[0].modelKey;
            res.DominantName = list[0].modelName;
            res.DominantShare = Math.Max(0.0, Math.Min(1.0, Math.Round(list[0].share, 2)));
            res.ActiveKey = res.DominantKey;
            res.ActiveName = res.DominantName;

            if (latestTs > long.MinValue)
            {
                long recentCutoff = latestTs - 15L * 60L * 1000L;
                Dictionary<string, ModelSliceAcc> recentByKey = new Dictionary<string, ModelSliceAcc>(StringComparer.OrdinalIgnoreCase);
                for (int i = 0; i < requests.Count; i++)
                {
                    UsageRequestRecord r = requests[i];
                    if (r == null || r.TimestampMs < recentCutoff || UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName)) continue;
                    string fk = UsagePricingCatalog.CanonicalModelFamilyKey(r.ModelName);
                    if (string.IsNullOrEmpty(fk)) continue;
                    double c = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, rules, r.ServiceTier);
                    ModelSliceAcc acc;
                    if (!recentByKey.TryGetValue(fk, out acc))
                    {
                        acc = new ModelSliceAcc { RawName = r.ModelName };
                        recentByKey[fk] = acc;
                    }
                    acc.Cost += c;
                }
                string bestRecentKey = null;
                ModelSliceAcc bestRecentAcc = null;
                foreach (KeyValuePair<string, ModelSliceAcc> kv in recentByKey)
                {
                    if (bestRecentAcc == null || kv.Value.Cost > bestRecentAcc.Cost)
                    {
                        bestRecentKey = kv.Key;
                        bestRecentAcc = kv.Value;
                    }
                }
                if (bestRecentAcc != null && bestRecentAcc.Cost > 0)
                {
                    res.ActiveKey = bestRecentKey.ToLowerInvariant();
                    res.ActiveName = UsagePricingCatalog.FriendlyModelDisplayName(bestRecentKey, rules, bestRecentAcc.RawName);
                }
            }
            return res;
        }

        internal sealed class PoolObservationSlice
        {
            public long CycleBucket;
            public double DeltaUsedFraction;
            public Dictionary<string, double> ModelCosts;
            public Dictionary<string, long> ModelTokens;
            public Dictionary<string, string> ModelNames;
            public double UnattributedCostUSD;
        }

        private const string UnattributedModelBucketKey = "__unattributed__";

        internal static List<UsageModelQuotaCapacityEstimate> SolvePoolModelCapacities(List<PoolObservationSlice> rawSlices, double minCalibratedBurn)
        {
            List<UsageModelQuotaCapacityEstimate> empty = new List<UsageModelQuotaCapacityEstimate>();
            if (rawSlices == null || rawSlices.Count == 0) return empty;

            List<PoolObservationSlice> slices = new List<PoolObservationSlice>();
            for (int i = 0; i < rawSlices.Count; i++)
            {
                PoolObservationSlice s = rawSlices[i];
                if (s == null || double.IsNaN(s.DeltaUsedFraction) || double.IsInfinity(s.DeltaUsedFraction) || s.DeltaUsedFraction < 0.02) continue;
                double sumC = Math.Max(0.0, s.UnattributedCostUSD);
                if (s.ModelCosts != null)
                {
                    foreach (KeyValuePair<string, double> kv in s.ModelCosts) sumC += Math.Max(0.0, kv.Value);
                }
                if (sumC > 0.0001 && !double.IsNaN(sumC) && !double.IsInfinity(sumC)) slices.Add(s);
            }
            if (slices.Count == 0) return empty;

            HashSet<string> realSet = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            Dictionary<string, string> nameByKey = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            bool hasUnattr = false;
            double totalU = 0.0;
            double totalC = 0.0;

            for (int i = 0; i < slices.Count; i++)
            {
                PoolObservationSlice s = slices[i];
                totalU += s.DeltaUsedFraction;
                if (s.ModelCosts != null)
                {
                    foreach (KeyValuePair<string, double> kv in s.ModelCosts)
                    {
                        if (kv.Value > 0 && !string.IsNullOrEmpty(kv.Key) && !string.Equals(kv.Key, UnattributedModelBucketKey, StringComparison.OrdinalIgnoreCase))
                        {
                            string lk = kv.Key.ToLowerInvariant();
                            realSet.Add(lk);
                            totalC += kv.Value;
                            if (!nameByKey.ContainsKey(lk) && s.ModelNames != null)
                            {
                                string nm;
                                if (s.ModelNames.TryGetValue(kv.Key, out nm) && !string.IsNullOrEmpty(nm)) nameByKey[lk] = nm;
                            }
                        }
                    }
                }
                if (s.UnattributedCostUSD > 0.0001)
                {
                    hasUnattr = true;
                    totalC += s.UnattributedCostUSD;
                }
            }

            List<string> realModels = realSet.ToList();
            realModels.Sort(StringComparer.Ordinal);
            if (realModels.Count == 0 || totalU <= 0.0001 || totalC <= 0.0001) return empty;

            List<string> allCols = new List<string>(realModels);
            if (hasUnattr) allCols.Add(UnattributedModelBucketKey);

            double w0 = totalU / totalC;
            Dictionary<string, double> theta = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < allCols.Count; i++) theta[allCols[i]] = 1.0;
            double priorMu = 0.015 * 0.015;
            double huberDelta = 0.045;

            for (int irls = 0; irls < 8; irls++)
            {
                double[] weights = new double[slices.Count];
                for (int i = 0; i < slices.Count; i++)
                {
                    double pred = 0.0;
                    for (int c = 0; c < allCols.Count; c++)
                    {
                        pred += theta[allCols[c]] * w0 * GetSliceColumnCost(slices[i], allCols[c]);
                    }
                    double err = Math.Abs(pred - slices[i].DeltaUsedFraction);
                    weights[i] = err <= huberDelta ? 1.0 : (huberDelta / Math.Max(err, 1e-6));
                }
                for (int iter = 0; iter < 36; iter++)
                {
                    for (int c = 0; c < allCols.Count; c++)
                    {
                        string col = allCols[c];
                        double num = 2.0 * priorMu * 1.0;
                        double den = 2.0 * priorMu;
                        for (int i = 0; i < slices.Count; i++)
                        {
                            double x = w0 * GetSliceColumnCost(slices[i], col);
                            if (x <= 0) continue;
                            double otherSum = 0.0;
                            for (int o = 0; o < allCols.Count; o++)
                            {
                                if (o == c) continue;
                                otherSum += theta[allCols[o]] * w0 * GetSliceColumnCost(slices[i], allCols[o]);
                            }
                            double rem = slices[i].DeltaUsedFraction - otherSum;
                            double wk = weights[i];
                            num += 2.0 * wk * x * rem;
                            den += 2.0 * wk * x * x;
                        }
                        double updated = den > 0 ? (num / den) : 1.0;
                        theta[col] = Math.Min(10.0, Math.Max(0.10, updated));
                    }
                }
            }

            List<UsageModelQuotaCapacityEstimate> estimates = new List<UsageModelQuotaCapacityEstimate>();
            for (int mIdx = 0; mIdx < realModels.Count; mIdx++)
            {
                string m = realModels[mIdx];
                double burnPerUsd = theta[m] * w0;
                if (burnPerUsd <= 0 || double.IsNaN(burnPerUsd) || double.IsInfinity(burnPerUsd)) continue;
                double fullUsd = 1.0 / burnPerUsd;

                double sumMCost = 0.0;
                long sumMTok = 0L;
                double maxShare = 0.0;
                double minShare = 1.0;
                for (int i = 0; i < slices.Count; i++)
                {
                    PoolObservationSlice s = slices[i];
                    double sTot = Math.Max(0.0, s.UnattributedCostUSD);
                    if (s.ModelCosts != null)
                    {
                        foreach (KeyValuePair<string, double> kv in s.ModelCosts) sTot += Math.Max(0.0, kv.Value);
                    }
                    double cm = GetSliceColumnCost(s, m);
                    sumMCost += cm;
                    if (s.ModelTokens != null)
                    {
                        long tm;
                        if (s.ModelTokens.TryGetValue(m, out tm) && tm > 0) sumMTok += tm;
                    }
                    if (sTot > 0)
                    {
                        double sh = cm / sTot;
                        if (sh > maxShare) maxShare = sh;
                        if (sh < minShare) minShare = sh;
                    }
                }
                double tokPerUsd = sumMCost > 0 ? ((double)sumMTok / sumMCost) : 0.0;
                double fullTokD = fullUsd * tokPerUsd;
                long fullTok = (!double.IsNaN(fullTokD) && !double.IsInfinity(fullTokD) && fullTokD > 0) ? (long)Math.Round(fullTokD) : 0L;
                double obsBurn = sumMCost / fullUsd;
                bool isIdentifiable = (allCols.Count == 1 && maxShare >= 0.85) ||
                    (maxShare >= 0.65) ||
                    ((maxShare - minShare) >= 0.20 && maxShare >= 0.25);
                bool calibrated = (obsBurn >= minCalibratedBurn) && isIdentifiable && fullTok > 0;
                string dispName;
                if (!nameByKey.TryGetValue(m, out dispName) || string.IsNullOrEmpty(dispName)) dispName = m;

                estimates.Add(new UsageModelQuotaCapacityEstimate
                {
                    modelKey = m,
                    modelName = dispName,
                    estimatedFullCostUSD = Math.Round(fullUsd, 4),
                    estimatedFullTokens = fullTok,
                    observedQuotaBurn = Math.Round(obsBurn, 3),
                    isCalibrated = calibrated
                });
            }

            estimates.Sort(delegate(UsageModelQuotaCapacityEstimate a, UsageModelQuotaCapacityEstimate b)
            {
                if (a.isCalibrated != b.isCalibrated) return a.isCalibrated ? -1 : 1;
                if (Math.Abs(a.observedQuotaBurn - b.observedQuotaBurn) > 1e-4) return b.observedQuotaBurn.CompareTo(a.observedQuotaBurn);
                return string.Compare(a.modelKey, b.modelKey, StringComparison.Ordinal);
            });
            return estimates;
        }

        private static double GetSliceColumnCost(PoolObservationSlice s, string col)
        {
            if (string.Equals(col, UnattributedModelBucketKey, StringComparison.OrdinalIgnoreCase))
            {
                return Math.Max(0.0, s.UnattributedCostUSD);
            }
            if (s.ModelCosts == null) return 0.0;
            double v;
            return (s.ModelCosts.TryGetValue(col, out v) && v > 0) ? v : 0.0;
        }

        private static void ResolveEffectiveWindowCycleAnchor(
            string appId,
            long nominalStartMs,
            long obsTimeMs,
            long? obsResetMs,
            double? obsRemainingPercent,
            long durationMs,
            string modelGroupLabel,
            List<UsageQuotaHistoryPoint> history,
            out long effectiveStartMs,
            out double baseUsedFraction,
            out bool isMidCycleRefill)
        {
            effectiveStartMs = nominalStartMs;
            baseUsedFraction = 0.0;
            isMidCycleRefill = false;
            if (history == null || history.Count == 0 || string.IsNullOrEmpty(appId)) return;

            bool isWeekly = IsWeeklyDurationMs(durationMs);
            long lookbackStartMs = nominalStartMs - 24L * 3600000L;
            long upperObsMs = obsTimeMs + 5000L;

            List<UsageQuotaHistoryPoint> pts = new List<UsageQuotaHistoryPoint>();
            for (int i = 0; i < history.Count; i++)
            {
                UsageQuotaHistoryPoint pt = history[i];
                if (pt == null || !string.Equals(pt.appID, appId, StringComparison.OrdinalIgnoreCase)) continue;
                if (!pt.resetsAtMs.HasValue && pt.EffectiveRemainingPercent >= 99.95) continue;
                if (pt.timestampMs < lookbackStartMs || pt.timestampMs > upperObsMs) continue;
                long ptDur = InferWindowDurationMs(pt.windowLabel, pt.windowID);
                if (isWeekly)
                {
                    if (!IsWeeklyDurationMs(ptDur)) continue;
                }
                else
                {
                    if (Math.Abs(ptDur - durationMs) > Math.Max(1800000L, (long)(durationMs * 0.25))) continue;
                }
                if (string.Equals(appId, "antigravity", StringComparison.OrdinalIgnoreCase))
                {
                    if (!IsSameAntigravityGroup(pt.windowLabel, modelGroupLabel)) continue;
                }
                pts.Add(pt);
            }
            if (pts.Count == 0) return;
            pts.Sort(delegate(UsageQuotaHistoryPoint a, UsageQuotaHistoryPoint b) { return a.timestampMs.CompareTo(b.timestampMs); });

            for (int i = 1; i < pts.Count; i++)
            {
                UsageQuotaHistoryPoint prev = pts[i - 1];
                UsageQuotaHistoryPoint cur = pts[i];
                if (cur.timestampMs < nominalStartMs - 300000L) continue;
                double prevRem = prev.EffectiveRemainingPercent;
                double curRem = cur.EffectiveRemainingPercent;

                if (obsResetMs.HasValue && prev.resetsAtMs.HasValue && cur.resetsAtMs.HasValue &&
                    Math.Abs(prev.resetsAtMs.Value - obsResetMs.Value) > 3600000L &&
                    Math.Abs(cur.resetsAtMs.Value - obsResetMs.Value) <= 3600000L)
                {
                    effectiveStartMs = Math.Max(effectiveStartMs, curRem >= 99.5 ? cur.timestampMs : prev.timestampMs);
                    baseUsedFraction = 0.0;
                    isMidCycleRefill = false;
                    continue;
                }

                if (obsResetMs.HasValue)
                {
                    if (cur.resetsAtMs.HasValue && Math.Abs(cur.resetsAtMs.Value - obsResetMs.Value) > 3600000L) continue;
                    if (prev.resetsAtMs.HasValue && cur.resetsAtMs.HasValue && Math.Abs(cur.resetsAtMs.Value - prev.resetsAtMs.Value) > 3600000L) continue;
                }

                double deltaRem = curRem - prevRem;
                bool isRefillJump = (deltaRem >= 5.0) || (curRem >= 98.5 && deltaRem >= 2.5);
                if (isRefillJump && cur.timestampMs >= nominalStartMs)
                {
                    effectiveStartMs = cur.timestampMs;
                    baseUsedFraction = curRem >= 99.5 ? 0.0 : Math.Max(0.0, Math.Min(1.0, (100.0 - curRem) / 100.0));
                    isMidCycleRefill = true;
                }
            }

            if (obsRemainingPercent.HasValue && pts.Count > 0)
            {
                UsageQuotaHistoryPoint lastPt = pts[pts.Count - 1];
                if (lastPt.timestampMs < obsTimeMs && lastPt.timestampMs >= nominalStartMs)
                {
                    bool sameTarget = !obsResetMs.HasValue || !lastPt.resetsAtMs.HasValue ||
                        Math.Abs(lastPt.resetsAtMs.Value - obsResetMs.Value) <= 3600000L;
                    if (sameTarget)
                    {
                        double obsRem = obsRemainingPercent.Value;
                        double deltaToObs = obsRem - lastPt.EffectiveRemainingPercent;
                        if ((deltaToObs >= 5.0) || (obsRem >= 98.5 && deltaToObs >= 2.5))
                        {
                            effectiveStartMs = obsRem >= 99.5 ? obsTimeMs : lastPt.timestampMs;
                            baseUsedFraction = obsRem >= 90.0 ? 0.0 : Math.Max(0.0, Math.Min(1.0, (100.0 - obsRem) / 100.0));
                            isMidCycleRefill = true;
                        }
                    }
                }
            }
        }

        private static bool IsSameScheduleQuotaRefill(UsageDailyWeeklyQuotaRecord prev, UsageDailyWeeklyQuotaRecord cur)
        {
            if (prev == null || cur == null) return false;
            if (prev.resetsAtMs.HasValue && cur.resetsAtMs.HasValue && Math.Abs(cur.resetsAtMs.Value - prev.resetsAtMs.Value) > 24L * 3600000L)
            {
                return false;
            }
            if (prev.usedPercent - cur.usedPercent >= 5.0) return true;
            if (cur.usedPercent <= 2.0 && prev.usedPercent - cur.usedPercent >= 2.5) return true;
            if (prev.usedCostUSD >= 5.0 && cur.usedCostUSD < prev.usedCostUSD * 0.65 && cur.usedPercent < prev.usedPercent - 1.5) return true;
            return false;
        }

        private static List<PoolObservationSlice> ExtractHistoryMacroSlices(
            string appId,
            List<UsageQuotaHistoryPoint> history,
            List<UsageRequestRecord> requests,
            long? earliestAppLogMs,
            long targetDurationMs,
            string modelGroupLabel,
            string beforeDateKey,
            IList<UsagePriceRule> rules)
        {
            List<PoolObservationSlice> outList = new List<PoolObservationSlice>();
            if (history == null || history.Count == 0 || requests == null || requests.Count == 0) return outList;

            bool isWeekly = IsWeeklyDurationMs(targetDurationMs);
            double minDeltaU = isWeekly ? 0.04 : 0.06;
            long minSpanMs = isWeekly ? (45L * 60L * 1000L) : (10L * 60L * 1000L);
            long covTolMs = isWeekly ? (6L * 3600L * 1000L) : (1800L * 1000L);

            List<UsageQuotaHistoryPoint> pts = new List<UsageQuotaHistoryPoint>();
            for (int i = 0; i < history.Count; i++)
            {
                UsageQuotaHistoryPoint pt = history[i];
                if (pt == null || !string.Equals(pt.appID, appId, StringComparison.OrdinalIgnoreCase)) continue;
                if (!pt.resetsAtMs.HasValue && pt.EffectiveRemainingPercent >= 99.95) continue;
                if (!string.IsNullOrEmpty(beforeDateKey) && string.Compare(FormatLocalDayKeyFromMs(pt.timestampMs), beforeDateKey, StringComparison.Ordinal) >= 0) continue;
                long dur = InferWindowDurationMs(pt.windowLabel, pt.windowID);
                if (isWeekly)
                {
                    if (!IsWeeklyDurationMs(dur)) continue;
                }
                else
                {
                    if (Math.Abs(dur - targetDurationMs) > Math.Max(1800000L, (long)(targetDurationMs * 0.25))) continue;
                }
                if (string.Equals(appId, "antigravity", StringComparison.OrdinalIgnoreCase))
                {
                    if (!IsSameAntigravityGroup(pt.windowLabel, modelGroupLabel)) continue;
                }
                pts.Add(pt);
            }
            if (pts.Count == 0) return outList;
            pts.Sort(delegate(UsageQuotaHistoryPoint a, UsageQuotaHistoryPoint b) { return a.timestampMs.CompareTo(b.timestampMs); });

            List<UsageRequestRecord> sortedReqs = new List<UsageRequestRecord>(requests);
            sortedReqs.Sort(delegate(UsageRequestRecord a, UsageRequestRecord b) { return a.TimestampMs.CompareTo(b.TimestampMs); });

            long? anchorMs = null;
            double anchorUsed = 0.0;
            long? anchorResetMs = null;
            bool anchoredAtZero = false;
            long? prevPtMs = null;
            long subCycleOffset = 0L;

            for (int i = 0; i < pts.Count; i++)
            {
                UsageQuotaHistoryPoint pt = pts[i];
                long ptMs = pt.timestampMs;
                long? lastSeenPtMs = prevPtMs;
                prevPtMs = ptMs;
                double u = Math.Max(0.0, Math.Min(1.0, (100.0 - pt.EffectiveRemainingPercent) / 100.0));
                long? rst = pt.resetsAtMs;

                bool sameCycle = false;
                if (anchorMs.HasValue && ptMs >= anchorMs.Value)
                {
                    if (anchorResetMs.HasValue && rst.HasValue)
                    {
                        sameCycle = Math.Abs(rst.Value - anchorResetMs.Value) <= 3600000L && u >= anchorUsed - 0.015;
                    }
                    else
                    {
                        sameCycle = (ptMs - anchorMs.Value <= targetDurationMs) && u >= anchorUsed - 0.015;
                    }
                }

                if (!sameCycle)
                {
                    bool sameScheduleRefill = anchorResetMs.HasValue && rst.HasValue &&
                        Math.Abs(rst.Value - anchorResetMs.Value) <= 3600000L && u < anchorUsed - 0.015;
                    if (sameScheduleRefill)
                    {
                        subCycleOffset++;
                        anchorMs = ptMs;
                        anchorUsed = u;
                        anchorResetMs = rst;
                        anchoredAtZero = (u <= 0.005);
                        continue;
                    }
                    subCycleOffset = 0L;
                    if (rst.HasValue)
                    {
                        long rawWinStart = rst.Value - targetDurationMs;
                        long clampedWinStart = lastSeenPtMs.HasValue ? Math.Max(rawWinStart, lastSeenPtMs.Value) : rawWinStart;
                        if (lastSeenPtMs.HasValue && u <= 0.005)
                        {
                            anchorMs = ptMs;
                            anchorUsed = u;
                            anchorResetMs = rst;
                            anchoredAtZero = true;
                            continue;
                        }
                        else if (earliestAppLogMs.HasValue && clampedWinStart >= earliestAppLogMs.Value - covTolMs)
                        {
                            anchorMs = clampedWinStart;
                            anchorUsed = 0.0;
                            anchorResetMs = rst;
                            anchoredAtZero = (clampedWinStart == rawWinStart);
                        }
                        else
                        {
                            anchorMs = ptMs;
                            anchorUsed = u;
                            anchorResetMs = rst;
                            anchoredAtZero = false;
                            continue;
                        }
                    }
                    else
                    {
                        anchorMs = ptMs;
                        anchorUsed = u;
                        anchorResetMs = null;
                        anchoredAtZero = false;
                        continue;
                    }
                }

                if (!anchorMs.HasValue) continue;
                double du = u - anchorUsed;
                if (du < minDeltaU || (ptMs - anchorMs.Value) < minSpanMs) continue;

                long upperMs = ptMs + 15000L;
                Dictionary<string, double> mCosts = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
                Dictionary<string, long> mToks = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
                Dictionary<string, string> mNames = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                int reqCnt = 0;
                bool sawFallback = false;
                double sliceSumCost = 0.0;

                for (int rIdx = 0; rIdx < sortedReqs.Count; rIdx++)
                {
                    UsageRequestRecord r = sortedReqs[rIdx];
                    if (r.TimestampMs > upperMs) break;
                    bool afterStart = anchoredAtZero ? (r.TimestampMs >= anchorMs.Value) : (r.TimestampMs > anchorMs.Value);
                    if (!afterStart) continue;
                    if (!MatchesModelGroup(r.ModelName, modelGroupLabel)) continue;
                    if (UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName)) continue;
                    string fk = UsagePricingCatalog.CanonicalModelFamilyKey(r.ModelName);
                    if (string.IsNullOrEmpty(fk)) continue;
                    fk = fk.ToLowerInvariant();
                    if (UsagePricingCatalog.Resolve(r.ModelName, rules).IsFallback) sawFallback = true;
                    double c = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, rules, r.ServiceTier);
                    double prevC;
                    mCosts[fk] = (mCosts.TryGetValue(fk, out prevC) ? prevC : 0.0) + c;
                    long prevT;
                    mToks[fk] = (mToks.TryGetValue(fk, out prevT) ? prevT : 0L) + r.TotalTokens;
                    if (!mNames.ContainsKey(fk)) mNames[fk] = UsagePricingCatalog.FriendlyModelDisplayName(fk, rules, r.ModelName);
                    sliceSumCost += c;
                    reqCnt++;
                }

                if (!sawFallback && reqCnt >= 3 && sliceSumCost > 0.0001)
                {
                    long rawBucket = (rst.HasValue ? rst.Value : ptMs) / (isWeekly ? (24L * 3600000L) : 3600000L);
                    long bucket = rawBucket * 16L + subCycleOffset;
                    outList.Add(new PoolObservationSlice
                    {
                        CycleBucket = bucket,
                        DeltaUsedFraction = du,
                        ModelCosts = mCosts,
                        ModelTokens = mToks,
                        ModelNames = mNames,
                        UnattributedCostUSD = 0.0
                    });
                    anchorMs = ptMs;
                    anchorUsed = u;
                    anchoredAtZero = false;
                }
            }
            return outList;
        }

        private static List<PoolObservationSlice> ExtractDailyRecordCycleSlices(List<UsageDailyWeeklyQuotaRecord> records)
        {
            List<PoolObservationSlice> outList = new List<PoolObservationSlice>();
            if (records == null || records.Count == 0) return outList;
            List<UsageDailyWeeklyQuotaRecord> sorted = new List<UsageDailyWeeklyQuotaRecord>(records);
            sorted.Sort(delegate(UsageDailyWeeklyQuotaRecord a, UsageDailyWeeklyQuotaRecord b) { return string.Compare(a.dateKey, b.dateKey, StringComparison.Ordinal); });

            long? curBucket = null;
            UsageDailyWeeklyQuotaRecord prevRec = null;
            double prevUsed = 0.0;
            Dictionary<string, double> prevCosts = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
            Dictionary<string, long> prevToks = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
            double prevUnattr = 0.0;
            long synthIdx = 1L;
            long subCycleOffset = 0L;

            for (int i = 0; i < sorted.Count; i++)
            {
                UsageDailyWeeklyQuotaRecord rec = sorted[i];
                if (rec == null) continue;
                bool sameScheduleRefill = prevRec != null && IsSameScheduleQuotaRefill(prevRec, rec);
                bool sameCycle = false;
                if (curBucket.HasValue && prevRec != null && !sameScheduleRefill)
                {
                    if (prevRec.resetsAtMs.HasValue && rec.resetsAtMs.HasValue)
                    {
                        sameCycle = Math.Abs(rec.resetsAtMs.Value - prevRec.resetsAtMs.Value) <= 24L * 3600L * 1000L;
                    }
                    else
                    {
                        sameCycle = (rec.usedPercent / 100.0) >= (prevUsed - 0.01);
                    }
                }
                if (!sameCycle)
                {
                    if (sameScheduleRefill) subCycleOffset++;
                    else subCycleOffset = 0L;
                    synthIdx++;
                    curBucket = rec.resetsAtMs.HasValue ? ((rec.resetsAtMs.Value / (24L * 3600000L)) * 16L + subCycleOffset) : (-synthIdx);
                    prevUsed = 0.0;
                    prevCosts = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
                    prevToks = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
                    prevUnattr = 0.0;
                }
                prevRec = rec;
                if (rec.hasFallbackPricing) continue;
                double u = Math.Max(0.0, Math.Min(1.0, rec.usedPercent / 100.0));
                double du = u - prevUsed;
                if (du < 0.025) continue;

                List<UsageQuotaModelSlice> eff = rec.EffectiveModelSlices();
                Dictionary<string, double> curCosts = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
                Dictionary<string, long> curToks = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
                Dictionary<string, string> names = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                double sumKnown = 0.0;
                for (int sIdx = 0; sIdx < eff.Count; sIdx++)
                {
                    UsageQuotaModelSlice sl = eff[sIdx];
                    string lk = sl.modelKey.ToLowerInvariant();
                    double pc;
                    curCosts[lk] = (curCosts.TryGetValue(lk, out pc) ? pc : 0.0) + sl.usedCostUSD;
                    long pt;
                    curToks[lk] = (curToks.TryGetValue(lk, out pt) ? pt : 0L) + sl.usedTokens;
                    names[lk] = sl.modelName;
                    sumKnown += sl.usedCostUSD;
                }
                double curUnattr = Math.Max(0.0, rec.usedCostUSD - sumKnown);

                Dictionary<string, double> dc = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
                Dictionary<string, long> dt = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
                HashSet<string> allKeys = new HashSet<string>(curCosts.Keys, StringComparer.OrdinalIgnoreCase);
                foreach (string pk in prevCosts.Keys) allKeys.Add(pk);
                double dcSum = 0.0;
                foreach (string k in allKeys)
                {
                    double cNow, cPrev;
                    double diffC = Math.Max(0.0, (curCosts.TryGetValue(k, out cNow) ? cNow : 0.0) - (prevCosts.TryGetValue(k, out cPrev) ? cPrev : 0.0));
                    long tNow, tPrev;
                    long diffT = Math.Max(0L, (curToks.TryGetValue(k, out tNow) ? tNow : 0L) - (prevToks.TryGetValue(k, out tPrev) ? tPrev : 0L));
                    if (diffC > 0)
                    {
                        dc[k] = diffC;
                        dt[k] = diffT;
                        dcSum += diffC;
                    }
                }
                double dUnattr = Math.Max(0.0, curUnattr - prevUnattr);
                if (dcSum + dUnattr > 0.0001)
                {
                    outList.Add(new PoolObservationSlice
                    {
                        CycleBucket = curBucket.HasValue ? curBucket.Value : 0L,
                        DeltaUsedFraction = du,
                        ModelCosts = dc,
                        ModelTokens = dt,
                        ModelNames = names,
                        UnattributedCostUSD = dUnattr
                    });
                    prevUsed = u;
                    prevCosts = curCosts;
                    prevToks = curToks;
                    prevUnattr = curUnattr;
                }
            }
            return outList;
        }

        private static List<PoolObservationSlice> CombineWeeklyObservationSlices(List<PoolObservationSlice> dailySlices, List<PoolObservationSlice> historySlices)
        {
            if (historySlices == null || historySlices.Count == 0) return dailySlices ?? new List<PoolObservationSlice>();
            if (dailySlices == null || dailySlices.Count == 0) return historySlices;

            Dictionary<long, List<PoolObservationSlice>> dByB = new Dictionary<long, List<PoolObservationSlice>>();
            for (int i = 0; i < dailySlices.Count; i++)
            {
                List<PoolObservationSlice> l;
                if (!dByB.TryGetValue(dailySlices[i].CycleBucket, out l)) { l = new List<PoolObservationSlice>(); dByB[dailySlices[i].CycleBucket] = l; }
                l.Add(dailySlices[i]);
            }
            Dictionary<long, List<PoolObservationSlice>> hByB = new Dictionary<long, List<PoolObservationSlice>>();
            for (int i = 0; i < historySlices.Count; i++)
            {
                List<PoolObservationSlice> l;
                if (!hByB.TryGetValue(historySlices[i].CycleBucket, out l)) { l = new List<PoolObservationSlice>(); hByB[historySlices[i].CycleBucket] = l; }
                l.Add(historySlices[i]);
            }

            HashSet<long> buckets = new HashSet<long>(dByB.Keys);
            foreach (long hb in hByB.Keys) buckets.Add(hb);
            List<long> sortedB = buckets.ToList();
            sortedB.Sort();

            List<PoolObservationSlice> merged = new List<PoolObservationSlice>();
            for (int i = 0; i < sortedB.Count; i++)
            {
                long b = sortedB[i];
                List<PoolObservationSlice> dL, hL;
                bool hasD = dByB.TryGetValue(b, out dL) && dL.Count > 0;
                bool hasH = hByB.TryGetValue(b, out hL) && hL.Count > 0;
                if (!hasD && hasH) merged.AddRange(hL);
                else if (hasD && !hasH) merged.AddRange(dL);
                else if (hasD && hasH)
                {
                    double dU = 0.0, hU = 0.0;
                    for (int j = 0; j < dL.Count; j++) dU += dL[j].DeltaUsedFraction;
                    for (int j = 0; j < hL.Count; j++) hU += hL[j].DeltaUsedFraction;
                    if (hL.Count > dL.Count && hU >= dU * 0.85) merged.AddRange(hL);
                    else merged.AddRange(dL);
                }
            }
            return merged;
        }

        private static List<UsageDailyWeeklyQuotaRecord> EnrichLiveRecordsMissingSlices(
            List<UsageDailyWeeklyQuotaRecord> existing,
            List<UsageRequestRecord> allReqs,
            Dictionary<string, long> earliestByApp,
            List<UsageQuotaHistoryPoint> history,
            IList<UsagePriceRule> rules)
        {
            List<UsageDailyWeeklyQuotaRecord> enriched = new List<UsageDailyWeeklyQuotaRecord>();
            if (existing == null || existing.Count == 0 || allReqs == null || allReqs.Count == 0) return enriched;

            for (int i = 0; i < existing.Count; i++)
            {
                UsageDailyWeeklyQuotaRecord rec = existing[i];
                if (rec == null || !string.Equals(rec.sampleSource, "live", StringComparison.Ordinal)) continue;
                if (rec.modelSlices != null && rec.modelSlices.Length > 0) continue;
                if (!rec.resetsAtMs.HasValue || string.IsNullOrEmpty(rec.appID)) continue;
                long earliestMs;
                if (earliestByApp == null || !earliestByApp.TryGetValue(rec.appID, out earliestMs)) continue;
                long nominalStartMs = rec.resetsAtMs.Value - 7L * 86400L * 1000L;
                long winStartMs;
                double anchorBaseUsed;
                bool anchorMidRefill;
                ResolveEffectiveWindowCycleAnchor(
                    rec.appID,
                    nominalStartMs,
                    rec.recordedAtMs,
                    rec.resetsAtMs,
                    (double?)rec.remainingPercent,
                    7L * 86400L * 1000L,
                    rec.modelGroupLabel,
                    history,
                    out winStartMs,
                    out anchorBaseUsed,
                    out anchorMidRefill);
                if (!HasCycleLogCoverage(winStartMs, earliestMs, history, rec.appID, rec.modelGroupLabel)) continue;

                long recEndMs = rec.recordedAtMs + 60000L;
                List<UsageRequestRecord> matched = new List<UsageRequestRecord>();
                for (int k = 0; k < allReqs.Count; k++)
                {
                    UsageRequestRecord r = allReqs[k];
                    if (!string.Equals(r.AppId, rec.appID, StringComparison.OrdinalIgnoreCase)) continue;
                    if (r.TimestampMs < winStartMs || r.TimestampMs > recEndMs) continue;
                    if (!MatchesModelGroup(r.ModelName, rec.modelGroupLabel)) continue;
                    matched.Add(r);
                }
                WindowModelBreakdown bd = AnalyzeWindowModels(matched, rules);
                if (bd.Slices.Length == 0) continue;

                enriched.Add(new UsageDailyWeeklyQuotaRecord
                {
                    dateKey = rec.dateKey,
                    appID = rec.appID,
                    seriesKey = rec.seriesKey,
                    windowLabel = rec.windowLabel,
                    modelGroupLabel = rec.modelGroupLabel,
                    estimatedFullTokens = rec.estimatedFullTokens,
                    estimatedFullCostUSD = rec.estimatedFullCostUSD,
                    usedTokens = rec.usedTokens,
                    usedCostUSD = rec.usedCostUSD,
                    usedPercent = rec.usedPercent,
                    remainingPercent = rec.remainingPercent,
                    requestCount = rec.requestCount,
                    resetsAtMs = rec.resetsAtMs,
                    planLabel = rec.planLabel,
                    hasFallbackPricing = rec.hasFallbackPricing,
                    sampleSource = rec.sampleSource,
                    recordedAtMs = rec.recordedAtMs,
                    dominantModel = string.IsNullOrEmpty(rec.dominantModel) ? bd.DominantName : rec.dominantModel,
                    dominantModelKey = string.IsNullOrEmpty(rec.dominantModelKey) ? bd.DominantKey : rec.dominantModelKey,
                    dominantModelShare = rec.dominantModelShare.HasValue ? rec.dominantModelShare : bd.DominantShare,
                    modelSlices = bd.Slices
                });
            }
            return enriched;
        }

        private static bool HasCycleLogCoverage(
            long windowStartMs,
            long earliestAppLogMs,
            List<UsageQuotaHistoryPoint> history,
            string appId,
            string groupLabel)
        {
            long tolMs = 6L * 3600L * 1000L;
            if (windowStartMs >= earliestAppLogMs - tolMs) return true;
            if (history == null) return false;
            long upper = earliestAppLogMs + tolMs;
            for (int i = 0; i < history.Count; i++)
            {
                UsageQuotaHistoryPoint pt = history[i];
                if (pt == null || !string.Equals(pt.appID, appId, StringComparison.OrdinalIgnoreCase)) continue;
                long durMs = InferWindowDurationMs(pt.windowLabel, pt.windowID);
                if (!IsWeeklyDurationMs(durMs)) continue;
                if (string.Equals(appId, "antigravity", StringComparison.OrdinalIgnoreCase))
                {
                    if (!IsSameAntigravityGroup(pt.windowLabel, groupLabel)) continue;
                }
                if (pt.timestampMs >= windowStartMs && pt.timestampMs <= upper && pt.EffectiveRemainingPercent >= 99.5)
                {
                    return true;
                }
            }
            return false;
        }

        private static UsageDailyWeeklyQuotaRecord RepairRefillContaminatedLiveRecord(
            UsageDailyWeeklyQuotaRecord rec,
            List<UsageRequestRecord> allReqs,
            Dictionary<string, long> earliestByApp,
            List<UsageQuotaHistoryPoint> history,
            IList<UsagePriceRule> rules)
        {
            if (rec == null || !string.Equals(rec.sampleSource, "live", StringComparison.Ordinal)) return rec;
            if (!rec.resetsAtMs.HasValue || string.IsNullOrEmpty(rec.appID)) return rec;
            if (allReqs == null || allReqs.Count == 0 || history == null || history.Count == 0) return rec;
            long earliestMs;
            if (earliestByApp == null || !earliestByApp.TryGetValue(rec.appID, out earliestMs)) return rec;

            long nominalStartMs = rec.resetsAtMs.Value - 7L * 86400L * 1000L;
            long anchorStartMs;
            double anchorBaseUsed;
            bool anchorMidRefill;
            ResolveEffectiveWindowCycleAnchor(
                rec.appID,
                nominalStartMs,
                rec.recordedAtMs,
                rec.resetsAtMs,
                (double?)rec.remainingPercent,
                7L * 86400L * 1000L,
                rec.modelGroupLabel,
                history,
                out anchorStartMs,
                out anchorBaseUsed,
                out anchorMidRefill);

            if (anchorStartMs <= nominalStartMs + 300000L) return rec;
            if (!HasCycleLogCoverage(anchorStartMs, earliestMs, history, rec.appID, rec.modelGroupLabel)) return rec;

            IList<UsagePriceRule> activeRules = (rules != null && rules.Count > 0) ? rules : UsagePricingCatalog.CreateDefaults();
            long upperEndMs = rec.recordedAtMs + 60000L;
            long actualTokens = 0L;
            double actualCost = 0.0;
            int actualCount = 0;
            bool actualFallback = false;
            List<UsageRequestRecord> matched = new List<UsageRequestRecord>();
            for (int k = 0; k < allReqs.Count; k++)
            {
                UsageRequestRecord r = allReqs[k];
                if (!string.Equals(r.AppId, rec.appID, StringComparison.OrdinalIgnoreCase)) continue;
                if (r.TimestampMs < anchorStartMs || r.TimestampMs > upperEndMs) continue;
                if (!MatchesModelGroup(r.ModelName, rec.modelGroupLabel)) continue;
                double c = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules, r.ServiceTier);
                actualTokens += r.TotalTokens;
                actualCost += c;
                actualCount++;
                matched.Add(r);
                if (!actualFallback && !UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName) && UsagePricingCatalog.Resolve(r.ModelName, activeRules).IsFallback)
                {
                    actualFallback = true;
                }
            }
            bool contaminated = (rec.requestCount > actualCount + 5) || (rec.usedCostUSD > actualCost * 1.25 + 1.0);
            if (!contaminated) return rec;

            double totalUsedFrac = Math.Max(0.0, Math.Min(1.0, (100.0 - rec.remainingPercent) / 100.0));
            double effUsedFrac = Math.Max(0.0, totalUsedFrac - Math.Min(totalUsedFrac, anchorBaseUsed));
            if (effUsedFrac < 0.01 || actualCount < 3 || actualTokens <= 0 || actualCost <= 0) return null;

            double fullTok = (double)actualTokens / effUsedFrac;
            double fullUsd = actualCost / effUsedFrac;
            if (double.IsNaN(fullTok) || double.IsInfinity(fullTok) || fullTok <= 0 || double.IsNaN(fullUsd) || double.IsInfinity(fullUsd) || fullUsd <= 0) return null;

            WindowModelBreakdown bd = AnalyzeWindowModels(matched, activeRules);
            return new UsageDailyWeeklyQuotaRecord
            {
                dateKey = rec.dateKey,
                appID = rec.appID,
                seriesKey = rec.seriesKey,
                windowLabel = rec.windowLabel,
                modelGroupLabel = rec.modelGroupLabel,
                estimatedFullTokens = (long)Math.Round(fullTok),
                estimatedFullCostUSD = Math.Round(fullUsd, 4),
                usedTokens = actualTokens,
                usedCostUSD = Math.Round(actualCost, 4),
                usedPercent = Math.Round(effUsedFrac * 100.0, 1),
                remainingPercent = rec.remainingPercent,
                requestCount = actualCount,
                resetsAtMs = rec.resetsAtMs,
                planLabel = rec.planLabel,
                hasFallbackPricing = actualFallback,
                sampleSource = rec.sampleSource,
                recordedAtMs = rec.recordedAtMs,
                dominantModel = bd.DominantName,
                dominantModelKey = bd.DominantKey,
                dominantModelShare = bd.DominantShare,
                modelSlices = bd.Slices
            };
        }

        private List<UsageDailyWeeklyQuotaRecord> ReconcileDailyWeeklyLocked(
            List<UsageDailyWeeklyQuotaRecord> liveIncoming,
            List<UsageDailyWeeklyQuotaRecord> backfillIncoming,
            List<UsageQuotaHistoryPoint> history,
            Dictionary<string, long> earliestAppLogByApp,
            List<UsageRequestRecord> allReqs,
            IList<UsagePriceRule> rules,
            DateTimeOffset now)
        {
            EnsureDailyWeeklyLoadedLocked(now);
            List<UsageDailyWeeklyQuotaRecord> merged = PruneDailyWeeklyList(
                ReconcileDailyWeeklyRecords(dailyWeeklyRecords, liveIncoming, backfillIncoming, history, earliestAppLogByApp, allReqs, rules),
                now);
            bool changed = !AreDailyWeeklyListsEqual(dailyWeeklyRecords, merged);
            if (changed)
            {
                dailyWeeklyRecords = merged;
                PersistDailyWeeklyLocked();
            }
            return new List<UsageDailyWeeklyQuotaRecord>(dailyWeeklyRecords);
        }

        internal static List<UsageDailyWeeklyQuotaRecord> ReconcileDailyWeeklyRecords(
            List<UsageDailyWeeklyQuotaRecord> existing,
            List<UsageDailyWeeklyQuotaRecord> liveIncoming,
            List<UsageDailyWeeklyQuotaRecord> backfillIncoming,
            List<UsageQuotaHistoryPoint> history,
            Dictionary<string, long> earliestAppLogByApp,
            List<UsageRequestRecord> allReqs = null,
            IList<UsagePriceRule> rules = null)
        {
            Dictionary<string, string[]> boundsByApp = new Dictionary<string, string[]>(StringComparer.OrdinalIgnoreCase);
            if (history != null)
            {
                for (int i = 0; i < history.Count; i++)
                {
                    UsageQuotaHistoryPoint pt = history[i];
                    if (pt == null || string.IsNullOrEmpty(pt.appID)) continue;
                    string dk = FormatLocalDayKeyFromMs(pt.timestampMs);
                    string[] b;
                    if (!boundsByApp.TryGetValue(pt.appID, out b))
                    {
                        boundsByApp[pt.appID] = new string[] { dk, dk };
                    }
                    else
                    {
                        if (string.Compare(dk, b[0], StringComparison.Ordinal) < 0) b[0] = dk;
                        if (string.Compare(dk, b[1], StringComparison.Ordinal) > 0) b[1] = dk;
                    }
                }
            }

            List<UsageDailyWeeklyQuotaRecord> retained = new List<UsageDailyWeeklyQuotaRecord>();
            if (existing != null)
            {
                for (int i = 0; i < existing.Count; i++)
                {
                    UsageDailyWeeklyQuotaRecord r = existing[i];
                    if (r == null) continue;
                    if (!string.Equals(r.sampleSource, "backfill", StringComparison.Ordinal))
                    {
                        UsageDailyWeeklyQuotaRecord repaired = RepairRefillContaminatedLiveRecord(r, allReqs, earliestAppLogByApp, history, rules);
                        if (repaired != null) retained.Add(repaired);
                        continue;
                    }
                    long earliestMs;
                    if (string.IsNullOrEmpty(r.appID) || earliestAppLogByApp == null || !earliestAppLogByApp.TryGetValue(r.appID, out earliestMs))
                    {
                        retained.Add(r);
                        continue;
                    }
                    string[] bounds;
                    if (boundsByApp.TryGetValue(r.appID, out bounds) &&
                        string.Compare(r.dateKey, bounds[0], StringComparison.Ordinal) >= 0 &&
                        string.Compare(r.dateKey, bounds[1], StringComparison.Ordinal) <= 0)
                    {
                        continue;
                    }
                    if (r.resetsAtMs.HasValue)
                    {
                        long winStartMs = r.resetsAtMs.Value - 7L * 86400L * 1000L;
                        if (!HasCycleLogCoverage(winStartMs, earliestMs, history, r.appID, r.modelGroupLabel))
                        {
                            continue;
                        }
                    }
                    retained.Add(r);
                }
            }
            List<UsageDailyWeeklyQuotaRecord> incoming = new List<UsageDailyWeeklyQuotaRecord>();
            if (backfillIncoming != null) incoming.AddRange(backfillIncoming);
            if (liveIncoming != null)
            {
                for (int i = 0; i < liveIncoming.Count; i++)
                {
                    UsageDailyWeeklyQuotaRecord rep = RepairRefillContaminatedLiveRecord(liveIncoming[i], allReqs, earliestAppLogByApp, history, rules);
                    if (rep != null) incoming.Add(rep);
                }
            }
            return MergeDailyWeeklyRecords(retained, incoming);
        }

        private List<UsageDailyWeeklyQuotaRecord> UpsertDailyWeeklyLocked(List<UsageDailyWeeklyQuotaRecord> incoming, DateTimeOffset now)
        {
            EnsureDailyWeeklyLoadedLocked(now);
            if (incoming == null || incoming.Count == 0)
            {
                return new List<UsageDailyWeeklyQuotaRecord>(dailyWeeklyRecords);
            }
            List<UsageDailyWeeklyQuotaRecord> merged = PruneDailyWeeklyList(MergeDailyWeeklyRecords(dailyWeeklyRecords, incoming), now);
            bool changed = !AreDailyWeeklyListsEqual(dailyWeeklyRecords, merged);
            if (changed)
            {
                dailyWeeklyRecords = merged;
                PersistDailyWeeklyLocked();
            }
            return new List<UsageDailyWeeklyQuotaRecord>(dailyWeeklyRecords);
        }

        private void PersistDailyWeeklyLocked()
        {
            try
            {
                Directory.CreateDirectory(storageDirectory);
                string tmp = DailyWeeklyFilePath + ".tmp";
                File.WriteAllText(tmp, json.Serialize(dailyWeeklyRecords), new UTF8Encoding(false));
                if (File.Exists(DailyWeeklyFilePath)) File.Replace(tmp, DailyWeeklyFilePath, null);
                else File.Move(tmp, DailyWeeklyFilePath);
            }
            catch
            {
            }
        }

        private static List<UsageDailyWeeklyQuotaRecord> PruneDailyWeeklyList(List<UsageDailyWeeklyQuotaRecord> list, DateTimeOffset now)
        {
            string cutoffKey = FormatLocalDayKey(now.AddDays(-365));
            List<UsageDailyWeeklyQuotaRecord> cleaned = list
                .Where(delegate(UsageDailyWeeklyQuotaRecord r) { return r != null && !string.IsNullOrEmpty(r.dateKey) && !string.IsNullOrEmpty(r.seriesKey) && string.Compare(r.dateKey, cutoffKey, StringComparison.Ordinal) >= 0; })
                .ToList();
            cleaned.Sort(delegate(UsageDailyWeeklyQuotaRecord a, UsageDailyWeeklyQuotaRecord b)
            {
                int cmp = string.Compare(a.dateKey, b.dateKey, StringComparison.Ordinal);
                return cmp != 0 ? cmp : string.Compare(a.seriesKey, b.seriesKey, StringComparison.Ordinal);
            });
            if (cleaned.Count > 2000)
            {
                cleaned = cleaned.Skip(cleaned.Count - 2000).ToList();
            }
            return cleaned;
        }

        private static bool AreDailyWeeklyListsEqual(List<UsageDailyWeeklyQuotaRecord> a, List<UsageDailyWeeklyQuotaRecord> b)
        {
            if (a.Count != b.Count) return false;
            for (int i = 0; i < a.Count; i++)
            {
                UsageDailyWeeklyQuotaRecord x = a[i];
                UsageDailyWeeklyQuotaRecord y = b[i];
                int xSlices = x.modelSlices != null ? x.modelSlices.Length : 0;
                int ySlices = y.modelSlices != null ? y.modelSlices.Length : 0;
                if (x.RecordId != y.RecordId ||
                    x.estimatedFullTokens != y.estimatedFullTokens ||
                    Math.Abs(x.estimatedFullCostUSD - y.estimatedFullCostUSD) > 1e-4 ||
                    Math.Abs(x.usedPercent - y.usedPercent) > 0.05 ||
                    x.requestCount != y.requestCount ||
                    x.resetsAtMs != y.resetsAtMs ||
                    x.hasFallbackPricing != y.hasFallbackPricing ||
                    x.sampleSource != y.sampleSource ||
                    xSlices != ySlices ||
                    !string.Equals(x.dominantModelKey, y.dominantModelKey, StringComparison.Ordinal) ||
                    Math.Abs((x.dominantModelShare ?? 0.0) - (y.dominantModelShare ?? 0.0)) > 0.01)
                {
                    return false;
                }
            }
            return true;
        }

        internal static List<UsageDailyWeeklyQuotaRecord> MergeDailyWeeklyRecords(
            List<UsageDailyWeeklyQuotaRecord> existing,
            List<UsageDailyWeeklyQuotaRecord> incoming)
        {
            Dictionary<string, UsageDailyWeeklyQuotaRecord> map = new Dictionary<string, UsageDailyWeeklyQuotaRecord>(StringComparer.Ordinal);
            if (existing != null)
            {
                for (int i = 0; i < existing.Count; i++)
                {
                    if (existing[i] != null) map[existing[i].RecordId] = existing[i];
                }
            }
            if (incoming != null)
            {
                for (int i = 0; i < incoming.Count; i++)
                {
                    UsageDailyWeeklyQuotaRecord cand = incoming[i];
                    if (cand == null) continue;
                    UsageDailyWeeklyQuotaRecord cur;
                    if (!map.TryGetValue(cand.RecordId, out cur))
                    {
                        map[cand.RecordId] = cand;
                        continue;
                    }
                    bool curLive = string.Equals(cur.sampleSource, "live", StringComparison.Ordinal);
                    bool candLive = string.Equals(cand.sampleSource, "live", StringComparison.Ordinal);
                    if (!curLive && candLive)
                    {
                        map[cand.RecordId] = cand;
                        continue;
                    }
                    if (curLive && !candLive)
                    {
                        bool missingDom = string.IsNullOrEmpty(cur.dominantModelKey) && !string.IsNullOrEmpty(cand.dominantModelKey);
                        bool missingSlices = (cur.modelSlices == null || cur.modelSlices.Length == 0) && (cand.modelSlices != null && cand.modelSlices.Length > 0);
                        if (missingDom || missingSlices)
                        {
                            if (missingDom)
                            {
                                cur.dominantModel = cand.dominantModel;
                                cur.dominantModelKey = cand.dominantModelKey;
                                cur.dominantModelShare = cand.dominantModelShare;
                            }
                            if (missingSlices) cur.modelSlices = cand.modelSlices;
                            cur.hasFallbackPricing = cur.hasFallbackPricing && cand.hasFallbackPricing;
                            if (string.IsNullOrEmpty(cur.planLabel)) cur.planLabel = cand.planLabel;
                        }
                        continue;
                    }
                    if (!curLive && !candLive)
                    {
                        map[cand.RecordId] = cand;
                        continue;
                    }
                    bool sameSchedule = !cur.resetsAtMs.HasValue || !cand.resetsAtMs.HasValue || Math.Abs(cur.resetsAtMs.Value - cand.resetsAtMs.Value) <= 3600000L;
                    if (sameSchedule)
                    {
                        if (cand.recordedAtMs >= cur.recordedAtMs)
                        {
                            if (IsSameScheduleQuotaRefill(cur, cand))
                            {
                                if (cand.usedPercent >= 10.0 || cur.usedPercent < 10.0) map[cand.RecordId] = cand;
                            }
                            else
                            {
                                map[cand.RecordId] = cand;
                            }
                        }
                    }
                    else if (cur.resetsAtMs.HasValue && cand.resetsAtMs.HasValue && cand.resetsAtMs.Value > cur.resetsAtMs.Value)
                    {
                        if (cand.usedPercent >= 10.0 || cur.usedPercent < 10.0) map[cand.RecordId] = cand;
                    }
                    else if (cand.recordedAtMs >= cur.recordedAtMs)
                    {
                        map[cand.RecordId] = cand;
                    }
                }
            }
            List<UsageDailyWeeklyQuotaRecord> list = map.Values.ToList();
            list.Sort(delegate(UsageDailyWeeklyQuotaRecord a, UsageDailyWeeklyQuotaRecord b)
            {
                int cmp = string.Compare(a.dateKey, b.dateKey, StringComparison.Ordinal);
                return cmp != 0 ? cmp : string.Compare(a.seriesKey, b.seriesKey, StringComparison.Ordinal);
            });
            return list;
        }

        private sealed class WeeklyHistoryCandidate
        {
            public UsageQuotaHistoryPoint Point;
            public string AppId;
            public string DateKey;
            public string SeriesKey;
            public string SeriesTitle;
            public string GroupLabel;
        }

        private static List<UsageDailyWeeklyQuotaRecord> BackfillDailyWeeklyRecords(
            List<UsageQuotaHistoryPoint> history,
            List<UsageRequestRecord> requests,
            List<UsagePriceRule> activeRules,
            Dictionary<string, string> plans,
            List<UsageDailyWeeklyQuotaRecord> existingPersisted,
            long logHorizonStartMs)
        {
            List<UsageDailyWeeklyQuotaRecord> result = new List<UsageDailyWeeklyQuotaRecord>();
            if (history == null || history.Count == 0 || requests == null || requests.Count == 0) return result;

            HashSet<string> liveIds = new HashSet<string>(StringComparer.Ordinal);
            if (existingPersisted != null)
            {
                for (int i = 0; i < existingPersisted.Count; i++)
                {
                    UsageDailyWeeklyQuotaRecord r = existingPersisted[i];
                    if (r != null && string.Equals(r.sampleSource, "live", StringComparison.Ordinal) &&
                        !string.IsNullOrEmpty(r.dominantModelKey) && r.modelSlices != null && r.modelSlices.Length > 0)
                    {
                        liveIds.Add(r.RecordId);
                    }
                }
            }

            Dictionary<string, List<UsageRequestRecord>> reqsByApp = new Dictionary<string, List<UsageRequestRecord>>(StringComparer.OrdinalIgnoreCase);
            Dictionary<string, long> earliestReqByApp = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
            for (int i = 0; i < requests.Count; i++)
            {
                UsageRequestRecord r = requests[i];
                List<UsageRequestRecord> bucket;
                if (!reqsByApp.TryGetValue(r.AppId, out bucket))
                {
                    bucket = new List<UsageRequestRecord>();
                    reqsByApp[r.AppId] = bucket;
                }
                bucket.Add(r);
                long curMin;
                if (!earliestReqByApp.TryGetValue(r.AppId, out curMin) || r.TimestampMs < curMin)
                {
                    earliestReqByApp[r.AppId] = r.TimestampMs;
                }
            }

            Dictionary<string, List<WeeklyHistoryCandidate>> grouped = new Dictionary<string, List<WeeklyHistoryCandidate>>(StringComparer.Ordinal);
            for (int i = 0; i < history.Count; i++)
            {
                UsageQuotaHistoryPoint pt = history[i];
                if (pt == null || string.IsNullOrEmpty(pt.appID) || !reqsByApp.ContainsKey(pt.appID)) continue;
                long durMs = InferWindowDurationMs(pt.windowLabel, pt.windowID);
                if (!IsWeeklyDurationMs(durMs)) continue;
                if (!pt.resetsAtMs.HasValue || pt.resetsAtMs.Value <= pt.timestampMs) continue;
                double remPct = pt.EffectiveRemainingPercent;
                double usedPct = Math.Max(0.0, Math.Min(100.0, 100.0 - remPct));
                if (usedPct < 1.0) continue;

                string group = string.Equals(pt.appID, "antigravity", StringComparison.OrdinalIgnoreCase) ? InferAntigravityGroup(pt.windowLabel) : null;
                string sKey, sTitle;
                ResolveWeeklySeriesKeyAndTitle(pt.appID, group, out sKey, out sTitle);
                string dKey = FormatLocalDayKeyFromMs(pt.timestampMs);
                string recId = dKey + "::" + sKey;
                if (liveIds.Contains(recId)) continue;

                List<WeeklyHistoryCandidate> list;
                if (!grouped.TryGetValue(recId, out list))
                {
                    list = new List<WeeklyHistoryCandidate>();
                    grouped[recId] = list;
                }
                list.Add(new WeeklyHistoryCandidate
                {
                    Point = pt,
                    AppId = pt.appID,
                    DateKey = dKey,
                    SeriesKey = sKey,
                    SeriesTitle = sTitle,
                    GroupLabel = group
                });
            }

            foreach (KeyValuePair<string, List<WeeklyHistoryCandidate>> pair in grouped)
            {
                List<WeeklyHistoryCandidate> items = pair.Value;
                items.Sort(delegate(WeeklyHistoryCandidate a, WeeklyHistoryCandidate b) { return a.Point.timestampMs.CompareTo(b.Point.timestampMs); });
                List<long> cycleOrder = new List<long>();
                Dictionary<long, List<WeeklyHistoryCandidate>> byCycle = new Dictionary<long, List<WeeklyHistoryCandidate>>();
                long subEpoch = 0L;
                WeeklyHistoryCandidate prevCand = null;
                for (int i = 0; i < items.Count; i++)
                {
                    if (prevCand != null)
                    {
                        long pRst = prevCand.Point.resetsAtMs.HasValue ? prevCand.Point.resetsAtMs.Value : 0L;
                        long cRst = items[i].Point.resetsAtMs.HasValue ? items[i].Point.resetsAtMs.Value : 0L;
                        double dRem = items[i].Point.EffectiveRemainingPercent - prevCand.Point.EffectiveRemainingPercent;
                        if (Math.Abs(cRst - pRst) <= 3600000L && (dRem >= 5.0 || (items[i].Point.EffectiveRemainingPercent >= 98.5 && dRem >= 2.5)))
                        {
                            subEpoch++;
                        }
                        else if (Math.Abs(cRst - pRst) > 3600000L)
                        {
                            subEpoch = 0L;
                        }
                    }
                    prevCand = items[i];
                    long bucket = ((items[i].Point.resetsAtMs.HasValue ? items[i].Point.resetsAtMs.Value : 0L) / 3600000L) * 16L + subEpoch;
                    List<WeeklyHistoryCandidate> cList;
                    if (!byCycle.TryGetValue(bucket, out cList))
                    {
                        cycleOrder.Add(bucket);
                        cList = new List<WeeklyHistoryCandidate>();
                        byCycle[bucket] = cList;
                    }
                    cList.Add(items[i]);
                }
                WeeklyHistoryCandidate picked = null;
                double[] thresholds = new double[] { 10.0, 5.0 };
                for (int t = 0; t < thresholds.Length && picked == null; t++)
                {
                    for (int i = cycleOrder.Count - 1; i >= 0; i--)
                    {
                        List<WeeklyHistoryCandidate> cList = byCycle[cycleOrder[i]];
                        WeeklyHistoryCandidate last = cList[cList.Count - 1];
                        if ((100.0 - last.Point.EffectiveRemainingPercent) >= thresholds[t])
                        {
                            picked = last;
                            break;
                        }
                    }
                }
                if (picked == null) picked = items[items.Count - 1];
                if (!picked.Point.resetsAtMs.HasValue) continue;

                long resetsMs = picked.Point.resetsAtMs.Value;
                long nominalStartMs = resetsMs - 7L * 86400L * 1000L;
                double remPct = picked.Point.EffectiveRemainingPercent;
                long windowStartMs;
                double anchorBaseUsedFrac;
                bool anchorIsMidRefill;
                ResolveEffectiveWindowCycleAnchor(
                    picked.AppId,
                    nominalStartMs,
                    picked.Point.timestampMs,
                    (long?)resetsMs,
                    (double?)remPct,
                    7L * 86400L * 1000L,
                    picked.GroupLabel,
                    history,
                    out windowStartMs,
                    out anchorBaseUsedFrac,
                    out anchorIsMidRefill);
                if (windowStartMs < logHorizonStartMs) continue;
                long earliestMs;
                if (!earliestReqByApp.TryGetValue(picked.AppId, out earliestMs) ||
                    !HasCycleLogCoverage(windowStartMs, earliestMs, history, picked.AppId, picked.GroupLabel))
                {
                    continue;
                }

                double totalUsedFrac = Math.Max(0.0, Math.Min(1.0, (100.0 - remPct) / 100.0));
                double usedFrac = Math.Max(0.0, totalUsedFrac - Math.Min(totalUsedFrac, anchorBaseUsedFrac));
                if (usedFrac < 0.01) continue;

                long wTokens = 0;
                double wCost = 0;
                int wCount = 0;
                bool hasFallback = false;
                List<UsageRequestRecord> matchedReqs = new List<UsageRequestRecord>();
                List<UsageRequestRecord> appReqs = reqsByApp[picked.AppId];
                for (int k = 0; k < appReqs.Count; k++)
                {
                    UsageRequestRecord r = appReqs[k];
                    if (r.TimestampMs < windowStartMs || r.TimestampMs > picked.Point.timestampMs + 60000L) continue;
                    if (!MatchesModelGroup(r.ModelName, picked.GroupLabel)) continue;
                    double reqCost = UsagePricingCatalog.EstimateCostUSD(r.ModelName, r.UncachedInputTokens, r.CachedInputTokens, r.CacheWriteTokens, r.OutputTokens, activeRules, r.ServiceTier);
                    wTokens += r.TotalTokens;
                    wCost += reqCost;
                    wCount++;
                    matchedReqs.Add(r);
                    if (!hasFallback && !UsagePricingCatalog.IsGenericPlaceholderModel(r.ModelName) && UsagePricingCatalog.Resolve(r.ModelName, activeRules).IsFallback)
                    {
                        hasFallback = true;
                    }
                }
                if (wCount < 3 || wTokens <= 0 || wCost <= 0) continue;
                double fullTok = (double)wTokens / usedFrac;
                double fullUsd = wCost / usedFrac;
                if (double.IsNaN(fullTok) || double.IsInfinity(fullTok) || fullTok <= 0 || double.IsNaN(fullUsd) || double.IsInfinity(fullUsd) || fullUsd <= 0) continue;

                WindowModelBreakdown bd = AnalyzeWindowModels(matchedReqs, activeRules);
                string plan = null;
                if (plans != null) plans.TryGetValue(picked.AppId, out plan);
                result.Add(new UsageDailyWeeklyQuotaRecord
                {
                    dateKey = picked.DateKey,
                    appID = picked.AppId,
                    seriesKey = picked.SeriesKey,
                    windowLabel = string.IsNullOrEmpty(picked.GroupLabel) ? "周限额" : (picked.SeriesTitle + " · 周限额"),
                    modelGroupLabel = picked.GroupLabel,
                    estimatedFullTokens = (long)Math.Round(fullTok),
                    estimatedFullCostUSD = Math.Round(fullUsd, 4),
                    usedTokens = wTokens,
                    usedCostUSD = Math.Round(wCost, 4),
                    usedPercent = Math.Round(usedFrac * 100.0, 1),
                    remainingPercent = Math.Round(remPct, 1),
                    requestCount = wCount,
                    resetsAtMs = resetsMs,
                    planLabel = plan,
                    hasFallbackPricing = hasFallback,
                    sampleSource = "backfill",
                    recordedAtMs = picked.Point.timestampMs,
                    dominantModel = bd.DominantName,
                    dominantModelKey = bd.DominantKey,
                    dominantModelShare = bd.DominantShare,
                    modelSlices = bd.Slices
                });
            }
            return result;
        }

        private static double? MedianDouble(List<double> values)
        {
            if (values == null || values.Count == 0) return null;
            List<double> sorted = new List<double>(values);
            sorted.Sort();
            int mid = sorted.Count / 2;
            if (sorted.Count % 2 == 1) return sorted[mid];
            return (sorted[mid - 1] + sorted[mid]) / 2.0;
        }

        private static double? PercentChange(double current, double? reference)
        {
            if (!reference.HasValue || reference.Value <= 0.0001) return null;
            double pct = ((current - reference.Value) / reference.Value) * 100.0;
            if (double.IsNaN(pct) || double.IsInfinity(pct)) return null;
            return Math.Round(pct, 1);
        }

        private static void EvaluateRecordEfficiency(
            UsageDailyWeeklyQuotaRecord record,
            Dictionary<string, UsageModelQuotaCapacityEstimate> capMap,
            double? fallbackAvgFullCost,
            double? fallbackAvgFullTokens,
            bool allowAnonSingleModelFallback,
            out double? etaCost,
            out double? etaTok,
            out double coverage)
        {
            etaCost = null;
            etaTok = null;
            coverage = 0.0;
            if (record == null) return;
            double u = record.usedPercent / 100.0;
            if (u < 0.005) return;
            List<UsageQuotaModelSlice> slices = record.EffectiveModelSlices();
            if (slices.Count == 0)
            {
                if (allowAnonSingleModelFallback && fallbackAvgFullCost.HasValue && fallbackAvgFullCost.Value > 0)
                {
                    double ec = record.estimatedFullCostUSD / fallbackAvgFullCost.Value;
                    double et = (fallbackAvgFullTokens.HasValue && fallbackAvgFullTokens.Value > 0)
                        ? ((double)record.estimatedFullTokens / fallbackAvgFullTokens.Value)
                        : ec;
                    if (!double.IsNaN(ec) && !double.IsInfinity(ec) && ec > 0)
                    {
                        etaCost = ec;
                        etaTok = (!double.IsNaN(et) && !double.IsInfinity(et) && et > 0) ? et : ec;
                        coverage = 1.0;
                    }
                }
                return;
            }
            if (capMap == null || capMap.Count == 0) return;

            double expCostU = 0.0;
            double expTokU = 0.0;
            double coveredCost = 0.0;
            double knownCost = 0.0;

            for (int i = 0; i < slices.Count; i++)
            {
                UsageQuotaModelSlice s = slices[i];
                knownCost += s.usedCostUSD;
                UsageModelQuotaCapacityEstimate cap;
                if (capMap.TryGetValue(s.modelKey, out cap) && cap.estimatedFullCostUSD > 0)
                {
                    expCostU += s.usedCostUSD / cap.estimatedFullCostUSD;
                    if (cap.estimatedFullTokens > 0) expTokU += (double)s.usedTokens / (double)cap.estimatedFullTokens;
                    if (cap.isCalibrated) coveredCost += s.usedCostUSD;
                }
                else if (fallbackAvgFullCost.HasValue && fallbackAvgFullCost.Value > 0)
                {
                    expCostU += s.usedCostUSD / fallbackAvgFullCost.Value;
                }
            }
            double unattr = Math.Max(0.0, record.usedCostUSD - knownCost);
            if (unattr > 0.0001 && fallbackAvgFullCost.HasValue && fallbackAvgFullCost.Value > 0)
            {
                expCostU += unattr / fallbackAvgFullCost.Value;
            }
            double denomCost = Math.Max(record.usedCostUSD, knownCost);
            coverage = denomCost > 0 ? Math.Max(0.0, Math.Min(1.0, coveredCost / denomCost)) : 0.0;
            if (coverage < 0.85 || expCostU <= 0.0001) return;

            double resC = expCostU / u;
            double resT = expTokU > 0.0001 ? (expTokU / u) : resC;
            if (!double.IsNaN(resC) && !double.IsInfinity(resC) && resC > 0)
            {
                etaCost = resC;
                etaTok = (!double.IsNaN(resT) && !double.IsInfinity(resT) && resT > 0) ? resT : resC;
            }
        }

        private sealed class WeeklyPointEvalItem
        {
            public UsageDailyWeeklyQuotaRecord Record;
            public bool IsNewCycle;
            public bool IsQuotaRefill;
            public int CycleIndex;
            public bool IsModelMixMismatch;
            public double? EtaCost;
            public double? EtaTok;
            public double Coverage;
            public string MarginalName;
            public string MarginalKey;
            public double? MarginalShare;
            public double? DeltaPrevCost;
            public double? DeltaBaseCost;
            public double? DeltaPrevTok;
            public double? DeltaBaseTok;
        }

        internal static object[] BuildWeeklyQuotaSeriesDtos(
            List<UsageDailyWeeklyQuotaRecord> allRecords,
            string appId,
            List<UsageQuotaHistoryPoint> history = null,
            List<UsageRequestRecord> appRequests = null,
            long? earliestAppLogMs = null,
            IList<UsagePriceRule> rules = null)
        {
            if (allRecords == null || allRecords.Count == 0 || string.IsNullOrEmpty(appId)) return new object[0];
            IList<UsagePriceRule> activeRules = (rules != null && rules.Count > 0) ? rules : UsagePricingCatalog.CreateDefaults();

            Dictionary<string, List<UsageDailyWeeklyQuotaRecord>> bySeries = new Dictionary<string, List<UsageDailyWeeklyQuotaRecord>>(StringComparer.Ordinal);
            for (int i = 0; i < allRecords.Count; i++)
            {
                UsageDailyWeeklyQuotaRecord r = allRecords[i];
                if (r == null || !string.Equals(r.appID, appId, StringComparison.OrdinalIgnoreCase)) continue;
                List<UsageDailyWeeklyQuotaRecord> list;
                if (!bySeries.TryGetValue(r.seriesKey, out list))
                {
                    list = new List<UsageDailyWeeklyQuotaRecord>();
                    bySeries[r.seriesKey] = list;
                }
                list.Add(r);
            }
            List<string> keys = bySeries.Keys.ToList();
            keys.Sort(StringComparer.Ordinal);
            List<object> seriesDtos = new List<object>();

            for (int s = 0; s < keys.Count; s++)
            {
                string key = keys[s];
                List<UsageDailyWeeklyQuotaRecord> sorted = bySeries[key];
                sorted.Sort(delegate(UsageDailyWeeklyQuotaRecord a, UsageDailyWeeklyQuotaRecord b) { return string.Compare(a.dateKey, b.dateKey, StringComparison.Ordinal); });
                if (sorted.Count == 0) continue;
                UsageDailyWeeklyQuotaRecord latest = sorted[sorted.Count - 1];
                List<UsageDailyWeeklyQuotaRecord> prior = sorted.Take(sorted.Count - 1).ToList();
                List<UsageDailyWeeklyQuotaRecord> exactConfidentPrior = prior.Where(delegate(UsageDailyWeeklyQuotaRecord x) { return !x.IsLowConfidence && !x.hasFallbackPricing; }).ToList();
                List<UsageDailyWeeklyQuotaRecord> anyConfidentPrior = prior.Where(delegate(UsageDailyWeeklyQuotaRecord x) { return !x.IsLowConfidence; }).ToList();
                List<UsageDailyWeeklyQuotaRecord> reliablePrior = exactConfidentPrior.Count > 0 ? exactConfidentPrior : anyConfidentPrior;
                bool hasReliableBaseline = reliablePrior.Count > 0;
                List<UsageDailyWeeklyQuotaRecord> poolSrc = reliablePrior.Count > 0 ? reliablePrior : prior;
                List<UsageDailyWeeklyQuotaRecord> recentPool = poolSrc.Skip(Math.Max(0, poolSrc.Count - 14)).ToList();

                HashSet<string> distinctModels = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                for (int i = 0; i < sorted.Count; i++)
                {
                    List<UsageQuotaModelSlice> sls = sorted[i].EffectiveModelSlices();
                    for (int j = 0; j < sls.Count; j++)
                    {
                        if (sls[j].share >= 0.05 && !string.IsNullOrEmpty(sls[j].modelKey))
                        {
                            distinctModels.Add(sls[j].modelKey.ToLowerInvariant());
                        }
                    }
                }

                List<PoolObservationSlice> priorDailySlices = ExtractDailyRecordCycleSlices(prior);
                List<PoolObservationSlice> priorHistSlices = ExtractHistoryMacroSlices(appId, history, appRequests, earliestAppLogMs, 7L * 86400000L, latest.modelGroupLabel, latest.dateKey, activeRules);
                List<PoolObservationSlice> priorCombined = CombineWeeklyObservationSlices(priorDailySlices, priorHistSlices);
                List<UsageModelQuotaCapacityEstimate> rawPriorCaps = SolvePoolModelCapacities(priorCombined, 0.05);
                Dictionary<string, UsageModelQuotaCapacityEstimate> rawPriorMap = new Dictionary<string, UsageModelQuotaCapacityEstimate>(StringComparer.OrdinalIgnoreCase);
                for (int i = 0; i < rawPriorCaps.Count; i++) rawPriorMap[rawPriorCaps[i].modelKey] = rawPriorCaps[i];

                double? rawFallbackBaseCost = MedianDouble(recentPool.Select(delegate(UsageDailyWeeklyQuotaRecord x) { return x.estimatedFullCostUSD; }).ToList());
                double? rawFallbackBaseTokD = MedianDouble(recentPool.Select(delegate(UsageDailyWeeklyQuotaRecord x) { return (double)x.estimatedFullTokens; }).ToList());

                List<double> centerCostEtas = new List<double>();
                List<double> centerTokEtas = new List<double>();
                for (int i = 0; i < recentPool.Count; i++)
                {
                    if (recentPool[i].hasFallbackPricing) continue;
                    double? ec, et;
                    double cov;
                    EvaluateRecordEfficiency(recentPool[i], rawPriorMap, rawFallbackBaseCost, rawFallbackBaseTokD, distinctModels.Count <= 1, out ec, out et, out cov);
                    if (ec.HasValue) centerCostEtas.Add(ec.Value);
                    if (et.HasValue) centerTokEtas.Add(et.Value);
                }
                double? medC = MedianDouble(centerCostEtas);
                double scaleC = (medC.HasValue && !double.IsNaN(medC.Value) && medC.Value > 0.1 && medC.Value < 10.0) ? medC.Value : 1.0;
                double? medT = MedianDouble(centerTokEtas);
                double scaleT = (medT.HasValue && !double.IsNaN(medT.Value) && medT.Value > 0.1 && medT.Value < 10.0) ? medT.Value : scaleC;

                List<UsageModelQuotaCapacityEstimate> baselineCaps = new List<UsageModelQuotaCapacityEstimate>(rawPriorCaps.Count);
                Dictionary<string, UsageModelQuotaCapacityEstimate> priorCapMap = new Dictionary<string, UsageModelQuotaCapacityEstimate>(StringComparer.OrdinalIgnoreCase);
                bool hasCalibratedPriorModels = false;
                for (int i = 0; i < rawPriorCaps.Count; i++)
                {
                    UsageModelQuotaCapacityEstimate cp = rawPriorCaps[i];
                    UsageModelQuotaCapacityEstimate scaled = new UsageModelQuotaCapacityEstimate
                    {
                        modelKey = cp.modelKey,
                        modelName = cp.modelName,
                        estimatedFullCostUSD = Math.Round(cp.estimatedFullCostUSD * scaleC, 4),
                        estimatedFullTokens = Math.Max(1L, (long)Math.Round(cp.estimatedFullTokens * scaleT)),
                        observedQuotaBurn = cp.observedQuotaBurn,
                        isCalibrated = cp.isCalibrated
                    };
                    baselineCaps.Add(scaled);
                    priorCapMap[scaled.modelKey] = scaled;
                    if (scaled.isCalibrated) hasCalibratedPriorModels = true;
                }

                List<PoolObservationSlice> allDailySlices = ExtractDailyRecordCycleSlices(sorted);
                List<PoolObservationSlice> allHistSlices = ExtractHistoryMacroSlices(appId, history, appRequests, earliestAppLogMs, 7L * 86400000L, latest.modelGroupLabel, null, activeRules);
                List<PoolObservationSlice> allCombined = CombineWeeklyObservationSlices(allDailySlices, allHistSlices);
                List<UsageModelQuotaCapacityEstimate> liveCaps = SolvePoolModelCapacities(allCombined, 0.05);
                Dictionary<string, UsageModelQuotaCapacityEstimate> liveCapMap = new Dictionary<string, UsageModelQuotaCapacityEstimate>(StringComparer.OrdinalIgnoreCase);
                List<UsageModelQuotaCapacityEstimate> allCalibrated = new List<UsageModelQuotaCapacityEstimate>();
                for (int i = 0; i < liveCaps.Count; i++)
                {
                    liveCapMap[liveCaps[i].modelKey] = liveCaps[i];
                    if (liveCaps[i].isCalibrated) allCalibrated.Add(liveCaps[i]);
                }

                UsageModelQuotaCapacityEstimate baseTopCal = baselineCaps.FirstOrDefault(delegate(UsageModelQuotaCapacityEstimate x) { return x.isCalibrated; });
                string baseDomKey = baseTopCal != null ? baseTopCal.modelKey : (recentPool.Count > 0 ? recentPool[recentPool.Count - 1].dominantModelKey : null);
                string baseDomName = baseTopCal != null ? baseTopCal.modelName : (recentPool.Count > 0 ? recentPool[recentPool.Count - 1].dominantModel : null);

                List<WeeklyPointEvalItem> evalPts = new List<WeeklyPointEvalItem>(sorted.Count);
                int runningCycleIndex = 0;
                for (int i = 0; i < sorted.Count; i++)
                {
                    UsageDailyWeeklyQuotaRecord rec = sorted[i];
                    UsageDailyWeeklyQuotaRecord prev = i > 0 ? sorted[i - 1] : null;
                    bool scheduleNewCycle = prev != null && prev.resetsAtMs.HasValue && rec.resetsAtMs.HasValue &&
                        Math.Abs(rec.resetsAtMs.Value - prev.resetsAtMs.Value) > 24L * 3600L * 1000L;
                    bool quotaRefilled = prev != null && !scheduleNewCycle && IsSameScheduleQuotaRefill(prev, rec);
                    bool isNewCycle = scheduleNewCycle || quotaRefilled;
                    if (i > 0 && isNewCycle) runningCycleIndex++;

                    string margName = rec.dominantModel;
                    string margKey = rec.dominantModelKey;
                    double? margShare = rec.dominantModelShare;
                    List<UsageQuotaModelSlice> recSlices = rec.EffectiveModelSlices();
                    if (prev != null && !isNewCycle && (rec.usedPercent - prev.usedPercent) >= 1.5 && recSlices.Count > 0)
                    {
                        List<UsageQuotaModelSlice> prevSlices = prev.EffectiveModelSlices();
                        Dictionary<string, double> pMap = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
                        for (int j = 0; j < prevSlices.Count; j++) pMap[prevSlices[j].modelKey] = prevSlices[j].usedCostUSD;
                        string bestK = null, bestN = null;
                        double bestDC = 0.0, totDC = 0.0;
                        for (int j = 0; j < recSlices.Count; j++)
                        {
                            double pv;
                            double dc = Math.Max(0.0, recSlices[j].usedCostUSD - (pMap.TryGetValue(recSlices[j].modelKey, out pv) ? pv : 0.0));
                            totDC += dc;
                            if (dc > bestDC) { bestDC = dc; bestK = recSlices[j].modelKey; bestN = recSlices[j].modelName; }
                        }
                        if (totDC > 0.01 && !string.IsNullOrEmpty(bestK))
                        {
                            margKey = bestK;
                            margName = string.IsNullOrEmpty(bestN) ? bestK : bestN;
                            margShare = Math.Max(0.0, Math.Min(1.0, Math.Round(bestDC / totDC, 2)));
                        }
                    }

                    double? ec = null, et = null;
                    double cov = 0.0;
                    bool mismatch = false;
                    if (hasCalibratedPriorModels)
                    {
                        EvaluateRecordEfficiency(rec, priorCapMap, rawFallbackBaseCost, rawFallbackBaseTokD, distinctModels.Count <= 1, out ec, out et, out cov);
                        mismatch = (!ec.HasValue) && recSlices.Count > 0;
                    }
                    else if (distinctModels.Count == 0)
                    {
                        ec = (rawFallbackBaseCost.HasValue && rawFallbackBaseCost.Value > 0) ? (double?)(rec.estimatedFullCostUSD / rawFallbackBaseCost.Value) : null;
                        et = (rawFallbackBaseTokD.HasValue && rawFallbackBaseTokD.Value > 0) ? (double?)((double)rec.estimatedFullTokens / rawFallbackBaseTokD.Value) : ec;
                        cov = ec.HasValue ? 1.0 : 0.0;
                        mismatch = false;
                    }
                    else
                    {
                        EvaluateRecordEfficiency(rec, liveCapMap, rec.estimatedFullCostUSD, (double)rec.estimatedFullTokens, false, out ec, out et, out cov);
                        if (hasReliableBaseline) cov = 0.0;
                        mismatch = hasReliableBaseline && recSlices.Count > 0;
                    }

                    WeeklyPointEvalItem prevEval = evalPts.Count > 0 ? evalPts[evalPts.Count - 1] : null;
                    double? dBaseC = ec.HasValue ? PercentChange(ec.Value, 1.0) : null;
                    double? dPrevC = (ec.HasValue && prevEval != null && prevEval.EtaCost.HasValue)
                        ? PercentChange(ec.Value, prevEval.EtaCost)
                        : ((distinctModels.Count == 0 && prev != null) ? PercentChange(rec.estimatedFullCostUSD, prev.estimatedFullCostUSD) : null);
                    double? dBaseT = et.HasValue ? PercentChange(et.Value, 1.0) : null;
                    double? dPrevT = (et.HasValue && prevEval != null && prevEval.EtaTok.HasValue)
                        ? PercentChange(et.Value, prevEval.EtaTok)
                        : ((distinctModels.Count == 0 && prev != null) ? PercentChange((double)rec.estimatedFullTokens, (double)prev.estimatedFullTokens) : null);

                    evalPts.Add(new WeeklyPointEvalItem
                    {
                        Record = rec,
                        IsNewCycle = isNewCycle,
                        IsQuotaRefill = quotaRefilled,
                        CycleIndex = runningCycleIndex,
                        IsModelMixMismatch = mismatch,
                        EtaCost = ec,
                        EtaTok = et,
                        Coverage = cov,
                        MarginalName = margName,
                        MarginalKey = margKey,
                        MarginalShare = margShare,
                        DeltaPrevCost = dPrevC,
                        DeltaBaseCost = dBaseC,
                        DeltaPrevTok = dPrevT,
                        DeltaBaseTok = dBaseT
                    });
                }

                WeeklyPointEvalItem latestPt = evalPts[evalPts.Count - 1];
                bool latestComparable = hasReliableBaseline && ((hasCalibratedPriorModels && latestPt.EtaCost.HasValue) || distinctModels.Count == 0);
                bool isModelMixShift = hasReliableBaseline && !latestComparable && distinctModels.Count > 0;
                bool baselineMatchedSameModel = hasReliableBaseline && latestComparable && distinctModels.Count > 0;

                UsageModelQuotaCapacityEstimate chosenRef = null;
                string[] refCands = new string[] { latestPt.MarginalKey, latest.dominantModelKey, baseDomKey };
                for (int cIdx = 0; cIdx < refCands.Length && chosenRef == null; cIdx++)
                {
                    string ck = refCands[cIdx];
                    if (string.IsNullOrEmpty(ck)) continue;
                    chosenRef = allCalibrated.FirstOrDefault(delegate(UsageModelQuotaCapacityEstimate x) { return string.Equals(x.modelKey, ck, StringComparison.OrdinalIgnoreCase); });
                    if (chosenRef == null)
                    {
                        chosenRef = baselineCaps.FirstOrDefault(delegate(UsageModelQuotaCapacityEstimate x) { return x.isCalibrated && string.Equals(x.modelKey, ck, StringComparison.OrdinalIgnoreCase); });
                    }
                }
                if (chosenRef == null)
                {
                    chosenRef = allCalibrated.Count > 0 ? allCalibrated[0] : baselineCaps.FirstOrDefault(delegate(UsageModelQuotaCapacityEstimate x) { return x.isCalibrated; });
                }

                bool isMultiPool = distinctModels.Count >= 2 && chosenRef != null;
                UsageModelQuotaCapacityEstimate refPriorCap = null;
                if (chosenRef != null)
                {
                    refPriorCap = baselineCaps.FirstOrDefault(delegate(UsageModelQuotaCapacityEstimate x)
                    {
                        return x.isCalibrated && string.Equals(x.modelKey, chosenRef.modelKey, StringComparison.OrdinalIgnoreCase);
                    });
                }

                double? summaryBaseCost = isMultiPool
                    ? (refPriorCap != null ? (double?)refPriorCap.estimatedFullCostUSD : (chosenRef != null ? (double?)chosenRef.estimatedFullCostUSD : null))
                    : (refPriorCap != null ? (double?)refPriorCap.estimatedFullCostUSD : rawFallbackBaseCost);
                long? summaryBaseTok = isMultiPool
                    ? (refPriorCap != null ? (long?)refPriorCap.estimatedFullTokens : (chosenRef != null ? (long?)chosenRef.estimatedFullTokens : null))
                    : (refPriorCap != null ? (long?)refPriorCap.estimatedFullTokens : (rawFallbackBaseTokD.HasValue ? (long?)((long)Math.Round(rawFallbackBaseTokD.Value)) : null));

                double summaryLatestCost = (isMultiPool && latestPt.EtaCost.HasValue && summaryBaseCost.HasValue && summaryBaseCost.Value > 0)
                    ? Math.Round(latestPt.EtaCost.Value * summaryBaseCost.Value, 4)
                    : Math.Round(latest.estimatedFullCostUSD, 4);
                long summaryLatestTok = (isMultiPool && latestPt.EtaTok.HasValue && summaryBaseTok.HasValue && summaryBaseTok.Value > 0)
                    ? (long)Math.Round(latestPt.EtaTok.Value * (double)summaryBaseTok.Value)
                    : latest.estimatedFullTokens;

                double? vsPrevCycleCost = null;
                double? vsPrevCycleTok = null;
                if (latestPt.CycleIndex >= 1 && evalPts.Count > 1)
                {
                    int targetPrevIdx = latestPt.CycleIndex - 1;
                    WeeklyPointEvalItem bestPrev = null;
                    for (int i = 0; i < evalPts.Count - 1; i++)
                    {
                        WeeklyPointEvalItem cand = evalPts[i];
                        if (cand.CycleIndex != targetPrevIdx) continue;
                        if (cand.Record.IsLowConfidence || !cand.EtaCost.HasValue) continue;
                        if (bestPrev == null || cand.Record.usedPercent > bestPrev.Record.usedPercent) bestPrev = cand;
                    }
                    if (bestPrev != null && latestPt.EtaCost.HasValue && bestPrev.EtaCost.HasValue)
                    {
                        vsPrevCycleCost = PercentChange(latestPt.EtaCost.Value, bestPrev.EtaCost.Value);
                        vsPrevCycleTok = (latestPt.EtaTok.HasValue && bestPrev.EtaTok.HasValue)
                            ? PercentChange(latestPt.EtaTok.Value, bestPrev.EtaTok.Value)
                            : vsPrevCycleCost;
                    }
                }

                List<object> ptDtos = new List<object>(evalPts.Count);
                for (int i = 0; i < evalPts.Count; i++)
                {
                    WeeklyPointEvalItem ep = evalPts[i];
                    UsageDailyWeeklyQuotaRecord rec = ep.Record;
                    ptDtos.Add(new
                    {
                        dateKey = rec.dateKey,
                        dateLabel = rec.DateLabel,
                        estimatedFullTokens = rec.estimatedFullTokens,
                        estimatedFullCostUSD = Math.Round(rec.estimatedFullCostUSD, 4),
                        usedTokens = rec.usedTokens,
                        usedCostUSD = Math.Round(rec.usedCostUSD, 4),
                        usedPercent = rec.usedPercent,
                        remainingPercent = rec.remainingPercent,
                        requestCount = rec.requestCount,
                        resetsAtMs = rec.resetsAtMs,
                        planLabel = rec.planLabel,
                        hasFallbackPricing = rec.hasFallbackPricing,
                        isLowConfidence = rec.IsLowConfidence,
                        roundingUncertaintyPct = rec.RoundingUncertaintyPct,
                        sampleSource = rec.sampleSource,
                        isNewCycle = ep.IsNewCycle,
                        isQuotaRefill = ep.IsQuotaRefill,
                        dominantModel = rec.dominantModel,
                        dominantModelKey = rec.dominantModelKey,
                        dominantModelShare = rec.dominantModelShare,
                        modelSlices = rec.EffectiveModelSlices().ToArray(),
                        marginalModelName = ep.MarginalName,
                        marginalModelKey = ep.MarginalKey,
                        marginalModelShare = ep.MarginalShare,
                        costEfficiencyRatio = ep.EtaCost.HasValue ? (double?)Math.Round(ep.EtaCost.Value, 6) : null,
                        tokenEfficiencyRatio = ep.EtaTok.HasValue ? (double?)Math.Round(ep.EtaTok.Value, 6) : null,
                        calibratedCoverage = Math.Round(ep.Coverage, 4),
                        isModelMixMismatch = ep.IsModelMixMismatch,
                        deltaVsPreviousCostPct = ep.DeltaPrevCost,
                        deltaVsBaselineCostPct = ep.DeltaBaseCost,
                        deltaVsPreviousTokensPct = ep.DeltaPrevTok,
                        deltaVsBaselineTokensPct = ep.DeltaBaseTok
                    });
                }

                double? vsBaseCost = latestComparable ? latestPt.DeltaBaseCost : null;
                double? vsBaseTok = latestComparable ? latestPt.DeltaBaseTok : null;

                string status;
                if (sorted.Count < 2) status = "collecting";
                else if (latest.IsLowConfidence) status = "lowConfidence";
                else if (latest.hasFallbackPricing) status = "unverifiedPricing";
                else if (!hasReliableBaseline) status = "lowConfidence";
                else if (isModelMixShift) status = "modelMixShift";
                else if (vsBaseCost.HasValue && vsBaseCost.Value <= -15.0) status = "cut";
                else if (vsBaseCost.HasValue && vsBaseCost.Value >= 15.0) status = "raised";
                else status = "stable";

                string resolvedKey, resolvedTitle;
                ResolveWeeklySeriesKeyAndTitle(appId, latest.modelGroupLabel, out resolvedKey, out resolvedTitle);
                seriesDtos.Add(new
                {
                    id = key,
                    appId = appId,
                    title = resolvedTitle,
                    modelGroupLabel = latest.modelGroupLabel,
                    status = status,
                    baselineCostUSD = summaryBaseCost.HasValue ? (double?)Math.Round(summaryBaseCost.Value, 4) : null,
                    baselineTokens = summaryBaseTok,
                    latestCostUSD = summaryLatestCost,
                    latestTokens = summaryLatestTok,
                    vsPreviousDayCostPct = latestPt.DeltaPrevCost,
                    vsBaselineCostPct = vsBaseCost,
                    vsPreviousCycleCostPct = vsPrevCycleCost,
                    vsPreviousDayTokensPct = latestPt.DeltaPrevTok,
                    vsBaselineTokensPct = vsBaseTok,
                    vsPreviousCycleTokensPct = vsPrevCycleTok,
                    baselineDominantModel = chosenRef != null ? chosenRef.modelName : baseDomName,
                    baselineDominantModelKey = chosenRef != null ? chosenRef.modelKey : baseDomKey,
                    latestDominantModel = !string.IsNullOrEmpty(latestPt.MarginalName) ? latestPt.MarginalName : latest.dominantModel,
                    latestDominantModelKey = !string.IsNullOrEmpty(latestPt.MarginalKey) ? latestPt.MarginalKey : latest.dominantModelKey,
                    latestDominantModelShare = latestPt.MarginalShare.HasValue ? latestPt.MarginalShare : latest.dominantModelShare,
                    baselineMatchedSameModel = baselineMatchedSameModel,
                    isMultiModelPool = isMultiPool,
                    distinctModelCount = distinctModels.Count,
                    defaultReferenceModelKey = chosenRef != null ? chosenRef.modelKey : null,
                    defaultReferenceModelName = chosenRef != null ? chosenRef.modelName : null,
                    modelCapacities = liveCaps.ToArray(),
                    baselineModelCapacities = baselineCaps.ToArray(),
                    points = ptDtos.ToArray()
                });
            }
            return seriesDtos.ToArray();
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

            // 2. 验证模型定价匹配、新模型同档位降级、长上下文/Fast 倍率与三层合并
            List<UsagePriceRule> defaults = UsagePricingCatalog.CreateDefaults();
            double cost = UsagePricingCatalog.EstimateCostUSD("gpt-6.2-astra", 20000, 10000, 0, 500, defaults);
            double expected = (20000 * 8.00 + 10000 * 0.40 + 500 * 40.0) / 1000000.0;
            if (Math.Abs(cost - expected) > 0.000001)
            {
                throw new Exception("UsageBillingEngine gpt-6.2-astra 费用计算自测失败");
            }
            UsagePriceResolution r63 = UsagePricingCatalog.Resolve("gpt-6.3-astra", defaults);
            if (r63.MatchKind != "exact" || Math.Abs(r63.Rule.inputPerMillion - 8.00) > 1e-6)
            {
                throw new Exception("UsageBillingEngine gpt-6.3-astra 精确匹配自测失败");
            }
            UsagePriceResolution rFuture = UsagePricingCatalog.Resolve("gpt-6.4-astra", defaults);
            if (rFuture.MatchKind != "tierFallback" || rFuture.Rule.id != "gpt-6.3-astra")
            {
                throw new Exception("UsageBillingEngine 未来模型同档位最新代降级自测失败");
            }
            double longCtxCost = UsagePricingCatalog.EstimateCostUSD("gpt-6.3-astra", 100000, 200000, 0, 1000, defaults);
            double longCtxExp = (100000 * 16.00 + 200000 * 0.80 + 1000 * 60.0) / 1000000.0;
            if (Math.Abs(longCtxCost - longCtxExp) > 0.000001)
            {
                throw new Exception("UsageBillingEngine 长上下文阶梯价自测失败");
            }
            if (UsageBillingSanitizer.FormatCodexPlan("prolite") != "ChatGPT Pro Lite")
            {
                throw new Exception("UsageBillingEngine prolite 计划名格式化自测失败");
            }
            string sampleOR = "{\"data\":[{\"id\":\"openai/gpt-6.4-astra\",\"name\":\"OpenAI: GPT-6.4 Astra\",\"pricing\":{\"prompt\":\"0.000009\",\"completion\":\"0.000045\",\"input_cache_read\":\"0.00000045\"}},{\"id\":\"openai/gpt-6.4-astra:batch\",\"name\":\"Batch\",\"pricing\":{\"prompt\":\"0.000004\",\"completion\":\"0.00002\"}}]}";
            List<UsagePriceRule> parsedOR = UsagePricingCatalog.ParseOpenRouterModelsJson(sampleOR);
            if (parsedOR == null || parsedOR.Count != 1 || parsedOR[0].id != "gpt-6.4-astra" || Math.Abs(parsedOR[0].inputPerMillion - 9.0) > 1e-6)
            {
                throw new Exception("UsageBillingEngine OpenRouter 公开价目解析自测失败");
            }
            List<UsagePriceRule> legacySaved = new List<UsagePriceRule>
            {
                new UsagePriceRule { id = "gpt-5.4", displayName = "GPT-5.4", provider = "OpenAI", inputPerMillion = 2.00, cachedInputPerMillion = 0.20, cacheWritePerMillion = 0, outputPerMillion = 14.00, isCustom = false },
                new UsagePriceRule { id = "gpt-5", displayName = "GPT-5", provider = "OpenAI", inputPerMillion = 3.33, cachedInputPerMillion = 0.33, cacheWritePerMillion = 0, outputPerMillion = 11.00, isCustom = false }
            };
            List<UsagePriceRule> extracted = UsagePricingCatalog.ExtractUserOverrides(legacySaved, defaults);
            if (extracted.Count != 1 || extracted[0].id != "gpt-5" || !extracted[0].isUserOverride)
            {
                throw new Exception("UsageBillingEngine 旧版 usage-pricing.json 迁移自测失败");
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

            // 4. 验证新版 Gemini 无 "4" 精确匹配、每日预估周额度合并、模型切换防误报与削减检测
            UsagePriceResolution rNeon = UsagePricingCatalog.Resolve("Gemini Neon (XHigh)", defaults);
            if (rNeon.MatchKind != "exact" || rNeon.Rule.id != "gemini-neon" || Math.Abs(rNeon.Rule.inputPerMillion - 3.00) > 1e-6)
            {
                throw new Exception("UsageBillingEngine Gemini Neon 精确匹配自测失败");
            }
            List<UsageDailyWeeklyQuotaRecord> dailySample = new List<UsageDailyWeeklyQuotaRecord>
            {
                new UsageDailyWeeklyQuotaRecord { dateKey = "2026-12-20", appID = "codex", seriesKey = "codex::weekly", windowLabel = "周限额", estimatedFullTokens = 400000000, estimatedFullCostUSD = 800, usedTokens = 120000000, usedCostUSD = 240, usedPercent = 30, remainingPercent = 70, requestCount = 80, resetsAtMs = 1798000000000L, sampleSource = "live", recordedAtMs = 1797800000000L, dominantModel = "GPT-6.3 Astra", dominantModelKey = "gpt-6.3-astra", dominantModelShare = 1.0 },
                new UsageDailyWeeklyQuotaRecord { dateKey = "2026-12-21", appID = "codex", seriesKey = "codex::weekly", windowLabel = "周限额", estimatedFullTokens = 410000000, estimatedFullCostUSD = 820, usedTokens = 205000000, usedCostUSD = 410, usedPercent = 50, remainingPercent = 50, requestCount = 120, resetsAtMs = 1798000000000L, sampleSource = "live", recordedAtMs = 1797886400000L, dominantModel = "GPT-6.3 Astra", dominantModelKey = "gpt-6.3-astra", dominantModelShare = 1.0 },
                new UsageDailyWeeklyQuotaRecord { dateKey = "2026-12-27", appID = "codex", seriesKey = "codex::weekly", windowLabel = "周限额", estimatedFullTokens = 260000000, estimatedFullCostUSD = 520, usedTokens = 78000000, usedCostUSD = 156, usedPercent = 30, remainingPercent = 70, requestCount = 60, resetsAtMs = 1798604800000L, sampleSource = "live", recordedAtMs = 1798400000000L, dominantModel = "GPT-6.3 Astra", dominantModelKey = "gpt-6.3-astra", dominantModelShare = 1.0 }
            };
            object[] seriesOut = BuildWeeklyQuotaSeriesDtos(dailySample, "codex");
            if (seriesOut.Length != 1)
            {
                throw new Exception("UsageBillingEngine 每日预估周额度序列构建失败");
            }
            List<UsageDailyWeeklyQuotaRecord> mixShiftSample = new List<UsageDailyWeeklyQuotaRecord>
            {
                new UsageDailyWeeklyQuotaRecord { dateKey = "2026-12-23", appID = "antigravity", seriesKey = "antigravity::gemini", windowLabel = "Gemini 模型 · 周限额", modelGroupLabel = "Gemini 模型", estimatedFullTokens = 1200000000, estimatedFullCostUSD = 800, usedTokens = 540000000, usedCostUSD = 360, usedPercent = 45, remainingPercent = 55, requestCount = 200, resetsAtMs = 1798161231000L, sampleSource = "backfill", recordedAtMs = 1798030341744L, dominantModel = "Gemini Carbon", dominantModelKey = "gemini-carbon", dominantModelShare = 0.75 },
                new UsageDailyWeeklyQuotaRecord { dateKey = "2026-12-27", appID = "antigravity", seriesKey = "antigravity::gemini", windowLabel = "Gemini 模型 · 周限额", modelGroupLabel = "Gemini 模型", estimatedFullTokens = 5000000000, estimatedFullCostUSD = 1860, usedTokens = 525000000, usedCostUSD = 195, usedPercent = 10.5, remainingPercent = 89.5, requestCount = 1500, resetsAtMs = 1798766031000L, sampleSource = "live", recordedAtMs = 1798360958034L, dominantModel = "Gemini Neon", dominantModelKey = "gemini-neon", dominantModelShare = 0.89 }
            };
            object[] mixOut = BuildWeeklyQuotaSeriesDtos(mixShiftSample, "antigravity");
            string mixJson = new JavaScriptSerializer().Serialize(mixOut);
            if (mixJson.IndexOf("\"status\":\"modelMixShift\"", StringComparison.Ordinal) < 0)
            {
                throw new Exception("UsageBillingEngine 模型切换防误报自测失败");
            }

            // 5. 验证共用池多模型独立容量解算（Neon -> Carbon 混用回切不误报削减，真实同池缩水仍准确检出 cut）
            List<UsageDailyWeeklyQuotaRecord> multiPoolSample = new List<UsageDailyWeeklyQuotaRecord>
            {
                new UsageDailyWeeklyQuotaRecord
                {
                    dateKey = "2026-12-24", appID = "antigravity", seriesKey = "antigravity::gemini", windowLabel = "Gemini 模型 · 周限额", modelGroupLabel = "Gemini 模型",
                    estimatedFullTokens = 1300000000L, estimatedFullCostUSD = 750.0, usedTokens = 520000000L, usedCostUSD = 300.0, usedPercent = 40.0, remainingPercent = 60.0,
                    requestCount = 600, resetsAtMs = 1798161231000L, sampleSource = "backfill", recordedAtMs = 1798102871768L,
                    dominantModel = "Gemini Carbon", dominantModelKey = "gemini-carbon", dominantModelShare = 1.0,
                    modelSlices = new UsageQuotaModelSlice[] { new UsageQuotaModelSlice { modelKey = "gemini-carbon", modelName = "Gemini Carbon", usedTokens = 520000000L, usedCostUSD = 300.0, requestCount = 600, share = 1.0 } }
                },
                new UsageDailyWeeklyQuotaRecord
                {
                    dateKey = "2026-12-27", appID = "antigravity", seriesKey = "antigravity::gemini", windowLabel = "Gemini 模型 · 周限额", modelGroupLabel = "Gemini 模型",
                    estimatedFullTokens = 5560000000L, estimatedFullCostUSD = 1941.5, usedTokens = 722800000L, usedCostUSD = 252.4, usedPercent = 13.0, remainingPercent = 87.0,
                    requestCount = 2800, resetsAtMs = 1798766031000L, sampleSource = "live", recordedAtMs = 1798382322840L,
                    dominantModel = "Gemini Neon", dominantModelKey = "gemini-neon", dominantModelShare = 0.91,
                    modelSlices = new UsageQuotaModelSlice[]
                    {
                        new UsageQuotaModelSlice { modelKey = "gemini-neon", modelName = "Gemini Neon", usedTokens = 677000000L, usedCostUSD = 229.0, requestCount = 2600, share = 0.9073 },
                        new UsageQuotaModelSlice { modelKey = "gemini-carbon", modelName = "Gemini Carbon", usedTokens = 45800000L, usedCostUSD = 23.4, requestCount = 200, share = 0.0927 }
                    }
                },
                new UsageDailyWeeklyQuotaRecord
                {
                    dateKey = "2026-12-28", appID = "antigravity", seriesKey = "antigravity::gemini", windowLabel = "Gemini 模型 · 周限额", modelGroupLabel = "Gemini 模型",
                    estimatedFullTokens = 3180000000L, estimatedFullCostUSD = 1303.1, usedTokens = 1033500000L, usedCostUSD = 423.5, usedPercent = 32.5, remainingPercent = 67.5,
                    requestCount = 4100, resetsAtMs = 1798766031000L, sampleSource = "live", recordedAtMs = 1798460504852L,
                    dominantModel = "Gemini Neon", dominantModelKey = "gemini-neon", dominantModelShare = 0.63,
                    modelSlices = new UsageQuotaModelSlice[]
                    {
                        new UsageQuotaModelSlice { modelKey = "gemini-neon", modelName = "Gemini Neon", usedTokens = 786000000L, usedCostUSD = 266.0, requestCount = 3000, share = 0.6281 },
                        new UsageQuotaModelSlice { modelKey = "gemini-carbon", modelName = "Gemini Carbon", usedTokens = 247500000L, usedCostUSD = 157.5, requestCount = 1100, share = 0.3719 }
                    }
                }
            };
            object[] multiStableOut = BuildWeeklyQuotaSeriesDtos(multiPoolSample, "antigravity");
            string multiStableJson = new JavaScriptSerializer().Serialize(multiStableOut);
            if (multiStableJson.IndexOf("\"status\":\"stable\"", StringComparison.Ordinal) < 0 ||
                multiStableJson.IndexOf("\"isMultiModelPool\":true", StringComparison.Ordinal) < 0)
            {
                throw new Exception("UsageBillingEngine 多模型共用池混用归一化稳定自测失败");
            }
        }
    }
}
