using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;

namespace CodexCompanion.PulseWebPreview
{
    /// <summary>
    /// 与 macOS NetworkHealthMonitor 对齐的 Windows 四层双链路只读网络诊断引擎：
    /// 本地网关 + 物理直连公网 + 本地 DNS + 代理/VPN 通道 + 智能归因 + 异常时间线 + 本地 JSONL 历史。
    /// </summary>
    internal sealed class PulseNetworkMonitor : IDisposable
    {
        private sealed class LayerWindow
        {
            private readonly Queue<bool> outcomes = new Queue<bool>();
            private readonly Queue<double> latencies = new Queue<double>();
            private const int MaxSamples = 10;
            private const int RecoveryStreak = 3;

            public void Clear()
            {
                outcomes.Clear();
                latencies.Clear();
            }

            public void Add(bool ok, double? latencyMs, double maxHealthyMs)
            {
                outcomes.Enqueue(ok);
                while (outcomes.Count > MaxSamples) outcomes.Dequeue();
                if (ok && latencyMs.HasValue)
                {
                    latencies.Enqueue(latencyMs.Value);
                    while (latencies.Count > MaxSamples) latencies.Dequeue();
                }
                if (outcomes.Count > RecoveryStreak)
                {
                    bool[] arr = outcomes.ToArray();
                    bool tailAllOk = true;
                    for (int i = arr.Length - RecoveryStreak; i < arr.Length; i++)
                    {
                        if (!arr[i]) { tailAllOk = false; break; }
                    }
                    bool hasOldFail = false;
                    for (int i = 0; i < arr.Length - RecoveryStreak; i++)
                    {
                        if (!arr[i]) { hasOldFail = true; break; }
                    }
                    if (tailAllOk && hasOldFail && (!latencyMs.HasValue || latencyMs.Value < maxHealthyMs))
                    {
                        outcomes.Clear();
                        for (int i = 0; i < RecoveryStreak; i++) outcomes.Enqueue(true);
                    }
                }
            }

            public int LossPercent
            {
                get
                {
                    if (outcomes.Count == 0) return 0;
                    int fail = 0;
                    foreach (bool ok in outcomes) if (!ok) fail++;
                    return (int)Math.Round(fail * 100.0 / outcomes.Count);
                }
            }

            public double? JitterMs
            {
                get
                {
                    if (latencies.Count < 2) return null;
                    double[] arr = latencies.ToArray();
                    double sum = 0;
                    for (int i = 1; i < arr.Length; i++) sum += Math.Abs(arr[i] - arr[i - 1]);
                    return Math.Round(sum / (arr.Length - 1), 1);
                }
            }
        }

        private sealed class IncidentItem
        {
            public string id;
            public long timestampMs;
            public string timeLabel;
            public string severity; // critical | warning | recovered | info
            public string title;
            public string detail;
        }

        private readonly object syncLock = new object();
        private readonly LayerWindow gatewayWindow = new LayerWindow();
        private readonly LayerWindow directWindow = new LayerWindow();
        private readonly LayerWindow dnsWindow = new LayerWindow();
        private readonly LayerWindow proxyWindow = new LayerWindow();
        private readonly List<double> directHistory = new List<double>();
        private readonly List<double> proxyHistory = new List<double>();
        private readonly List<IncidentItem> incidents = new List<IncidentItem>();
        private readonly JavaScriptSerializer json = new JavaScriptSerializer();
        private readonly string historyDir;

        private CancellationTokenSource loopCts;
        private int probeGeneration;
        private string lastInterfaceSig;
        private string lastProxySig;
        private bool networkEventsHooked;
        private bool probing;
        private bool enabled;
        private bool disposed;
        private string lastVerdictCode = "probing";
        private string resetNotice = "";
        private bool resetInProgress;
        private object currentSnapshot;

        internal event Action Updated;

        internal PulseNetworkMonitor(string historyDir = null)
        {
            this.historyDir = string.IsNullOrWhiteSpace(historyDir)
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "CodexQuotaOverlay", "network-history")
                : historyDir;
            currentSnapshot = BuildInitialSnapshot();
            HookNetworkEvents();
        }

