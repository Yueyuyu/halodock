import SwiftUI

enum NetworkHealthPalette {
    static let proxyCyan = Color(red: 56.0 / 255.0, green: 189.0 / 255.0, blue: 248.0 / 255.0) // #38BDF8
    static let filteredTeal = Color(red: 94.0 / 255.0, green: 214.0 / 255.0, blue: 185.0 / 255.0)

    static func color(for status: LayerHealthStatus) -> Color {
        switch status {
        case .healthy: return PulseTokens.green
        case .degraded: return PulseTokens.amber
        case .failed: return PulseTokens.red
        case .filtered: return filteredTeal
        case .inactive, .probing: return PulseTokens.muted
        }
    }

    static func severityColor(for severity: NetworkIncidentSeverity) -> Color {
        switch severity {
        case .critical: return PulseTokens.red
        case .warning: return PulseTokens.amber
        case .recovered: return PulseTokens.green
        case .info: return proxyCyan
        }
    }

    static func interfaceSymbol(for interface: PhysicalInterfaceInfo, physicalStatus: LayerHealthStatus) -> String {
        switch interface.kind {
        case .wifi:
            return (physicalStatus == .failed && !interface.isConnected) ? "wifi.slash" : "wifi"
        case .ethernet:
            return "cable.connector"
        case .cellular:
            return "personalhotspot"
        case .other:
            return "network"
        case .none:
            return "wifi.slash"
        }
    }
}

/// 悬浮轨顶部双同心环：外环 = 本地物理网络（强制绕过代理/TUN），内环 = 代理/VPN 通道。
struct PulseNetworkRingView: View {
    let snapshot: NetworkHealthSnapshot
    let motionEnabled: Bool
    let isWindowActive: Bool
    var lightSurface: Bool = false
    var cutoutColor: Color = PulseTokens.surface
    var adaptiveTheme: FloatingSurfaceTheme? = nil

    private var resolvedTheme: FloatingSurfaceTheme {
        if let adaptiveTheme { return adaptiveTheme }
        return lightSurface
            ? FloatingSurfaceTheme(hex: "#F8FAFC")
            : FloatingSurfaceTheme.defaultDark
    }

    private var outerTrim: Double {
        switch snapshot.physicalStatus {
        case .failed: return 1.0
        case .probing: return 0.25
        case .inactive: return 0.0
        case .degraded:
            return max(0.35, Double(snapshot.physicalScore ?? 55) / 100.0)
        case .healthy, .filtered:
            return max(0.25, Double(snapshot.physicalScore ?? 100) / 100.0)
        }
    }

    private var innerTrim: Double {
        switch snapshot.proxyStatus {
        case .inactive: return 0.0
        case .probing: return 0.25
        case .failed: return 1.0
        case .degraded:
            return max(0.35, Double(snapshot.proxyScore ?? 55) / 100.0)
        case .healthy, .filtered:
            return max(0.25, Double(snapshot.proxyScore ?? 100) / 100.0)
        }
    }

    private func ringColor(for status: LayerHealthStatus) -> Color {
        switch status {
        case .probing: return resolvedTheme.muted.opacity(0.6)
        default: return resolvedTheme.color(for: status)
        }
    }

    private var outerColor: Color { ringColor(for: snapshot.physicalStatus) }
    private var innerColor: Color { ringColor(for: snapshot.proxyStatus) }

    private var glyphColor: Color {
        switch snapshot.physicalStatus {
        case .failed: return resolvedTheme.red
        case .degraded: return resolvedTheme.amber
        case .probing: return resolvedTheme.muted
        default: return resolvedTheme.ink
        }
    }

