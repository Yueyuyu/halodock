import AppKit
import Combine
import SwiftUI

@MainActor
final class PulseDockState: ObservableObject {
    @Published var mode: DockMode = .compact
    @Published var side: DockSide = .right
    @Published var attached: Bool = false
    @Published var pinned: Bool = false
    @Published var selectedApp: PulseAppID = .codex
    @Published var reorderingApp: PulseAppID? = nil
    @Published var reorderEdgeDirection: Int = 0
    @Published var isHoveringRail: Bool = false
    @Published var showSpeedDetails: Bool = false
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
                    .stroke(PulseTokens.track, lineWidth: 2.8)
                    .frame(width: 37, height: 37)
                if progress(for: remaining) > 0 {
                    Circle()
                        .trim(from: 0, to: progress(for: remaining))
                        .stroke(PulseTokens.color(for: primaryTone), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 37, height: 37)
                }

                Circle()
                    .stroke(Color.white.opacity(0.14), lineWidth: 2.2)
                    .frame(width: 28, height: 28)
                if progress(for: secondaryRemaining) > 0 {
                    Circle()
                        .trim(from: 0, to: progress(for: secondaryRemaining))
                        .stroke(PulseTokens.color(for: secondaryTone), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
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
                    isWindowActive: isWindowActive
                )
            } else {
                Circle()
                    .stroke(PulseTokens.track, lineWidth: 4)
                    .frame(width: 36, height: 36)
                if remaining != nil, progress(for: remaining) > 0 {
                    Circle()
                        .trim(from: 0, to: progress(for: remaining))
                        .stroke(PulseTokens.color(for: primaryTone), style: StrokeStyle(lineWidth: 4, lineCap: .round))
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
                    isWindowActive: isWindowActive
                )
            }