        private void HookNetworkEvents()
        {
            if (networkEventsHooked) return;
            networkEventsHooked = true;
            try
            {
                NetworkChange.NetworkAddressChanged += OnSystemNetworkChanged;
                NetworkChange.NetworkAvailabilityChanged += OnSystemAvailabilityChanged;
            }
            catch
            {
            }
        }

        private void UnhookNetworkEvents()
        {
            if (!networkEventsHooked) return;
            networkEventsHooked = false;
            try
            {
                NetworkChange.NetworkAddressChanged -= OnSystemNetworkChanged;
                NetworkChange.NetworkAvailabilityChanged -= OnSystemAvailabilityChanged;
            }
            catch
            {
            }
        }

        private void OnSystemNetworkChanged(object sender, EventArgs e)
        {
            TriggerImmediatePreemptProbe();
        }

        private void OnSystemAvailabilityChanged(object sender, NetworkAvailabilityEventArgs e)
        {
            TriggerImmediatePreemptProbe();
        }

        private void TriggerImmediatePreemptProbe()
        {
            bool shouldRestart = false;
            lock (syncLock)
            {
                if (!disposed && enabled) shouldRestart = true;
            }
            if (shouldRestart)
            {
                StartLoop();
            }
        }

        internal string HistoryDirectory { get { return historyDir; } }

        internal object Snapshot
        {
            get
            {
                lock (syncLock)
                {
                    return currentSnapshot;
                }
            }
        }

        internal void SetEnabled(bool active)
        {
            lock (syncLock)
            {
                if (disposed) return;
                if (enabled == active) return;
                enabled = active;
                if (!active)
                {
                    CancelLoopLocked();
                    return;
                }
            }
            StartLoop();
        }

        internal void ProbeNow()
        {
            if (disposed) return;
            Task.Run(delegate { RunProbeOnce(true); });
        }

        internal void OpenHistoryFolder()
        {
            try
            {
                Directory.CreateDirectory(historyDir);
                Process.Start(new ProcessStartInfo("explorer.exe", "\"" + historyDir + "\"") { UseShellExecute = true });
            }
            catch
            {
            }
        }

        internal void TriggerOfflineReset(Action onStateChanged)
        {
            lock (syncLock)
            {
                if (disposed || resetInProgress) return;
                resetInProgress = true;
            }
            if (onStateChanged != null) onStateChanged();

            MessageBoxResult choice = MessageBox.Show(
                "将执行只读安全网络栈清理（刷新本机 DNS 缓存：ipconfig /flushdns），不会修改代理配置、防火墙或第三方软件。\n\n确认立即执行吗？",
                "HaloDock · 离线网络复位",
                MessageBoxButton.OKCancel,
                MessageBoxImage.Question);

            if (choice != MessageBoxResult.OK)
            {
                lock (syncLock)
                {
                    resetInProgress = false;
                    resetNotice = "已取消离线复位";
                    RebuildNoticeOnlyLocked();
                }
                if (onStateChanged != null) onStateChanged();
                return;
            }

            Task.Run(delegate
            {
                string outcome;
                try
                {
                    ProcessStartInfo psi = new ProcessStartInfo("ipconfig.exe", "/flushdns")
                    {
                        CreateNoWindow = true,
                        UseShellExecute = false,
                        RedirectStandardOutput = true,
                        RedirectStandardError = true
                    };
                    using (Process p = Process.Start(psi))
                    {
                        if (p != null && p.WaitForExit(8000) && p.ExitCode == 0)
                        {
                            outcome = "已刷新 Windows DNS 缓存，正在自动复测链路…";
                        }
                        else
                        {
                            outcome = "DNS 刷新未完成，请稍后重试或检查系统网络设置。";
                        }
                    }
                }
                catch
                {
                    outcome = "无法调用 ipconfig 刷新 DNS 缓存。";
                }

                lock (syncLock)
                {
                    resetInProgress = false;
                    resetNotice = outcome;
                    AddIncidentLocked("info", "执行离线网络复位", outcome);
                }
                RunProbeOnce();
                if (onStateChanged != null) onStateChanged();
            });
        }

