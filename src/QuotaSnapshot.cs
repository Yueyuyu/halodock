using System;

namespace CodexQuotaOverlay
{
    internal sealed class CodexQuotaWindow
    {
        public string Label { get; private set; }
        public string ShortTag { get; private set; }
        public int WindowDurationMins { get; private set; }
        public int RemainingPercent { get; private set; }
        public DateTimeOffset ResetsAtUtc { get; private set; }

        public CodexQuotaWindow(
            string label,
            string shortTag,
            int windowDurationMins,
            int remainingPercent,
            DateTimeOffset resetsAtUtc)
        {
            Label = label ?? string.Empty;
            ShortTag = shortTag ?? string.Empty;
            WindowDurationMins = windowDurationMins;
            RemainingPercent = remainingPercent;
            ResetsAtUtc = resetsAtUtc;
        }
    }

    internal sealed class QuotaSnapshot
    {
        public int RemainingPercent { get; private set; }
        public double UsedPercent { get; private set; }
        public int WindowDurationMins { get; private set; }
        public DateTimeOffset ResetsAtUtc { get; private set; }
        public string LimitId { get; private set; }
        public string LimitName { get; private set; }
        public CodexQuotaWindow[] Windows { get; private set; }

        public QuotaSnapshot(
            int remainingPercent,
            double usedPercent,
            int windowDurationMins,
            DateTimeOffset resetsAtUtc,
            string limitId,
            string limitName,
            CodexQuotaWindow[] windows = null)
        {
            RemainingPercent = remainingPercent;
            UsedPercent = usedPercent;
            WindowDurationMins = windowDurationMins;
            ResetsAtUtc = resetsAtUtc;
            LimitId = limitId ?? string.Empty;
            LimitName = limitName ?? string.Empty;
            Windows = (windows != null && windows.Length > 0)
                ? windows
                : new CodexQuotaWindow[]
                {
                    new CodexQuotaWindow("周剩余额度", "周", windowDurationMins, remainingPercent, resetsAtUtc)
                };
        }
    }

    internal sealed class QuotaEventArgs : EventArgs
    {
        public QuotaSnapshot Snapshot { get; private set; }

        public QuotaEventArgs(QuotaSnapshot snapshot)
        {
            Snapshot = snapshot;
        }
    }

    internal sealed class StatusEventArgs : EventArgs
    {
        public string Status { get; private set; }

        public StatusEventArgs(string status)
        {
            Status = status ?? string.Empty;
        }
    }
}