            if mood == .attention {
                PulseOuterAttentionDot(
                    isDual: isDual,
                    motionEnabled: motionEnabled,
                    isWindowActive: isWindowActive
                )
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

private struct PulseSpeedSparkline: View {
    let values: [Double]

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
                    .fill(PulseTokens.green.opacity(0.14))

                    Path { path in
                        path.move(to: points[0])
                        for pt in points.dropFirst() { path.addLine(to: pt) }
                    }
                    .stroke(PulseTokens.green, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
                if let last = points.last {
                    Circle().fill(PulseTokens.green).frame(width: 4.5, height: 4.5).position(last)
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
                hasSpeed: model.telemetry(for: appID) != nil,
                hasDualQuota: model.railDisplay(for: appID).isDual
            )
        }
    }
    private var railLayout: MultiAppRailLayout {
        FloatingPlacement.multiAppLayout(slots: railSlots, attached: dock.attached, hasPager: pageCount > 1)
    }

    private func valueColor(for tone: PulseQuotaTone) -> Color {
        switch tone {
        case .spent: return PulseTokens.spent
        case .unknown: return PulseTokens.muted
        default: return PulseTokens.ink
        }
    }

    private func dualValueColor(remaining: Int, emphasized: Bool) -> Color {
        let tone = PulseQuotaTone.from(remaining: remaining)
        switch tone {
        case .spent: return PulseTokens.spent
        case .critical: return PulseTokens.red
        case .caution: return PulseTokens.amber
        case .healthy: return emphasized ? PulseTokens.ink : PulseTokens.ink.opacity(0.76)
        case .unknown: return PulseTokens.muted
        }
    }

    private var watchedRows: [(UUID, CompanionThread?)] {
        model.favorites.ids.map { ($0, model.feed[$0]) }
    }

    private var otherRows: [CompanionThread] {
        guard let rows = model.feed.rows else { return [] }
        let watched = Set(model.favorites.ids)
        return rows.filter { !watched.contains($0.id) }
    }

    var body: some View {
        ZStack(alignment: dock.side == .right ? .topTrailing : .topLeading) {
            Color.clear
            if dock.mode == .docked {
                dockedSliverView
            } else {
                HStack(alignment: .top, spacing: CGFloat(FloatingPlacement.railPanelGap)) {
                    if dock.side == .right {
                        if dock.mode == .expanded { detailBubblePanel }
                        railView
                    } else {
                        railView
                        if dock.mode == .expanded { detailBubblePanel }
                    }
                }
            }
        }
        .frame(width: CGFloat(FloatingPlacement.canvasWidth),
               height: dock.canvasHeight,
               alignment: dock.side == .right ? .topTrailing : .topLeading)
    }

    private var dockedSliverView: some View {
        let attachedHeight = FloatingPlacement.multiAppLayout(slots: railSlots, attached: true, hasPager: pageCount > 1).railHeight
        let topOffset = max(0.0, (attachedHeight - FloatingPlacement.sliverHeight) / 2.0)
        return HStack(spacing: 0) {
            if dock.side == .right { Spacer(minLength: 0) }
            DockBerthShape(side: dock.side, openness: 0)
                .fill(PulseTokens.surface)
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
                DockBerthShape(side: dock.side, openness: 1)
                    .fill(PulseTokens.surface)
            } else {
                Capsule(style: .continuous)
                    .fill(PulseTokens.surface)
            }

            if !dock.attached {
                if dock.reorderingApp != nil && pageCount > 1 && currentPage > 0 {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(dock.reorderEdgeDirection == -1 ? PulseTokens.green : PulseTokens.muted.opacity(0.85))
                        .scaleEffect(dock.reorderEdgeDirection == -1 ? 1.18 : 1.0)
                        .animation(.easeOut(duration: 0.12), value: dock.reorderEdgeDirection)
                        .padding(.top, 5)
                } else {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(PulseTokens.grabMark)
                        .frame(width: 14, height: 2)
                        .opacity(dock.isHoveringRail ? 1 : 0)
                        .padding(.top, 9)
                }
            } else if dock.reorderingApp != nil && pageCount > 1 && currentPage > 0 {
                Image(systemName: "chevron.up")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(dock.reorderEdgeDirection == -1 ? PulseTokens.green : PulseTokens.muted.opacity(0.85))
                    .scaleEffect(dock.reorderEdgeDirection == -1 ? 1.18 : 1.0)
                    .animation(.easeOut(duration: 0.12), value: dock.reorderEdgeDirection)
                    .padding(.top, 26)
            }

            ForEach(Array(visiblePageApps.enumerated()), id: \.element) { index, appID in
                let slot = layout.slots[min(index, layout.slots.count - 1)]
                let display = model.railDisplay(for: appID)
                let tel = model.telemetry(for: appID)
                let tone = PulseQuotaTone.from(remaining: display.outer?.remaining)
                let mood = model.brandMood(for: appID)
                let isWindowActive = model.floatingVisible && dock.mode != .docked

                let isReordering = (dock.reorderingApp == appID)

                VStack(spacing: 0) {
                    PulseQuotaRingView(
                        appID: appID,
                        remaining: display.outer?.remaining,
                        secondaryRemaining: display.inner?.remaining,
                        mood: mood,
                        speedTps: tel?.tokensPerSecond,
                        motionEnabled: model.floatingLivingMotion,
                        isWindowActive: isWindowActive
                    )
                    if let outer = display.outer, let inner = display.inner {
                        let innerTighter = inner.remaining < outer.remaining
                        VStack(spacing: 1) {
                            dualQuotaLine(
                                tag: outer.shortTag.isEmpty ? "5h" : outer.shortTag,
                                remaining: outer.remaining,
                                emphasized: !innerTighter
                            )
                            dualQuotaLine(
                                tag: inner.shortTag.isEmpty ? "周" : inner.shortTag,
                                remaining: inner.remaining,
                                emphasized: innerTighter
                            )
                        }
                        .padding(.top, 3)
                    } else {
                        Text(verbatim: display.outer.map { "\($0.remaining)%" } ?? "—")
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
                            Text(verbatim: valueText)
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(PulseTokens.green)
                            Text(verbatim: "tok/s")
                                .font(.system(size: 7.5, weight: .medium, design: .rounded))
                                .foregroundStyle(PulseTokens.green.opacity(0.84))
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(width: CGFloat(FloatingPlacement.railWidth - 8), height: 13)
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, isReordering ? 2 : 0)
                .background(
                    Group {
                        if isReordering {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(PulseTokens.green.opacity(0.65), lineWidth: 1)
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
                        .foregroundStyle(isFlippingPrev ? PulseTokens.green : PulseTokens.ink)
                        .frame(width: 16, height: 24)
                    Text(verbatim: "\(currentPage + 1)/\(pageCount)")
                        .font(.system(size: 11, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle((isFlippingPrev || isFlippingNext) ? PulseTokens.green : PulseTokens.muted)
                    Text("›")
                        .font(.system(size: 16, weight: isFlippingNext ? .bold : .regular))
                        .foregroundStyle(isFlippingNext ? PulseTokens.green : PulseTokens.ink)
                        .frame(width: 16, height: 24)
                }
                .frame(width: CGFloat(FloatingPlacement.railWidth - 8), height: 24)
                .background(
                    Group {
                        if isFlippingNext {
                            Capsule(style: .continuous)
                                .fill(PulseTokens.green.opacity(0.18))
                                .overlay(
                                    Capsule(style: .continuous)
                                        .stroke(PulseTokens.green.opacity(0.65), lineWidth: 1)
                                )
                        }
                    }
                )
                .animation(.easeOut(duration: 0.12), value: dock.reorderEdgeDirection)
                .padding(.top, CGFloat(layout.railHeight - 36))
            }
        }
        .frame(width: CGFloat(FloatingPlacement.railWidth), height: CGFloat(layout.railHeight))
    }

    private var detailBubblePanel: some View {
        let leadingPad: CGFloat = dock.side == .left ? 38 : 18
        let trailingPad: CGFloat = dock.side == .right ? 38 : 18
        let slot = railLayout.slots[min(activePageSlotIndex, railLayout.slots.count - 1)]
        let panelTopOffset = FloatingPlacement.panelTopOffset(forRingCenterY: slot.ringCenterY, attached: dock.attached)
        let pointerCentre = CGFloat(slot.ringCenterY - panelTopOffset)
        let snap = activeSnapshot

        return VStack(alignment: .leading, spacing: 0) {
            // Header（高 24，底距 14）
            HStack(spacing: 4) {
                HStack(spacing: 8) {
                    PulseAppBrandGlyph(appID: activeApp, size: 16, muted: false)
                    Text(verbatim: activeApp.displayName)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(PulseTokens.ink)
                }
                Spacer()
                HStack(spacing: 2) {
                    if apps.count > 1 {
                        Button {
                            _ = model.moveVisibleApp(activeApp, by: -1)
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(model.canMoveVisibleApp(activeApp, by: -1) ? PulseTokens.muted : PulseTokens.muted.opacity(0.32))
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
                                .foregroundStyle(model.canMoveVisibleApp(activeApp, by: 1) ? PulseTokens.muted : PulseTokens.muted.opacity(0.32))
                                .frame(width: 20, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!model.canMoveVisibleApp(activeApp, by: 1))
                        .help("下移一位（也可长按外轨图标 0.35 秒上下拖动排序）")
                    }

                    Button(action: onTogglePin) {
                        PulseVectorIcon(name: .pin, filled: dock.pinned, size: 15)
                            .foregroundStyle(dock.pinned ? PulseTokens.ink : PulseTokens.muted)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(dock.pinned ? "取消固定面板" : "固定面板")

                    Button(action: onCollapse) {
                        PulseVectorIcon(name: .close, size: 15)
                            .foregroundStyle(PulseTokens.muted)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("收起面板")
                }
            }
            .frame(height: 24)
            .padding(.bottom, 14)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 0) {
                    // 自动贴边 & 活体品牌图标动效开关（与 Windows Pulse 同步）
                    VStack(spacing: 8) {
                        HStack {
                            Text("自动贴边")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(PulseTokens.muted)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { model.floatingAutoDock },
                                set: { newValue in
                                    if newValue != model.floatingAutoDock { model.toggleFloatingAutoDock() }
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)
                            .tint(PulseTokens.green)
                        }

                        HStack {
                            Text("图标动效")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(PulseTokens.muted)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { model.floatingLivingMotion },
                                set: { newValue in
                                    if newValue != model.floatingLivingMotion { model.toggleFloatingLivingMotion() }
                                }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)
                            .tint(PulseTokens.green)
                        }

                        HStack {
                            Text("每页数量")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(PulseTokens.muted)
                            Spacer()
                            HStack(spacing: 0) {
                                Button {
                                    model.adjustFloatingAppsPerPage(by: -1)
                                } label: {
                                    Text("−")
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .foregroundStyle(perPage > FloatingPlacement.minAppsPerPage ? PulseTokens.ink : PulseTokens.muted.opacity(0.35))
                                        .frame(width: 22, height: 20)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(perPage <= FloatingPlacement.minAppsPerPage)
                                .help("减少每页显示的应用数量")

                                Text(verbatim: "\(perPage)")
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(PulseTokens.ink)
                                    .frame(minWidth: 20)

                                Button {
                                    model.adjustFloatingAppsPerPage(by: 1)
                                } label: {
                                    Text("+")
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .foregroundStyle(perPage < FloatingPlacement.maxAppsPerPage ? PulseTokens.ink : PulseTokens.muted.opacity(0.35))
                                        .frame(width: 22, height: 20)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .disabled(perPage >= FloatingPlacement.maxAppsPerPage)
                                .help("增加每页显示的应用数量（设为 9 即全部同页显示）")
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                    )
                            )
                        }
                    }
                    .padding(.bottom, 12)

                    // 额度卡片（单池或多模型组池）
                    quotaCardsSection(for: snap)

                    // 输出速率与上下文遥测（Codex 与 Antigravity 均支持最近一次对话只读指标）
                    if activeApp == .codex || activeApp == .antigravity {
                        telemetrySection
                    }

                    // 非 Codex 应用的授权与读取控制（对齐 PublicAccountControls.jsx）
                    if activeApp != .codex {
                        accountControlsSection(for: snap)
                    }

                    // Codex 专属：任务列表与重点关注
                    if activeApp == .codex {
                        taskSection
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
            .frame(height: min(max(dock.measuredContentHeight, 48), 408))

            // Footer（1px #303030 顶边）
            VStack(spacing: 0) {
                Rectangle().fill(PulseTokens.line).frame(height: 1)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
                HStack(spacing: 6) {
                    Text(verbatim: snap.sourceLabel)
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(PulseTokens.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if snap.readMode != .off && snap.quotaState != .authorizing && snap.quotaState != .unsupported {
                        Button { model.refreshApp(activeApp) } label: {
                            Text("刷新")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle((model.paused || snap.quotaState == .rateLimited) ? PulseTokens.muted : PulseTokens.ink)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(model.paused || snap.quotaState == .rateLimited)
                    }
                    Button(action: onDockToEdge) {
                        HStack(spacing: 4) {
                            PulseVectorIcon(name: .dock, size: 13)
                                .foregroundStyle(PulseTokens.ink)
                            Text("贴边收起")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(PulseTokens.ink)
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
            UsageBubbleShape(side: dock.side, pointerCentre: pointerCentre)
                .fill(PulseTokens.surface)
        )
        .preferredColorScheme(.dark)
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

    private func dualQuotaLine(tag: String, remaining: Int, emphasized: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2.5) {
            Text(verbatim: tag)
                .font(.system(size: 8.5, weight: .medium, design: .rounded))
                .foregroundStyle(PulseTokens.muted)
            Text(verbatim: "\(remaining)%")
                .font(.system(size: emphasized ? 10.5 : 10, weight: emphasized ? .semibold : .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(dualValueColor(remaining: remaining, emphasized: emphasized))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .frame(width: CGFloat(FloatingPlacement.railWidth - 6), height: 12.5)
    }

    private func fallbackQuotaLabel(for app: PulseAppID) -> String {
        switch app {
        case .codex: return "周剩余额度"
        case .grokBot: return "Grok Bot 周剩余"
        case .cursor: return "Cursor 月度额度"
        case .claude: return "Claude 额度"
        case .antigravity: return "模型组剩余额度"
        default: return "账户额度"
        }
    }

    @ViewBuilder
    private func quotaCardsSection(for snap: AppQuotaSnapshot) -> some View {
        let display = model.railDisplay(for: snap.id)
        if snap.quotaState == .ready && !snap.windows.isEmpty {
            if display.availableGroups.count > 1 {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(display.availableGroups, id: \.self) { groupName in
                        let groupWindows = snap.windows.filter { $0.group == groupName }
                        let isSelected = (display.activeGroup == groupName)
                        let isPinned = (isSelected && display.isGroupPinned)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Text(verbatim: groupName)
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(isSelected ? PulseTokens.ink : PulseTokens.muted)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Button {
                                    model.togglePinnedQuotaGroup(for: snap.id, group: groupName)
                                } label: {
                                    Text(verbatim: isPinned ? "已固定外轨" : (isSelected ? "外轨自动" : "固定到外轨"))
                                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(isPinned ? PulseTokens.green : (isSelected ? PulseTokens.ink : PulseTokens.muted))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(isPinned ? PulseTokens.green.opacity(0.16) : (isSelected ? Color.white.opacity(0.10) : Color.white.opacity(0.05)))
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(isPinned ? "点击恢复自动切换最低剩余模型组" : "将此模型组固定显示在外轨双环")
                            }
                            ForEach(groupWindows) { window in
                                let shortTitle = window.label.hasPrefix(groupName + " ")
                                    ? String(window.label.dropFirst(groupName.count + 1))
                                    : window.label
                                quotaBarCard(label: shortTitle, remaining: window.remaining, reset: window.reset, fallbackNote: nil)
                            }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(snap.windows) { window in
                        quotaBarCard(label: window.label, remaining: window.remaining, reset: window.reset, fallbackNote: nil)
                    }
                }
            }
        } else {
            quotaBarCard(label: fallbackQuotaLabel(for: activeApp), remaining: nil, reset: nil, fallbackNote: quotaStatusMessage(for: snap))
        }
    }

    private func quotaBarCard(label: String, remaining: Int?, reset: Date?, fallbackNote: String?) -> some View {
        let tone = PulseQuotaTone.from(remaining: remaining)
        let progress = remaining.map { min(max(Double($0) / 100.0, 0), 1) } ?? 0
        let barColor = PulseTokens.color(for: tone)

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: label)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.ink)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(verbatim: remaining.map { "\($0)%" } ?? "—")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(valueColor(for: tone))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(PulseTokens.track)
                    if remaining != nil, progress > 0 {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(barColor)
                            .frame(width: max(4, geo.size.width * CGFloat(progress)))
                    }
                }
            }
            .frame(height: 6)
            .padding(.vertical, 7)

            if let fallbackNote {
                Text(verbatim: fallbackNote)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.muted)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let reset {
                Text("重置：" + reset.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.muted)
            } else if remaining == 100 {
                Text("满额，开始使用后计时")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.muted)
            } else {
                Text("未提供重置时间")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.muted)
            }
        }
    }

    private func quotaStatusMessage(for snap: AppQuotaSnapshot) -> String {
        if let notice = snap.notice, !notice.isEmpty { return notice }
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
                Text(verbatim: notice)
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.muted)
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
                                .foregroundStyle(PulseTokens.ink)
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
                                .foregroundStyle(PulseTokens.ink)
                            Button("停止读取") { model.disconnectApp(activeApp) }
                                .buttonStyle(.plain)
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(PulseTokens.muted)
                        }
                    }
                }
                .padding(.top, 10)
            }

            Text("任务状态、关注与完成通知暂仅支持 Codex。")
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(PulseTokens.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, activeApp.canReadQuota ? 2 : 10)
        }
    }

    private func pulseActionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(PulseTokens.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(red: 41.0 / 255, green: 41.0 / 255, blue: 41.0 / 255), in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(PulseTokens.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var telemetrySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(PulseTokens.line).frame(height: 1)
                .padding(.top, 12)
                .padding(.bottom, 2)

            Button {
                withAnimation(.easeOut(duration: 0.16)) { dock.showSpeedDetails.toggle() }
            } label: {
                HStack(spacing: 6) {
                    SpeedometerGlyph(
                        speed: activeTelemetry?.tokensPerSecond,
                        size: 16,
                        fixedTint: activeTelemetry == nil ? PulseTokens.muted : PulseTokens.green
                    )
                    if let tel = activeTelemetry {
                        Text(verbatim: String(format: "%.1f tok/s", tel.tokensPerSecond))
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(PulseTokens.green)
                    } else {
                        Text("输出速率不可用")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(PulseTokens.muted)
                    }
                    Spacer()
                    if let ratio = activeTelemetry?.contextUsageRatio {
                        let percent = Int((ratio * 100).rounded())
                        Text(verbatim: "上下文 \(percent)%")
                            .font(.system(size: 12, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(ratio >= 0.85 ? PulseTokens.amber : PulseTokens.muted)
                    }
                    Image(systemName: dock.showSpeedDetails ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(PulseTokens.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if dock.showSpeedDetails {
                if let tel = activeTelemetry {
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
                        let ctxTone: Color = ratio >= 0.90 ? PulseTokens.red : (ratio >= 0.75 ? PulseTokens.amber : PulseTokens.green)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("上下文占用")
                                    .font(.system(size: 12, design: .rounded))
                                    .foregroundStyle(PulseTokens.muted)
                                Spacer()
                                Text(verbatim: "\(Self.formatTokens(used)) / \(Self.formatTokens(window))")
                                    .font(.system(size: 12, weight: .medium, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(PulseTokens.ink)
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3).fill(PulseTokens.track)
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
                                .foregroundStyle(PulseTokens.muted)
                            Spacer()
                            Text(verbatim: String(format: "%.1f%% (%@/%@)", cacheRatio * 100, Self.formatTokens(cached), Self.formatTokens(denom)))
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(PulseTokens.ink)
                        }
                    }
                } else {
                    Text(activeApp == .codex
                         ? (model.connected ? "完成一次模型输出后显示最近一次单步 tok/s、上下文占比与缓存命中。" : "连接 Codex 后显示本地只读速率与上下文信息。")
                         : "完成一次模型输出后显示最近一次单步 tok/s、上下文占比与缓存命中。")
                        .font(.system(size: 12, design: .rounded))
                        .foregroundStyle(PulseTokens.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func pulseMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(PulseTokens.muted)
            Text(verbatim: value)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(PulseTokens.ink)
                .lineLimit(1)
        }
    }

    private var taskSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("重点关注")
                Spacer()
                Text(verbatim: "\(watchedRows.count)")
                    .monospacedDigit()
            }
            .font(.system(size: 12, design: .rounded))
            .foregroundStyle(PulseTokens.muted)
            .padding(.top, 14)
            .padding(.bottom, 7)

            if watchedRows.isEmpty {
                Text("点击任务旁的星标，让它留在这里。")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.muted)
                    .padding(.vertical, 2)
            } else {
                ForEach(watchedRows, id: \.0) { id, task in
                    pulseTaskRow(id: id, task: task, watched: true)
                }
            }

            if !otherRows.isEmpty {
                HStack {
                    Text("其他任务")
                    Spacer()
                    Text(verbatim: "\(otherRows.count)")
                        .monospacedDigit()
                }
                .font(.system(size: 12, design: .rounded))
                .foregroundStyle(PulseTokens.muted)
                .padding(.top, 14)
                .padding(.bottom, 7)

                ForEach(otherRows) { task in
                    pulseTaskRow(id: task.id, task: task, watched: false)
                }
            } else if model.feed.rows == nil {
                Text(model.connected ? "正在读取任务…" : "任务暂不可用")
                    .font(.system(size: 12, design: .rounded))
                    .foregroundStyle(PulseTokens.muted)
                    .padding(.top, 10)
            }
        }
    }

    private func pulseTaskRow(id: UUID, task: CompanionThread?, watched: Bool) -> some View {
        let title = task?.title ?? CompanionThread.fallbackTitle(id)
        let state = task?.state
        let iconName: PulseIconName
        let iconColor: Color
        switch state {
        case .running: iconName = .running; iconColor = PulseTokens.green
        case .completed: iconName = .check; iconColor = PulseTokens.green
        case .attention: iconName = .attention; iconColor = PulseTokens.amber
        default: iconName = .unavailable; iconColor = PulseTokens.muted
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
                            .foregroundStyle(PulseTokens.ink)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        HStack(spacing: 6) {
                            Text(verbatim: state?.rawValue ?? "暂不可用")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(PulseTokens.muted)
                            if let tel = task?.telemetry {
                                Text(verbatim: String(format: "%.1f tok/s", tel.tokensPerSecond))
                                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(PulseTokens.green)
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
                    .foregroundStyle(watched ? PulseTokens.ink : PulseTokens.muted)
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
}

private final class NonActivatingPulsePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class PulseCanvasHostView: NSView {
    weak var bubbleAnchorView: NSView?
    var railHitRectProvider: (() -> CGRect)?
    var panelHitRectProvider: (() -> CGRect?)?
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
        let clickXFromLeft = Double(local.x - rail.minX)
        let clickYFromTop = Double(rail.maxY - local.y)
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
                        onReorderMove?(Double(curRail.maxY - pt.y))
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
                        onReorderMove?(Double(curRail.maxY - pt.y))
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
    private var screenObserver: NSObjectProtocol?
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
    private var lastSyncedRailHeight: Double = FloatingPlacement.floatingRailHeight
    private var isDragging = false
    private var reorderEdgeEnteredAt: Date?
    private var reorderEdgeDirection: Int = 0
    private var lastCrossPageFlipAt: Date?

    private static let reorderEdgeDwell: TimeInterval = 0.22
    private static let reorderCrossPageCooldown: TimeInterval = 0.55
    private static let reorderPostFlipSettle: TimeInterval = 0.18

    private static let railXKey = "pulseRailOriginX"
    private static let railYKey = "pulseRailOriginY"
    private static let sideKey = "pulseDockSide"
    private static let attachedKey = "pulseDockAttached"
    private static let pinnedKey = "pulseDockPinned"

    init(dashboard: Dashboard, defaults: UserDefaults = .standard) {
        self.dashboard = dashboard
        self.defaults = defaults
        super.init()
        if let rawSide = defaults.string(forKey: Self.sideKey), let savedSide = DockSide(rawValue: rawSide) {
            dockState.side = savedSide
        }
        dockState.attached = defaults.bool(forKey: Self.attachedKey)
        dockState.pinned = defaults.bool(forKey: Self.pinnedKey)
        if dockState.pinned {
            dockState.mode = .expanded
        } else if dockState.attached {
            dockState.mode = .docked
        } else {
            dockState.mode = .compact
        }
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

    private func currentHasPager() -> Bool {
        currentPageCount() > 1
    }

    private func currentPanelTopOffset() -> Double {
        let layout = currentMultiLayout()
        let pageApps = currentPageApps()
        let slotIdx = pageApps.firstIndex(of: dockState.selectedApp) ?? 0
        guard !layout.slots.isEmpty else { return 0.0 }
        let slot = layout.slots[min(max(slotIdx, 0), layout.slots.count - 1)]
        return FloatingPlacement.panelTopOffset(forRingCenterY: slot.ringCenterY, attached: dockState.attached)
    }

    private func currentCanvasHeight() -> Double {
        let railH: Double
        if dockState.mode == .docked {
            railH = FloatingPlacement.multiAppLayout(slots: currentRailSlots(), attached: true, hasPager: currentHasPager()).railHeight
        } else {
            railH = currentRailSize().height
        }
        let panelOffset = (dockState.mode == .expanded) ? currentPanelTopOffset() : 0.0
        let panelH = (dockState.mode == .expanded) ? Double(dockState.measuredPanelHeight) : 0.0
        return FloatingPlacement.requiredCanvasHeight(railHeight: railH, panelTopOffset: panelOffset, panelHeight: panelH)
    }

    private func currentRailSlots() -> [RailSlotSpec] {
        currentPageApps().map { appID in
            RailSlotSpec(
                hasSpeed: dashboard.telemetry(for: appID) != nil,
                hasDualQuota: dashboard.railDisplay(for: appID).isDual
            )
        }
    }

    private func currentRailSize() -> FloatingSize {
        FloatingPlacement.railSize(mode: dockState.mode, attached: dockState.attached, slots: currentRailSlots(), hasPager: currentHasPager())
    }

    private func currentMultiLayout() -> MultiAppRailLayout {
        FloatingPlacement.multiAppLayout(slots: currentRailSlots(), attached: dockState.attached, hasPager: currentHasPager())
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
    }

    func stop() {
        dashboardCancellable?.cancel()
        dashboardCancellable = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        stopExpansionMonitors()
        panel?.orderOut(nil)
    }

    private func handleModelLayoutChange() {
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
                if nextOrigin.y < screen.minY && newSize.height <= screen.height {
                    nextOrigin = FloatingPoint(x: nextOrigin.x, y: min(screen.minY + 12.0, screen.maxY - newSize.height))
                }
                nextOrigin = FloatingPlacement.clampRailOrigin(nextOrigin, railSize: newSize, visibleFrame: screen)
            }
            railOrigin = nextOrigin
            lastSyncedRailHeight = newSize.height
            saveRailOrigin()
            syncWindowFrame()
        } else {
            syncWindowFrame()
        }
    }

    func applyVisibilityAndLevel() {
        guard let panel else { return }
        panel.level = dashboard.floatingAlwaysOnTop ? .floating : .normal
        if dashboard.floatingVisible {
            syncWindowFrame()
            panel.orderFrontRegardless()
            updateExpansionMonitors()
        } else {
            stopExpansionMonitors()
            panel.orderOut(nil)
        }
    }

    func resetPosition() {
        defaults.removeObject(forKey: Self.railXKey)
        defaults.removeObject(forKey: Self.railYKey)
        dockState.attached = false
        dockState.side = .right
        dockState.mode = dockState.pinned ? .expanded : .compact
        saveDockFlags()
        let size = currentRailSize()
        if let screen = orderedVisibleFrames().first {
            railOrigin = FloatingPlacement.defaultRailOrigin(visibleFrame: screen, railHeight: size.height)
            lastSyncedRailHeight = size.height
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
        let side = FloatingPlacement.preferredSide(forRailOrigin: railOrigin, visibleFrame: visible)
        dockState.side = side
        dockState.attached = true
        dockState.pinned = false
        dockState.mode = .docked
        let sliverSize = FloatingPlacement.railSize(mode: .docked, attached: true)
        railOrigin = FloatingPlacement.attachedRailOrigin(side: side, railY: railOrigin.y, railSize: sliverSize, visibleFrame: visible)
        lastSyncedRailHeight = sliverSize.height
        saveDockFlags()
        saveRailOrigin()
        syncWindowFrame()
        updateExpansionMonitors()
    }

    private static func previewCanvasHeight(for model: Dashboard, mode: DockMode, attached: Bool, selectedApp: PulseAppID) -> Double {
        let apps = model.visibleApps
        let activeApp = apps.contains(selectedApp) ? selectedApp : (apps.first ?? .codex)
        let activeIdx = apps.firstIndex(of: activeApp) ?? 0
        let perPage = FloatingPlacement.clampAppsPerPage(model.floatingAppsPerPage)
        let page = FloatingPlacement.pageIndex(forAppIndex: activeIdx, perPage: perPage)
        let pageCount = FloatingPlacement.pageCount(totalApps: apps.count, perPage: perPage)
        let range = FloatingPlacement.pageSliceRange(totalApps: apps.count, page: page, perPage: perPage)
        let pageApps = (!range.isEmpty && range.upperBound <= apps.count) ? Array(apps[range]) : [activeApp]
        let slots = pageApps.map { RailSlotSpec(hasSpeed: model.telemetry(for: $0) != nil, hasDualQuota: model.railDisplay(for: $0).isDual) }
        let layout = FloatingPlacement.multiAppLayout(slots: slots, attached: attached, hasPager: pageCount > 1)
        let slotIdx = pageApps.firstIndex(of: activeApp) ?? 0
        let ringY = layout.slots[min(slotIdx, max(layout.slots.count - 1, 0))].ringCenterY
        let panelOffset = (mode == .expanded) ? FloatingPlacement.panelTopOffset(forRingCenterY: ringY, attached: attached) : 0.0
        let panelH = (mode == .expanded) ? 460.0 : 0.0
        return FloatingPlacement.requiredCanvasHeight(railHeight: layout.railHeight, panelTopOffset: panelOffset, panelHeight: panelH)
    }

    static func offscreenBitmap(_ model: Dashboard, mode: DockMode = .compact, attached: Bool = false,
                                side: DockSide = .right, selectedApp: PulseAppID = .codex,
                                expandedSpeedDetails: Bool = false) -> NSBitmapImageRep? {
        let canvasH = previewCanvasHeight(for: model, mode: mode, attached: attached, selectedApp: selectedApp)
        let state = PulseDockState()
        state.mode = mode
        state.attached = attached
        state.side = side
        state.selectedApp = selectedApp
        state.showSpeedDetails = expandedSpeedDetails
        state.canvasHeight = CGFloat(canvasH)
        let view = PulseDesktopDockView(
            model: model, dock: state,
            onTogglePin: {}, onCollapse: {}, onDockToEdge: {},
            onOpenTask: { _ in }, onPanelHeightChange: { _ in },
            onBubbleAnchorView: { _ in }
        )
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(
            width: CGFloat(FloatingPlacement.canvasWidth),
            height: CGFloat(canvasH)
        )
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image)
    }

    static func windowPreviewBitmap(_ model: Dashboard, mode: DockMode = .expanded, attached: Bool = false,
                                    side: DockSide = .right, selectedApp: PulseAppID = .codex,
                                    expandedSpeedDetails: Bool = false) -> NSBitmapImageRep? {
        let canvasH = previewCanvasHeight(for: model, mode: mode, attached: attached, selectedApp: selectedApp)
        let state = PulseDockState()
        state.mode = mode
        state.attached = attached
        state.side = side
        state.selectedApp = selectedApp
        state.showSpeedDetails = expandedSpeedDetails
        state.canvasHeight = CGFloat(canvasH)
        let view = PulseDesktopDockView(
            model: model, dock: state,
            onTogglePin: {}, onCollapse: {}, onDockToEdge: {},
            onOpenTask: { _ in }, onPanelHeightChange: { _ in },
            onBubbleAnchorView: { _ in }
        )
        let rect = NSRect(x: 0, y: 0, width: FloatingPlacement.canvasWidth, height: canvasH)
        let host = FirstMouseHostingView(rootView: view)
        host.frame = rect
        let win = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = NSAppearance(named: .darkAqua)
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
        let canvasSize = NSSize(width: FloatingPlacement.canvasWidth, height: FloatingPlacement.canvasHeight)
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
        window.appearance = NSAppearance(named: .darkAqua)
        window.hasShadow = false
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
                self?.syncWindowFrame()
            },
            onBubbleAnchorView: { [weak host] view in
                host?.bubbleAnchorView = view
            }
        )
        let hosting = FirstMouseHostingView(rootView: dockView)
        hosting.frame = host.bounds
        hosting.autoresizingMask = [.width, .height]
        host.addSubview(hosting)

        host.railHitRectProvider = { [weak self] in
            guard let self else { return .zero }
            return self.currentRailHitRectInCanvas()
        }
        host.panelHitRectProvider = { [weak self] in
            guard let self, self.dockState.mode == .expanded else { return nil }
            return self.currentPanelHitRectInCanvas()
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
        if let live = canvasHost?.liveBubbleRectInCanvas() {
            return live
        }
        return FloatingPlacement.panelFrameInCanvas(
            panelHeight: Double(dockState.measuredPanelHeight),
            panelTopOffset: currentPanelTopOffset(),
            side: dockState.side,
            canvasHeight: Double(dockState.canvasHeight)
        ).cgRect
    }

    private func currentRailHitRectInCanvas() -> CGRect {
        let size = currentRailSize()
        let canvasH = Double(dockState.canvasHeight)
        var rect = FloatingPlacement.railFrameInCanvas(railSize: size, side: dockState.side, canvasHeight: canvasH).cgRect
        if dockState.mode == .docked {
            let attachedHeight = FloatingPlacement.multiAppLayout(slots: currentRailSlots(), attached: true, hasPager: currentHasPager()).railHeight
            let topOffset = max(0.0, (attachedHeight - FloatingPlacement.sliverHeight) / 2.0)
            rect.origin.y = CGFloat(canvasH - topOffset - FloatingPlacement.sliverHeight)
        }
        return rect
    }

    private func appAt(yFromTop: Double) -> PulseAppID {
        let pageApps = currentPageApps()
        guard pageApps.count > 1, dockState.mode != .docked else { return pageApps.first ?? .codex }
        let idx = FloatingPlacement.slotIndex(atYFromTop: yFromTop, layout: currentMultiLayout())
        return pageApps[min(max(idx, 0), pageApps.count - 1)]
    }

    private func isPagerRegion(yFromTop: Double) -> Bool {
        guard currentHasPager(), dockState.mode != .docked else { return false }
        let layout = currentMultiLayout()
        return yFromTop >= (layout.railHeight - FloatingPlacement.pagerHeight - 8.0)
    }

    private func handleHoverRail(_ hovering: Bool, localPoint: NSPoint?) {
        dockState.isHoveringRail = hovering
        if isDragging { return }
        if hovering {
            cancelLeaveGrace()
            let railRect = currentRailHitRectInCanvas()
            if let localPoint, dockState.mode != .docked {
                let yFromTop = Double(railRect.maxY - localPoint.y)
                if isPagerRegion(yFromTop: yFromTop) {
                    if dockState.mode != .expanded { expandTemporarily() }
                    return
                }
                let target = appAt(yFromTop: yFromTop)
                let prev = lastRailHoverPoint
                lastRailHoverPoint = localPoint

                if dockState.mode != .expanded {
                    cancelPendingAppSwitch()
                    if dockState.selectedApp != target { dockState.selectedApp = target }
                    expandTemporarily()
                } else if dockState.selectedApp != target {
                    // 若指针正向展开的气泡侧斜向滑行（例如从 Antigravity 斜向移向底部「刷新」），短延迟防误切邻近应用。
                    let dx = prev.map { localPoint.x - $0.x } ?? 0
                    let dy = prev.map { localPoint.y - $0.y } ?? 0
                    let movingTowardBubble = (dockState.side == .right)
                        ? (dx < -1.5 && abs(dx) >= abs(dy) * 0.45)
                        : (dx > 1.5 && abs(dx) >= abs(dy) * 0.45)
                    if movingTowardBubble {
                        schedulePendingAppSwitch(to: target)
                    } else {
                        cancelPendingAppSwitch()
                        dockState.selectedApp = target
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

    private func schedulePendingAppSwitch(to target: PulseAppID) {
        cancelPendingAppSwitch()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.dockState.isHoveringRail, self.dockState.mode == .expanded else { return }
            self.pendingAppSwitchWorkItem = nil
            if self.dockState.selectedApp != target {
                self.dockState.selectedApp = target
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
        if isPagerRegion(yFromTop: yFromTop) {
            let apps = dashboard.visibleApps
            let perPage = currentAppsPerPage()
            let pageCount = FloatingPlacement.pageCount(totalApps: apps.count, perPage: perPage)
            let activeIdx = apps.firstIndex(of: dockState.selectedApp) ?? 0
            let currentPage = FloatingPlacement.pageIndex(forAppIndex: activeIdx, perPage: perPage)
            let step = xFromLeft < (FloatingPlacement.railWidth / 2.0) ? -1 : 1
            let nextPage = (currentPage + step + pageCount) % pageCount
            dockState.selectedApp = apps[min(nextPage * perPage, max(apps.count - 1, 0))]
            handleModelLayoutChange()
            return
        }
        let clickedApp = appAt(yFromTop: yFromTop)
        if dockState.mode == .expanded && dockState.selectedApp == clickedApp {
            collapsePanel()
        } else {
            dockState.selectedApp = clickedApp
            if dockState.mode != .expanded {
                expandTemporarily()
            } else {
                syncWindowFrame()
            }
        }
    }

    private func expandTemporarily() {
        dashboard.checkSettings()
        if dockState.mode == .docked {
            let screens = orderedVisibleFrames()
            if let visible = screenContainingRail(screens) ?? screens.first {
                let berthSize = FloatingPlacement.railSize(mode: .expanded, attached: true, slots: currentRailSlots(), hasPager: currentHasPager())
                let centerDelta = max(0.0, (berthSize.height - FloatingPlacement.sliverHeight) / 2.0)
                railOrigin = FloatingPlacement.attachedRailOrigin(
                    side: dockState.side,
                    railY: railOrigin.y - centerDelta,
                    railSize: berthSize,
                    visibleFrame: visible
                )
                lastSyncedRailHeight = berthSize.height
            }
        }
        dockState.mode = .expanded
        syncWindowFrame()
        updateExpansionMonitors()
    }

    private func collapsePanel() {
        cancelLeaveGrace()
        let wasExpandedAttached = (dockState.mode == .expanded && dockState.attached)
        let oldHeight = currentRailSize().height
        dockState.pinned = false
        dockState.mode = dockState.attached ? .docked : .compact
        if wasExpandedAttached {
            let screens = orderedVisibleFrames()
            if let visible = screenContainingRail(screens) ?? screens.first {
                let sliverSize = FloatingPlacement.railSize(mode: .docked, attached: true)
                let centerDelta = max(0.0, (oldHeight - FloatingPlacement.sliverHeight) / 2.0)
                railOrigin = FloatingPlacement.attachedRailOrigin(
                    side: dockState.side,
                    railY: railOrigin.y + centerDelta,
                    railSize: sliverSize,
                    visibleFrame: visible
                )
                lastSyncedRailHeight = sliverSize.height
            }
        }
        saveDockFlags()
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
              !isPagerRegion(yFromTop: yFromTop) else { return false }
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
        handleModelLayoutChange()
        updateExpansionMonitors()
    }

    private func handleDragStart() {
        isDragging = true
        cancelLeaveGrace()
        stopExpansionMonitors()
        let floatingSize = FloatingPlacement.railSize(mode: .compact, attached: false, slots: currentRailSlots(), hasPager: currentHasPager())
        if dockState.attached {
            let oldSize = currentRailSize()
            let deltaY = (oldSize.height - floatingSize.height) / 2.0
            let newX: Double = (dockState.side == .right)
                ? (railOrigin.x + oldSize.width - FloatingPlacement.railWidth)
                : railOrigin.x
            railOrigin = FloatingPoint(x: newX, y: railOrigin.y + deltaY)
            dockState.attached = false
        }
        if !dockState.pinned { dockState.mode = .compact }
        lastSyncedRailHeight = floatingSize.height
        dragStartRailOrigin = railOrigin
        syncWindowFrame()
    }

    private func handleDragMove(dx: Double, dy: Double) {
        let candidate = FloatingPoint(x: dragStartRailOrigin.x + dx, y: dragStartRailOrigin.y + dy)
        let floatingSize = FloatingPlacement.railSize(mode: .compact, attached: false, slots: currentRailSlots(), hasPager: currentHasPager())
        let screens = orderedVisibleFrames()
        let activeScreen = screenContainingPoint(
            FloatingPoint(x: candidate.x + floatingSize.width / 2, y: candidate.y + floatingSize.height / 2),
            screens: screens
        ) ?? screens.first
        if let activeScreen {
            railOrigin = FloatingPlacement.clampRailOrigin(candidate, railSize: floatingSize, visibleFrame: activeScreen)
        } else {
            railOrigin = candidate
        }
        syncWindowFrame()
    }

    private func handleDragEnd(dx: Double, dy: Double) {
        handleDragMove(dx: dx, dy: dy)
        isDragging = false
        let screens = orderedVisibleFrames()
        if let visible = screenContainingRail(screens) ?? screens.first {
            dockState.side = FloatingPlacement.preferredSide(forRailOrigin: railOrigin, visibleFrame: visible)
            if dashboard.floatingAutoDock,
               let edge = FloatingPlacement.dockingSide(railOrigin: railOrigin, visibleFrame: visible) {
                dockState.side = edge
                dockState.attached = true
                if !dockState.pinned {
                    dockState.mode = .docked
                    let sliverSize = FloatingPlacement.railSize(mode: .docked, attached: true)
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: edge, railY: railOrigin.y, railSize: sliverSize, visibleFrame: visible)
                    lastSyncedRailHeight = sliverSize.height
                } else {
                    let berthSize = FloatingPlacement.railSize(mode: .expanded, attached: true, slots: currentRailSlots(), hasPager: currentHasPager())
                    railOrigin = FloatingPlacement.attachedRailOrigin(side: edge, railY: railOrigin.y, railSize: berthSize, visibleFrame: visible)
                    lastSyncedRailHeight = berthSize.height
                }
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

    private func syncWindowFrame() {
        guard let panel else { return }
        let canvasH = currentCanvasHeight()
        if abs(dockState.canvasHeight - CGFloat(canvasH)) > 0.5 {
            dockState.canvasHeight = CGFloat(canvasH)
        }
        let targetOrigin: FloatingPoint
        if dockState.mode == .docked {
            let attachedHeight = FloatingPlacement.multiAppLayout(slots: currentRailSlots(), attached: true, hasPager: currentHasPager()).railHeight
            let topOffset = max(0.0, (attachedHeight - FloatingPlacement.sliverHeight) / 2.0)
            targetOrigin = FloatingPoint(
                x: dockState.side == .right ? (railOrigin.x + FloatingPlacement.sliverHitWidth - FloatingPlacement.canvasWidth) : railOrigin.x,
                y: railOrigin.y + FloatingPlacement.sliverHeight + topOffset - canvasH
            )
        } else {
            let size = currentRailSize()
            lastSyncedRailHeight = size.height
            targetOrigin = FloatingPlacement.canvasOrigin(forRailOrigin: railOrigin, railSize: size, side: dockState.side, canvasHeight: canvasH)
        }
        let targetFrame = NSRect(origin: targetOrigin.cgPoint, size: NSSize(width: FloatingPlacement.canvasWidth, height: canvasH))
        if abs(panel.frame.size.height - targetFrame.size.height) > 0.5 || abs(panel.frame.size.width - targetFrame.size.width) > 0.5 {
            panel.setFrame(targetFrame, display: true)
        } else {
            panel.setFrameOrigin(targetOrigin.cgPoint)
        }
    }

    private func restoreOrInitPosition() {
        let screens = orderedVisibleFrames()
        let size = currentRailSize()
        lastSyncedRailHeight = size.height
        if let resolved = FloatingPlacement.resolveRailOrigin(saved: savedRailOrigin(), railSize: size, screens: screens) {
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
        if let main = NSScreen.main, let idx = screens.firstIndex(of: main), idx != 0 {
            screens.swapAt(0, idx)
        }
        return screens.map { FloatingRect($0.visibleFrame) }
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
    }

    private func saveDockFlags() {
        defaults.set(dockState.side.rawValue, forKey: Self.sideKey)
        defaults.set(dockState.attached, forKey: Self.attachedKey)
        defaults.set(dockState.pinned, forKey: Self.pinnedKey)
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        let toggleExpand = NSMenuItem(title: dockState.mode == .expanded ? "收起详情" : "展开详情",
                                      action: #selector(handleToggleExpand), keyEquivalent: "")
        toggleExpand.target = self
        menu.addItem(toggleExpand)

        let dockItem = NSMenuItem(title: "贴边收起", action: #selector(handleDockToEdge), keyEquivalent: "")
        dockItem.target = self
        menu.addItem(dockItem)

        let autoDockItem = NSMenuItem(title: "自动贴边", action: #selector(handleToggleAutoDock), keyEquivalent: "")
        autoDockItem.target = self
        autoDockItem.state = dashboard.floatingAutoDock ? .on : .off
        menu.addItem(autoDockItem)

        let motionItem = NSMenuItem(title: "图标动效", action: #selector(handleToggleLivingMotion), keyEquivalent: "")
        motionItem.target = self
        motionItem.state = dashboard.floatingLivingMotion ? .on : .off
        menu.addItem(motionItem)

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

        let topItem = NSMenuItem(title: "始终置顶", action: #selector(handleToggleTop), keyEquivalent: "")
        topItem.target = self
        topItem.state = dashboard.floatingAlwaysOnTop ? .on : .off
        menu.addItem(topItem)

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

    @objc private func handleToggleExpand() {
        if dockState.mode == .expanded { collapsePanel() } else { expandTemporarily() }
    }
    @objc private func handleDockToEdge() { dockToEdge() }
    @objc private func handleToggleAutoDock() { dashboard.toggleFloatingAutoDock() }
    @objc private func handleToggleLivingMotion() { dashboard.toggleFloatingLivingMotion() }
    @objc private func handleSelectAppsPerPage(_ sender: NSMenuItem) { dashboard.setFloatingAppsPerPage(sender.tag) }
    @objc private func handleToggleTop() { dashboard.toggleFloatingAlwaysOnTop() }
    @objc private func handleResetPosition() { dashboard.requestResetFloatingPosition() }
    @objc private func handleHideFloating() { dashboard.toggleFloatingVisible() }
    @objc private func handleRefresh() { dashboard.refreshApp(dockState.selectedApp) }
    @objc private func handleTogglePause() { dashboard.togglePause() }
    @objc private func handleQuit() { NSApp.terminate(nil) }
}