        private void StartLoop()
        {
            CancellationToken token;
            lock (syncLock)
            {
                CancelLoopLocked();
                loopCts = new CancellationTokenSource();
                token = loopCts.Token;
            }

            Task.Run(async delegate
            {
                bool first = true;
                while (!token.IsCancellationRequested)
                {
                    RunProbeOnce(first);
                    first = false;
                    int waitSec = IsFastCadence() ? 2 : 5;
                    try
                    {
                        await Task.Delay(waitSec * 1000, token);
                    }
                    catch
                    {
                        break;
                    }
                }
            });
        }

        private bool IsFastCadence()
        {
            lock (syncLock)
            {
                return lastVerdictCode != "allHealthy" && lastVerdictCode != "probing";
            }
        }

        private void RunProbeOnce(bool preempt = false)
        {
            int gen;
            lock (syncLock)
            {
                if (disposed) return;
                if (probing && !preempt) return;
                probing = true;
                probeGeneration++;
                gen = probeGeneration;
            }

            try
            {
                // 1. 物理接口、网关、DNS、代理与 TUN 检测
                string ifaceName = null;
                string ifaceKind = "未连接";
                string localIP = null;
                string gatewayIP = null;
                List<string> dnsList = new List<string>();
                List<string> physicalNames = new List<string>();
                string tunAdapter = null;

                try
                {
                    NetworkInterface[] nics = NetworkInterface.GetAllNetworkInterfaces();
                    for (int i = 0; i < nics.Length; i++)
                    {
                        NetworkInterface nic = nics[i];
                        if (nic.OperationalStatus != OperationalStatus.Up) continue;
                        if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                        string descLower = ((nic.Description ?? "") + " " + (nic.Name ?? "")).ToLowerInvariant();
                        bool isVirtual =
                            descLower.IndexOf("tun", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("tap", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("wintun", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("clash", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("mihomo", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("wireguard", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("tailscale", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("vpn", StringComparison.Ordinal) >= 0 ||
                            nic.NetworkInterfaceType == NetworkInterfaceType.Tunnel;
                        if (isVirtual)
                        {
                            if (tunAdapter == null) tunAdapter = nic.Name;
                            continue;
                        }
                        if (descLower.IndexOf("virtualbox", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("vmware", StringComparison.Ordinal) >= 0 ||
                            descLower.IndexOf("hyper-v", StringComparison.Ordinal) >= 0)
                        {
                            continue;
                        }

                        IPInterfaceProperties props = nic.GetIPProperties();
                        string ipv4 = null;
                        foreach (UnicastIPAddressInformation ua in props.UnicastAddresses)
                        {
                            if (ua.Address.AddressFamily == AddressFamily.InterNetwork && !IPAddress.IsLoopback(ua.Address))
                            {
                                ipv4 = ua.Address.ToString();
                                break;
                            }
                        }
                        if (ipv4 == null) continue;
                        physicalNames.Add(nic.Name);

                        string gw = null;
                        foreach (GatewayIPAddressInformation g in props.GatewayAddresses)
                        {
                            if (g.Address.AddressFamily == AddressFamily.InterNetwork && !g.Address.Equals(IPAddress.Any))
                            {
                                gw = g.Address.ToString();
                                break;
                            }
                        }

                        if (ifaceName == null || (gatewayIP == null && gw != null))
                        {
                            ifaceName = nic.Name;
                            ifaceKind = nic.NetworkInterfaceType == NetworkInterfaceType.Wireless80211 ? "Wi-Fi" :
                                (nic.NetworkInterfaceType == NetworkInterfaceType.Ethernet ? "有线网" : "物理网卡");
                            localIP = ipv4;
                            gatewayIP = gw;
                            dnsList.Clear();
                            foreach (IPAddress d in props.DnsAddresses)
                            {
                                if (d.AddressFamily == AddressFamily.InterNetwork && dnsList.Count < 3) dnsList.Add(d.ToString());
                            }
                        }
                    }
                }
                catch
                {
                }

                // 2. 系统代理检测
                string proxyHost = null;
                int proxyPort = 0;
                try
                {
                    IWebProxy sysProxy = WebRequest.GetSystemWebProxy();
                    Uri testUri = new Uri("https://1.1.1.1/");
                    if (sysProxy != null && !sysProxy.IsBypassed(testUri))
                    {
                        Uri pUri = sysProxy.GetProxy(testUri);
                        if (pUri != null && !string.Equals(pUri.Host, "1.1.1.1", StringComparison.Ordinal))
                        {
                            proxyHost = pUri.Host;
                            proxyPort = pUri.Port;
                        }
                    }
                }
                catch
                {
                }

                bool hasSysProxy = !string.IsNullOrEmpty(proxyHost) && proxyPort > 0;
                bool hasTun = !string.IsNullOrEmpty(tunAdapter);
                string proxyMode = hasSysProxy && hasTun ? "系统代理 + TUN" : (hasSysProxy ? "系统代理" : (hasTun ? "虚拟网卡" : "直连模式"));
                string proxyEndpoint = hasSysProxy
                    ? (proxyHost + ":" + proxyPort.ToString(CultureInfo.InvariantCulture) + (hasTun ? " + TUN" : ""))
                    : (hasTun ? ("TUN (" + tunAdapter + ")") : "直连模式");

                // 3. 四层并发/串行低超时探测
                double? gwMs = null;
                bool gwOk = false;
                if (!string.IsNullOrEmpty(gatewayIP))
                {
                    gwMs = PingHost(gatewayIP, 800);
                    gwOk = gwMs.HasValue;
                }

                string directTarget = "223.5.5.5";
                double? directMs = TcpConnectLatency("223.5.5.5", 53, 1000);
                if (!directMs.HasValue)
                {
                    directMs = PingHost("223.5.5.5", 900);
                }
                if (!directMs.HasValue)
                {
                    directTarget = "119.29.29.29";
                    directMs = TcpConnectLatency("119.29.29.29", 53, 1000);
                }
                bool directOk = directMs.HasValue;

                double? dnsMs = ProbeDnsLatency("www.baidu.com", 1000);
                bool dnsOk = dnsMs.HasValue;

                bool proxyActive = hasSysProxy || hasTun;
                bool? proxyPortOk = null;
                double? proxyMs = null;
                bool? proxyOk = null;
                string proxyTarget = "—";
                if (hasSysProxy)
                {
                    proxyTarget = proxyHost + ":" + proxyPort.ToString(CultureInfo.InvariantCulture);
                    double? portMs = TcpConnectLatency(proxyHost, proxyPort, 800);
                    proxyPortOk = portMs.HasValue;
                    if (portMs.HasValue)
                    {
                        proxyMs = ProbeHttpViaSystemProxy("https://www.gstatic.com/generate_204", 1700);
                        proxyOk = proxyMs.HasValue;
                    }
                    else
                    {
                        proxyOk = false;
                    }
                }
                else if (hasTun)
                {
                    proxyTarget = "gstatic.com";
                    proxyMs = ProbeHttpViaSystemProxy("https://www.gstatic.com/generate_204", 1700);
                    proxyOk = proxyMs.HasValue;
                }

                // 4. 聚合与智能归因
                lock (syncLock)
                {
                    if (gen != probeGeneration) return;
                    string ifSig = (ifaceKind ?? "") + "|" + (ifaceName ?? "") + "|" + (gatewayIP ?? "");
                    string prxSig = (proxyMode ?? "") + "|" + (proxyEndpoint ?? "");
                    if (lastInterfaceSig != null && !string.Equals(lastInterfaceSig, ifSig, StringComparison.Ordinal))
                    {
                        gatewayWindow.Clear();
                        directWindow.Clear();
                        dnsWindow.Clear();
                        proxyWindow.Clear();
                    }
                    else if (lastProxySig != null && !string.Equals(lastProxySig, prxSig, StringComparison.Ordinal))
                    {
                        proxyWindow.Clear();
                    }
                    lastInterfaceSig = ifSig;
                    lastProxySig = prxSig;

                    if (!string.IsNullOrEmpty(gatewayIP)) gatewayWindow.Add(gwOk, gwMs, 50.0);
                    directWindow.Add(directOk, directMs, 180.0);
                    dnsWindow.Add(dnsOk, dnsMs, 300.0);
                    if (proxyActive) proxyWindow.Add(proxyOk == true, proxyMs, 650.0);

                    if (directMs.HasValue)
                    {
                        directHistory.Add(Math.Round(directMs.Value, 1));
                        if (directHistory.Count > 24) directHistory.RemoveAt(0);
                    }
                    if (proxyMs.HasValue)
                    {
                        proxyHistory.Add(Math.Round(proxyMs.Value, 1));
                        if (proxyHistory.Count > 24) proxyHistory.RemoveAt(0);
                    }

                    string gwStatus = string.IsNullOrEmpty(gatewayIP) ? "inactive" : (gwOk ? (gatewayWindow.LossPercent >= 20 ? "degraded" : "healthy") : (directOk ? "filtered" : "failed"));
                    string directStatus = directOk ? ((directMs.Value > 180 || directWindow.LossPercent >= 15) ? "degraded" : "healthy") : "failed";
                    string dnsStatus = dnsOk ? (dnsMs.Value > 300 ? "degraded" : "healthy") : "failed";
                    string proxyStatus = !proxyActive ? "inactive" : (proxyOk == true ? ((proxyMs.Value > 650 || proxyWindow.LossPercent >= 15) ? "degraded" : "healthy") : "failed");

                    string verdictCode;
                    string verdictHeadline;
                    string verdictDetail;
                    if (ifaceName == null || localIP == null)
                    {
                        verdictCode = "physicalDisconnected";
                        verdictHeadline = "物理网络未连接";
                        verdictDetail = "未检测到已启用的有线或 Wi-Fi 物理网卡。";
                    }
                    else if (!directOk && !gwOk)
                    {
                        verdictCode = "wifiOrLanIssue";
                        verdictHeadline = "局域网 / 网关不可达";
                        verdictDetail = "本地网关与公网直连均超时，请检查路由器或 Wi-Fi 连接。";
                    }
                    else if (!directOk)
                    {
                        verdictCode = "ispOrWanIssue";
                        verdictHeadline = "公网直连中断";
                        verdictDetail = "本地网关正常，但公网直连探测失败，可能是宽带侧或防火墙阻断。";
                    }
                    else if (!dnsOk)
                    {
                        verdictCode = "localDNSIssue";
                        verdictHeadline = "本地 DNS 解析异常";
                        verdictDetail = "直连 IP 正常但域名解析超时，可点击「离线复位」刷新本机 DNS 缓存。";
                    }
                    else if (hasSysProxy && proxyPortOk == false)
                    {
                        verdictCode = "proxyPortUnreachable";
                        verdictHeadline = "本地代理端口未响应";
                        verdictDetail = "系统代理指向 " + proxyTarget + "，但本地监听端口无法连接，请检查代理客户端是否已启动。";
                    }
                    else if (proxyActive && proxyOk == false)
                    {
                        verdictCode = "vpnIssue";
                        verdictHeadline = "代理 / VPN 通道超时";
                        verdictDetail = "物理直连正常（" + ((int)Math.Round(directMs.Value)).ToString(CultureInfo.InvariantCulture) + "ms），但代理通道探测失败，建议切换节点。";
                    }
                    else if (proxyStatus == "degraded")
                    {
                        verdictCode = "vpnSlow";
                        verdictHeadline = "代理通道延迟偏高";
                        verdictDetail = "物理直连正常，代理延迟 " + (proxyMs.HasValue ? ((int)Math.Round(proxyMs.Value)).ToString(CultureInfo.InvariantCulture) + "ms" : "波动") + "。";
                    }
                    else if (directStatus == "degraded")
                    {
                        verdictCode = "physicalJitter";
                        verdictHeadline = "物理链路轻微波动";
                        verdictDetail = "公网直连延迟偏高或存在丢包，已切换 2s 高频抓拍。";
                    }
                    else
                    {
                        verdictCode = "allHealthy";
                        verdictHeadline = proxyActive ? "双链路健康" : "物理直连健康";
                        verdictDetail = proxyActive
                            ? ("直连 " + ((int)Math.Round(directMs.Value)).ToString(CultureInfo.InvariantCulture) + "ms · 代理 " + (proxyMs.HasValue ? ((int)Math.Round(proxyMs.Value)).ToString(CultureInfo.InvariantCulture) + "ms" : "正常"))
                            : ("直连 " + ((int)Math.Round(directMs.Value)).ToString(CultureInfo.InvariantCulture) + "ms · 当前未启用系统代理");
                    }

                    if (verdictCode != lastVerdictCode)
                    {
                        if (verdictCode == "allHealthy" && lastVerdictCode != "probing")
                        {
                            AddIncidentLocked("recovered", "链路已恢复", verdictDetail);
                        }
                        else if (verdictCode != "allHealthy" && verdictCode != "probing")
                        {
                            string sev = (verdictCode == "vpnSlow" || verdictCode == "physicalJitter") ? "warning" : "critical";
                            AddIncidentLocked(sev, verdictHeadline, verdictDetail);
                        }
                        lastVerdictCode = verdictCode;
                    }

                    bool fastCadence = verdictCode != "allHealthy" && verdictCode != "probing";
                    string checkedAt = DateTime.Now.ToString("HH:mm:ss");
                    string ifaceSub = ifaceName != null
                        ? (ifaceKind + " (" + ifaceName + ")" + (physicalNames.Count > 1 ? " · 多网卡" : ""))
                        : "无可用物理接口";
                    string ifaceMeta = string.Join(" · ", new string[] {
                        localIP != null ? ("本机 " + localIP) : null,
                        gatewayIP != null ? ("网关 " + gatewayIP) : null
                    }.Where(delegate(string s) { return !string.IsNullOrEmpty(s); }).ToArray());

                    currentSnapshot = new
                    {
                        ok = directOk,
                        latencyLabel = directMs.HasValue ? (((int)Math.Round(directMs.Value)).ToString(CultureInfo.InvariantCulture) + " ms") : "超时",
                        proxyLatencyLabel = proxyMs.HasValue ? (((int)Math.Round(proxyMs.Value)).ToString(CultureInfo.InvariantCulture) + " ms") : (proxyActive ? "超时" : "未启用"),
                        summary = verdictDetail,
                        verdictCode = verdictCode,
                        verdictHeadline = verdictHeadline,
                        verdictDetail = verdictDetail,
                        physicalStatus = directStatus,
                        proxyStatus = proxyStatus,
                        isFastCadence = fastCadence,
                        pollingIntervalSeconds = fastCadence ? 2 : 5,
                        directMs = directMs.HasValue ? (double?)Math.Round(directMs.Value, 1) : null,
                        proxyMs = proxyMs.HasValue ? (double?)Math.Round(proxyMs.Value, 1) : null,
                        proxyConfigured = proxyActive,
                        proxyMode = proxyMode,
                        proxySummary = proxyEndpoint,
                        interfaceSubtitle = ifaceSub,
                        interfaceDetail = string.IsNullOrEmpty(ifaceMeta) ? "—" : ifaceMeta,
                        dnsSummary = dnsList.Count > 0 ? ("DNS: " + string.Join(", ", dnsList.Take(2).ToArray())) : "未读取到 DNS",
                        checkedAt = checkedAt,
                        resetInProgress = resetInProgress,
                        resetNotice = resetNotice,
                        gateway = new { status = gwStatus, label = StatusLabel(gwStatus), latencyMs = gwMs.HasValue ? (double?)Math.Round(gwMs.Value, 1) : null, lossPercent = gatewayWindow.LossPercent, targetLabel = gatewayIP ?? "—" },
                        directPublic = new { status = directStatus, label = StatusLabel(directStatus), latencyMs = directMs.HasValue ? (double?)Math.Round(directMs.Value, 1) : null, lossPercent = directWindow.LossPercent, targetLabel = directTarget },
                        localDNS = new { status = dnsStatus, label = StatusLabel(dnsStatus), latencyMs = dnsMs.HasValue ? (double?)Math.Round(dnsMs.Value, 1) : null, lossPercent = dnsWindow.LossPercent, targetLabel = "系统 DNS" },
                        proxyChannel = new { status = proxyStatus, label = StatusLabel(proxyStatus), latencyMs = proxyMs.HasValue ? (double?)Math.Round(proxyMs.Value, 1) : null, lossPercent = proxyWindow.LossPercent, targetLabel = proxyTarget },
                        historyMs = directHistory.ToArray(),
                        directHistoryMs = directHistory.ToArray(),
                        proxyHistoryMs = proxyHistory.ToArray(),
                        incidents = incidents.Take(12).ToArray()
                    };

                    AppendDailyHistoryLocked(verdictCode, directMs, proxyMs);
                }
            }
            catch
            {
            }
            finally
            {
                bool isCurrentGen = false;
                lock (syncLock)
                {
                    if (gen == probeGeneration)
                    {
                        probing = false;
                        isCurrentGen = true;
                    }
                }
                Action cb = Updated;
                if (isCurrentGen && cb != null && !disposed) cb();
            }
        }

        private void RebuildNoticeOnlyLocked()
        {
            // 在取消复位后立即把当前 notice 反映给 UI（下一次探测也会刷新）
            Dictionary<string, object> dict = json.Deserialize<Dictionary<string, object>>(json.Serialize(currentSnapshot));
            if (dict != null)
            {
                dict["resetInProgress"] = resetInProgress;
                dict["resetNotice"] = resetNotice;
                currentSnapshot = dict;
            }
        }

        private void AddIncidentLocked(string severity, string title, string detail)
        {
            incidents.Insert(0, new IncidentItem
            {
                id = Guid.NewGuid().ToString("N"),
                timestampMs = (long)Math.Round((DateTimeOffset.UtcNow - new DateTimeOffset(1970, 1, 1, 0, 0, 0, TimeSpan.Zero)).TotalMilliseconds),
                timeLabel = DateTime.Now.ToString("HH:mm:ss"),
                severity = severity,
                title = title,
                detail = detail
            });
            if (incidents.Count > 40) incidents.RemoveRange(40, incidents.Count - 40);
        }

        private void AppendDailyHistoryLocked(string verdictCode, double? directMs, double? proxyMs)
        {
            try
            {
                Directory.CreateDirectory(historyDir);
                string file = Path.Combine(historyDir, "network-" + DateTime.Now.ToString("yyyy-MM-dd") + ".jsonl");
                string line = json.Serialize(new
                {
                    ts = DateTimeOffset.UtcNow.ToString("o"),
                    verdict = verdictCode,
                    directMs = directMs.HasValue ? (double?)Math.Round(directMs.Value, 1) : null,
                    proxyMs = proxyMs.HasValue ? (double?)Math.Round(proxyMs.Value, 1) : null
                });
                File.AppendAllText(file, line + "\n", new UTF8Encoding(false));
            }
            catch
            {
            }
        }

        private static string StatusLabel(string status)
        {
            if (status == "healthy") return "正常";
            if (status == "degraded") return "波动";
            if (status == "failed") return "异常";
            if (status == "filtered") return "禁 Ping";
            if (status == "inactive") return "未启用";
            return "检测中";
        }

        private static object BuildInitialSnapshot()
        {
            return new
            {
                ok = false,
                latencyLabel = "检测中…",
                proxyLatencyLabel = "—",
                summary = "正在初始化四层双链路网络探测…",
                verdictCode = "probing",
                verdictHeadline = "正在探测双链路网络…",
                verdictDetail = "按需只读探测本机网关、公网直连、本地 DNS 与系统代理通道",
                physicalStatus = "probing",
                proxyStatus = "inactive",
                isFastCadence = false,
                pollingIntervalSeconds = 12,
                directMs = (double?)null,
                proxyMs = (double?)null,
                proxyConfigured = false,
                proxyMode = "检测中",
                proxySummary = "待探测",
                interfaceSubtitle = "正在读取物理网卡…",
                interfaceDetail = "—",
                dnsSummary = "—",
                checkedAt = "",
                resetInProgress = false,
                resetNotice = "",
                gateway = new { status = "probing", label = "检测中", latencyMs = (double?)null, lossPercent = 0, targetLabel = "—" },
                directPublic = new { status = "probing", label = "检测中", latencyMs = (double?)null, lossPercent = 0, targetLabel = "223.5.5.5" },
                localDNS = new { status = "probing", label = "检测中", latencyMs = (double?)null, lossPercent = 0, targetLabel = "系统 DNS" },
                proxyChannel = new { status = "inactive", label = "未启用", latencyMs = (double?)null, lossPercent = 0, targetLabel = "—" },
                historyMs = new double[0],
                directHistoryMs = new double[0],
                proxyHistoryMs = new double[0],
                incidents = new object[0]
            };
        }

        private static double? PingHost(string host, int timeoutMs)
        {
            try
            {
                using (Ping ping = new Ping())
                {
                    PingReply reply = ping.Send(host, timeoutMs);
                    if (reply != null && reply.Status == IPStatus.Success)
                    {
                        return Math.Max(1.0, (double)reply.RoundtripTime);
                    }
                }
            }
            catch
            {
            }
            return null;
        }

        private static double? TcpConnectLatency(string host, int port, int timeoutMs)
        {
            try
            {
                Stopwatch sw = Stopwatch.StartNew();
                using (TcpClient client = new TcpClient())
                {
                    IAsyncResult ar = client.BeginConnect(host, port, null, null);
                    if (!ar.AsyncWaitHandle.WaitOne(timeoutMs, false)) return null;
                    client.EndConnect(ar);
                    sw.Stop();
                    return Math.Max(1.0, sw.Elapsed.TotalMilliseconds);
                }
            }
            catch
            {
                return null;
            }
        }

        private static double? ProbeDnsLatency(string host, int timeoutMs)
        {
            try
            {
                Stopwatch sw = Stopwatch.StartNew();
                Task<IPAddress[]> task = Dns.GetHostAddressesAsync(host);
                if (!task.Wait(timeoutMs)) return null;
                sw.Stop();
                return (task.Result != null && task.Result.Length > 0) ? (double?)Math.Max(1.0, sw.Elapsed.TotalMilliseconds) : null;
            }
            catch
            {
                return null;
            }
        }

        private static double? ProbeHttpViaSystemProxy(string url, int timeoutMs)
        {
            try
            {
                Stopwatch sw = Stopwatch.StartNew();
                HttpWebRequest req = (HttpWebRequest)WebRequest.Create(url);
                req.Method = "HEAD";
                req.Timeout = timeoutMs;
                req.ReadWriteTimeout = timeoutMs;
                req.AllowAutoRedirect = false;
                using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
                {
                    sw.Stop();
                    int code = (int)resp.StatusCode;
                    return (code >= 200 && code < 500) ? (double?)Math.Max(1.0, sw.Elapsed.TotalMilliseconds) : null;
                }
            }
            catch
            {
                return null;
            }
        }

        private void CancelLoopLocked()
        {
            if (loopCts != null)
            {
                try { loopCts.Cancel(); } catch { }
                try { loopCts.Dispose(); } catch { }
                loopCts = null;
            }
        }

        public void Dispose()
        {
            UnhookNetworkEvents();
            lock (syncLock)
            {
                if (disposed) return;
                disposed = true;
                enabled = false;
                CancelLoopLocked();
            }
        }
    }
}