    var body: some View {
        ZStack {
            // 外环：物理网络
            Circle()
                .stroke(resolvedTheme.track, lineWidth: 2.8)
                .frame(width: 37, height: 37)
            if outerTrim > 0 {
                Circle()
                    .trim(from: 0, to: outerTrim)
                    .stroke(outerColor, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 37, height: 37)
            }

            // 内环：代理 / VPN 通道
            Circle()
                .stroke(resolvedTheme.innerTrack, lineWidth: 2.2)
                .frame(width: 28, height: 28)
            if innerTrim > 0 {
                Circle()
                    .trim(from: 0, to: innerTrim)
                    .stroke(innerColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 28, height: 28)
            }

            Image(systemName: NetworkHealthPalette.interfaceSymbol(for: snapshot.interface, physicalStatus: snapshot.physicalStatus))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(glyphColor)
                .frame(width: 20, height: 20)

            if snapshot.needsAttention {
                PulseOuterAttentionDot(
                    isDual: true,
                    motionEnabled: motionEnabled,
                    isWindowActive: isWindowActive,
                    cutoutColor: adaptiveTheme?.surface ?? cutoutColor,
                    accentColor: resolvedTheme.amber
                )
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

/// 悬浮轨顶部固定网络槽位（双环 + 「直 / 代」紧凑两行读数）。
struct PulseNetworkSlotView: View {
    let snapshot: NetworkHealthSnapshot
    let motionEnabled: Bool
    let isWindowActive: Bool
    @Environment(\.floatingTheme) private var theme

    private func readoutColor(for status: LayerHealthStatus, emphasized: Bool) -> Color {
        switch status {
        case .failed: return theme.red
        case .degraded: return theme.amber
        case .healthy, .filtered: return emphasized ? theme.ink : theme.ink.opacity(0.76)
        case .inactive, .probing: return theme.muted
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PulseNetworkRingView(
                snapshot: snapshot,
                motionEnabled: motionEnabled,
                isWindowActive: isWindowActive,
                lightSurface: theme.isLight,
                cutoutColor: theme.surface,
                adaptiveTheme: theme
            )

            VStack(spacing: 1) {
                compactLine(
                    tag: "直",
                    value: snapshot.railPhysicalReadout,
                    color: readoutColor(for: snapshot.physicalStatus, emphasized: true),
                    bold: snapshot.physicalStatus == .failed || snapshot.physicalStatus == .degraded
                )
                compactLine(
                    tag: "代",
                    value: snapshot.railProxyReadout,
                    color: readoutColor(for: snapshot.proxyStatus, emphasized: snapshot.proxyStatus == .failed || snapshot.proxyStatus == .degraded),
                    bold: snapshot.proxyStatus == .failed || snapshot.proxyStatus == .degraded
                )
            }
            .padding(.top, 3)
        }
        .frame(width: CGFloat(FloatingPlacement.railWidth), alignment: .top)
    }

    private func compactLine(tag: String, value: String, color: Color, bold: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2.5) {
            Text(verbatim: tag)
                .font(.system(size: 8.5, weight: .medium, design: .rounded))
                .foregroundStyle(theme.muted)
            Text(verbatim: value)
                .font(.system(size: 9.5, weight: bold ? .semibold : .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(width: CGFloat(FloatingPlacement.railWidth - 6), height: 12.5)
    }
}

/// 物理直连 vs 代理通道双折线延迟趋势图。
struct PulseDualLatencySparkline: View {
    let directValues: [Double]
    let proxyValues: [Double]
    @Environment(\.floatingTheme) private var theme

    private var ceilingMs: Double {
        let maxVal = max(directValues.max() ?? 0, proxyValues.max() ?? 0)
        return max(40.0, maxVal * 1.15)
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let maxY = ceilingMs

            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(theme.isLight ? Color.black.opacity(0.04) : Color.white.opacity(0.04))

                if proxyValues.count >= 2 {
                    seriesPath(values: proxyValues, width: w, height: h, maxVal: maxY)
                        .stroke(theme.proxyCyan, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    if let lastPt = lastPoint(values: proxyValues, width: w, height: h, maxVal: maxY) {
                        Circle().fill(theme.proxyCyan).frame(width: 4, height: 4).position(lastPt)
                    }
                }

                if directValues.count >= 2 {
                    fillPath(values: directValues, width: w, height: h, maxVal: maxY)
                        .fill(theme.green.opacity(0.14))
                    seriesPath(values: directValues, width: w, height: h, maxVal: maxY)
                        .stroke(theme.green, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    if let lastPt = lastPoint(values: directValues, width: w, height: h, maxVal: maxY) {
                        Circle().fill(theme.green).frame(width: 4, height: 4).position(lastPt)
                    }
                }
            }
        }
        .frame(height: 30)
    }

    private func points(values: [Double], width: CGFloat, height: CGFloat, maxVal: Double) -> [CGPoint] {
        guard !values.isEmpty else { return [] }
        let stepX = values.count > 1 ? width / CGFloat(values.count - 1) : 0
        return values.enumerated().map { idx, val in
            let norm = CGFloat(min(max(val / maxVal, 0), 1))
            let x = values.count > 1 ? CGFloat(idx) * stepX : width / 2
            let y = height - 3 - norm * max(1, height - 8)
            return CGPoint(x: x, y: y)
        }
    }

    private func seriesPath(values: [Double], width: CGFloat, height: CGFloat, maxVal: Double) -> Path {
        let pts = points(values: values, width: width, height: height, maxVal: maxVal)
        return Path { path in
            guard let first = pts.first else { return }
            path.move(to: first)
            for pt in pts.dropFirst() { path.addLine(to: pt) }
        }
    }

    private func fillPath(values: [Double], width: CGFloat, height: CGFloat, maxVal: Double) -> Path {
        let pts = points(values: values, width: width, height: height, maxVal: maxVal)
        return Path { path in
            guard let first = pts.first, let last = pts.last else { return }
            path.move(to: CGPoint(x: first.x, y: height))
            for pt in pts { path.addLine(to: pt) }
            path.addLine(to: CGPoint(x: last.x, y: height))
            path.closeSubpath()
        }
    }

    private func lastPoint(values: [Double], width: CGFloat, height: CGFloat, maxVal: Double) -> CGPoint? {
        points(values: values, width: width, height: height, maxVal: maxVal).last
    }
}

/// 悬停展开后的 270pt 网络分层诊断气泡主体。
struct PulseNetworkBubbleBodyView: View {
    @ObservedObject var model: Dashboard
    @Binding var showIncidents: Bool
    @Environment(\.floatingTheme) private var theme

    private var snap: NetworkHealthSnapshot { model.networkHealth }

    private var verdictColor: Color {
        switch snap.verdictCode {
        case .probing: return theme.muted
        case .allHealthy: return theme.green
        case .physicalDisconnected, .ispOrWanIssue, .proxyPortUnreachable, .vpnIssue:
            return theme.red
        case .wifiOrLanIssue, .localDNSIssue, .physicalLossAmplifiedOnVPN, .vpnSlow, .physicalJitter:
            return (snap.physicalStatus == .failed || snap.proxyStatus == .failed) ? theme.red : theme.amber
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            verdictBanner
            layerStackSection
            if snap.directHistoryMs.count >= 2 || snap.proxyHistoryMs.count >= 2 {
                trendSection
            }
            incidentsSection
            offlineRecoverySection
        }
    }

    private var verdictBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 6) {
                Circle()
                    .fill(verdictColor)
                    .frame(width: 7, height: 7)
                Text(verbatim: snap.verdictHeadline)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: snap.verdictDetail)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(verdictColor.opacity(theme.isLight ? 0.09 : 0.11))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(verdictColor.opacity(0.32), lineWidth: 1)
                )
        )
    }

    private var layerStackSection: some View {
        VStack(alignment: .leading, spacing: 5.5) {
            HStack {
                Text("链路分层诊断")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.muted)
                Spacer()
                Text(verbatim: snap.proxyConfig.mode.displayName)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(snap.proxyConfig.mode.isActive ? theme.proxyCyan : theme.muted)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill(theme.subtleFill)
                    )
            }

            // 1. 物理接口层
            layerRow(
                title: "物理网卡",
                badge: snap.interface.hasMultipleInterfaces ? "多网卡" : nil,
                badgeColor: theme.amber,
                status: snap.interface.isConnected ? (snap.interface.wifi?.isWeakSignal == true ? .degraded : .healthy) : .failed,
                metric: snap.interface.isConnected ? snap.interface.kind.displayName : "断开",
                detail: physicalInterfaceDetail
            )

            // 2. 局域网网关层
            layerRow(
                title: "默认网关",
                badge: nil,
                badgeColor: theme.muted,
                status: snap.gateway.status,
                metric: metricText(for: snap.gateway),
                detail: "\(snap.gateway.targetLabel) · \(snap.gateway.detail)"
            )

            // 3. 物理直连公网层
            layerRow(
                title: "物理直连",
                badge: "绕过代理",
                badgeColor: theme.green,
                status: snap.directPublic.status,
                metric: metricText(for: snap.directPublic),
                detail: "\(snap.directPublic.targetLabel) · \(snap.directPublic.detail)"
            )

            // 4. 本地 DNS 层
            layerRow(
                title: "本地 DNS",
                badge: nil,
                badgeColor: theme.muted,
                status: snap.localDNS.status,
                metric: metricText(for: snap.localDNS),
                detail: snap.localDNS.detail
            )

            // 5. 代理 / VPN 通道层
            layerRow(
                title: "代理通道",
                badge: nil,
                badgeColor: theme.proxyCyan,
                status: snap.proxyChannel.status,
                metric: proxyMetricText,
                detail: snap.proxyChannel.detail
            )
        }
    }

