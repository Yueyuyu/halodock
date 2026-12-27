import AppKit
import ApplicationServices
import Combine
import QuartzCore
import SwiftUI

@MainActor
final class PulseDockState: ObservableObject {
    @Published var motionVisible = true
    @Published var mode: DockMode = .compact
    @Published var side: DockSide = .right
    @Published var attached: Bool = false
    @Published var pinned: Bool = false
    @Published var selectedApp: PulseAppID = .codex
    @Published var selectedNetwork: Bool = false
    @Published var showNetworkLayerDetails: Bool = false
    @Published var reorderingApp: PulseAppID? = nil
    @Published var reorderEdgeDirection: Int = 0
    @Published var isHoveringRail: Bool = false
    @Published var isHoveringPanelButton: Bool = false
    @Published var showSpeedDetails: Bool = false
    @Published var showFloatingSettings: Bool = false
    @Published var measuredContentHeight: CGFloat = 220
    @Published var measuredPanelHeight: CGFloat = 340
    @Published var canvasHeight: CGFloat = CGFloat(FloatingPlacement.canvasHeight)
}

private struct PulseQuotaRingView: View {
    let appID: PulseAppID
    let remaining: Int?
    let secondaryRemaining: Int?
    let mood: PulseBrandMood
    let speedTps: Double?
    let motionEnabled: Bool
    let isWindowActive: Bool
    @Environment(\.floatingTheme) private var theme

    init(
        appID: PulseAppID,
        remaining: Int?,
        secondaryRemaining: Int? = nil,
        mood: PulseBrandMood = .idle,
        speedTps: Double? = nil,
        motionEnabled: Bool = true,
        isWindowActive: Bool = true
    ) {
        self.appID = appID
        self.remaining = remaining
        self.secondaryRemaining = secondaryRemaining
        self.mood = mood
        self.speedTps = speedTps
        self.motionEnabled = motionEnabled
        self.isWindowActive = isWindowActive
    }

    private var primaryTone: PulseQuotaTone { PulseQuotaTone.from(remaining: remaining) }
    private var secondaryTone: PulseQuotaTone { PulseQuotaTone.from(remaining: secondaryRemaining) }

    private func progress(for value: Int?) -> Double {
        guard let value else { return 0 }
        return min(max(Double(value) / 100.0, 0), 1)
    }

    var body: some View {
        let isDual = (remaining != nil && secondaryRemaining != nil)
        ZStack {
            if isDual {
                // 方案 A：双同心环（外环 = 短周期 5h / Auto，内环 = 长周期 周 / API）
                Circle()
                    .stroke(remaining == 0 ? theme.spent : theme.track,
                            style: StrokeStyle(lineWidth: 2.8, dash: remaining == 0 ? [3, 2] : []))
                    .frame(width: 37, height: 37)
                if progress(for: remaining) > 0 {
                    Circle()
                        .trim(from: 0, to: progress(for: remaining))
                        .stroke(secondaryRemaining == 0 ? theme.muted : theme.color(for: primaryTone),
                                style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 37, height: 37)
                }

                Circle()
                    .stroke(secondaryRemaining == 0 ? theme.spent : theme.innerTrack,
                            style: StrokeStyle(lineWidth: secondaryRemaining == 0 ? 2.8 : 2.2, dash: secondaryRemaining == 0 ? [3, 2] : []))
                    .frame(width: 28, height: 28)
                if progress(for: secondaryRemaining) > 0 {
                    Circle()
                        .trim(from: 0, to: progress(for: secondaryRemaining))
                        .stroke(remaining == 0 ? theme.muted : theme.color(for: secondaryTone), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 28, height: 28)
                }

                PulseLivingBrandMarkView(
                    appID: appID,
                    glyphSize: 14,
                    containerSize: 22,
                    mood: mood,
                    speedTps: speedTps,
                    motionEnabled: motionEnabled,
                    isWindowActive: isWindowActive,
                    inkColor: theme.ink,
                    mutedColor: theme.muted,
                    claudeTint: theme.claudeBrand,
                    showBacking: theme.needsBrandBacking(for: appID),
                    backingFill: theme.brandBackingFill,
                    backingStroke: theme.brandBackingStroke,
                    accentGreen: theme.green,
                    accentAmber: theme.amber,
                    accentCyan: theme.proxyCyan,
                    isLightSurface: theme.isLight
                )
            } else {
                Circle()
                    .stroke(theme.track, lineWidth: 4)
                    .frame(width: 36, height: 36)
                if remaining != nil, progress(for: remaining) > 0 {
                    Circle()
                        .trim(from: 0, to: progress(for: remaining))
                        .stroke(theme.color(for: primaryTone), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 36, height: 36)
                }
                PulseLivingBrandMarkView(
                    appID: appID,
                    glyphSize: 16,
                    containerSize: 28,
                    mood: mood,
                    speedTps: speedTps,
                    motionEnabled: motionEnabled,
                    isWindowActive: isWindowActive,
                    inkColor: theme.ink,
                    mutedColor: theme.muted,
                    claudeTint: theme.claudeBrand,
                    showBacking: theme.needsBrandBacking(for: appID),
                    backingFill: theme.brandBackingFill,
                    backingStroke: theme.brandBackingStroke,
                    accentGreen: theme.green,
                    accentAmber: theme.amber,
                    accentCyan: theme.proxyCyan,
                    isLightSurface: theme.isLight
                )
            }

            if mood == .attention {
                PulseOuterAttentionDot(
                    isDual: isDual,
                    motionEnabled: motionEnabled,
                    isWindowActive: isWindowActive,
                    cutoutColor: theme.surface,
                    accentColor: theme.amber
                )
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

private struct PulseSpeedSparkline: View {
    let values: [Double]
    @Environment(\.floatingTheme) private var theme

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let minVal = max(0, (values.min() ?? 0) * 0.85)
            let maxVal = max(minVal + 1, (values.max() ?? 1) * 1.08)
            let stepX = values.count > 1 ? width / CGFloat(values.count - 1) : 0
            let points: [CGPoint] = values.enumerated().map { index, value in
                let normalized = CGFloat((value - minVal) / (maxVal - minVal))
                let x = values.count > 1 ? CGFloat(index) * stepX : width / 2
                let y = height - 2 - normalized * max(1, height - 4)
                return CGPoint(x: x, y: y)
            }

            ZStack {
                if points.count >= 2 {
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: height))
                        for pt in points { path.addLine(to: pt) }
                        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: height))
                        path.closeSubpath()
                    }
                    .fill(theme.green.opacity(0.14))

                    Path { path in
                        path.move(to: points[0])
                        for pt in points.dropFirst() { path.addLine(to: pt) }
                    }
                    .stroke(theme.green, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                if let last = points.last {
                    Circle().fill(theme.green).frame(width: 4.5, height: 4.5).position(last)
                }
            }
        }
        .frame(height: 24)
    }
}

/// 用 AppKit 原生视图布局回调替代 SwiftUI PreferenceKey，保证渲染高度与命中矩形 100% 实时同步。
private final class FrameObservingNSView: NSView {
    var onFrameChange: ((CGSize, NSView) -> Void)?
    private var lastReported: CGSize = .zero
    private var reportedInWindow = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        reportIfNeeded()
    }

    override func layout() {
        super.layout()
        reportIfNeeded()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            reportedInWindow = false
            return
        }
        reportIfNeeded()
    }

    private func reportIfNeeded() {
        let size = bounds.size
        guard size.width > 1, size.height > 1 else { return }
        let sizeChanged = abs(size.width - lastReported.width) > 0.5 || abs(size.height - lastReported.height) > 0.5
        if sizeChanged || (window != nil && !reportedInWindow) {
            lastReported = size
            reportedInWindow = (window != nil)
            onFrameChange?(size, self)
        }
    }
}

private struct FrameObserverView: NSViewRepresentable {
    var onFrameChange: (CGSize, NSView) -> Void

    func makeNSView(context: Context) -> FrameObservingNSView {
        let view = FrameObservingNSView(frame: .zero)
        view.onFrameChange = onFrameChange
        return view
    }

    func updateNSView(_ nsView: FrameObservingNSView, context: Context) {
        nsView.onFrameChange = onFrameChange
    }
}

