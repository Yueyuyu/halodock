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

/// 物理直连 vs 代理通道双折线延迟趋势图（极简 24pt，峰值内置右上角）。
struct PulseDualLatencySparkline: View {
    let directValues: [Double]
    let proxyValues: [Double]
    var peakLabel: String? = nil
    @Environment(\.floatingTheme) private var theme

    private var ceilingMs: Double {
        let maxVal = max(directValues.max() ?? 0, proxyValues.max() ?? 0)
        return max(40.0, maxVal * 1.25)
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
                        .stroke(theme.proxyCyan, style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
                    if let lastPt = lastPoint(values: proxyValues, width: w, height: h, maxVal: maxY) {
                        Circle().fill(theme.proxyCyan).frame(width: 3.5, height: 3.5).position(lastPt)
                    }
                }

                if directValues.count >= 2 {
                    fillPath(values: directValues, width: w, height: h, maxVal: maxY)
                        .fill(theme.green.opacity(0.14))
                    seriesPath(values: directValues, width: w, height: h, maxVal: maxY)
                        .stroke(theme.green, style: StrokeStyle(lineWidth: 1.45, lineCap: .round, lineJoin: .round))
                    if let lastPt = lastPoint(values: directValues, width: w, height: h, maxVal: maxY) {
                        Circle().fill(theme.green).frame(width: 3.5, height: 3.5).position(lastPt)
                    }
                }

                if let peakLabel, !peakLabel.isEmpty {
                    Text(verbatim: peakLabel)
                        .font(.system(size: 8.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(theme.muted.opacity(0.9))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            Capsule(style: .continuous)
                                .fill(theme.surface.opacity(0.75))
                        )
                        .padding(.top, 2)
                        .padding(.trailing, 3)
                }
            }
        }
        .frame(height: 28)
    }

    private func points(values: [Double], width: CGFloat, height: CGFloat, maxVal: Double) -> [CGPoint] {
        guard !values.isEmpty else { return [] }
        let stepX = values.count > 1 ? width / CGFloat(values.count - 1) : 0
        let topInset: CGFloat = (peakLabel?.isEmpty == false) ? 13 : 4
        let usableH = max(1, height - topInset - 3)
        return values.enumerated().map { idx, val in
            let norm = CGFloat(min(max(val / maxVal, 0), 1))
            let x = values.count > 1 ? CGFloat(idx) * stepX : width / 2
            let y = height - 3 - norm * usableH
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

/// 悬停展开后的 270pt 精简网络速览气泡（方案 A：结论卡 + 双链路核心卡 + 极简微折线 + 可折叠 5 层细节与最近 1 条异常）。
struct PulseNetworkBubbleBodyView: View {
    @ObservedObject var model: Dashboard
    @Binding var showLayerDetails: Bool
    var onOpenDiagnostics: (() -> Void)? = nil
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

    private var shouldOfferOfflineReset: Bool {
        snap.physicalStatus == .failed || snap.proxyStatus == .failed || model.networkResetInProgress || (model.networkResetNotice?.isEmpty == false)
    }

    private var abnormalLayerCount: Int {
        let ifaceStatus: LayerHealthStatus = snap.interface.isConnected
            ? (snap.interface.wifi?.isWeakSignal == true ? .degraded : .healthy)
            : .failed
        let statuses: [LayerHealthStatus] = [
            ifaceStatus,
            snap.gateway.status,
            snap.directPublic.status,
            snap.localDNS.status,
            snap.proxyConfig.mode.isActive ? snap.proxyChannel.status : .inactive
        ]
        return statuses.filter { $0 == .failed || $0 == .degraded }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            verdictSection
            dualChannelSection
            collapsibleDetailsSection
        }
    }

    @ViewBuilder
    private var verdictSection: some View {
        if snap.verdictCode == .allHealthy && !shouldOfferOfflineReset {
            HStack(spacing: 6) {
                Circle()
                    .fill(theme.green)
                    .frame(width: 6.5, height: 6.5)
                Text(verbatim: snap.proxyConfig.mode.isActive
                     ? "网络通畅 · \(snap.interface.kind.displayName) + \(snap.proxyConfig.mode.displayName)"
                     : "网络通畅 · \(snap.interface.kind.displayName)直连")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
        } else if snap.verdictCode == .probing && !shouldOfferOfflineReset {
            HStack(spacing: 6) {
                Circle()
                    .fill(theme.muted)
                    .frame(width: 6.5, height: 6.5)
                Text("正在检测网络链路…")
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.muted)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
        } else {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 6) {
                    Circle()
                        .fill(verdictColor)
                        .frame(width: 7, height: 7)
                    Text(verbatim: snap.verdictHeadline)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if shouldOfferOfflineReset {
                        Button {
                            model.triggerOfflineNetworkReset()
                        } label: {
                            Text(model.networkResetInProgress ? "复位中…" : "离线复位")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(theme.amber)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(theme.amber.opacity(theme.isLight ? 0.14 : 0.18))
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(model.networkResetInProgress)
                        .help("断网或严重丢包时纯离线清代理残留、恢复自动 DNS 并重连 Wi-Fi（需二次确认与系统密码授权）")
                    }
                }
                Text(verbatim: snap.verdictDetail)
                    .font(.system(size: 10.5, design: .rounded))
                    .foregroundStyle(theme.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let notice = model.networkResetNotice, !notice.isEmpty {
                    Text(verbatim: notice)
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(notice.contains("失败") ? theme.red : theme.green)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(verdictColor.opacity(theme.isLight ? 0.08 : 0.11))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(verdictColor.opacity(0.30), lineWidth: 1)
                    )
            )
        }
    }

    private var dualChannelSection: some View {
        let directLegendDot: Color = (snap.physicalStatus == .healthy || snap.physicalStatus == .filtered)
            ? theme.green
            : theme.color(for: snap.physicalStatus)
        let proxyLegendDot: Color = {
            if !snap.proxyConfig.mode.isActive { return theme.muted }
            if snap.proxyStatus == .healthy || snap.proxyStatus == .filtered { return theme.proxyCyan }
            return theme.color(for: snap.proxyStatus)
        }()
        let peakMs = max(
            snap.directHistoryMs.max() ?? 0,
            snap.proxyConfig.mode.isActive ? (snap.proxyHistoryMs.max() ?? 0) : 0
        )

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                channelCard(
                    title: "直连",
                    tag: snap.interface.isConnected ? snap.interface.kind.displayName : "断开",
                    dotColor: directLegendDot,
                    value: directPrimaryMetric,
                    valueColor: (snap.physicalStatus == .healthy || snap.physicalStatus == .filtered) ? theme.ink : theme.color(for: snap.physicalStatus),
                    subtitle: directStatusSubtitle,
                    subtitleColor: (snap.physicalStatus == .failed || snap.physicalStatus == .degraded) ? theme.color(for: snap.physicalStatus) : theme.muted
                )
                channelCard(
                    title: "代理",
                    tag: snap.proxyConfig.mode.isActive ? snap.proxyConfig.mode.displayName : "未启用",
                    dotColor: proxyLegendDot,
                    value: proxyPrimaryMetric,
                    valueColor: (!snap.proxyConfig.mode.isActive || snap.proxyStatus == .healthy || snap.proxyStatus == .filtered)
                        ? (snap.proxyConfig.mode.isActive ? theme.ink : theme.muted)
                        : theme.color(for: snap.proxyStatus),
                    subtitle: proxyStatusSubtitle,
                    subtitleColor: (snap.proxyConfig.mode.isActive && (snap.proxyStatus == .failed || snap.proxyStatus == .degraded))
                        ? theme.color(for: snap.proxyStatus)
                        : theme.muted
                )
            }

            if snap.directHistoryMs.count >= 2 || (snap.proxyConfig.mode.isActive && snap.proxyHistoryMs.count >= 2) {
                PulseDualLatencySparkline(
                    directValues: snap.directHistoryMs,
                    proxyValues: snap.proxyConfig.mode.isActive ? snap.proxyHistoryMs : [],
                    peakLabel: peakMs > 0 ? "峰 \(NetworkHealthSnapshot.formatShortLatency(peakMs))" : nil
                )
            }
        }
    }

    private func channelCard(
        title: String,
        tag: String,
        dotColor: Color,
        value: String,
        valueColor: Color,
        subtitle: String,
        subtitleColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 5.5, height: 5.5)
                Text(verbatim: title)
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.muted)
                Spacer(minLength: 2)
                Text(verbatim: tag)
                    .font(.system(size: 9.5, design: .rounded))
                    .foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
            Text(verbatim: value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: subtitle)
                .font(.system(size: 9.5, design: .rounded))
                .foregroundStyle(subtitleColor)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme.subtleFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(theme.subtleStroke, lineWidth: 1)
                )
        )
    }

    private var directPrimaryMetric: String {
        if !snap.interface.isConnected { return "断网" }
        if snap.directPublic.status == .probing { return "测中" }
        if let ms = snap.directPublic.latencyMs { return NetworkHealthSnapshot.formatShortLatency(ms) }
        if snap.directPublic.status == .failed { return "超时" }
        return snap.directPublic.status.label
    }

    private var directStatusSubtitle: String {
        if !snap.interface.isConnected { return "网口未连接" }
        if snap.gateway.status == .failed { return "网关不可达" }
        if snap.directPublic.lossPercent > 0 { return "丢包 \(snap.directPublic.lossPercent)%" }
        if snap.gateway.lossPercent > 0 { return "网关丢包 \(snap.gateway.lossPercent)%" }
        if snap.localDNS.status == .failed { return "DNS 无响应" }
        if snap.directPublic.status == .degraded || snap.gateway.status == .degraded { return "偏慢 / 抖动" }
        if snap.interface.wifi?.isWeakSignal == true { return "Wi-Fi 信号弱" }
        if snap.directPublic.status == .probing { return "探测中…" }
        return "稳定"
    }

    private var proxyPrimaryMetric: String {
        if !snap.proxyConfig.mode.isActive { return "直连" }
        if snap.verdictCode == .proxyPortUnreachable { return "无响应" }
        if snap.proxyChannel.status == .probing { return "测中" }
        if let ms = snap.proxyChannel.latencyMs { return NetworkHealthSnapshot.formatShortLatency(ms) }
        if snap.proxyChannel.status == .failed { return "超时" }
        return snap.proxyChannel.status.label
    }

    private var proxyStatusSubtitle: String {
        if !snap.proxyConfig.mode.isActive { return "未开启代理" }
        if snap.verdictCode == .proxyPortUnreachable { return "端口未连通" }
        if snap.proxyChannel.lossPercent > 0 { return "丢包 \(snap.proxyChannel.lossPercent)%" }
        if snap.proxyChannel.status == .failed { return "通道异常" }
        if snap.proxyChannel.status == .degraded { return "节点偏慢" }
        if snap.proxyChannel.status == .probing { return "探测中…" }
        return "正常"
    }

    private var collapsibleDetailsSection: some View {
        let issues = abnormalLayerCount
        let summaryColor: Color = issues == 0 ? theme.muted : ((snap.physicalStatus == .failed || snap.proxyStatus == .failed) ? theme.red : theme.amber)

        return VStack(alignment: .leading, spacing: 6) {
            Rectangle().fill(theme.line).frame(height: 1)

            // 1. 折叠抽屉：5 层链路细节（默认收起）
            Button {
                withAnimation(.easeOut(duration: 0.14)) { showLayerDetails.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text("链路细节")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.ink)
                    Text(verbatim: issues > 0 ? "\(issues) 项波动" : "5 层正常")
                        .font(.system(size: 9.5, weight: issues > 0 ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(summaryColor)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(issues > 0 ? summaryColor.opacity(0.14) : theme.subtleFill)
                        )
                    Spacer(minLength: 4)
                    Image(systemName: showLayerDetails ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(theme.muted)
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showLayerDetails {
                VStack(alignment: .leading, spacing: 4) {
                    compactLayerRow(
                        title: "网卡",
                        status: snap.interface.isConnected ? (snap.interface.wifi?.isWeakSignal == true ? .degraded : .healthy) : .failed,
                        target: compactInterfaceTarget,
                        metric: snap.interface.isConnected ? snap.interface.kind.displayName : "断开",
                        help: physicalInterfaceDetail
                    )
                    compactLayerRow(
                        title: "网关",
                        status: snap.gateway.status,
                        target: snap.gateway.targetLabel,
                        metric: compactProbeMetric(snap.gateway),
                        help: "\(snap.gateway.targetLabel) · \(snap.gateway.detail)"
                    )
                    compactLayerRow(
                        title: "直连",
                        status: snap.directPublic.status,
                        target: snap.directPublic.targetLabel,
                        metric: compactProbeMetric(snap.directPublic),
                        help: "绕过代理 · \(snap.directPublic.targetLabel) · \(snap.directPublic.detail)"
                    )
                    compactLayerRow(
                        title: "DNS",
                        status: snap.localDNS.status,
                        target: snap.localDNS.targetLabel,
                        metric: compactProbeMetric(snap.localDNS),
                        help: snap.localDNS.detail
                    )
                    compactLayerRow(
                        title: "代理",
                        status: snap.proxyConfig.mode.isActive ? snap.proxyChannel.status : .inactive,
                        target: snap.proxyConfig.mode.isActive ? snap.proxyConfig.endpointSummary : "未启用",
                        metric: snap.proxyConfig.mode.isActive ? compactProxyMetric : "—",
                        help: snap.proxyChannel.detail
                    )
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(theme.subtleFill)
                )
            }

            // 2. 最近 1 条异常单行入口（点击直达控制中心看完整时间线与历史记录）
            if let latest = snap.incidents.first {
                Button {
                    if let onOpenDiagnostics {
                        onOpenDiagnostics()
                    } else {
                        model.onOpenControlCenter?(.diagnostics)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(theme.color(for: latest.severity))
                            .frame(width: 5.5, height: 5.5)
                        Text(verbatim: latest.title)
                            .font(.system(size: 10.5, design: .rounded))
                            .foregroundStyle(theme.ink)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text(verbatim: Self.shortTimeFormatter.string(from: latest.timestamp))
                            .font(.system(size: 9.5, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(theme.muted)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(theme.muted.opacity(0.75))
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(latest.detail)\n点击打开控制中心查看完整异常记录")
            }
        }
    }

    private func compactLayerRow(
        title: String,
        status: LayerHealthStatus,
        target: String,
        metric: String,
        help: String
    ) -> some View {
        let dotColor = theme.color(for: status)
        return HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 5.5, height: 5.5)
            Text(verbatim: title)
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(theme.ink)
                .frame(width: 28, alignment: .leading)
            Text(verbatim: target)
                .font(.system(size: 10, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(theme.muted)
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(0)
            Spacer(minLength: 4)
            Text(verbatim: metric)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(status == .healthy || status == .inactive ? theme.ink : dotColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
        }
        .help(help)
    }

    private var compactInterfaceTarget: String {
        guard snap.interface.isConnected else { return "未连接" }
        if let name = snap.interface.name, let ip = snap.interface.localIP {
            return "\(name) · \(ip)"
        }
        return snap.interface.name ?? snap.interface.localIP ?? "已连接"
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

    private func compactProbeMetric(_ layer: ProbeLayerMetrics) -> String {
        switch layer.status {
        case .probing: return "测中"
        case .inactive: return "—"
        case .filtered: return "禁 Ping"
        case .failed, .degraded:
            if let ms = layer.latencyMs, layer.lossPercent > 0 {
                return "\(NetworkHealthSnapshot.formatShortLatency(ms)) 丢\(layer.lossPercent)%"
            }
            if let ms = layer.latencyMs { return NetworkHealthSnapshot.formatShortLatency(ms) }
            return layer.lossPercent > 0 ? "丢\(layer.lossPercent)%" : "超时"
        case .healthy:
            if let ms = layer.latencyMs { return NetworkHealthSnapshot.formatShortLatency(ms) }
            return "正常"
        }
    }

    private var compactProxyMetric: String {
        if snap.verdictCode == .proxyPortUnreachable { return "端口无响应" }
        return compactProbeMetric(snap.proxyChannel)
    }

    private static let shortTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()
}