    private var physicalInterfaceDetail: String {
        guard snap.interface.isConnected else { return "未检测到活跃 Wi-Fi 或有线网口" }
        var parts: [String] = []
        if let name = snap.interface.name { parts.append(name) }
        if let wifi = snap.interface.wifi {
            parts.append(wifi.summaryText)
        } else if let ip = snap.interface.localIP {
            parts.append(ip)
        }
        return parts.joined(separator: " · ")
    }

    private func metricText(for layer: ProbeLayerMetrics) -> String {
        switch layer.status {
        case .probing: return "测中"
        case .inactive: return "未启"
        case .filtered: return "禁 Ping"
        case .failed:
            if let ms = layer.latencyMs { return NetworkHealthSnapshot.formatShortLatency(ms) }
            return layer.lossPercent > 0 ? "丢\(layer.lossPercent)%" : "超时"
        case .degraded, .healthy:
            if let ms = layer.latencyMs { return NetworkHealthSnapshot.formatShortLatency(ms) }
            return layer.status.label
        }
    }

    private var proxyMetricText: String {
        if snap.verdictCode == .proxyPortUnreachable { return "端口无响应" }
        return metricText(for: snap.proxyChannel)
    }

    private func layerRow(
        title: String,
        badge: String?,
        badgeColor: Color,
        status: LayerHealthStatus,
        metric: String,
        detail: String
    ) -> some View {
        let dotColor = theme.color(for: status)
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .center, spacing: 5) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                Text(verbatim: title)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.ink)
                if let badge {
                    Text(verbatim: badge)
                        .font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule(style: .continuous)
                                .fill(badgeColor.opacity(0.14))
                        )
                }
                Spacer(minLength: 4)
                Text(verbatim: metric)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(status == .healthy ? theme.ink : dotColor)
            }
            Text(verbatim: detail)
                .font(.system(size: 10, design: .rounded))
                .foregroundStyle(theme.muted)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, 11)
        }
    }

    private var trendSection: some View {
        let peakMs = max(snap.directHistoryMs.max() ?? 0, (snap.proxyConfig.mode.isActive ? (snap.proxyHistoryMs.max() ?? 0) : 0))
        return VStack(alignment: .leading, spacing: 4) {
            Rectangle().fill(theme.line).frame(height: 1)
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Circle().fill(theme.green).frame(width: 5, height: 5)
                    Text(verbatim: "直连 \(snap.directPublic.latencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "—")")
                        .font(.system(size: 10.5, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(theme.ink)
                }
                if snap.proxyConfig.mode.isActive {
                    HStack(spacing: 4) {
                        Circle().fill(theme.proxyCyan).frame(width: 5, height: 5)
                        Text(verbatim: "代理 \(snap.proxyChannel.latencyMs.map(NetworkHealthSnapshot.formatShortLatency) ?? "—")")
                            .font(.system(size: 10.5, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(theme.ink)
                    }
                }
                Spacer(minLength: 2)
                if peakMs > 0 {
                    Text(verbatim: "峰 \(NetworkHealthSnapshot.formatShortLatency(peakMs))")
                        .font(.system(size: 9.5, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(theme.muted)
                }
            }
            PulseDualLatencySparkline(
                directValues: snap.directHistoryMs,
                proxyValues: snap.proxyConfig.mode.isActive ? snap.proxyHistoryMs : []
            )
        }
    }

    private var incidentsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(theme.line).frame(height: 1)
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeOut(duration: 0.14)) { showIncidents.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Text("异常黑匣子")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(theme.ink)
                        Text(verbatim: "\(snap.incidents.count)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(snap.incidents.isEmpty ? theme.muted : theme.amber)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(theme.subtleFill))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Button {
                    model.openNetworkHistoryFolder()
                } label: {
                    Image(systemName: "folder")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.muted)
                        .frame(width: 20, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("在访达中打开长期网络记录目录（按天 JSONL，自动保留 30 天）")

                Button {
                    withAnimation(.easeOut(duration: 0.14)) { showIncidents.toggle() }
                } label: {
                    Image(systemName: showIncidents ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(theme.muted)
                        .frame(width: 16, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if let today = snap.todaySummary, today.totalSamples > 0 {
                HStack(spacing: 6) {
                    Text(verbatim: "今日 \(today.totalSamples) 次")
                        .foregroundStyle(theme.muted)
                    if let physPct = today.physicalAvailabilityPercent {
                        Text(verbatim: String(format: "直 %.0f%%", physPct))
                            .foregroundStyle(physPct >= 98 ? theme.green : (physPct >= 90 ? theme.amber : theme.red))
                    }
                    if let proxyPct = today.proxyAvailabilityPercent {
                        Text(verbatim: String(format: "代 %.0f%%", proxyPct))
                            .foregroundStyle(proxyPct >= 95 ? theme.proxyCyan : (proxyPct >= 85 ? theme.amber : theme.red))
                    }
                    Spacer(minLength: 0)
                }
                .font(.system(size: 10, design: .rounded))
                .monospacedDigit()
            }

            if showIncidents {
                if snap.incidents.isEmpty {
                    Text("近期链路稳定，断网、高丢包或网卡切换时自动抓拍。")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(snap.incidents.prefix(6)) { ev in
                            HStack(alignment: .top, spacing: 6) {
                                Circle()
                                    .fill(theme.color(for: ev.severity))
                                    .frame(width: 5.5, height: 5.5)
                                    .padding(.top, 4)
                                VStack(alignment: .leading, spacing: 1) {
                                    HStack(spacing: 5) {
                                        Text(verbatim: ev.title)
                                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                            .foregroundStyle(theme.ink)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Text(verbatim: Self.timeFormatter.string(from: ev.timestamp))
                                            .font(.system(size: 9.5, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(theme.muted)
                                    }
                                    Text(verbatim: ev.detail)
                                        .font(.system(size: 10, design: .rounded))
                                        .foregroundStyle(theme.muted)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var offlineRecoverySection: some View {
        let emphasize = (snap.physicalStatus == .failed || snap.proxyStatus == .failed)
        let accent = emphasize ? theme.amber : theme.muted
        return VStack(alignment: .leading, spacing: 5) {
            Rectangle().fill(theme.line).frame(height: 1)
            Button {
                model.triggerOfflineNetworkReset()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: model.networkResetInProgress ? "hourglass" : "arrow.counterclockwise.circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(emphasize ? theme.amber : theme.ink)
                    Text(model.networkResetInProgress ? "正在复位网络…" : "离线复位网络")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.ink)
                    Spacer(minLength: 4)
                    Text("二次确认")
                        .font(.system(size: 9.5, design: .rounded))
                        .foregroundStyle(theme.muted)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(emphasize ? theme.amber.opacity(0.11) : theme.subtleFill)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(accent.opacity(emphasize ? 0.38 : 0.24), lineWidth: 1)
                        )
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.networkResetInProgress)
            .help("断网时纯离线切回默认位置、关闭残留系统代理、清空手动 DNS 并重连 Wi-Fi（需二次确认与系统密码授权）")

            if let notice = model.networkResetNotice, !notice.isEmpty {
                Text(verbatim: notice)
                    .font(.system(size: 10, design: .rounded))
                    .foregroundStyle(notice.contains("失败") ? theme.red : theme.green)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("纯离线清代理残留、恢复自动 DNS 并重连 Wi-Fi，不删密码。")
                    .font(.system(size: 9.5, design: .rounded))
                    .foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()
}