@MainActor
private struct PulseDesktopDockView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: Dashboard
    @ObservedObject var dock: PulseDockState
    var onTogglePin: () -> Void
    var onCollapse: () -> Void
    var onDockToEdge: () -> Void
    var onOpenTask: (UUID) -> Void
    var onPanelHeightChange: (CGFloat) -> Void
    var onBubbleAnchorView: (NSView?) -> Void

    private var apps: [PulseAppID] { model.visibleApps }
    private var activeApp: PulseAppID {
        apps.contains(dock.selectedApp) ? dock.selectedApp : (apps.first ?? .codex)
    }
    private var activeIndex: Int {
        apps.firstIndex(of: activeApp) ?? 0
    }
    private var perPage: Int { FloatingPlacement.clampAppsPerPage(model.floatingAppsPerPage) }
    private var pageCount: Int { FloatingPlacement.pageCount(totalApps: apps.count, perPage: perPage) }
    private var currentPage: Int { FloatingPlacement.pageIndex(forAppIndex: activeIndex, perPage: perPage) }
    private var visiblePageApps: [PulseAppID] {
        let range = FloatingPlacement.pageSliceRange(totalApps: apps.count, page: currentPage, perPage: perPage)
        guard !range.isEmpty, range.upperBound <= apps.count else { return [activeApp] }
        return Array(apps[range])
    }
    private var activePageSlotIndex: Int {
        visiblePageApps.firstIndex(of: activeApp) ?? 0
    }
    private var activeSnapshot: AppQuotaSnapshot { model.snapshot(for: activeApp) }
    private var activeTelemetry: ThreadTelemetry? { model.telemetry(for: activeApp) }

    private var railSlots: [RailSlotSpec] {
        visiblePageApps.map { appID in
            RailSlotSpec(
                hasSpeed: model.railSpeed(appID) != nil,
                hasDualQuota: model.railQuota(appID).isDual
            )
        }
    }
    private var hasTopNetworkPin: Bool { model.showNetwork }
    private var showingNetworkBubble: Bool { hasTopNetworkPin && dock.selectedNetwork }
    private var railLayout: MultiAppRailLayout {
        FloatingPlacement.multiAppLayout(slots: railSlots, attached: dock.attached, hasPager: pageCount > 1, hasTopPin: hasTopNetworkPin, hasPanelButton: true)
    }

    private var theme: FloatingSurfaceTheme { model.floatingTheme }

    private func valueColor(for tone: PulseQuotaTone) -> Color {
        switch tone {
        case .spent: return theme.spent
        case .unknown: return theme.muted
        default: return theme.ink
        }
    }

    private func dualValueColor(remaining: Int, emphasized: Bool) -> Color {
        let tone = PulseQuotaTone.from(remaining: remaining)
        switch tone {
        case .spent: return theme.spent
        case .critical: return theme.red
        case .caution: return theme.amber
        case .healthy: return emphasized ? theme.ink : theme.ink.opacity(0.76)
        case .unknown: return theme.muted
        }
    }

    private var queuedIDs: Set<UUID> { Set(model.queue.prefix(2).map(\.id)) }

    private var watchedRows: [(UUID, CompanionThread?)] {
        let queued = queuedIDs
        return model.favorites.ids.filter { !queued.contains($0) }.map { ($0, model.feed[$0]) }
    }

    private var otherRows: [CompanionThread] {
        let shown = Set(model.favorites.ids).union(queuedIDs)
        return (model.feed.rows ?? []).filter { !shown.contains($0.id) }
    }

    var body: some View {
        let railScale = FloatingPlacement.clampRailScale(model.floatingRailScale)
        let scaledW = CGFloat(FloatingPlacement.scaledCanvasWidth(scale: railScale))
        let scaledH = CGFloat(FloatingPlacement.scaledCanvasHeight(logicalHeight: Double(dock.canvasHeight), scale: railScale))
        let scaleAnchor: UnitPoint = (dock.side == .right) ? .topTrailing : .topLeading
        let frameAlign: Alignment = (dock.side == .right) ? .topTrailing : .topLeading
        ZStack(alignment: .topLeading) {
            Color.clear
            if dock.mode == .docked {
                dockedSliverView
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: dock.side == .right ? .topTrailing : .topLeading)
            } else {
                // 详情气泡与侧轨分离为独立图层，气泡显隐或高度变化不参与侧轨布局，彻底消除侧轨抖动。
                ZStack(alignment: dock.side == .right ? .topLeading : .topTrailing) {
                    Color.clear
                    if dock.mode == .expanded {
                        detailBubblePanel.transition(.opacity)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: dock.mode == .expanded)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                railView
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: dock.side == .right ? .topTrailing : .topLeading)
            }
        }
        .transaction { if reduceMotion { $0.disablesAnimations = true; $0.animation = nil } }
        .environment(\.floatingTheme, theme)
        .frame(width: CGFloat(FloatingPlacement.canvasWidth),
               height: dock.canvasHeight,
               alignment: .topLeading)
        .scaleEffect(CGFloat(railScale), anchor: scaleAnchor)
        .frame(width: scaledW, height: scaledH, alignment: frameAlign)
    }

    private var dockedSliverView: some View {
        let attachedHeight = FloatingPlacement.multiAppLayout(slots: railSlots, attached: true, hasPager: pageCount > 1, hasTopPin: hasTopNetworkPin, hasPanelButton: true).railHeight
        let topOffset = max(0.0, (attachedHeight - FloatingPlacement.sliverHeight) / 2.0)
        let sliverShape = DockBerthShape(side: dock.side, openness: 0)
        return HStack(spacing: 0) {
            if dock.side == .right { Spacer(minLength: 0) }
            sliverShape
                .fill(theme.surface)
                .overlay {
                    if theme.needsOutline {
                        sliverShape.stroke(theme.outline, lineWidth: 2)
                    }
                }
                .clipShape(sliverShape)
                .frame(width: CGFloat(FloatingPlacement.sliverWidth),
                       height: CGFloat(FloatingPlacement.sliverHeight))
            if dock.side == .left { Spacer(minLength: 0) }
        }
        .frame(width: CGFloat(FloatingPlacement.sliverHitWidth),
               height: CGFloat(FloatingPlacement.sliverHeight))
        .padding(.top, CGFloat(topOffset))
    }

    private var railView: some View {
        let layout = railLayout
        return ZStack(alignment: .top) {
            if dock.attached {
                let berthShape = DockBerthShape(side: dock.side, openness: 1)
                berthShape
                    .fill(theme.surface)
                    .overlay {
                        if theme.needsOutline {
                            berthShape.stroke(theme.outline, lineWidth: 2)
                        }
                    }
                    .clipShape(berthShape)
            } else {
                Capsule(style: .circular)
                    .fill(theme.surface)
                    .overlay {
                        if theme.needsOutline {
                            Capsule(style: .circular)
                                .strokeBorder(theme.outline, lineWidth: 1)
                        }
                    }
            }

            if !dock.attached {
                if !hasTopNetworkPin && dock.reorderingApp != nil && pageCount > 1 && currentPage > 0 {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(dock.reorderEdgeDirection == -1 ? theme.green : theme.muted.opacity(0.85))
                        .scaleEffect(dock.reorderEdgeDirection == -1 ? 1.18 : 1.0)
                        .animation(.easeOut(duration: 0.12), value: dock.reorderEdgeDirection)
                        .padding(.top, 5)
                } else {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(theme.grabMark)
                        .frame(width: 14, height: 2)
                        .opacity(dock.isHoveringRail ? 1 : 0)
                        .padding(.top, 9)
                }
            } else if !hasTopNetworkPin && dock.reorderingApp != nil && pageCount > 1 && currentPage > 0 {
                Image(systemName: "chevron.up")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(dock.reorderEdgeDirection == -1 ? theme.green : theme.muted.opacity(0.85))
                    .scaleEffect(dock.reorderEdgeDirection == -1 ? 1.18 : 1.0)
                    .animation(.easeOut(duration: 0.12), value: dock.reorderEdgeDirection)
                    .padding(.top, 26)
            }

            if let topPin = layout.topPinSlot {
                let isWindowActive = model.floatingVisible && dock.motionVisible && dock.mode != .docked
                PulseNetworkSlotView(
                    snapshot: model.networkHealth,
                    motionEnabled: model.floatingLivingMotion && !model.focusProfile.isMinimalFocus,
                    isWindowActive: isWindowActive
                )
                .padding(.top, CGFloat(topPin.top - 2))
            }

            if let dividerY = layout.topDividerY {
                if dock.reorderingApp != nil && pageCount > 1 && currentPage > 0 {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(dock.reorderEdgeDirection == -1 ? theme.green : theme.muted.opacity(0.85))
                        .scaleEffect(dock.reorderEdgeDirection == -1 ? 1.18 : 1.0)
                        .animation(.easeOut(duration: 0.12), value: dock.reorderEdgeDirection)
                        .padding(.top, CGFloat(dividerY - 5))
                } else {
                    Rectangle()
                        .fill(theme.divider)
                        .frame(width: 34, height: 1)
                        .padding(.top, CGFloat(dividerY))
                }
            }

            ForEach(Array(visiblePageApps.enumerated()), id: \.element) { index, appID in
                let slot = layout.slots[min(index, layout.slots.count - 1)]
                let display = model.railQuota(appID)
                let tel = model.railSpeed(appID)
                let live = model.isLive(appID)
                let tone = PulseQuotaTone.from(remaining: model.bottleneck(appID)?.statusPercent)
                let currentMood = model.brandMood(for: appID)
                let mood: PulseBrandMood = (!model.showTasks && currentMood == .attention) || (!model.showQuota && currentMood == .spent) ? .idle : currentMood
                let isWindowActive = model.floatingVisible && dock.motionVisible && dock.mode != .docked

                let isReordering = (dock.reorderingApp == appID)

                VStack(spacing: 0) {
                    PulseQuotaRingView(
                        appID: appID,
                        remaining: display.outer?.statusPercent,
                        secondaryRemaining: display.inner?.statusPercent,
                        mood: mood,
                        speedTps: live ? tel?.tokensPerSecond : nil,
                        motionEnabled: model.floatingLivingMotion && !model.focusProfile.isMinimalFocus,
                        isWindowActive: isWindowActive
                    )
                    if !model.showQuota { Color.clear.frame(height: 19) }
                    else if let outer = display.outer, let inner = display.inner {
                        let innerTighter = inner.remainingPercent < outer.remainingPercent
                        VStack(spacing: 1) {
                            dualQuotaLine(
                                tag: outer.shortTag.isEmpty ? "5h" : outer.shortTag,
                                remaining: outer.statusPercent, text: outer.percentText,
                                emphasized: !innerTighter
                            )
                            dualQuotaLine(
                                tag: inner.shortTag.isEmpty ? "周" : inner.shortTag,
                                remaining: inner.statusPercent, text: inner.percentText,
                                emphasized: innerTighter
                            )
                        }
                        .padding(.top, 3)
                    } else {
                        Text(verbatim: display.outer?.percentText ?? "—")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(valueColor(for: tone))
                            .frame(height: 15)
                            .padding(.top, 4)
                    }
                    // 方案 1：外轨 >= 100 自动取整（如 171 tok/s），微收字号并留足两侧与底部圆弧边距（详情气泡仍保留 1 位小数）。
                    if let tel {
                        let valueText = tel.tokensPerSecond >= 100
                            ? String(format: "%.0f", tel.tokensPerSecond)
                            : String(format: "%.1f", tel.tokensPerSecond)
                        HStack(alignment: .firstTextBaseline, spacing: 1) {
                            Text(verbatim: live ? valueText : "上次 " + valueText)
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle((live ? theme.green : theme.muted))
                            if live {
                                Text(verbatim: "tok/s")
                                    .font(.system(size: 8, weight: .medium, design: .rounded))
                                    .foregroundStyle(theme.green)
                            }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(width: CGFloat(FloatingPlacement.railWidth - 8), height: 13)
                        .help(model.speedLabel(appID, tel))
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, isReordering ? 2 : 0)
                .background(
                    Group {
                        if isReordering {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(theme.subtleFill)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(theme.green.opacity(0.65), lineWidth: 1)
                                )
                                .padding(.horizontal, 4)
                        }
                    }
                )
                .scaleEffect(isReordering ? 1.04 : 1.0)
                .animation(.easeOut(duration: 0.14), value: isReordering)
                .frame(width: CGFloat(FloatingPlacement.railWidth), alignment: .top)
                .padding(.top, CGFloat(slot.top - 2))
            }

            if pageCount > 1 {
                let isFlippingPrev = (dock.reorderEdgeDirection == -1)
                let isFlippingNext = (dock.reorderEdgeDirection == 1)
                HStack(spacing: 2) {
                    Text("‹")
                        .font(.system(size: 16, weight: isFlippingPrev ? .bold : .regular))
                        .foregroundStyle(isFlippingPrev ? theme.green : theme.ink)
                        .frame(width: 16, height: 24)
                    Text(verbatim: "\(currentPage + 1)/\(pageCount)")
                        .font(.system(size: 11, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle((isFlippingPrev || isFlippingNext) ? theme.green : theme.muted)
                    Text("›")
                        .font(.system(size: 16, weight: isFlippingNext ? .bold : .regular))
                        .foregroundStyle(isFlippingNext ? theme.green : theme.ink)
                        .frame(width: 16, height: 24)
                }
                .frame(width: CGFloat(FloatingPlacement.railWidth - 8), height: 24)
                .background(
                    Group {
                        if isFlippingNext {
                            Capsule(style: .continuous)
                                .fill(theme.green.opacity(0.18))
                                .overlay(
                                    Capsule(style: .continuous)
                                        .stroke(theme.green.opacity(0.65), lineWidth: 1)
                                )
                        }
                    }
                )
                .animation(.easeOut(duration: 0.12), value: dock.reorderEdgeDirection)
                .padding(.top, CGFloat(layout.pagerTopY ?? (layout.railHeight - 36)))
            }

            if let bottomDivY = layout.bottomDividerY, let btnTop = layout.bottomPanelButtonTop {
                Rectangle()
                    .fill(theme.divider)
                    .frame(width: 24, height: 1)
                    .padding(.top, CGFloat(bottomDivY))

                ZStack {
                    Capsule(style: .continuous)
                        .fill(dock.isHoveringPanelButton ? theme.subtleFill : Color.clear)
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(dock.isHoveringPanelButton ? theme.subtleStroke : Color.clear, lineWidth: 1)
                        )
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(dock.isHoveringPanelButton ? theme.ink : theme.muted.opacity(0.82))
                }
                .frame(width: 36, height: CGFloat(FloatingPlacement.panelButtonHeight))
                .animation(.easeOut(duration: 0.12), value: dock.isHoveringPanelButton)
                .padding(.top, CGFloat(btnTop))
                .help("打开控制中心面板")
            }
        }
        .frame(width: CGFloat(FloatingPlacement.railWidth), height: CGFloat(layout.railHeight))
    }

    private var detailBubblePanel: some View {
        let leadingPad: CGFloat = dock.side == .left ? 38 : 18
        let trailingPad: CGFloat = dock.side == .right ? 38 : 18
        let isNetwork = showingNetworkBubble
        let ringCenterY: Double = {
            if isNetwork, let topPin = railLayout.topPinSlot {
                return topPin.ringCenterY
            }
            return railLayout.slots[min(activePageSlotIndex, railLayout.slots.count - 1)].ringCenterY
        }()
        let panelTopOffset = FloatingPlacement.panelTopOffset(forRingCenterY: ringCenterY, attached: dock.attached)
        let pointerCentre = CGFloat(ringCenterY - panelTopOffset)
        let snap = activeSnapshot
        let bubbleShape = UsageBubbleShape(side: dock.side, pointerCentre: pointerCentre)

        return VStack(alignment: .leading, spacing: 0) {
            // Header（高 24，底距 14）
            HStack(spacing: 4) {
                if isNetwork {
                    let net = model.networkHealth
                    HStack(spacing: 7) {
                        Image(systemName: NetworkHealthPalette.interfaceSymbol(for: net.interface, physicalStatus: net.physicalStatus))
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(theme.color(for: net.physicalStatus))
                        Text("网络监测")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(theme.ink)
                    }
                } else {
                    HStack(spacing: 8) {
                        PulseAppBrandGlyph(
                            appID: activeApp,
                            size: 16,
                            muted: false,
                            inkColor: theme.ink,
                            mutedColor: theme.muted,
                            claudeTint: theme.claudeBrand,
                            showBacking: theme.needsBrandBacking(for: activeApp),
                            backingFill: theme.brandBackingFill,
                            backingStroke: theme.brandBackingStroke
                        )
                        Text(verbatim: activeApp.displayName)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(theme.ink)
                    }
                }
                Spacer()
                HStack(spacing: 2) {
                    if !isNetwork && apps.count > 1 {
                        Button {
                            _ = model.moveVisibleApp(activeApp, by: -1)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(model.canMoveVisibleApp(activeApp, by: -1) ? theme.muted : theme.muted.opacity(0.32))
                                .frame(width: 20, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.canMoveVisibleApp(activeApp, by: -1))
                        .help("上移一位（也可长按外轨图标 0.35 秒上下拖动排序）")

                        Button {
                            _ = model.moveVisibleApp(activeApp, by: 1)
                        } label: {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(model.canMoveVisibleApp(activeApp, by: 1) ? theme.muted : theme.muted.opacity(0.32))
                                .frame(width: 20, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.canMoveVisibleApp(activeApp, by: 1))
                        .help("下移一位（也可长按外轨图标 0.35 秒上下拖动排序）")
                    }

                    Button {
                        if isNetwork {
                            model.onOpenControlCenter?(.diagnostics)
                        } else {
                            model.onOpenControlCenter?(.overview)
                        }
                        if !dock.pinned { onCollapse() }
                    } label: {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.muted)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("打开控制中心面板")

                    Button(action: onTogglePin) {
                        PulseVectorIcon(name: .pin, filled: dock.pinned, size: 15)
                            .foregroundStyle(dock.pinned ? theme.ink : theme.muted)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(dock.pinned ? "取消固定面板" : "固定面板")

                    Button(action: onCollapse) {
                        PulseVectorIcon(name: .close, size: 15)
                            .foregroundStyle(theme.muted)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("收起面板")
                }
            }
            .frame(height: 24)
            .padding(.bottom, 14)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    if isNetwork {
                        PulseNetworkBubbleBodyView(
                            model: model,
                            showLayerDetails: $dock.showNetworkLayerDetails,
                            onOpenDiagnostics: {
                                model.onOpenControlCenter?(.diagnostics)
                                if !dock.pinned { onCollapse() }
                            }
                        )
                    } else {
                    if model.showTasks && activeApp == .codex { AttentionList(model: model, compact: true) }
                    if model.showQuota {
                        quotaCardsSection(for: snap)
                        QuotaActions(model: model, app: activeApp, inBubble: true)
                            .foregroundStyle(theme.muted).padding(.top, 3)
                    }
                    if model.showSpeed, let telemetry = activeTelemetry { telemetrySection(telemetry) }
                    if !model.focusProfile.isMinimalFocus {
                        DisclosureGroup("浮窗设置", isExpanded: $dock.showFloatingSettings) {
                            // 浮窗形态、贴边收回、拖边吸附、活体动效与网络监测开关
                            VStack(spacing: 8) {
                                HStack(spacing: 6) {
                                    Text("浮窗样式")
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(theme.muted)
                                    Spacer(minLength: 4)
                                    HStack(spacing: 2) {
                                        ForEach(FloatingRailStyle.allCases) { style in
                                            let selected = model.floatingRailStyle == style
                                            Button {
                                                model.setFloatingRailStyle(style)
                                            } label: {
                                                Text(verbatim: style.shortTitle(language: model.appLanguage))
                                                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular, design: .rounded))
                                                    .foregroundStyle(selected ? theme.ink : theme.muted)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 3)
                                                    .background(
                                                        selected ? theme.actionButtonBg : Color.clear,
                                                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                    )
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                            .stroke(selected ? theme.green.opacity(0.65) : Color.clear, lineWidth: 1)
                                                    )
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(2)
                                    .background(theme.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }

                                HStack {
                                    Text("贴边自动收回")
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(theme.muted)
                                    Spacer()
                                    Toggle("", isOn: Binding(
                                        get: { model.floatingDockAutoRetract },
                                        set: { newValue in
                                            model.setFloatingDockAutoRetract(newValue)
                                        }
                                    ))
                                    .labelsHidden()
                                    .toggleStyle(.checkbox)
                                    .tint(theme.green)
                                }

                                if model.floatingRailStyle == .capsule {
                                    HStack {
                                        Text("拖边自动贴边")
                                            .font(.system(size: 12, design: .rounded))
                                            .foregroundStyle(theme.muted)
                                        Spacer()
                                        Toggle("", isOn: Binding(
                                            get: { model.floatingAutoDock },
                                            set: { newValue in
                                                if newValue != model.floatingAutoDock { model.toggleFloatingAutoDock() }
                                            }
                                        ))
                                        .labelsHidden()
                                        .toggleStyle(.checkbox)
                                        .tint(theme.green)
                                    }
                                }

                                HStack {
                                    Text("图标动效")
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(theme.muted)
                                    Spacer()
                                    Toggle("", isOn: Binding(
                                        get: { model.floatingLivingMotion },
                                        set: { newValue in
                                            if newValue != model.floatingLivingMotion { model.toggleFloatingLivingMotion() }
                                        }
                                    ))
                                    .labelsHidden()
                                    .toggleStyle(.checkbox)
                                    .tint(theme.green)
                                }

                                HStack {
                                    Text("网络监测")
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(theme.muted)
                                    Spacer()
                                    Toggle("", isOn: Binding(
                                        get: { model.floatingNetworkMonitor },
                                        set: { newValue in
                                            if newValue != model.floatingNetworkMonitor { model.toggleFloatingNetworkMonitor() }
                                        }
                                    ))
                                    .labelsHidden()
                                    .toggleStyle(.checkbox)
                                    .tint(theme.green)
                                }

                                HStack {
                                    Text("浮窗大小")
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(theme.muted)
                                    Spacer()
                                    let scaleVal = FloatingPlacement.clampRailScale(model.floatingRailScale)
                                    let scalePct = FloatingPlacement.railScalePercent(scaleVal)
                                    HStack(spacing: 0) {
                                        Button {
                                            model.adjustFloatingRailScale(by: -FloatingPlacement.railScaleStep)
                                        } label: {
                                            Text("−")
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .foregroundStyle(scaleVal > FloatingPlacement.minRailScale + 0.001 ? theme.ink : theme.muted.opacity(0.35))
                                                .frame(width: 22, height: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(scaleVal <= FloatingPlacement.minRailScale + 0.001)
                                        .help("缩小浮窗（最小 75%）")

                                        Button {
                                            model.resetFloatingRailScale()
                                        } label: {
                                            Text(verbatim: "\(scalePct)%")
                                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                                .monospacedDigit()
                                                .foregroundStyle(theme.ink)
                                                .frame(minWidth: 36, minHeight: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .help("点击恢复默认大小（100%）")

                                        Button {
                                            model.adjustFloatingRailScale(by: FloatingPlacement.railScaleStep)
                                        } label: {
                                            Text("+")
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .foregroundStyle(scaleVal < FloatingPlacement.maxRailScale - 0.001 ? theme.ink : theme.muted.opacity(0.35))
                                                .frame(width: 22, height: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(scaleVal >= FloatingPlacement.maxRailScale - 0.001)
                                        .help("放大浮窗（最大 150%）")
                                    }
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(theme.subtleFill)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .stroke(theme.subtleStroke, lineWidth: 1)
                                            )
                                    )
                                }

                                HStack {
                                    Text("每页数量")
                                        .font(.system(size: 12, design: .rounded))
                                        .foregroundStyle(theme.muted)
                                    Spacer()
                                    HStack(spacing: 0) {
                                        Button {
                                            model.adjustFloatingAppsPerPage(by: -1)
                                        } label: {
                                            Text("−")
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .foregroundStyle(perPage > FloatingPlacement.minAppsPerPage ? theme.ink : theme.muted.opacity(0.35))
                                                .frame(width: 22, height: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(perPage <= FloatingPlacement.minAppsPerPage)
                                        .help("减少每页显示的应用数量")

                                        Text(verbatim: "\(perPage)")
                                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                            .monospacedDigit()
                                            .foregroundStyle(theme.ink)
                                            .frame(minWidth: 20)

                                        Button {
                                            model.adjustFloatingAppsPerPage(by: 1)
                                        } label: {
                                            Text("+")
                                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                                .foregroundStyle(perPage < FloatingPlacement.maxAppsPerPage ? theme.ink : theme.muted.opacity(0.35))
                                                .frame(width: 22, height: 20)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(perPage >= FloatingPlacement.maxAppsPerPage)
                                        .help("增加每页显示的应用数量（设为 9 即全部同页显示）")
                                    }
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(theme.subtleFill)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .stroke(theme.subtleStroke, lineWidth: 1)
                                            )
                                    )
                                }
                            }
                            .padding(.bottom, 12)

                        }.font(.caption).padding(.vertical, 8)
                    }
                    // 非 Codex 应用的授权与读取控制（对齐 PublicAccountControls.jsx）
                    if activeApp != .codex {
                        accountControlsSection(for: snap)
                    }

                    // Codex 专属：任务列表与重点关注
                    if model.showTasks && !model.focusProfile.isMinimalFocus && activeApp == .codex {
                        taskSection
                    }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    FrameObserverView { size, _ in
                        let clamped = min(max(size.height, 48), 408)
                        if abs(dock.measuredContentHeight - clamped) > 0.5 {
                            DispatchQueue.main.async {
                                if abs(dock.measuredContentHeight - clamped) > 0.5 {
                                    dock.measuredContentHeight = clamped
                                }
                            }
                        }
                    }
                )
            }
            .id(isNetwork ? "network" : activeApp.rawValue)
            .scrollIndicators(.hidden)
            .frame(height: min(max(dock.measuredContentHeight, 48), 408))

            // Footer（1px 顶边）
            VStack(spacing: 0) {
                Rectangle().fill(theme.line).frame(height: 1)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
                HStack(spacing: 6) {
                    if isNetwork {
                        let net = model.networkHealth
                        let cadenceText = "\(Int(net.pollingIntervalSeconds.rounded()))s"
                        let refreshHelp = net.updatedAt.map { "立即复测（上次 \(Self.netTimeFormatter.string(from: $0)) · 每 \(cadenceText) 自动检测）" } ?? "立即复测"
                        Button {
                            model.onOpenControlCenter?(.diagnostics)
                            if !dock.pinned { onCollapse() }
                        } label: {
                            Text("完整诊断")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.proxyCyan)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("打开控制中心查看完整 5 层诊断、异常黑匣子与历史记录")
                        Spacer(minLength: 4)
                        Button { model.refreshNetworkHealth() } label: {
                            Text("复测")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.ink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(refreshHelp)
                    } else {
                        Spacer(minLength: 4)
                        Button { model.openUsageBilling(for: activeApp) } label: {
                            Text("账单")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.green)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        QuotaRefreshButton(model: model, app: activeApp)
                            .buttonStyle(.plain)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(theme.ink)
                            .padding(.horizontal, 2)
                    }
                    Button(action: onDockToEdge) {
                        HStack(spacing: 4) {
                            PulseVectorIcon(name: .dock, size: 13)
                                .foregroundStyle(theme.ink)
                            Text("贴边收起").lineLimit(1).fixedSize()
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.ink)
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 18)
        .padding(.bottom, 14)
        .padding(.leading, leadingPad)
        .padding(.trailing, trailingPad)
        .frame(minWidth: CGFloat(FloatingPlacement.panelWidth),
               maxWidth: CGFloat(FloatingPlacement.panelWidth),
               minHeight: max(pointerCentre + 42, 200),
               alignment: .topLeading)
        .background(
            bubbleShape
                .fill(theme.surface)
                .overlay {
                    if theme.needsOutline {
                        bubbleShape.stroke(theme.outline, lineWidth: 2)
                    }
                }
                .clipShape(bubbleShape)
        )
        .preferredColorScheme(theme.colorScheme)
        .background(
            FrameObserverView { size, view in
                onBubbleAnchorView(view)
                guard size.height > 60 else { return }
                if abs(dock.measuredPanelHeight - size.height) > 0.5 {
                    DispatchQueue.main.async {
                        if abs(dock.measuredPanelHeight - size.height) > 0.5 {
                            dock.measuredPanelHeight = size.height
                            onPanelHeightChange(size.height)
                        }
                    }
                }
            }
        )
        .padding(.top, CGFloat(panelTopOffset))
    }

    private func dualQuotaLine(tag: String, remaining: Int, text: String, emphasized: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2.5) {
            Text(verbatim: tag)
                .font(.system(size: 9, weight: emphasized ? .bold : .medium, design: .rounded))
                .foregroundStyle(emphasized && remaining == 0 ? theme.spent : theme.muted)
            Text(verbatim: text)
                .font(.system(size: emphasized ? 10.5 : 10, weight: emphasized ? .semibold : .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(dualValueColor(remaining: remaining, emphasized: emphasized))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .frame(width: CGFloat(FloatingPlacement.railWidth - 6), height: 12.5)
    }

    @ViewBuilder
    private func quotaCardsSection(for snap: AppQuotaSnapshot) -> some View {
        let display = model.railDisplay(for: snap.id)
        let windows = snap.prioritizedWindows(pinnedGroup: display.activeGroup)
        if snap.quotaState == .ready, let primary = windows.first {
            if model.focusProfile.isMinimalFocus {
                if let group = primary.group { Text(group).font(.caption).foregroundStyle(theme.muted) }
                quotaBarCard(label: primary.label, window: primary)
            } else if display.availableGroups.count > 1 {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(display.availableGroups, id: \.self) { groupName in
                        let groupWindows = windows.filter { $0.group == groupName }
                        let isSelected = (display.activeGroup == groupName)
                        let isPinned = (isSelected && display.isGroupPinned)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Text(verbatim: groupName)
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(isSelected ? theme.ink : theme.muted)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Button {
                                    model.togglePinnedQuotaGroup(for: snap.id, group: groupName)
                                } label: {
                                    Text(verbatim: isPinned ? "已固定外轨" : (isSelected ? "外轨自动" : "固定到外轨"))
                                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(isPinned ? theme.green : (isSelected ? theme.ink : theme.muted))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(isPinned ? theme.green.opacity(0.16) : (isSelected ? theme.subtleFill : theme.subtleFill.opacity(0.65)))
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(isPinned ? "点击恢复自动切换最低剩余模型组" : "将此模型组固定显示在外轨双环")
                            }
                            ForEach(groupWindows) { window in
                                let shortTitle = window.label.hasPrefix(groupName + " ")
                                    ? String(window.label.dropFirst(groupName.count + 1))
                                    : window.label
                                quotaBarCard(label: shortTitle, window: window)
                            }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(windows) { window in
                        quotaBarCard(label: window.label, window: window)
                    }
                }
            }
        } else if snap.resetting.isEmpty {
            Text(verbatim: quotaStatusMessage(for: snap))
                .font(.system(size: 12)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func quotaBarCard(label: String, window: QuotaWindow) -> some View {
        let tone = PulseQuotaTone.from(remaining: window.statusPercent)
        let reset = window.resetDescription(now: model.now)
        if window.remainingPercent == 0 {
            VStack(alignment: .leading, spacing: 5) {
                Label(window.quotaTitle + "已用完", systemImage: "exclamationmark.circle.fill")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.spent)
                HStack(spacing: 4) {
                    Text(reset).foregroundStyle(theme.ink).monospacedDigit()
                    Spacer(minLength: 2)
                    if !model.watches.contains(where: { $0.id == window.watchID(activeApp) }) {
                        Button("恢复时提醒我") { model.watch(activeApp, window) }
                            .controlSize(.small).fixedSize()
                    }
                }
                .font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(9)
            .background(theme.subtleFill.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
        } else {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(verbatim: label).foregroundStyle(theme.ink).lineLimit(1)
                    Spacer(minLength: 6)
                    Text(verbatim: window.percentText).monospacedDigit().fontWeight(.semibold)
                        .foregroundStyle(valueColor(for: tone))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(theme.track)
                        Capsule().fill(theme.color(for: tone))
                            .frame(width: max(3, geo.size.width * CGFloat(window.remainingPercent) / 100))
                    }
                }.frame(height: 5)
                Text(reset).font(.system(size: 11)).monospacedDigit().foregroundStyle(theme.muted)
            }.font(.system(size: 12, design: .rounded))
        }
    }

    private func quotaStatusMessage(for snap: AppQuotaSnapshot) -> String {
        if let notice = snap.notice, !notice.isEmpty { return model.safeStatus(notice) }
        switch snap.quotaState {
        case .loading: return "正在读取额度…"
        case .authorizing: return "等待官方页面授权…"
        case .signedOut: return "尚未授权，请点击下方登录"
        case .unsupported: return "此产品额度尚未接入"
        case .rateLimited: return "服务限流，稍后重试"
        case .error: return "读取失败，暂不展示旧读数"
        default: return "暂无可用额度数据"
        }
    }

    private func accountControlsSection(for snap: AppQuotaSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if snap.quotaState == .ready, let notice = snap.notice, !notice.isEmpty {
                Text(verbatim: model.safeStatus(notice))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }

            if activeApp == .antigravity || activeApp.canAuthorize {
                HStack(spacing: 10) {
                    if activeApp == .antigravity {
                        if snap.readMode == .off {
                            pulseActionButton("允许官方 CLI 查询") { model.enableAntigravityCLI() }
                        } else {
                            Button("停止读取") { model.disconnectApp(.antigravity) }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.ink)
                        }
                    } else if activeApp.canAuthorize {
                        if snap.quotaState == .authorizing {
                            pulseActionButton("取消登录") { model.cancelAppAuthorization(activeApp) }
                        } else if snap.readMode == .off || snap.quotaState == .signedOut || !snap.hasStoredCredential {
                            pulseActionButton("使用官方网页登录") { model.authorizeApp(activeApp) }
                        } else {
                            Button("重新授权") { model.authorizeApp(activeApp) }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.ink)
                            Button("停止读取") { model.disconnectApp(activeApp) }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.muted)
                        }
                    }
                }
                .padding(.top, 10)
            }

        }
    }

    private func pulseActionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.actionButtonBg, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func telemetrySection(_ tel: ThreadTelemetry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(theme.line).frame(height: 1)
                .padding(.top, 12)
                .padding(.bottom, 2)

            Button {
                withAnimation(.easeOut(duration: 0.16)) { dock.showSpeedDetails.toggle() }
            } label: {
                HStack(spacing: 6) {
                    SpeedometerGlyph(
                        speed: tel.tokensPerSecond,
                        size: 16,
                        fixedTint: model.isLive(activeApp) ? theme.green : theme.muted
                    )
                    Text(verbatim: model.speedLabel(activeApp, tel)).lineLimit(1).minimumScaleFactor(0.80)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(model.isLive(activeApp) ? theme.green : theme.muted)
                    Spacer()
                    if model.isLive(activeApp), let ratio = tel.contextUsageRatio {
                        let percent = Int((ratio * 100).rounded())
                        Text(verbatim: "上下文 \(percent)%")
                            .font(.system(size: 12, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ratio >= 0.85 ? theme.amber : theme.muted)
                    }
                    Image(systemName: dock.showSpeedDetails ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if dock.showSpeedDetails {
                HStack(alignment: .top, spacing: 0) {
                    pulseMetric("本步输出", "\(Self.formatTokens(tel.lastOutputTokens)) (\(String(format: "%.1fs", tel.lastStepDuration)))")
                    Spacer(minLength: 8)
                    pulseMetric("均值", String(format: "%.1f", tel.averageTokensPerSecond ?? tel.tokensPerSecond))
                    Spacer(minLength: 8)
                    pulseMetric("峰值", String(format: "%.1f", tel.peakTokensPerSecond ?? tel.tokensPerSecond))
                }

                if tel.recentSpeeds.count >= 2 {
                    PulseSpeedSparkline(values: tel.recentSpeeds)
                }

                if let ratio = tel.contextUsageRatio,
                   let used = tel.contextUsedTokens,
                   let window = tel.contextWindowTokens {
                    let ctxTone: Color = ratio >= 0.90 ? theme.red : (ratio >= 0.75 ? theme.amber : theme.green)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("上下文占用")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.muted)
                            Spacer()
                            Text(verbatim: "\(Self.formatTokens(used)) / \(Self.formatTokens(window))")
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(theme.ink)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 3).fill(theme.track)
                                RoundedRectangle(cornerRadius: 3).fill(ctxTone)
                                    .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                            }
                        }
                        .frame(height: 6)
                    }
                }

                if let cacheRatio = tel.cacheHitRatio,
                   let cached = tel.cachedInputTokens,
                   let denom = tel.totalInputTokens ?? tel.contextUsedTokens {
                    HStack {
                        Text("缓存命中")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(theme.muted)
                        Spacer()
                        Text(verbatim: String(format: "%.1f%% (%@/%@)", cacheRatio * 100, Self.formatTokens(cached), Self.formatTokens(denom)))
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(theme.ink)
                    }
                }
            }
        }
    }

    private func pulseMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(theme.muted)
            Text(verbatim: value)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(theme.ink)
                .lineLimit(1)
        }
    }

    private var taskSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !watchedRows.isEmpty {
                HStack {
                    Text("重点关注")
                    Spacer()
                    Text(verbatim: "\(watchedRows.count)")
                        .monospacedDigit()
                }
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(theme.muted)
                .padding(.top, 14)
                .padding(.bottom, 7)

                ForEach(watchedRows, id: \.0) { id, task in
                    pulseTaskRow(id: id, task: task, watched: true)
                }
            }

            if !otherRows.isEmpty {
                HStack {
                    Text(watchedRows.isEmpty && queuedIDs.isEmpty ? "任务" : "其他任务")
                    Spacer()
                    Text(verbatim: "\(otherRows.count)")
                        .monospacedDigit()
                }
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(theme.muted)
                .padding(.top, 14)
                .padding(.bottom, 7)

                ForEach(otherRows) { task in
                    pulseTaskRow(id: task.id, task: task, watched: false)
                }
            } else if model.feed.rows == nil {
                Text(model.connected ? "正在读取任务…" : "任务暂不可用")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(theme.muted)
                    .padding(.top, 10)
            }
        }
    }

    private func pulseTaskRow(id: UUID, task: CompanionThread?, watched: Bool) -> some View {
        let rawTitle = task?.title ?? CompanionThread.fallbackTitle(id)
        let title = model.focusProfile.maskedTaskTitle(rawTitle, language: model.appLanguage)
        let state = task?.state
        let iconName: PulseIconName
        let iconColor: Color
        switch state {
        case .running: iconName = .running; iconColor = theme.green
        case .completed: iconName = .check; iconColor = theme.green
        case .attention: iconName = .attention; iconColor = theme.amber
        default: iconName = .unavailable; iconColor = theme.muted
        }
        let watchDisabled = !watched && model.favorites.ids.count >= Favorites.limit

        return HStack(spacing: 4) {
            Button { onOpenTask(id) } label: {
                HStack(spacing: 8) {
                    PulseVectorIcon(name: iconName, size: 15)
                        .foregroundStyle(iconColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: title)
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(theme.ink)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        HStack(spacing: 6) {
                            Text(verbatim: state?.rawValue ?? "暂不可用")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(theme.muted)
                            if model.showSpeed, let tel = task?.telemetry, tel.isLive(running: task?.state == .running, now: model.now) {
                                Text(verbatim: String(format: "%.1f tok/s", tel.tokensPerSecond))
                                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(theme.green)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(task == nil)

            Button { model.toggleFavorite(id) } label: {
                PulseVectorIcon(name: .star, filled: watched, size: 15)
                    .foregroundStyle(watched ? theme.ink : theme.muted)
                    .frame(width: 24, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(watchDisabled)
            .opacity(watchDisabled ? 0.45 : 1)
            .help(watchDisabled ? "最多关注 5 项" : (watched ? "取消关注" : "关注任务"))
        }
    }

    private static func formatTokens(_ count: Int) -> String {
        if count >= 1_000_000 { return String(format: "%.2fM", Double(count) / 1_000_000) }
        if count >= 1_000 { return String(format: "%.1fK", Double(count) / 1_000) }
        return String(count)
    }

    private static let netTimeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()
}

private final class NonActivatingPulsePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // 侧轨屏内保护由 FloatingPlacement 显式管理；允许透明预留画布超出屏幕/菜单栏边界，避免 setFrame 与 setFrameOrigin 产生位置跳动。
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class PulseCanvasHostView: NSView {
    weak var bubbleAnchorView: NSView?
    var railHitRectProvider: (() -> CGRect)?
    var panelHitRectProvider: (() -> CGRect?)?
    var railScaleProvider: (() -> Double)?
    var onHoverRailChanged: ((Bool, NSPoint?) -> Void)?
    var onHoverPanelActive: (() -> Void)?
    var onRailClick: ((Double, Double) -> Void)?
    var canReorderAtYProvider: ((Double) -> Bool)?
    var onReorderStart: ((Double) -> Bool)?
    var onReorderMove: ((Double) -> Void)?
    var onReorderEnd: (() -> Void)?
    var onDragStart: (() -> Void)?
    var onDragMove: ((Double, Double) -> Void)?
    var onDragEnd: ((Double, Double) -> Void)?
    var contextMenuProvider: (() -> NSMenu)?

    private var tracking: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func liveBubbleRectInCanvas() -> CGRect? {
        guard let anchor = bubbleAnchorView,
              anchor.window != nil,
              anchor.bounds.width > 40,
              anchor.bounds.height > 40 else { return nil }
        return anchor.convert(anchor.bounds, to: self)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if let rail = railHitRectProvider?(), rail.contains(local) {
            return self
        }
        if let panel = panelHitRectProvider?(), panel.contains(local) {
            return super.hitTest(point)
        }
        return nil
    }

    override func mouseEntered(with event: NSEvent) {
        updateHover(for: event)
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover(for: event)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverRailChanged?(false, nil)
    }

    private func updateHover(for event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        if let rail = railHitRectProvider?(), rail.contains(local) {
            onHoverRailChanged?(true, local)
        } else {
            onHoverRailChanged?(false, nil)
            if let panel = panelHitRectProvider?(), panel.insetBy(dx: -8, dy: -8).contains(local) {
                onHoverPanelActive?()
            }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let local = convert(event.locationInWindow, from: nil)
        if railHitRectProvider?().contains(local) == true {
            return contextMenuProvider?()
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        let local = convert(event.locationInWindow, from: nil)
        guard let rail = railHitRectProvider?(), rail.contains(local) else {
            super.mouseDown(with: event)
            return
        }
        let scale = max(railScaleProvider?() ?? 1.0, 0.1)
        let clickXFromLeft = Double(local.x - rail.minX) / scale
        let clickYFromTop = Double(rail.maxY - local.y) / scale
        let startMouse = NSEvent.mouseLocation
        var allowReorder = (canReorderAtYProvider?(clickYFromTop) == true)
        let longPressDeadline = Date().addingTimeInterval(0.35)
        var mode: Int = 0 // 0=pending, 1=window-drag, 2=app-reorder

        while true {
            let until: Date
            if mode == 0 && allowReorder {
                until = longPressDeadline
            } else if mode == 2 {
                until = Date().addingTimeInterval(0.05)
            } else {
                until = .distantFuture
            }
            guard let nextEvent = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp], until: until, inMode: .eventTracking, dequeue: true) else {
                if mode == 0 && allowReorder {
                    if onReorderStart?(clickYFromTop) == true {
                        mode = 2
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        continue
                    } else {
                        // 无法进入排序时退回等待释放或普通拖动
                        allowReorder = false
                        continue
                    }
                }
                if mode == 2 {
                    if (NSEvent.pressedMouseButtons & 1) == 0 {
                        onReorderEnd?()
                        return
                    }
                    let winPt = window.convertPoint(fromScreen: NSEvent.mouseLocation)
                    let pt = convert(winPt, from: nil)
                    if let curRail = railHitRectProvider?() {
                        let curScale = max(railScaleProvider?() ?? 1.0, 0.1)
                        onReorderMove?(Double(curRail.maxY - pt.y) / curScale)
                    }
                    continue
                }
                break
            }

            let current = NSEvent.mouseLocation
            let dx = Double(current.x - startMouse.x)
            let dy = Double(current.y - startMouse.y)

            switch nextEvent.type {
            case .leftMouseDragged:
                if mode == 0 {
                    if FloatingPlacement.isDrag(deltaX: dx, deltaY: dy) {
                        mode = 1
                        onDragStart?()
                        onDragMove?(dx, dy)
                    }
                } else if mode == 1 {
                    onDragMove?(dx, dy)
                } else if mode == 2 {
                    let winPt = window.convertPoint(fromScreen: current)
                    let pt = convert(winPt, from: nil)
                    if let curRail = railHitRectProvider?() {
                        let curScale = max(railScaleProvider?() ?? 1.0, 0.1)
                        onReorderMove?(Double(curRail.maxY - pt.y) / curScale)
                    }
                }
            case .leftMouseUp:
                if mode == 1 {
                    onDragEnd?(dx, dy)
                } else if mode == 2 {
                    onReorderEnd?()
                } else {
                    onRailClick?(clickXFromLeft, clickYFromTop)
                }
                return
            default:
                break
            }
        }
        if mode == 2 { onReorderEnd?() }
    }
}

@MainActor
final class FloatingWindowController: NSObject {
    private let dashboard: Dashboard
    private let defaults: UserDefaults
    private let dockState = PulseDockState()
    private var panel: NonActivatingPulsePanel?
    private var canvasHost: PulseCanvasHostView?
    private weak var hostingView: NSView?
    private var screenObserver: NSObjectProtocol?
    private var workspaceActivateObserver: NSObjectProtocol?
    private var workspaceSpaceObserver: NSObjectProtocol?
    private var visibilityPollTimer: Timer?
    private var globalPointerMonitor: Any?
    private var localPointerMonitor: Any?
    private var inputRegion: FloatingInputRegion?
    private var fullScreenCache: (display: UInt32?, time: TimeInterval, value: Bool)?
    private var isAutoHidden = false
    private var activeDisplayID: UInt32?
    private var dashboardCancellable: AnyCancellable?
    private var pointerWatchTimer: Timer?
    private var leaveGraceWorkItem: DispatchWorkItem?
    private var pendingAppSwitchWorkItem: DispatchWorkItem?
    private var lastRailHoverPoint: NSPoint?
    private var outsideClickMonitor: Any?
    private var escapeKeyMonitor: Any?

    // 锚定侧轨顶边（railTopY）与左边（railX），让多应用高度变化时侧轨顶边稳定不抖动。
    private var railOrigin = FloatingPoint(x: 0, y: 0)
    private var dragStartRailOrigin = FloatingPoint(x: 0, y: 0)
    private var dragStartWasAttached = false
    private var dragStartSize = FloatingSize(width: FloatingPlacement.railWidth, height: FloatingPlacement.floatingRailHeight)
    private var lastSyncedRailHeight: Double = FloatingPlacement.floatingRailHeight
    private var lastSyncedRailWidth: Double = FloatingPlacement.railWidth
    private var appliedRailStyle: FloatingRailStyle
    private var appliedAutoRetract: Bool
    private var appliedRailScale: Double
    private var isDragging = false
    private var reorderEdgeEnteredAt: Date?
    private var reorderEdgeDirection: Int = 0
    private var lastCrossPageFlipAt: Date?

    private static let reorderEdgeDwell: TimeInterval = 0.22
    private static let reorderCrossPageCooldown: TimeInterval = 0.55
    private static let reorderPostFlipSettle: TimeInterval = 0.18

    private static let railXKey = "pulseRailOriginX"
    private static let railYKey = "pulseRailOriginY"
    private static let railHeightKey = "pulseRailHeight"
    private static let railWidthKey = "pulseRailWidth"
    private static let sideKey = "pulseDockSide"
    private static let attachedKey = "pulseDockAttached"
    private static let pinnedKey = "pulseDockPinned"

    init(dashboard: Dashboard, defaults: UserDefaults = .standard) {
        self.dashboard = dashboard
        self.defaults = defaults
        self.appliedRailStyle = dashboard.floatingRailStyle
        self.appliedAutoRetract = dashboard.floatingDockAutoRetract
        self.appliedRailScale = FloatingPlacement.clampRailScale(dashboard.floatingRailScale)
        super.init()
        if let rawSide = defaults.string(forKey: Self.sideKey), let savedSide = DockSide(rawValue: rawSide) {
            dockState.side = savedSide
        }
        let savedAttached = defaults.bool(forKey: Self.attachedKey)
        dockState.attached = FloatingPlacement.initialAttached(style: dashboard.floatingRailStyle, savedAttached: savedAttached)
        dockState.pinned = defaults.bool(forKey: Self.pinnedKey)
        dockState.mode = FloatingPlacement.initialMode(
            pinned: dockState.pinned,
            attached: dockState.attached,
            autoRetract: dashboard.floatingDockAutoRetract
        )
    }

    private func currentAppsPerPage() -> Int {
        FloatingPlacement.clampAppsPerPage(dashboard.floatingAppsPerPage)
    }

    private func currentPageCount() -> Int {
        FloatingPlacement.pageCount(totalApps: dashboard.visibleApps.count, perPage: currentAppsPerPage())
    }

    private func currentPageIndex() -> Int {
        let apps = dashboard.visibleApps
        let activeIdx = apps.firstIndex(of: dockState.selectedApp) ?? 0
        return FloatingPlacement.pageIndex(forAppIndex: activeIdx, perPage: currentAppsPerPage())
    }

    private func currentPageApps() -> [PulseAppID] {
        let apps = dashboard.visibleApps
        let range = FloatingPlacement.pageSliceRange(totalApps: apps.count, page: currentPageIndex(), perPage: currentAppsPerPage())
        guard !range.isEmpty, range.upperBound <= apps.count else { return apps.isEmpty ? [.codex] : [apps[0]] }
        return Array(apps[range])
    }

    private enum HoverTarget: Equatable {
        case network
        case app(PulseAppID)
    }

    private var hasTopNetworkPin: Bool {
        dashboard.showNetwork
    }

    private func currentHoverTarget() -> HoverTarget {
        (hasTopNetworkPin && dockState.selectedNetwork) ? .network : .app(dockState.selectedApp)
    }

    private func applyHoverTarget(_ target: HoverTarget) {
        switch target {
        case .network:
            if !dockState.selectedNetwork { dockState.selectedNetwork = true }
        case .app(let id):
            if dockState.selectedNetwork { dockState.selectedNetwork = false }
            if dockState.selectedApp != id { dockState.selectedApp = id }
        }
    }

    private func currentHasPager() -> Bool {
        currentPageCount() > 1
    }

    private func currentPanelTopOffset() -> Double {
        let layout = currentMultiLayout()
        if hasTopNetworkPin && dockState.selectedNetwork, let topPin = layout.topPinSlot {
            return FloatingPlacement.panelTopOffset(forRingCenterY: topPin.ringCenterY, attached: dockState.attached)
        }
        let pageApps = currentPageApps()
        let slotIdx = pageApps.firstIndex(of: dockState.selectedApp) ?? 0
        guard !layout.slots.isEmpty else { return 0.0 }
        let slot = layout.slots[min(max(slotIdx, 0), layout.slots.count - 1)]
        return FloatingPlacement.panelTopOffset(forRingCenterY: slot.ringCenterY, attached: dockState.attached)
    }

    private func currentCanvasHeight() -> Double {
        // 按当前页静态结构（含最底槽位最大偏移与最大气泡高度）恒定预留透明画布高度，
        // 避免悬停展开、槽位切换、收起或开始拖动时改变窗口尺寸导致侧轨上下跳动。
        let attachedForCanvas = dockState.attached || dockState.mode == .docked || dashboard.floatingRailStyle == .berth
        let layout = FloatingPlacement.multiAppLayout(
            slots: currentRailSlots(),
            attached: attachedForCanvas,
            hasPager: currentHasPager(),
            hasTopPin: hasTopNetworkPin,
            hasPanelButton: true
        )
        let maxRingY = layout.slots.last?.ringCenterY ?? layout.topPinSlot?.ringCenterY ?? 40.0
        let maxPanelOffset = FloatingPlacement.panelTopOffset(forRingCenterY: maxRingY, attached: attachedForCanvas)
        let reservedBubbleH = max(FloatingPlacement.maxBubbleHeight, Double(dockState.measuredPanelHeight))
        return FloatingPlacement.requiredCanvasHeight(
            railHeight: layout.railHeight,
            panelTopOffset: maxPanelOffset,
            panelHeight: reservedBubbleH
        )
    }

    private func currentRailSlots() -> [RailSlotSpec] {
        currentPageApps().map { appID in
            RailSlotSpec(
                hasSpeed: dashboard.railSpeed(appID) != nil,
                hasDualQuota: dashboard.railQuota(appID).isDual
            )
        }
    }

    private func currentRailScale() -> Double {
        FloatingPlacement.clampRailScale(dashboard.floatingRailScale)
    }

    private func currentScaledRailWidth() -> Double {
        FloatingPlacement.railWidth * currentRailScale()
    }

    private func currentScaledSliverSize() -> FloatingSize {
        FloatingPlacement.scaledRailSize(mode: .docked, attached: true, scale: currentRailScale())
    }

    private func currentRailSize() -> FloatingSize {
        FloatingPlacement.scaledRailSize(
            mode: dockState.mode,
            attached: dockState.attached,
            slots: currentRailSlots(),
            hasPager: currentHasPager(),
            hasTopPin: hasTopNetworkPin,
            hasPanelButton: true,
            scale: currentRailScale()
        )
    }

    private func currentMultiLayout() -> MultiAppRailLayout {
        FloatingPlacement.multiAppLayout(slots: currentRailSlots(), attached: dockState.attached, hasPager: currentHasPager(), hasTopPin: hasTopNetworkPin, hasPanelButton: true)
    }

    func start() {
        ensurePanel()
        restoreOrInitPosition()
        applyVisibilityAndLevel()
        dashboardCancellable = dashboard.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.handleModelLayoutChange() }
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reconcilePositionToScreens() }
        }
        startVisibilityAndDisplayMonitors()
    }

    func stop() {
        stopVisibilityAndDisplayMonitors()
        dashboardCancellable?.cancel()
        dashboardCancellable = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        stopExpansionMonitors()
        panel?.orderOut(nil)
    }

    private func handleModelLayoutChange() {
        let targetAppearance = dashboard.floatingTheme.nsAppearanceName
        if panel?.appearance?.name != targetAppearance {
            panel?.appearance = NSAppearance(named: targetAppearance)
        }
        if !dashboard.showNetwork && dockState.selectedNetwork {
            dockState.selectedNetwork = false
        }
        let apps = dashboard.visibleApps
        if !apps.contains(dockState.selectedApp), let first = apps.first {
            dockState.selectedApp = first
        }
        guard !isDragging else { return }
        let newSize = currentRailSize()
        if abs(newSize.height - lastSyncedRailHeight) > 0.5 && dockState.mode != .docked {
            // 保持侧轨顶边不动，向下自然伸缩高度；若增高后底部超出当前屏可见区且屏幕容纳得下，轻柔上移保证全部槽位立即可见。
            let oldTop = railOrigin.y + lastSyncedRailHeight
            var nextOrigin = FloatingPoint(x: railOrigin.x, y: oldTop - newSize.height)
            let screens = orderedVisibleFrames()
            if let screen = screenContainingRail(screens) ?? screens.first {
                if dockState.attached {
                    nextOrigin = FloatingPlacement.attachedRailOrigin(
                        side: dockState.side,
                        railY: nextOrigin.y,
                        railSize: newSize,
                        visibleFrame: screen
                    )
                } else {
                    if nextOrigin.y < screen.minY && newSize.height <= screen.height {
                        nextOrigin = FloatingPoint(x: nextOrigin.x, y: min(screen.minY + 12.0, screen.maxY - newSize.height))
                    }
                    nextOrigin = FloatingPlacement.clampRailOrigin(nextOrigin, railSize: newSize, visibleFrame: screen)
                }
            }
            railOrigin = nextOrigin
            lastSyncedRailHeight = newSize.height
            lastSyncedRailWidth = newSize.width
            saveRailOrigin()
            syncWindowFrame()
        } else {
            syncWindowFrame()
        }
    }

    private func applyStyleAndRetractPolicyIfNeeded() {
        let targetStyle = dashboard.floatingRailStyle
        let targetAutoRetract = dashboard.floatingDockAutoRetract
        let targetScale = currentRailScale()
        let styleChanged = (targetStyle != appliedRailStyle)
        let retractChanged = (targetAutoRetract != appliedAutoRetract)
        let scaleChanged = abs(targetScale - appliedRailScale) > 0.001
        guard styleChanged || retractChanged || scaleChanged else { return }

        let oldScale = appliedRailScale
        appliedRailStyle = targetStyle
        appliedAutoRetract = targetAutoRetract
        appliedRailScale = targetScale

        let screens = orderedVisibleFrames()
        let visible = screenContainingRail(screens) ?? screens.first

        if scaleChanged && !styleChanged {
            let oldSize = FloatingPlacement.scaledRailSize(
                mode: dockState.mode,
                attached: dockState.attached,
                slots: currentRailSlots(),
                hasPager: currentHasPager(),
                hasTopPin: hasTopNetworkPin,
                hasPanelButton: true,
                scale: oldScale
            )
            let newSize = currentRailSize()
            if let visible {
                let centeredY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: oldSize.height, toHeight: newSize.height)
                if dockState.attached {
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: dockState.side, railY: centeredY, railSize: newSize, visibleFrame: visible)
                } else {
                    let centeredX = railOrigin.x + (oldSize.width - newSize.width) / 2.0
                    let clampedY = min(max(centeredY, visible.minY), max(visible.minY, visible.maxY - newSize.height))
                    railOrigin = FloatingPlacement.clampRailOrigin(
                        FloatingPoint(x: centeredX, y: clampedY),
                        railSize: newSize,
                        visibleFrame: visible
                    )
                }
            }
            lastSyncedRailHeight = newSize.height
            lastSyncedRailWidth = newSize.width
            saveRailOrigin()
        }

        if styleChanged {
            let wasDocked = (dockState.mode == .docked)
            let oldAttached = dockState.attached
            let oldSize = FloatingPlacement.scaledRailSize(
                mode: dockState.mode,
                attached: oldAttached,
                slots: currentRailSlots(),
                hasPager: currentHasPager(),
                hasTopPin: hasTopNetworkPin,
                hasPanelButton: true,
                scale: oldScale
            )
            switch targetStyle {
            case .berth:
                if let visible {
                    if !oldAttached {
                        dockState.side = FloatingPlacement.preferredSide(forRailOrigin: railOrigin, railWidth: oldSize.width, visibleFrame: visible)
                    }
                }
                dockState.attached = true
                if !dockState.pinned && dockState.mode != .expanded {
                    dockState.mode = FloatingPlacement.collapsedMode(attached: true, autoRetract: targetAutoRetract)
                }
                let newSize = currentRailSize()
                if let visible {
                    let nextY: Double
                    if dockState.mode == .docked {
                        nextY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: oldSize.height, toHeight: newSize.height)
                    } else if wasDocked {
                        nextY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: FloatingPlacement.sliverHeight * oldScale, toHeight: newSize.height)
                    } else {
                        nextY = FloatingPlacement.alignedOriginY(
                            fromOriginY: railOrigin.y,
                            fromHeight: oldSize.height,
                            fromAttached: oldAttached,
                            toHeight: newSize.height,
                            toAttached: true,
                            scale: targetScale
                        )
                    }
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: dockState.side, railY: nextY, railSize: newSize, visibleFrame: visible)
                }
                lastSyncedRailHeight = newSize.height
                lastSyncedRailWidth = newSize.width
            case .capsule:
                dockState.attached = false
                if dockState.mode == .docked {
                    dockState.mode = dockState.pinned ? .expanded : .compact
                }
                let newSize = currentRailSize()
                if let visible {
                    let nextX = oldAttached
                        ? FloatingPlacement.detachedCapsuleX(side: dockState.side, railWidth: newSize.width, visibleFrame: visible)
                        : railOrigin.x
                    let rawY: Double
                    if wasDocked {
                        rawY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: FloatingPlacement.sliverHeight * oldScale, toHeight: newSize.height)
                    } else {
                        rawY = FloatingPlacement.alignedOriginY(
                            fromOriginY: railOrigin.y,
                            fromHeight: oldSize.height,
                            fromAttached: oldAttached,
                            toHeight: newSize.height,
                            toAttached: false,
                            scale: targetScale
                        )
                    }
                    let maxY = max(visible.minY, visible.maxY - newSize.height)
                    let clampedY = min(max(rawY, visible.minY), maxY)
                    railOrigin = FloatingPlacement.clampRailOrigin(
                        FloatingPoint(x: nextX, y: clampedY),
                        railSize: newSize,
                        visibleFrame: visible
                    )
                }
                lastSyncedRailHeight = newSize.height
                lastSyncedRailWidth = newSize.width
            }
            saveDockFlags()
            saveRailOrigin()
        } else if retractChanged && dockState.attached {
            if targetAutoRetract {
                // 仅在当前未展开/未固定/未悬停时立即收为窄条；若正在气泡中勾选开关，则等光标移出后再自动收回。
                if dockState.mode == .compact && !dockState.pinned && !isDragging && !dockState.isHoveringRail {
                    let oldHeight = currentRailSize().height
                    dockState.mode = .docked
                    let sliverSize = currentScaledSliverSize()
                    if let visible {
                        let nextY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: oldHeight, toHeight: sliverSize.height)
                        railOrigin = FloatingPlacement.attachedRailOrigin(side: dockState.side, railY: nextY, railSize: sliverSize, visibleFrame: visible)
                    }
                    lastSyncedRailHeight = sliverSize.height
                    lastSyncedRailWidth = sliverSize.width
                    saveDockFlags()
                    saveRailOrigin()
                }
            } else if dockState.mode == .docked {
                dockState.mode = .compact
                let berthSize = currentRailSize()
                if let visible {
                    let nextY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: FloatingPlacement.sliverHeight * targetScale, toHeight: berthSize.height)
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: dockState.side, railY: nextY, railSize: berthSize, visibleFrame: visible)
                }
                lastSyncedRailHeight = berthSize.height
                lastSyncedRailWidth = berthSize.width
                saveDockFlags()
                saveRailOrigin()
            }
        }
    }

    func applyVisibilityAndLevel() {
        applyStyleAndRetractPolicyIfNeeded()
        guard let panel else { return }
        panel.appearance = NSAppearance(named: dashboard.floatingTheme.nsAppearanceName)
        panel.level = dashboard.floatingAlwaysOnTop ? .floating : .normal
        updateVisibilityAndDisplayMonitorsState()
        if dashboard.floatingVisible {
            if dashboard.floatingVisibilityMode == .alwaysShow && isAutoHidden {
                applyAutoHiddenState(false)
            }
            repositionForDisplayPolicyIfNeeded(force: true)
            syncWindowFrame()
            if !isAutoHidden {
                panel.alphaValue = 1.0
                panel.orderFrontRegardless()
                refreshInputRegion()
            }
            updateExpansionMonitors()
            evaluateAutoHide(mouseLocation: NSEvent.mouseLocation)
        } else {
            isAutoHidden = false
            dockState.motionVisible = true
            panel.ignoresMouseEvents = true
            stopExpansionMonitors()
            panel.orderOut(nil)
        }
    }

    func resetPosition() {
        defaults.removeObject(forKey: Self.railXKey)
        defaults.removeObject(forKey: Self.railYKey)
        defaults.removeObject(forKey: Self.railHeightKey)
        defaults.removeObject(forKey: Self.railWidthKey)
        let isBerth = dashboard.floatingRailStyle == .berth
        dockState.attached = isBerth
        dockState.side = .right
        dockState.mode = dockState.pinned
            ? .expanded
            : FloatingPlacement.collapsedMode(attached: isBerth, autoRetract: dashboard.floatingDockAutoRetract)
        saveDockFlags()
        let size = currentRailSize()
        if let screen = orderedVisibleFrames().first {
            if isBerth {
                let defaultY = screen.minY + max(24.0, (screen.height - size.height) * 0.42)
                railOrigin = FloatingPlacement.attachedRailOrigin(side: .right, railY: defaultY, railSize: size, visibleFrame: screen)
            } else {
                railOrigin = FloatingPlacement.defaultRailOrigin(visibleFrame: screen, railHeight: size.height, railWidth: size.width)
            }
            lastSyncedRailHeight = size.height
            lastSyncedRailWidth = size.width
            saveRailOrigin()
            syncWindowFrame()
        }
        if dashboard.floatingVisible {
            panel?.orderFrontRegardless()
            updateExpansionMonitors()
        }
    }

    func dockToEdge() {
        let screens = orderedVisibleFrames()
        let currentScreen = screenContainingRail(screens) ?? screens.first
        guard let visible = currentScreen else { return }
        let oldSize = currentRailSize()
        let side = dockState.attached
            ? dockState.side
            : FloatingPlacement.preferredSide(forRailOrigin: railOrigin, railWidth: oldSize.width, visibleFrame: visible)
        dockState.side = side
        dockState.attached = true
        dockState.pinned = false
        dockState.mode = .docked
        let sliverSize = currentScaledSliverSize()
        let centeredY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: oldSize.height, toHeight: sliverSize.height)
        railOrigin = FloatingPlacement.attachedRailOrigin(side: side, railY: centeredY, railSize: sliverSize, visibleFrame: visible)
        lastSyncedRailHeight = sliverSize.height
        lastSyncedRailWidth = sliverSize.width
        saveDockFlags()
        saveRailOrigin()
        syncWindowFrame()
        updateExpansionMonitors()
    }

    private static func previewCanvasHeight(for model: Dashboard, mode: DockMode, attached: Bool, selectedApp: PulseAppID, selectedNetwork: Bool = false) -> Double {
        let apps = model.visibleApps
        let activeApp = apps.contains(selectedApp) ? selectedApp : (apps.first ?? .codex)
        let activeIdx = apps.firstIndex(of: activeApp) ?? 0
        let perPage = FloatingPlacement.clampAppsPerPage(model.floatingAppsPerPage)
        let page = FloatingPlacement.pageIndex(forAppIndex: activeIdx, perPage: perPage)
        let pageCount = FloatingPlacement.pageCount(totalApps: apps.count, perPage: perPage)
        let range = FloatingPlacement.pageSliceRange(totalApps: apps.count, page: page, perPage: perPage)
        let pageApps = (!range.isEmpty && range.upperBound <= apps.count) ? Array(apps[range]) : [activeApp]
        let slots = pageApps.map { RailSlotSpec(hasSpeed: model.railSpeed($0) != nil, hasDualQuota: model.railQuota($0).isDual) }
        let hasTopPin = model.showNetwork
        let layout = FloatingPlacement.multiAppLayout(slots: slots, attached: attached, hasPager: pageCount > 1, hasTopPin: hasTopPin, hasPanelButton: true)
        let ringY: Double
        if hasTopPin && selectedNetwork, let topPin = layout.topPinSlot {
            ringY = topPin.ringCenterY
        } else {
            let slotIdx = pageApps.firstIndex(of: activeApp) ?? 0
            ringY = layout.slots[min(slotIdx, max(layout.slots.count - 1, 0))].ringCenterY
        }
        let panelOffset = (mode == .expanded) ? FloatingPlacement.panelTopOffset(forRingCenterY: ringY, attached: attached) : 0.0
        let panelH = (mode == .expanded) ? 540.0 : 0.0
        return FloatingPlacement.requiredCanvasHeight(railHeight: layout.railHeight, panelTopOffset: panelOffset, panelHeight: panelH)
    }

    static func offscreenBitmap(_ model: Dashboard, mode: DockMode = .compact, attached: Bool = false,
                                side: DockSide = .right, selectedApp: PulseAppID = .codex,
                                selectedNetwork: Bool = false,
                                expandedSpeedDetails: Bool = false) -> NSBitmapImageRep? {
        let canvasH = previewCanvasHeight(for: model, mode: mode, attached: attached, selectedApp: selectedApp, selectedNetwork: selectedNetwork)
        let state = PulseDockState()
        state.mode = mode
        state.attached = attached
        state.side = side
        state.selectedApp = selectedApp
        state.selectedNetwork = selectedNetwork
        state.showSpeedDetails = expandedSpeedDetails
        state.canvasHeight = CGFloat(canvasH)
        let view = PulseDesktopDockView(
            model: model, dock: state,
            onTogglePin: {}, onCollapse: {}, onDockToEdge: {},
            onOpenTask: { _ in }, onPanelHeightChange: { _ in },
            onBubbleAnchorView: { _ in }
        )
        let railScale = FloatingPlacement.clampRailScale(model.floatingRailScale)
        let scaledW = FloatingPlacement.scaledCanvasWidth(scale: railScale)
        let scaledH = FloatingPlacement.scaledCanvasHeight(logicalHeight: canvasH, scale: railScale)
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(
            width: CGFloat(scaledW),
            height: CGFloat(scaledH)
        )
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image)
    }

    static func windowPreviewBitmap(_ model: Dashboard, mode: DockMode = .expanded, attached: Bool = false,
                                    side: DockSide = .right, selectedApp: PulseAppID = .codex,
                                    selectedNetwork: Bool = false,
                                    expandedSpeedDetails: Bool = false,
                                    expandedFloatingSettings: Bool = false,
                                    expandedNetworkLayerDetails: Bool = false) -> NSBitmapImageRep? {
        let canvasH = previewCanvasHeight(for: model, mode: mode, attached: attached, selectedApp: selectedApp, selectedNetwork: selectedNetwork)
        let railScale = FloatingPlacement.clampRailScale(model.floatingRailScale)
        let scaledW = FloatingPlacement.scaledCanvasWidth(scale: railScale)
        let scaledH = FloatingPlacement.scaledCanvasHeight(logicalHeight: canvasH, scale: railScale)
        let state = PulseDockState()
        state.mode = mode
        state.attached = attached
        state.side = side
        state.selectedApp = selectedApp
        state.selectedNetwork = selectedNetwork
        state.showSpeedDetails = expandedSpeedDetails
        state.showFloatingSettings = expandedFloatingSettings
        state.showNetworkLayerDetails = expandedNetworkLayerDetails
        state.canvasHeight = CGFloat(canvasH)
        let view = PulseDesktopDockView(
            model: model, dock: state,
            onTogglePin: {}, onCollapse: {}, onDockToEdge: {},
            onOpenTask: { _ in }, onPanelHeightChange: { _ in },
            onBubbleAnchorView: { _ in }
        )
        let rect = NSRect(x: 0, y: 0, width: scaledW, height: scaledH)
        let host = FirstMouseHostingView(rootView: view)
        host.frame = rect
        let win = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = NSAppearance(named: model.floatingTheme.nsAppearanceName)
        win.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        host.layoutSubtreeIfNeeded()
        guard let bmp = host.bitmapImageRepForCachingDisplay(in: rect) else { return nil }
        host.cacheDisplay(in: rect, to: bmp)
        return bmp
    }

    private func ensurePanel() {
        if panel != nil { return }
        let s = currentRailScale()
        let canvasSize = NSSize(
            width: FloatingPlacement.scaledCanvasWidth(scale: s),
            height: FloatingPlacement.scaledCanvasHeight(logicalHeight: FloatingPlacement.canvasHeight, scale: s)
        )
        let window = NonActivatingPulsePanel(
            contentRect: NSRect(origin: .zero, size: canvasSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isFloatingPanel = true
        window.becomesKeyOnlyIfNeeded = true
        window.hidesOnDeactivate = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: dashboard.floatingTheme.nsAppearanceName)
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.acceptsMouseMovedEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isMovableByWindowBackground = false

        let host = PulseCanvasHostView(frame: NSRect(origin: .zero, size: canvasSize))
        let dockView = PulseDesktopDockView(
            model: dashboard,
            dock: dockState,
            onTogglePin: { [weak self] in self?.togglePin() },
            onCollapse: { [weak self] in self?.collapsePanel() },
            onDockToEdge: { [weak self] in self?.dockToEdge() },
            onOpenTask: { [weak self] id in
                guard let self else { return }
                self.dashboard.open(id)
                if !self.dockState.pinned { self.collapsePanel() }
            },
            onPanelHeightChange: { [weak self] _ in
                guard let self else { return }
                let needed = self.currentCanvasHeight()
                if abs(Double(self.dockState.canvasHeight) - needed) > 0.5 {
                    self.syncWindowFrame()
                } else {
                    self.refreshInputRegion()
                }
            },
            onBubbleAnchorView: { [weak host, weak self] view in
                host?.bubbleAnchorView = view
                DispatchQueue.main.async { self?.refreshInputRegion() }
            }
        )
        let hosting = FirstMouseHostingView(rootView: dockView)
        hosting.sizingOptions = []
        hosting.frame = host.bounds
        hosting.autoresizingMask = [.width, .height]
        host.addSubview(hosting)
        self.hostingView = hosting

        host.railHitRectProvider = { [weak self] in
            guard let self else { return .zero }
            return self.currentRailHitRectInCanvas()
        }
        host.panelHitRectProvider = { [weak self] in
            guard let self, self.dockState.mode == .expanded else { return nil }
            return self.currentPanelHitRectInCanvas()
        }
        host.railScaleProvider = { [weak self] in
            self?.currentRailScale() ?? 1.0
        }
        host.onHoverRailChanged = { [weak self] hovering, localPoint in
            self?.handleHoverRail(hovering, localPoint: localPoint)
        }
        host.onHoverPanelActive = { [weak self] in
            self?.cancelLeaveGrace()
            self?.cancelPendingAppSwitch()
        }
        host.onRailClick = { [weak self] xFromLeft, yFromTop in
            self?.handleRailClick(xFromLeft: xFromLeft, yFromTop: yFromTop)
        }
        host.canReorderAtYProvider = { [weak self] yFromTop in
            guard let self else { return false }
            return self.canStartReorder(atYFromTop: yFromTop)
        }
        host.onReorderStart = { [weak self] yFromTop in
            guard let self else { return false }
            return self.handleReorderStart(atYFromTop: yFromTop)
        }
        host.onReorderMove = { [weak self] yFromTop in
            self?.handleReorderMove(atYFromTop: yFromTop)
        }
        host.onReorderEnd = { [weak self] in
            self?.handleReorderEnd()
        }
        host.onDragStart = { [weak self] in self?.handleDragStart() }
        host.onDragMove = { [weak self] dx, dy in self?.handleDragMove(dx: dx, dy: dy) }
        host.onDragEnd = { [weak self] dx, dy in self?.handleDragEnd(dx: dx, dy: dy) }
        host.contextMenuProvider = { [weak self] in self?.buildContextMenu() ?? NSMenu() }

        window.contentView = host
        self.canvasHost = host
        self.panel = window
    }

    private func currentPanelHitRectInCanvas() -> CGRect {
        let s = currentRailScale()
        if abs(s - 1.0) <= 0.001, let live = canvasHost?.liveBubbleRectInCanvas() {
            return live
        }
        let scaledW = FloatingPlacement.scaledCanvasWidth(scale: s)
        let scaledH = FloatingPlacement.scaledCanvasHeight(logicalHeight: Double(dockState.canvasHeight), scale: s)
        return FloatingPlacement.panelFrameInCanvas(
            panelHeight: Double(dockState.measuredPanelHeight),
            panelTopOffset: currentPanelTopOffset(),
            side: dockState.side,
            canvasWidth: scaledW,
            canvasHeight: scaledH,
            scale: s
        ).cgRect
    }

    private func currentRailHitRectInCanvas() -> CGRect {
        let s = currentRailScale()
        let size = currentRailSize()
        let scaledW = FloatingPlacement.scaledCanvasWidth(scale: s)
        let scaledH = FloatingPlacement.scaledCanvasHeight(logicalHeight: Double(dockState.canvasHeight), scale: s)
        var rect = FloatingPlacement.railFrameInCanvas(
            railSize: size,
            side: dockState.side,
            canvasWidth: scaledW,
            canvasHeight: scaledH
        ).cgRect
        if dockState.mode == .docked {
            let attachedHeight = FloatingPlacement.multiAppLayout(slots: currentRailSlots(), attached: true, hasPager: currentHasPager(), hasTopPin: hasTopNetworkPin, hasPanelButton: true).railHeight
            let topOffset = max(0.0, (attachedHeight - FloatingPlacement.sliverHeight) / 2.0) * s
            rect.origin.y = CGFloat(scaledH - topOffset - FloatingPlacement.sliverHeight * s)
        }
        return rect
    }

    private func targetAt(yFromTop: Double) -> HoverTarget {
        let layout = currentMultiLayout()
        if hasTopNetworkPin && FloatingPlacement.isTopPinHit(atYFromTop: yFromTop, layout: layout) {
            return .network
        }
        return .app(appAt(yFromTop: yFromTop))
    }

    private func appAt(yFromTop: Double) -> PulseAppID {
        let pageApps = currentPageApps()
        guard pageApps.count > 1, dockState.mode != .docked else { return pageApps.first ?? .codex }
        let idx = FloatingPlacement.slotIndex(atYFromTop: yFromTop, layout: currentMultiLayout())
        return pageApps[min(max(idx, 0), pageApps.count - 1)]
    }

    private func isPagerRegion(yFromTop: Double) -> Bool {
        guard currentHasPager(), dockState.mode != .docked else { return false }
        return FloatingPlacement.isPagerHit(atYFromTop: yFromTop, layout: currentMultiLayout())
    }

    private func isBottomPanelButtonRegion(yFromTop: Double) -> Bool {
        guard dockState.mode != .docked else { return false }
        return FloatingPlacement.isBottomPanelButtonHit(atYFromTop: yFromTop, layout: currentMultiLayout())
    }

    private func handleHoverRail(_ hovering: Bool, localPoint: NSPoint?) {
        if dockState.isHoveringRail != hovering {
            dockState.isHoveringRail = hovering
        }
        if !hovering && dockState.isHoveringPanelButton {
            dockState.isHoveringPanelButton = false
        }
        if isDragging { return }
        if hovering {
            cancelLeaveGrace()
            let railRect = currentRailHitRectInCanvas()
            if let localPoint, dockState.mode != .docked {
                let yFromTop = Double(railRect.maxY - localPoint.y) / currentRailScale()
                if isBottomPanelButtonRegion(yFromTop: yFromTop) {
                    if !dockState.isHoveringPanelButton { dockState.isHoveringPanelButton = true }
                    cancelPendingAppSwitch()
                    return
                }
                if dockState.isHoveringPanelButton { dockState.isHoveringPanelButton = false }
                if isPagerRegion(yFromTop: yFromTop) {
                    if dockState.mode != .expanded { expandTemporarily() }
                    return
                }
                let target = targetAt(yFromTop: yFromTop)
                let current = currentHoverTarget()
                let prev = lastRailHoverPoint
                lastRailHoverPoint = localPoint

                if dockState.mode != .expanded {
                    cancelPendingAppSwitch()
                    if current != target { applyHoverTarget(target) }
                    expandTemporarily()
                } else if current != target {
                    // 若指针正向展开的气泡侧斜向滑行（例如从 Antigravity 斜向移向底部「刷新」），短延迟防误切邻近项。
                    let dx = prev.map { localPoint.x - $0.x } ?? 0
                    let dy = prev.map { localPoint.y - $0.y } ?? 0
                    let movingTowardBubble = (dockState.side == .right)
                        ? (dx < -1.5 && abs(dx) >= abs(dy) * 0.45)
                        : (dx > 1.5 && abs(dx) >= abs(dy) * 0.45)
                    if movingTowardBubble {
                        schedulePendingAppSwitch(to: target)
                    } else {
                        cancelPendingAppSwitch()
                        applyHoverTarget(target)
                        syncWindowFrame()
                    }
                } else {
                    cancelPendingAppSwitch()
                }
            } else if dockState.mode != .expanded {
                expandTemporarily()
            }
        } else {
            lastRailHoverPoint = nil
            cancelPendingAppSwitch()
        }
    }

    private func schedulePendingAppSwitch(to target: HoverTarget) {
        cancelPendingAppSwitch()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.dockState.isHoveringRail, self.dockState.mode == .expanded else { return }
            self.pendingAppSwitchWorkItem = nil
            if self.currentHoverTarget() != target {
                self.applyHoverTarget(target)
                self.syncWindowFrame()
            }
        }
        pendingAppSwitchWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(140), execute: item)
    }

    private func cancelPendingAppSwitch() {
        pendingAppSwitchWorkItem?.cancel()
        pendingAppSwitchWorkItem = nil
    }

    private func handleRailClick(xFromLeft: Double, yFromTop: Double) {
        cancelLeaveGrace()
        cancelPendingAppSwitch()
        if isBottomPanelButtonRegion(yFromTop: yFromTop) {
            dockState.isHoveringPanelButton = false
            if dockState.mode == .expanded && !dockState.pinned {
                collapsePanel()
            }
            dashboard.onOpenControlCenter?(nil)
            return
        }
        if isPagerRegion(yFromTop: yFromTop) {
            let apps = dashboard.visibleApps
            let perPage = currentAppsPerPage()
            let pageCount = FloatingPlacement.pageCount(totalApps: apps.count, perPage: perPage)
            let activeIdx = apps.firstIndex(of: dockState.selectedApp) ?? 0
            let currentPage = FloatingPlacement.pageIndex(forAppIndex: activeIdx, perPage: perPage)
            let step = xFromLeft < (FloatingPlacement.railWidth / 2.0) ? -1 : 1
            let nextPage = (currentPage + step + pageCount) % pageCount
            dockState.selectedNetwork = false
            dockState.selectedApp = apps[min(nextPage * perPage, max(apps.count - 1, 0))]
            handleModelLayoutChange()
            return
        }
        let clickedTarget = targetAt(yFromTop: yFromTop)
        if dockState.mode == .expanded && currentHoverTarget() == clickedTarget {
            collapsePanel()
        } else {
            applyHoverTarget(clickedTarget)
            if dockState.mode != .expanded {
                expandTemporarily()
            } else {
                syncWindowFrame()
            }
        }
    }

    private func expandTemporarily() {
        dashboard.checkSettings()
        let s = currentRailScale()
        if dockState.mode == .docked {
            let screens = orderedVisibleFrames()
            if let visible = screenContainingRail(screens) ?? screens.first {
                let berthSize = FloatingPlacement.scaledRailSize(mode: .expanded, attached: true, slots: currentRailSlots(), hasPager: currentHasPager(), hasTopPin: hasTopNetworkPin, hasPanelButton: true, scale: s)
                let centerDelta = max(0.0, (berthSize.height - FloatingPlacement.sliverHeight * s) / 2.0)
                railOrigin = FloatingPlacement.attachedRailOrigin(
                    side: dockState.side,
                    railY: railOrigin.y - centerDelta,
                    railSize: berthSize,
                    visibleFrame: visible
                )
                lastSyncedRailHeight = berthSize.height
                lastSyncedRailWidth = berthSize.width
            }
        }
        dockState.mode = .expanded
        syncWindowFrame()
        updateExpansionMonitors()
    }

    private func collapsePanel() {
        cancelLeaveGrace()
        let s = currentRailScale()
        let wasExpandedAttached = (dockState.mode == .expanded && dockState.attached)
        let oldHeight = currentRailSize().height
        let shouldRetractToSliver = dockState.attached && dashboard.floatingDockAutoRetract
        dockState.pinned = false
        dockState.mode = FloatingPlacement.collapsedMode(attached: dockState.attached, autoRetract: dashboard.floatingDockAutoRetract)
        if wasExpandedAttached && shouldRetractToSliver {
            let screens = orderedVisibleFrames()
            if let visible = screenContainingRail(screens) ?? screens.first {
                let sliverSize = currentScaledSliverSize()
                let centerDelta = max(0.0, (oldHeight - FloatingPlacement.sliverHeight * s) / 2.0)
                railOrigin = FloatingPlacement.attachedRailOrigin(
                    side: dockState.side,
                    railY: railOrigin.y + centerDelta,
                    railSize: sliverSize,
                    visibleFrame: visible
                )
                lastSyncedRailHeight = sliverSize.height
                lastSyncedRailWidth = sliverSize.width
            }
        }
        saveDockFlags()
        saveRailOrigin()
        syncWindowFrame()
        updateExpansionMonitors()
    }

    private func togglePin() {
        dockState.pinned.toggle()
        saveDockFlags()
        if dockState.pinned {
            cancelLeaveGrace()
            if dockState.mode != .expanded { dockState.mode = .expanded }
        }
        updateExpansionMonitors()
    }

    private func canStartReorder(atYFromTop yFromTop: Double) -> Bool {
        guard dockState.mode != .docked,
              dashboard.visibleApps.count > 1,
              !isPagerRegion(yFromTop: yFromTop),
              !isBottomPanelButtonRegion(yFromTop: yFromTop),
              !(hasTopNetworkPin && FloatingPlacement.isTopPinHit(atYFromTop: yFromTop, layout: currentMultiLayout())) else { return false }
        return true
    }

    private func handleReorderStart(atYFromTop yFromTop: Double) -> Bool {
        guard canStartReorder(atYFromTop: yFromTop) else { return false }
        cancelLeaveGrace()
        cancelPendingAppSwitch()
        reorderEdgeEnteredAt = nil
        reorderEdgeDirection = 0
        lastCrossPageFlipAt = nil
        dockState.reorderEdgeDirection = 0
        let target = appAt(yFromTop: yFromTop)
        dockState.selectedNetwork = false
        dockState.reorderingApp = target
        dockState.selectedApp = target
        if dockState.mode == .expanded && !dockState.pinned {
            dockState.mode = .compact
        }
        isDragging = true
        syncWindowFrame()
        return true
    }

    private func syncRailTopAnchorDuringDrag() {
        let newSize = currentRailSize()
        if abs(newSize.height - lastSyncedRailHeight) > 0.5 && dockState.mode != .docked {
            let oldTop = railOrigin.y + lastSyncedRailHeight
            railOrigin = FloatingPoint(x: railOrigin.x, y: oldTop - newSize.height)
            lastSyncedRailHeight = newSize.height
            lastSyncedRailWidth = newSize.width
        }
        syncWindowFrame()
    }

    @discardableResult
    private func performCrossPageReorder(moving: PulseAppID, direction: Int, now: Date) -> Bool {
        let allVisible = dashboard.visibleApps
        let perPage = currentAppsPerPage()
        let activeIdx = allVisible.firstIndex(of: moving) ?? 0
        let page = FloatingPlacement.pageIndex(forAppIndex: activeIdx, perPage: perPage)
        guard let targetIdx = FloatingPlacement.crossPageTargetIndex(
            direction: direction,
            currentPage: page,
            perPage: perPage,
            totalApps: allVisible.count
        ) else { return false }
        if dashboard.moveVisibleApp(moving, toVisibleIndex: targetIdx) {
            dockState.selectedApp = moving
            lastCrossPageFlipAt = now
            reorderEdgeEnteredAt = nil
            reorderEdgeDirection = 0
            dockState.reorderEdgeDirection = 0
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            syncRailTopAnchorDuringDrag()
            return true
        }
        return false
    }

    private func handleReorderMove(atYFromTop yFromTop: Double) {
        guard let moving = dockState.reorderingApp else { return }
        let now = Date()
        let allVisible = dashboard.visibleApps
        guard allVisible.count > 1, let movingGlobalIdx = allVisible.firstIndex(of: moving) else { return }
        let perPage = currentAppsPerPage()
        let page = FloatingPlacement.pageIndex(forAppIndex: movingGlobalIdx, perPage: perPage)
        let pageCount = FloatingPlacement.pageCount(totalApps: allVisible.count, perPage: perPage)
        let layout = currentMultiLayout()

        let edgeDir = FloatingPlacement.reorderEdgeFlipDirection(
            yFromTop: yFromTop,
            layout: layout,
            currentPage: page,
            pageCount: pageCount
        )
        if edgeDir != 0 {
            let cooldownPassed = lastCrossPageFlipAt.map { now.timeIntervalSince($0) >= Self.reorderCrossPageCooldown } ?? true
            if cooldownPassed {
                if reorderEdgeDirection != edgeDir || reorderEdgeEnteredAt == nil {
                    reorderEdgeDirection = edgeDir
                    reorderEdgeEnteredAt = now
                    dockState.reorderEdgeDirection = edgeDir
                } else if let entered = reorderEdgeEnteredAt, now.timeIntervalSince(entered) >= Self.reorderEdgeDwell {
                    _ = performCrossPageReorder(moving: moving, direction: edgeDir, now: now)
                }
            } else if dockState.reorderEdgeDirection != 0 {
                dockState.reorderEdgeDirection = 0
            }
            return
        }

        if reorderEdgeEnteredAt != nil || reorderEdgeDirection != 0 || dockState.reorderEdgeDirection != 0 {
            reorderEdgeEnteredAt = nil
            reorderEdgeDirection = 0
            dockState.reorderEdgeDirection = 0
        }

        if let flippedAt = lastCrossPageFlipAt, now.timeIntervalSince(flippedAt) < Self.reorderPostFlipSettle {
            return
        }

        let pageApps = currentPageApps()
        guard pageApps.count > 1, let currentSlot = pageApps.firstIndex(of: moving) else { return }
        let nextSlot = FloatingPlacement.reorderTargetIndex(
            currentIndex: currentSlot,
            yFromTop: yFromTop,
            layout: layout
        )
        guard nextSlot != currentSlot else { return }
        let pageStart = page * perPage
        let targetVisibleIndex = min(max(pageStart + nextSlot, 0), allVisible.count - 1)
        if dashboard.moveVisibleApp(moving, toVisibleIndex: targetVisibleIndex) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            syncRailTopAnchorDuringDrag()
        }
    }

    private func handleReorderEnd() {
        if let moving = dockState.reorderingApp,
           reorderEdgeEnteredAt != nil,
           reorderEdgeDirection != 0 {
            _ = performCrossPageReorder(moving: moving, direction: reorderEdgeDirection, now: Date())
        }
        reorderEdgeEnteredAt = nil
        reorderEdgeDirection = 0
        lastCrossPageFlipAt = nil
        dockState.reorderEdgeDirection = 0
        dockState.reorderingApp = nil
        isDragging = false
        if dockState.attached && dashboard.floatingDockAutoRetract && !dockState.pinned && !dockState.isHoveringRail && dockState.mode == .compact {
            dockToEdge()
            return
        }
        handleModelLayoutChange()
        updateExpansionMonitors()
    }

    private func handleDragStart() {
        isDragging = true
        cancelLeaveGrace()
        stopExpansionMonitors()
        let s = currentRailScale()
        let floatingSize = FloatingPlacement.scaledRailSize(mode: .compact, attached: false, slots: currentRailSlots(), hasPager: currentHasPager(), hasTopPin: hasTopNetworkPin, hasPanelButton: true, scale: s)
        if dockState.mode == .docked {
            let oldSize = currentRailSize()
            let deltaY = (oldSize.height - floatingSize.height) / 2.0
            let newX: Double = (dockState.side == .right)
                ? (railOrigin.x + oldSize.width - floatingSize.width)
                : railOrigin.x
            railOrigin = FloatingPoint(x: newX, y: railOrigin.y + deltaY)
            dockState.attached = false
            dockState.mode = .compact
            dragStartWasAttached = false
            dragStartSize = floatingSize
            lastSyncedRailHeight = floatingSize.height
            lastSyncedRailWidth = floatingSize.width
        } else if dashboard.floatingRailStyle == .berth {
            if !dockState.pinned { dockState.mode = .compact }
            let size = currentRailSize()
            dragStartWasAttached = dockState.attached
            dragStartSize = size
            lastSyncedRailHeight = size.height
            lastSyncedRailWidth = size.width
        } else {
            if dockState.attached {
                let oldSize = currentRailSize()
                let newY = FloatingPlacement.alignedOriginY(
                    fromOriginY: railOrigin.y,
                    fromHeight: oldSize.height,
                    fromAttached: true,
                    toHeight: floatingSize.height,
                    toAttached: false,
                    scale: s
                )
                let newX: Double = (dockState.side == .right)
                    ? (railOrigin.x + oldSize.width - floatingSize.width)
                    : railOrigin.x
                railOrigin = FloatingPoint(x: newX, y: newY)
                dockState.attached = false
            }
            if !dockState.pinned { dockState.mode = .compact }
            dragStartWasAttached = false
            dragStartSize = floatingSize
            lastSyncedRailHeight = floatingSize.height
            lastSyncedRailWidth = floatingSize.width
        }
        dragStartRailOrigin = railOrigin
        syncWindowFrame()
    }

    private func handleDragMove(dx: Double, dy: Double) {
        let s = currentRailScale()
        let slots = currentRailSlots()
        let hasPager = currentHasPager()
        let floatingSize = FloatingPlacement.scaledRailSize(mode: .compact, attached: false, slots: slots, hasPager: hasPager, hasTopPin: hasTopNetworkPin, hasPanelButton: true, scale: s)
        let baseFloatingY = FloatingPlacement.alignedOriginY(
            fromOriginY: dragStartRailOrigin.y,
            fromHeight: dragStartSize.height,
            fromAttached: dragStartWasAttached,
            toHeight: floatingSize.height,
            toAttached: false,
            scale: s
        )
        let candidate = FloatingPoint(x: dragStartRailOrigin.x + dx, y: baseFloatingY + dy)
        let screens = orderedVisibleFrames()
        let activeScreen = screenContainingPoint(
            FloatingPoint(x: candidate.x + floatingSize.width / 2, y: candidate.y + floatingSize.height / 2),
            screens: screens
        ) ?? screens.first

        var shapeChanged = false
        if dashboard.floatingRailStyle == .berth,
           let activeScreen,
           let edge = FloatingPlacement.berthDragEdge(
               candidate: candidate,
               currentAttached: dockState.attached,
               currentSide: dockState.side,
               railWidth: floatingSize.width,
               visibleFrame: activeScreen
           ) {
            let berthSize = FloatingPlacement.scaledRailSize(mode: .compact, attached: true, slots: slots, hasPager: hasPager, hasTopPin: hasTopNetworkPin, hasPanelButton: true, scale: s)
            let berthY: Double
            if dragStartWasAttached {
                berthY = dragStartRailOrigin.y + dy
            } else {
                berthY = FloatingPlacement.alignedOriginY(
                    fromOriginY: candidate.y,
                    fromHeight: floatingSize.height,
                    fromAttached: false,
                    toHeight: berthSize.height,
                    toAttached: true,
                    scale: s
                )
            }
            if !dockState.attached {
                dockState.attached = true
                shapeChanged = true
            }
            if dockState.side != edge {
                dockState.side = edge
                shapeChanged = true
            }
            railOrigin = FloatingPlacement.attachedRailOrigin(side: edge, railY: berthY, railSize: berthSize, visibleFrame: activeScreen)
            lastSyncedRailHeight = berthSize.height
            lastSyncedRailWidth = berthSize.width
        } else {
            if dockState.attached {
                dockState.attached = false
                shapeChanged = true
            }
            if let activeScreen {
                let nextSide = FloatingPlacement.preferredSide(forRailOrigin: candidate, railWidth: floatingSize.width, visibleFrame: activeScreen)
                if dockState.side != nextSide {
                    dockState.side = nextSide
                    shapeChanged = true
                }
                railOrigin = FloatingPlacement.clampRailOrigin(candidate, railSize: floatingSize, visibleFrame: activeScreen)
            } else {
                railOrigin = candidate
            }
            lastSyncedRailHeight = floatingSize.height
            lastSyncedRailWidth = floatingSize.width
        }
        syncWindowFrame(forceAtomicLayout: shapeChanged, skipInputRegionRefresh: !shapeChanged)
    }

    private func handleDragEnd(dx: Double, dy: Double) {
        handleDragMove(dx: dx, dy: dy)
        isDragging = false
        let s = currentRailScale()
        let screens = orderedVisibleFrames()
        if let visible = screenContainingRail(screens) ?? screens.first {
            let currentSize = currentRailSize()
            if let edge = FloatingPlacement.dragEndAttachSide(
                style: dashboard.floatingRailStyle,
                autoDock: dashboard.floatingAutoDock,
                railOrigin: railOrigin,
                railWidth: currentSize.width,
                visibleFrame: visible
            ) {
                let oldAttached = dockState.attached
                let oldSize = currentSize
                dockState.side = edge
                dockState.attached = true
                if dockState.pinned {
                    dockState.mode = .expanded
                    let berthSize = currentRailSize()
                    let alignedY = FloatingPlacement.alignedOriginY(
                        fromOriginY: railOrigin.y,
                        fromHeight: oldSize.height,
                        fromAttached: oldAttached,
                        toHeight: berthSize.height,
                        toAttached: true,
                        scale: s
                    )
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: edge, railY: alignedY, railSize: berthSize, visibleFrame: visible)
                    lastSyncedRailHeight = berthSize.height
                    lastSyncedRailWidth = berthSize.width
                } else if dashboard.floatingDockAutoRetract {
                    dockState.mode = .docked
                    let sliverSize = currentScaledSliverSize()
                    let centeredY = FloatingPlacement.centeredOriginY(fromOriginY: railOrigin.y, fromHeight: oldSize.height, toHeight: sliverSize.height)
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: edge, railY: centeredY, railSize: sliverSize, visibleFrame: visible)
                    lastSyncedRailHeight = sliverSize.height
                    lastSyncedRailWidth = sliverSize.width
                } else {
                    dockState.mode = .compact
                    let berthSize = currentRailSize()
                    let alignedY = FloatingPlacement.alignedOriginY(
                        fromOriginY: railOrigin.y,
                        fromHeight: oldSize.height,
                        fromAttached: oldAttached,
                        toHeight: berthSize.height,
                        toAttached: true,
                        scale: s
                    )
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: edge, railY: alignedY, railSize: berthSize, visibleFrame: visible)
                    lastSyncedRailHeight = berthSize.height
                    lastSyncedRailWidth = berthSize.width
                }
            } else {
                dockState.side = FloatingPlacement.preferredSide(forRailOrigin: railOrigin, railWidth: currentSize.width, visibleFrame: visible)
                dockState.attached = false
            }
        }
        saveDockFlags()
        saveRailOrigin()
        syncWindowFrame()
        updateExpansionMonitors()
    }

    private func updateExpansionMonitors() {
        stopExpansionMonitors()
        guard dashboard.floatingVisible, dockState.mode == .expanded else { return }

        escapeKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.collapsePanel()
                return nil
            }
            return event
        }

        guard !dockState.pinned else { return }

        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkPointerPresence() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pointerWatchTimer = timer

        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.dockState.mode == .expanded, !self.dockState.pinned else { return }
                if !self.isPointerInsideVisibleDock() {
                    self.collapsePanel()
                }
            }
        }
    }

    private func stopExpansionMonitors() {
        cancelLeaveGrace()
        cancelPendingAppSwitch()
        pointerWatchTimer?.invalidate()
        pointerWatchTimer = nil
        if let outsideClickMonitor { NSEvent.removeMonitor(outsideClickMonitor) }
        outsideClickMonitor = nil
        if let escapeKeyMonitor { NSEvent.removeMonitor(escapeKeyMonitor) }
        escapeKeyMonitor = nil
    }

    private func checkPointerPresence() {
        guard dockState.mode == .expanded, !dockState.pinned, !isDragging else {
            cancelLeaveGrace()
            return
        }
        if isPointerInsideVisibleDock() {
            cancelLeaveGrace()
        } else if NSEvent.pressedMouseButtons == 0 {
            scheduleLeaveGrace()
        }
    }

    private func isPointerInsideVisibleDock() -> Bool {
        guard let panel else { return false }
        let mouse = NSEvent.mouseLocation
        let windowFrame = panel.frame
        let local = CGPoint(x: mouse.x - windowFrame.origin.x, y: mouse.y - windowFrame.origin.y)
        let railRect = currentRailHitRectInCanvas()
        if railRect.insetBy(dx: -8, dy: -8).contains(local) { return true }
        if dockState.mode == .expanded {
            let panelRect = currentPanelHitRectInCanvas()
            if panelRect.insetBy(dx: -8, dy: -8).contains(local) { return true }
            // 侧轨与气泡之间的过渡走廊：支持横向与斜向滑向「刷新」，同时不覆盖侧轨正下方透明桌面区。
            let gapMinX = (dockState.side == .right) ? panelRect.maxX : railRect.maxX
            let gapMaxX = (dockState.side == .right) ? railRect.minX : panelRect.minX
            let corridorMinY = min(railRect.minY, panelRect.minY) - 8
            let corridorMaxY = max(railRect.maxY, panelRect.maxY) + 8
            let corridorRect = CGRect(
                x: min(gapMinX, gapMaxX) - 6,
                y: corridorMinY,
                width: abs(gapMaxX - gapMinX) + 12,
                height: max(0, corridorMaxY - corridorMinY)
            )
            if corridorRect.contains(local) { return true }
        }
        return false
    }

    private func scheduleLeaveGrace() {
        guard leaveGraceWorkItem == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.leaveGraceWorkItem = nil
            if self.dockState.mode == .expanded && !self.dockState.pinned && !self.isDragging && NSEvent.pressedMouseButtons == 0 && !self.isPointerInsideVisibleDock() {
                self.collapsePanel()
            }
        }
        leaveGraceWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(FloatingPlacement.leaveGraceMilliseconds), execute: item)
    }

    private func cancelLeaveGrace() {
        leaveGraceWorkItem?.cancel()
        leaveGraceWorkItem = nil
    }

    private func syncWindowFrame(forceAtomicLayout: Bool = false, skipInputRegionRefresh: Bool = false) {
        guard let panel else { return }
        let s = currentRailScale()
        let logicalCanvasH = currentCanvasHeight()
        let scaledW = FloatingPlacement.scaledCanvasWidth(scale: s)
        let scaledH = FloatingPlacement.scaledCanvasHeight(logicalHeight: logicalCanvasH, scale: s)
        let canvasChanged = abs(dockState.canvasHeight - CGFloat(logicalCanvasH)) > 0.5
        let targetOrigin: FloatingPoint
        if dockState.mode == .docked {
            let attachedHeight = FloatingPlacement.multiAppLayout(slots: currentRailSlots(), attached: true, hasPager: currentHasPager(), hasTopPin: hasTopNetworkPin, hasPanelButton: true).railHeight
            let topOffset = max(0.0, (attachedHeight - FloatingPlacement.sliverHeight) / 2.0) * s
            let sliverHitW = FloatingPlacement.sliverHitWidth * s
            let sliverH = FloatingPlacement.sliverHeight * s
            targetOrigin = FloatingPoint(
                x: dockState.side == .right ? (railOrigin.x + sliverHitW - scaledW) : railOrigin.x,
                y: railOrigin.y + sliverH + topOffset - scaledH
            )
        } else {
            let size = currentRailSize()
            lastSyncedRailHeight = size.height
            lastSyncedRailWidth = size.width
            targetOrigin = FloatingPlacement.canvasOrigin(
                forRailOrigin: railOrigin,
                railSize: size,
                side: dockState.side,
                canvasWidth: scaledW,
                canvasHeight: scaledH
            )
        }
        let alignedOrigin = CGPoint(x: targetOrigin.x.rounded(), y: targetOrigin.y.rounded())
        let targetFrame = NSRect(origin: alignedOrigin, size: NSSize(width: scaledW, height: scaledH))
        let sizeChanged = abs(panel.frame.size.height - targetFrame.size.height) > 0.5
            || abs(panel.frame.size.width - targetFrame.size.width) > 0.5
        let originChanged = abs(panel.frame.origin.x - alignedOrigin.x) > 0.5
            || abs(panel.frame.origin.y - alignedOrigin.y) > 0.5
        if canvasChanged || sizeChanged || forceAtomicLayout {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if canvasChanged {
                dockState.canvasHeight = CGFloat(logicalCanvasH)
            }
            if sizeChanged {
                panel.setFrame(targetFrame, display: false)
            } else if originChanged {
                panel.setFrameOrigin(alignedOrigin)
            }
            hostingView?.layoutSubtreeIfNeeded()
            panel.displayIfNeeded()
            CATransaction.commit()
        } else if originChanged {
            panel.setFrameOrigin(alignedOrigin)
        }
        if !skipInputRegionRefresh {
            refreshInputRegion()
        }
    }

    private func refreshInputRegion() {
        let layout = currentMultiLayout()
        let i = currentPageApps().firstIndex(of: dockState.selectedApp) ?? 0
        let slot = (hasTopNetworkPin && dockState.selectedNetwork) ? layout.topPinSlot :
            (layout.slots.indices.contains(i) ? layout.slots[i] : nil)
        inputRegion = FloatingInputRegion(
            rail: currentRailHitRectInCanvas(), side: dockState.side, mode: dockState.mode,
            attached: dockState.attached,
            bubble: dockState.mode == .expanded ? currentPanelHitRectInCanvas() : nil,
            pointerCentre: CGFloat((slot?.ringCenterY ?? 40) - currentPanelTopOffset()),
            scale: CGFloat(currentRailScale()))
        routePointer(NSEvent.mouseLocation)
    }

    /// Returning nil from NSView.hitTest alone cannot pass input to a different process.
    private func routePointer(_ point: CGPoint, wake: Bool = false) {
        guard let panel else { return }
        let p = panel.convertPoint(fromScreen: point)
        let tracking = isDragging || dockState.reorderingApp != nil
        let accepts = dashboard.floatingVisible && !isAutoHidden &&
            (tracking || inputRegion?.contains(p) == true)
        guard panel.ignoresMouseEvents == accepts else { return }
        panel.ignoresMouseEvents = !accepts
        if !accepts {
            if dockState.isHoveringRail { handleHoverRail(false, localPoint: nil) }
        } else if wake && !tracking && NSEvent.pressedMouseButtons == 0,
                  inputRegion?.rail.contains(p) == true {
            handleHoverRail(true, localPoint: p)
        }
    }

    private func restoreOrInitPosition() {
        let screens = orderedVisibleFrames()
        let s = currentRailScale()
        let size = currentRailSize()
        lastSyncedRailHeight = size.height
        lastSyncedRailWidth = size.width
        if let resolved = FloatingPlacement.resolveRailOrigin(
            saved: savedRailOrigin(), railSize: size, screens: screens,
            savedHeight: defaults.double(forKey: Self.railHeightKey),
            savedWidth: defaults.double(forKey: Self.railWidthKey),
            scale: s
        ) {
            if dockState.attached {
                railOrigin = FloatingPlacement.attachedRailOrigin(side: dockState.side, railY: resolved.origin.y, railSize: size, visibleFrame: resolved.screen)
            } else {
                railOrigin = resolved.origin
                dockState.side = FloatingPlacement.preferredSide(forRailOrigin: railOrigin, railWidth: size.width, visibleFrame: resolved.screen)
            }
        }
        syncWindowFrame()
    }

    private func reconcilePositionToScreens() {
        restoreOrInitPosition()
    }

    private func orderedVisibleFrames() -> [FloatingRect] {
        var screens = NSScreen.screens
        if let preferred = resolvedTargetScreen(mouseLocation: NSEvent.mouseLocation),
           let idx = screens.firstIndex(of: preferred), idx != 0 {
            screens.swapAt(0, idx)
        } else if let main = NSScreen.main, let idx = screens.firstIndex(of: main), idx != 0 {
            screens.swapAt(0, idx)
        }
        return screens.map { FloatingRect($0.visibleFrame) }
    }

    // MARK: - Fullscreen Auto-Hide & Multi-Display Policy

    static func connectedDisplays() -> [HaloDisplayDescriptor] {
        let screens = NSScreen.screens
        let primaryID = screens.first.flatMap { displayID(for: $0) }
        return screens.enumerated().map { idx, screen in
            let did = displayID(for: screen) ?? UInt32(idx + 1)
            let name = screen.localizedName
            return HaloDisplayDescriptor(
                id: did,
                name: name,
                frame: FloatingRect(screen.frame),
                visibleFrame: FloatingRect(screen.visibleFrame),
                isPrimary: did == primaryID
            )
        }
    }

    static func displayID(for screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private func resolvedTargetScreen(mouseLocation: NSPoint = NSEvent.mouseLocation) -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return NSScreen.main }
        let displays = Self.connectedDisplays()
        guard let target = HaloDisplayPolicy.resolveTargetDisplay(
            mode: dashboard.floatingDisplayMode,
            preferredDisplayID: dashboard.preferredDisplayID,
            mouseLocation: FloatingPoint(x: Double(mouseLocation.x), y: Double(mouseLocation.y)),
            displays: displays
        ) else {
            return screens.first
        }
        return screens.first(where: { Self.displayID(for: $0) == target.id }) ?? screens.first
    }

    private func startVisibilityAndDisplayMonitors() {
        workspaceActivateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.fullScreenCache = nil
                self?.evaluateAutoHide(mouseLocation: NSEvent.mouseLocation)
            }
        }
        workspaceSpaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.fullScreenCache = nil
                self?.evaluateAutoHide(mouseLocation: NSEvent.mouseLocation)
            }
        }
        updateVisibilityAndDisplayMonitorsState()
    }

    private func stopVisibilityAndDisplayMonitors() {
        if let obs = workspaceActivateObserver { NSWorkspace.shared.notificationCenter.removeObserver(obs) }
        workspaceActivateObserver = nil
        if let obs = workspaceSpaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(obs) }
        workspaceSpaceObserver = nil
        visibilityPollTimer?.invalidate()
        visibilityPollTimer = nil
        if let mon = globalPointerMonitor { NSEvent.removeMonitor(mon) }
        globalPointerMonitor = nil
        if let mon = localPointerMonitor { NSEvent.removeMonitor(mon) }
        localPointerMonitor = nil
    }

    private func updateVisibilityAndDisplayMonitorsState() {
        let needsPoll = dashboard.floatingVisible && dashboard.floatingVisibilityMode != .alwaysShow
        if needsPoll && visibilityPollTimer == nil {
            let t = Timer(timeInterval: 0.75, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.evaluateAutoHide(mouseLocation: NSEvent.mouseLocation)
                }
            }
            RunLoop.main.add(t, forMode: .common)
            visibilityPollTimer = t
        } else if !needsPoll, let t = visibilityPollTimer {
            t.invalidate()
            visibilityPollTimer = nil
        }

        if dashboard.floatingVisible {
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseUp]
            if globalPointerMonitor == nil {
                globalPointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
                    self?.handleGlobalPointerMove(NSEvent.mouseLocation)
                }
            }
            if localPointerMonitor == nil {
                localPointerMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                    self?.handleGlobalPointerMove(NSEvent.mouseLocation)
                    return event
                }
            }
        } else {
            if let mon = globalPointerMonitor { NSEvent.removeMonitor(mon) }
            if let mon = localPointerMonitor { NSEvent.removeMonitor(mon) }
            globalPointerMonitor = nil
            localPointerMonitor = nil
        }
    }

    private func handleGlobalPointerMove(_ loc: NSPoint) {
        defer { routePointer(loc, wake: true) }
        if dashboard.floatingDisplayMode == .followMouse,
           !isDragging,
           dockState.mode != .expanded {
            repositionForDisplayPolicyIfNeeded(force: false, mouseLocation: loc)
        }
        if dashboard.floatingVisibilityMode != .alwaysShow {
            evaluateAutoHide(mouseLocation: loc)
        }
    }

    private func repositionForDisplayPolicyIfNeeded(force: Bool, mouseLocation: NSPoint = NSEvent.mouseLocation) {
        guard !isDragging else { return }
        guard let targetScreen = resolvedTargetScreen(mouseLocation: mouseLocation),
              let targetID = Self.displayID(for: targetScreen) else { return }
        if !force && activeDisplayID == targetID { return }

        let targetVisible = FloatingRect(targetScreen.visibleFrame)
        let size = currentRailSize()
        let currentScreens = NSScreen.screens.map { FloatingRect($0.visibleFrame) }
        let alreadyOnTarget: Bool
        if let cur = screenContainingRail(currentScreens) {
            alreadyOnTarget = abs(cur.minX - targetVisible.minX) < 1 && abs(cur.minY - targetVisible.minY) < 1
        } else {
            alreadyOnTarget = false
        }
        activeDisplayID = targetID
        // 重新应用策略时，同屏保留拖动位置。跨屏用侧轨实际可移动的高度换算。
        if alreadyOnTarget { return }

        let relativeY: Double
        if let cur = screenContainingRail(currentScreens), cur.height > size.height {
            relativeY = min(1.0, max(0.0, (railOrigin.y - cur.minY) / (cur.height - size.height)))
        } else {
            relativeY = 0.5
        }
        let targetY = targetVisible.minY + relativeY * max(0.0, targetVisible.height - size.height)
        if dockState.attached {
            railOrigin = FloatingPlacement.attachedRailOrigin(side: dockState.side, railY: targetY, railSize: size, visibleFrame: targetVisible)
        } else if dockState.side == .left {
            railOrigin = FloatingPlacement.clampRailOrigin(
                FloatingPoint(x: targetVisible.minX + 18.0, y: targetY),
                railSize: size,
                visibleFrame: targetVisible
            )
        } else {
            railOrigin = FloatingPlacement.clampRailOrigin(
                FloatingPoint(x: targetVisible.maxX - size.width - 18.0, y: targetY),
                railSize: size,
                visibleFrame: targetVisible
            )
        }
        saveRailOrigin()
        syncWindowFrame()
    }

    private func evaluateAutoHide(mouseLocation: NSPoint) {
        guard dashboard.floatingVisible, let panel else { return }
        let mode = dashboard.floatingVisibilityMode
        if mode == .alwaysShow {
            if isAutoHidden { applyAutoHiddenState(false) }
            return
        }
        guard let screen = resolvedTargetScreen(mouseLocation: mouseLocation) else { return }
        let edgeHotZone: CGFloat = isAutoHidden ? 20 : 38
        let atRevealEdge: Bool
        if dockState.side == .left {
            atRevealEdge = mouseLocation.x >= screen.frame.minX - 2
                && mouseLocation.x <= screen.frame.minX + edgeHotZone
                && mouseLocation.y >= screen.frame.minY
                && mouseLocation.y <= screen.frame.maxY
        } else {
            atRevealEdge = mouseLocation.x <= screen.frame.maxX + 2
                && mouseLocation.x >= screen.frame.maxX - edgeHotZone
                && mouseLocation.y >= screen.frame.minY
                && mouseLocation.y <= screen.frame.maxY
        }

        let railLocal = currentRailHitRectInCanvas()
        let railScreenRect = NSRect(
            x: panel.frame.minX + railLocal.minX,
            y: panel.frame.minY + railLocal.minY,
            width: railLocal.width,
            height: railLocal.height
        )
        let insideRail = !isAutoHidden && railScreenRect.insetBy(dx: -10, dy: -10).contains(mouseLocation)
        let isFullscreen = (mode == .autoHideOnFullscreen) ? isFrontmostAppFullscreen(on: screen) : false

        let shouldHide = HaloDisplayPolicy.shouldAutoHide(
            mode: mode,
            isFrontmostFullscreenOnTargetScreen: isFullscreen,
            isPointerAtRevealEdge: atRevealEdge,
            isPointerInsideRail: insideRail,
            isExpandedOrPinned: dockState.mode == .expanded || dockState.pinned,
            isDragging: isDragging
        )
        if shouldHide != isAutoHidden {
            applyAutoHiddenState(shouldHide)
        }
    }

    private func applyAutoHiddenState(_ hidden: Bool) {
        guard let panel else { return }
        isAutoHidden = hidden
        dockState.motionVisible = !hidden
        if hidden {
            panel.ignoresMouseEvents = true
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.20
                panel.animator().alphaValue = 0.0
            }
        } else {
            if !panel.isVisible && dashboard.floatingVisible {
                panel.alphaValue = 0.0
                panel.orderFrontRegardless()
            }
            refreshInputRegion()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                panel.animator().alphaValue = 1.0
            }
        }
    }

    /// 结合 `AXFullScreen` 与无边框 `CGWindow` 边界识别全屏应用（兼容 14"/16" 刘海屏）。
    private func isFrontmostAppFullscreen(on screen: NSScreen) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        let display = Self.displayID(for: screen)
        if let cache = fullScreenCache, cache.display == display, now - cache.time < 0.35 { return cache.value }
        let value = queryFullScreen(on: screen)
        fullScreenCache = (display, now, value)
        return value
    }

    private func queryFullScreen(on screen: NSScreen) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              front.bundleIdentifier != "com.apple.finder" else {
            return false
        }
        let primaryMaxY = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let targetCGFrame = FloatingRect(
            x: Double(screen.frame.minX),
            y: Double(primaryMaxY - screen.frame.maxY),
            width: Double(screen.frame.width),
            height: Double(screen.frame.height)
        )
        let frontPID = front.processIdentifier
        let axFullScreen = focusedWindowAXFullScreen(pid: frontPID)

        guard let rawList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return axFullScreen == true
        }
        for entry in rawList {
            guard let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
                  pid == frontPID,
                  let layer = entry[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let dict = entry[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: dict),
                  rect.width >= 200, rect.height >= 200 else {
                continue
            }
            let winRect = FloatingRect(
                x: Double(rect.minX),
                y: Double(rect.minY),
                width: Double(rect.width),
                height: Double(rect.height)
            )
            if HaloDisplayPolicy.isFullscreenWindowMatch(
                axFullScreen: axFullScreen,
                windowRect: winRect,
                targetScreenCGFrame: targetCGFrame
            ) {
                return true
            }
        }
        return false
    }

    private func focusedWindowAXFullScreen(pid: pid_t) -> Bool? {
        let appEl = AXUIElementCreateApplication(pid)
        var winRef: AnyObject?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &winRef) == .success,
              let winEl = winRef else {
            return nil
        }
        var fsRef: AnyObject?
        guard AXUIElementCopyAttributeValue(winEl as! AXUIElement, "AXFullScreen" as CFString, &fsRef) == .success,
              let num = fsRef as? NSNumber else {
            return nil
        }
        return num.boolValue
    }

    private func screenContainingRail(_ screens: [FloatingRect]) -> FloatingRect? {
        let size = currentRailSize()
        let center = FloatingPoint(x: railOrigin.x + size.width / 2.0, y: railOrigin.y + size.height / 2.0)
        return screenContainingPoint(center, screens: screens)
    }

    private func screenContainingPoint(_ pt: FloatingPoint, screens: [FloatingRect]) -> FloatingRect? {
        screens.first(where: { $0.contains(pt) })
    }

    private func savedRailOrigin() -> FloatingPoint? {
        guard defaults.object(forKey: Self.railXKey) != nil,
              defaults.object(forKey: Self.railYKey) != nil else { return nil }
        return FloatingPoint(x: defaults.double(forKey: Self.railXKey),
                             y: defaults.double(forKey: Self.railYKey))
    }

    private func saveRailOrigin() {
        defaults.set(railOrigin.x, forKey: Self.railXKey)
        defaults.set(railOrigin.y, forKey: Self.railYKey)
        defaults.set(lastSyncedRailHeight, forKey: Self.railHeightKey)
        defaults.set(lastSyncedRailWidth, forKey: Self.railWidthKey)
    }

    private func saveDockFlags() {
        defaults.set(dockState.side.rawValue, forKey: Self.sideKey)
        defaults.set(dockState.attached, forKey: Self.attachedKey)
        defaults.set(dockState.pinned, forKey: Self.pinnedKey)
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        let openPanelItem = NSMenuItem(title: "打开控制中心面板", action: #selector(handleOpenControlCenter), keyEquivalent: "")
        openPanelItem.target = self
        menu.addItem(openPanelItem)

        let openUsageItem = NSMenuItem(title: "查看额度与账单", action: #selector(handleOpenUsageBilling), keyEquivalent: "")
        openUsageItem.target = self
        menu.addItem(openUsageItem)

        menu.addItem(.separator())

        let toggleExpand = NSMenuItem(title: dockState.mode == .expanded ? "收起详情" : "展开详情",
                                      action: #selector(handleToggleExpand), keyEquivalent: "")
        toggleExpand.target = self
        menu.addItem(toggleExpand)

        let lang = dashboard.appLanguage
        let styleParent = NSMenuItem(
            title: HaloI18n.text("浮窗样式（\(dashboard.floatingRailStyle.title(language: lang))）", en: "Rail Style (\(dashboard.floatingRailStyle.title(language: lang)))", language: lang),
            action: nil, keyEquivalent: ""
        )
        let styleMenu = NSMenu()
        for style in FloatingRailStyle.allCases {
            let item = NSMenuItem(title: style.title(language: lang), action: #selector(handleSelectRailStyle(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = style.rawValue
            item.state = (style == dashboard.floatingRailStyle) ? .on : .off
            styleMenu.addItem(item)
        }
        styleParent.submenu = styleMenu
        menu.addItem(styleParent)

        let scalePct = FloatingPlacement.railScalePercent(dashboard.floatingRailScale)
        let sizeParent = NSMenuItem(
            title: HaloI18n.text("浮窗大小（\(scalePct)%）", en: "Rail Size (\(scalePct)%)", language: lang),
            action: nil, keyEquivalent: ""
        )
        let sizeMenu = NSMenu()
        for preset in [0.75, 0.80, 0.90, 1.00, 1.15, 1.30, 1.50] {
            let pct = FloatingPlacement.railScalePercent(preset)
            let label = pct == 100
                ? HaloI18n.text("100%（标准）", en: "100% (Default)", language: lang)
                : "\(pct)%"
            let item = NSMenuItem(title: label, action: #selector(handleSelectRailScale(_:)), keyEquivalent: "")
            item.target = self
            item.tag = pct
            item.state = (pct == scalePct) ? .on : .off
            sizeMenu.addItem(item)
        }
        sizeParent.submenu = sizeMenu
        menu.addItem(sizeParent)

        let autoRetractItem = NSMenuItem(title: "贴边后自动收回", action: #selector(handleToggleDockAutoRetract), keyEquivalent: "")
        autoRetractItem.target = self
        autoRetractItem.state = dashboard.floatingDockAutoRetract ? .on : .off
        menu.addItem(autoRetractItem)

        let dockItem = NSMenuItem(title: "贴边收起", action: #selector(handleDockToEdge), keyEquivalent: "")
        dockItem.target = self
        menu.addItem(dockItem)

        let autoDockItem = NSMenuItem(
            title: dashboard.floatingRailStyle == .berth ? "拖边自动贴边（胶囊样式生效）" : "拖边自动贴边",
            action: #selector(handleToggleAutoDock),
            keyEquivalent: ""
        )
        autoDockItem.target = self
        autoDockItem.state = dashboard.floatingAutoDock ? .on : .off
        autoDockItem.isEnabled = (dashboard.floatingRailStyle == .capsule)
        menu.addItem(autoDockItem)

        let motionItem = NSMenuItem(title: "图标动效", action: #selector(handleToggleLivingMotion), keyEquivalent: "")
        motionItem.target = self
        motionItem.state = dashboard.floatingLivingMotion ? .on : .off
        menu.addItem(motionItem)

        let netItem = NSMenuItem(title: "顶部网络监测", action: #selector(handleToggleNetworkMonitor), keyEquivalent: "")
        netItem.target = self
        netItem.state = dashboard.floatingNetworkMonitor ? .on : .off
        menu.addItem(netItem)

        let netResetItem = NSMenuItem(title: "离线复位网络…", action: #selector(handleOfflineNetworkReset), keyEquivalent: "")
        netResetItem.target = self
        netResetItem.isEnabled = !dashboard.networkResetInProgress
        menu.addItem(netResetItem)

        let perPageParent = NSMenuItem(title: "每页数量（当前 \(currentAppsPerPage()) 个）", action: nil, keyEquivalent: "")
        let perPageMenu = NSMenu()
        for count in FloatingPlacement.minAppsPerPage...FloatingPlacement.maxAppsPerPage {
            let title = (count == FloatingPlacement.maxAppsPerPage) ? "\(count) 个（全部同页）" : "\(count) 个"
            let item = NSMenuItem(title: title, action: #selector(handleSelectAppsPerPage(_:)), keyEquivalent: "")
            item.target = self
            item.tag = count
            item.state = (count == currentAppsPerPage()) ? .on : .off
            perPageMenu.addItem(item)
        }
        perPageParent.submenu = perPageMenu
        menu.addItem(perPageParent)

        let currentHex = dashboard.floatingSurfaceHex
        let activePreset = FloatingColorPreset.all.first(where: { $0.hex == currentHex })
        let colorParent = NSMenuItem(title: "浮窗底色（\(activePreset?.name ?? currentHex)）", action: nil, keyEquivalent: "")
        let colorMenu = NSMenu()
        for preset in FloatingColorPreset.all {
            let item = NSMenuItem(title: preset.name, action: #selector(handleSelectFloatingColor(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = preset.hex
            item.image = swatchMenuImage(hex: preset.hex)
            item.state = (preset.hex == currentHex) ? .on : .off
            colorMenu.addItem(item)
        }
        colorMenu.addItem(.separator())
        let customColorTitle = activePreset == nil ? "自定义颜色（\(currentHex)）…" : "自定义颜色…"
        let customColorItem = NSMenuItem(title: customColorTitle, action: #selector(handleOpenFloatingColorPicker), keyEquivalent: "")
        customColorItem.target = self
        if activePreset == nil {
            customColorItem.image = swatchMenuImage(hex: currentHex)
            customColorItem.state = .on
        }
        colorMenu.addItem(customColorItem)
        colorParent.submenu = colorMenu
        menu.addItem(colorParent)

        let topItem = NSMenuItem(title: "始终置顶", action: #selector(handleToggleTop), keyEquivalent: "")
        topItem.target = self
        topItem.state = dashboard.floatingAlwaysOnTop ? .on : .off
        menu.addItem(topItem)

        let visParent = NSMenuItem(
            title: HaloI18n.text("全屏与自动隐藏（\(dashboard.floatingVisibilityMode.title(language: lang))）", en: "Visibility (\(dashboard.floatingVisibilityMode.title(language: lang)))", language: lang),
            action: nil, keyEquivalent: ""
        )
        let visMenu = NSMenu()
        for mode in FloatingVisibilityMode.allCases {
            let item = NSMenuItem(title: mode.title(language: lang), action: #selector(handleSelectVisibilityMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == dashboard.floatingVisibilityMode) ? .on : .off
            visMenu.addItem(item)
        }
        visParent.submenu = visMenu
        menu.addItem(visParent)

        let dispParent = NSMenuItem(
            title: HaloI18n.text("多显示器（\(dashboard.floatingDisplayMode.title(language: lang))）", en: "Display (\(dashboard.floatingDisplayMode.title(language: lang)))", language: lang),
            action: nil, keyEquivalent: ""
        )
        let dispMenu = NSMenu()
        for mode in FloatingDisplayMode.allCases {
            let item = NSMenuItem(title: mode.title(language: lang), action: #selector(handleSelectDisplayMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == dashboard.floatingDisplayMode) ? .on : .off
            dispMenu.addItem(item)
        }
        dispParent.submenu = dispMenu
        menu.addItem(dispParent)

        let focusParent = NSMenuItem(
            title: HaloI18n.text("专注场景（\(dashboard.focusProfile.title(language: lang))）", en: "Focus Profile (\(dashboard.focusProfile.title(language: lang)))", language: lang),
            action: nil, keyEquivalent: ""
        )
        let focusMenu = NSMenu()
        for profile in FocusProfile.allCases {
            let item = NSMenuItem(title: profile.title(language: lang), action: #selector(handleSelectFocusProfile(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = profile.rawValue
            item.state = (profile == dashboard.focusProfile) ? .on : .off
            focusMenu.addItem(item)
        }
        focusParent.submenu = focusMenu
        menu.addItem(focusParent)

        let resetItem = NSMenuItem(title: "重置浮窗位置", action: #selector(handleResetPosition), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        let hideItem = NSMenuItem(title: "隐藏桌面浮窗", action: #selector(handleHideFloating), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)

        menu.addItem(.separator())

        let refreshItem = NSMenuItem(title: "立即刷新", action: #selector(handleRefresh), keyEquivalent: "")
        refreshItem.target = self
        refreshItem.isEnabled = !dashboard.paused
        menu.addItem(refreshItem)

        let pauseItem = NSMenuItem(title: dashboard.paused ? "恢复只读查询" : "暂停只读查询",
                                   action: #selector(handleTogglePause), keyEquivalent: "")
        pauseItem.target = self
        menu.addItem(pauseItem)

        let quitItem = NSMenuItem(title: "退出 HaloDock", action: #selector(handleQuit), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)
        return menu
    }

    private func swatchMenuImage(hex: String) -> NSImage {
        let rgb = FloatingRGBColor(hex: hex) ?? .defaultBlack
        let size = NSSize(width: 12, height: 12)
        let img = NSImage(size: size, flipped: false) { rect in
            let inset = rect.insetBy(dx: 1, dy: 1)
            let path = NSBezierPath(ovalIn: inset)
            NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1.0).setFill()
            path.fill()
            NSColor.labelColor.withAlphaComponent(0.28).setStroke()
            path.lineWidth = 1.0
            path.stroke()
            return true
        }
        img.isTemplate = false
        return img
    }

    @objc private func handleOpenControlCenter() {
        if dockState.mode == .expanded && !dockState.pinned { collapsePanel() }
        dashboard.onOpenControlCenter?(nil)
    }
    @objc private func handleOpenUsageBilling() {
        if dockState.mode == .expanded && !dockState.pinned { collapsePanel() }
        dashboard.onOpenControlCenter?(.usage)
    }
    @objc private func handleToggleExpand() {
        if dockState.mode == .expanded { collapsePanel() } else { expandTemporarily() }
    }
    @objc private func handleDockToEdge() { dockToEdge() }
    @objc private func handleSelectRailStyle(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let style = FloatingRailStyle(rawValue: raw) {
            dashboard.setFloatingRailStyle(style)
        }
    }
    @objc private func handleSelectRailScale(_ sender: NSMenuItem) {
        dashboard.setFloatingRailScale(Double(sender.tag) / 100.0)
    }
    @objc private func handleToggleDockAutoRetract() { dashboard.toggleFloatingDockAutoRetract() }
    @objc private func handleToggleAutoDock() { dashboard.toggleFloatingAutoDock() }
    @objc private func handleToggleLivingMotion() { dashboard.toggleFloatingLivingMotion() }
    @objc private func handleToggleNetworkMonitor() { dashboard.toggleFloatingNetworkMonitor() }
    @objc private func handleOfflineNetworkReset() { dashboard.triggerOfflineNetworkReset() }
    @objc private func handleSelectAppsPerPage(_ sender: NSMenuItem) { dashboard.setFloatingAppsPerPage(sender.tag) }
    @objc private func handleSelectFloatingColor(_ sender: NSMenuItem) {
        if let hex = sender.representedObject as? String {
            dashboard.setFloatingSurfaceHex(hex)
        }
    }
    @objc private func handleOpenFloatingColorPicker() {
        dashboard.onOpenControlCenter?(.preferences)
    }
    @objc private func handleToggleTop() { dashboard.toggleFloatingAlwaysOnTop() }
    @objc private func handleSelectVisibilityMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = FloatingVisibilityMode(rawValue: raw) {
            dashboard.setFloatingVisibilityMode(mode)
        }
    }
    @objc private func handleSelectDisplayMode(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let mode = FloatingDisplayMode(rawValue: raw) {
            dashboard.setFloatingDisplayMode(mode)
        }
    }
    @objc private func handleSelectFocusProfile(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let profile = FocusProfile(rawValue: raw) {
            dashboard.setFocusProfile(profile)
        }
    }
    @objc private func handleResetPosition() { dashboard.requestResetFloatingPosition() }
    @objc private func handleHideFloating() { dashboard.toggleFloatingVisible() }
    @objc private func handleRefresh() {
        if hasTopNetworkPin && dockState.selectedNetwork {
            dashboard.refreshNetworkHealth()
        } else {
            dashboard.refreshApp(dockState.selectedApp)
        }
    }
    @objc private func handleTogglePause() { dashboard.togglePause() }
    @objc private func handleQuit() { NSApp.terminate(nil) }
}
