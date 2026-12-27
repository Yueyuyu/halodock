import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

enum DockSide: String, Equatable {
    case left
    case right
}

enum DockMode: String, Equatable {
    case compact
    case expanded
    case docked
}

enum PulseQuotaTone: String, Equatable {
    case healthy
    case caution
    case critical
    case spent
    case unknown

    /// 与 ui-design-lab/systems/pulse-desktop/web/model.js quotaTone 完全一致。
    static func from(remaining: Int?) -> PulseQuotaTone {
        guard let raw = remaining else { return .unknown }
        let clamped = min(100, max(0, raw))
        if clamped == 0 { return .spent }
        if clamped <= 25 { return .critical }
        if clamped <= 50 { return .caution }
        return .healthy
    }
}

struct FloatingPoint: Equatable {
    let x: Double
    let y: Double
}

struct FloatingSize: Equatable {
    let width: Double
    let height: Double
}

struct FloatingRect: Equatable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    var minX: Double { x }
    var minY: Double { y }
    var maxX: Double { x + width }
    var maxY: Double { y + height }
    var midX: Double { x + width / 2.0 }
    var midY: Double { y + height / 2.0 }

    func contains(_ point: FloatingPoint) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }
}

struct RailSlotSpec: Equatable {
    let hasSpeed: Bool
    let hasDualQuota: Bool
}

struct RailSlotLayout: Equatable {
    let top: Double
    let height: Double
    let ringCenterY: Double
}

struct MultiAppRailLayout: Equatable {
    let railHeight: Double
    let topPinSlot: RailSlotLayout?
    let topDividerY: Double?
    let slots: [RailSlotLayout]
    let pagerTopY: Double?
    let bottomDividerY: Double?
    let bottomPanelButtonTop: Double?

    init(
        railHeight: Double,
        slots: [RailSlotLayout],
        topPinSlot: RailSlotLayout? = nil,
        topDividerY: Double? = nil,
        pagerTopY: Double? = nil,
        bottomDividerY: Double? = nil,
        bottomPanelButtonTop: Double? = nil
    ) {
        self.railHeight = railHeight
        self.topPinSlot = topPinSlot
        self.topDividerY = topDividerY
        self.slots = slots
        self.pagerTopY = pagerTopY
        self.bottomDividerY = bottomDividerY
        self.bottomPanelButtonTop = bottomPanelButtonTop
    }
}

/// 严格对齐 Pulse Desktop 布局参数与屏幕保护边界（AGENTS.md / ui-design-lab/systems/pulse-desktop）。
enum FloatingPlacement {
    static let railWidth: Double = 64.0
    static let floatingRailHeight: Double = 102.0
    static let attachedRailHeight: Double = 150.0
    static let baseSlotHeight: Double = 58.0      // 36px 环 + 6px 间距 + 16px 百分比
    static let speedSlotHeight: Double = 72.0     // 单环 + 百分比下 14px 绿色速率行
    static let dualSlotHeight: Double = 70.0      // 方案 A 双同心环 + 两行周期百分比（5h / 周）
    static let dualSpeedSlotHeight: Double = 84.0 // 方案 A 双同心环 + 两行周期百分比 + 绿色速率行
    static let networkSlotHeight: Double = 70.0   // 顶部固定网络双环槽位（物理外环 + 代理内环 + 直/代两行读数）
    static let topPinDividerGap: Double = 18.0    // 顶部网络槽位与下方 AI 应用区之间的极细分隔线留白
    static let slotGap: Double = 18.0             // 多应用项垂直间隔（单环时与 76px 步进一致）
    static let pagerHeight: Double = 32.0         // 多页时底部分页栏高度（对齐 PulseDock.jsx）
    static let panelButtonHeight: Double = 22.0   // 底部快捷打开控制中心面板按钮高度
    static let panelButtonBottomPad: Double = 14.0 // 按钮底部与胶囊圆弧留白（胶囊 64px 宽，14pt 处内宽 ~53pt，足够容纳 36pt 按钮）
    static let minAppsPerPage: Int = 1
    static let maxAppsPerPage: Int = 9
    static let defaultAppsPerPage: Int = 3
    static let minRailScale: Double = 0.75
    static let maxRailScale: Double = 1.50
    static let defaultRailScale: Double = 1.00
    static let railScaleStep: Double = 0.05
    static let railScalePresets: [Double] = [0.80, 0.90, 1.00, 1.15, 1.30]
    static let maxStaticPointerCentre: Double = 210.0
    static let floatingEndPad: Double = 22.0
    static let bottomSpeedExtraPad: Double = 4.0  // 底部项带 tok/s 时额外抬高 4pt，避开胶囊底部圆弧收窄区
    static let attachedEndPad: Double = 46.0
    static let sliverWidth: Double = 6.0
    static let sliverHitWidth: Double = 20.0
    static let sliverHeight: Double = 96.0
    static let panelWidth: Double = 270.0
    static let maxBubbleHeight: Double = 544.0
    static let railPanelGap: Double = 8.0
    static let canvasWidth: Double = panelWidth + railPanelGap + railWidth // 342pt
    static let canvasHeight: Double = 520.0
    static let dragThreshold: Double = 6.0
    static let dockingThreshold: Double = 28.0
    static let berthDragDetachThreshold: Double = 72.0
    static let defaultRightMargin: Double = 16.0
    static let minGrabbableRailWidth: Double = 16.0
    static let minGrabbableRailHeight: Double = 24.0
    static let leaveGraceMilliseconds: Int = 320

    static func isDrag(deltaX: Double, deltaY: Double, threshold: Double = dragThreshold) -> Bool {
        hypot(deltaX, deltaY) > threshold
    }

    static func slotHeight(for spec: RailSlotSpec) -> Double {
        if spec.hasDualQuota {
            return spec.hasSpeed ? dualSpeedSlotHeight : dualSlotHeight
        }
        return spec.hasSpeed ? speedSlotHeight : baseSlotHeight
    }

    static func clampAppsPerPage(_ value: Int) -> Int {
        min(max(value, minAppsPerPage), maxAppsPerPage)
    }

    static func clampRailScale(_ value: Double) -> Double {
        guard value.isFinite else { return defaultRailScale }
        let clamped = min(max(value, minRailScale), maxRailScale)
        return (clamped * 20.0).rounded() / 20.0
    }

    static func railScalePercent(_ value: Double) -> Int {
        Int((clampRailScale(value) * 100.0).rounded())
    }

    static func scaled(_ value: Double, scale: Double) -> Double {
        value * clampRailScale(scale)
    }

    static func scaledCanvasWidth(scale: Double = defaultRailScale) -> Double {
        let s = clampRailScale(scale)
        return abs(s - 1.0) < 0.001 ? canvasWidth : ceil(canvasWidth * s)
    }

    static func scaledCanvasHeight(logicalHeight: Double, scale: Double = defaultRailScale) -> Double {
        let s = clampRailScale(scale)
        return abs(s - 1.0) < 0.001 ? logicalHeight : ceil(logicalHeight * s)
    }

    static func scaledRailSize(
        mode: DockMode,
        attached: Bool,
        slots: [RailSlotSpec] = [RailSlotSpec(hasSpeed: false, hasDualQuota: false)],
        hasPager: Bool = false,
        hasTopPin: Bool = false,
        hasPanelButton: Bool = false,
        scale: Double = defaultRailScale
    ) -> FloatingSize {
        let base = railSize(
            mode: mode,
            attached: attached,
            slots: slots,
            hasPager: hasPager,
            hasTopPin: hasTopPin,
            hasPanelButton: hasPanelButton
        )
        let s = clampRailScale(scale)
        return FloatingSize(width: base.width * s, height: base.height * s)
    }

    static func pageCount(totalApps: Int, perPage: Int) -> Int {
        let size = clampAppsPerPage(perPage)
        return max(1, (max(totalApps, 1) + size - 1) / size)
    }

    static func pageIndex(forAppIndex index: Int, perPage: Int) -> Int {
        let size = clampAppsPerPage(perPage)
        return max(0, index) / size
    }

    static func pageSliceRange(totalApps: Int, page: Int, perPage: Int) -> Range<Int> {
        let size = clampAppsPerPage(perPage)
        let clampedTotal = max(0, totalApps)
        let start = max(0, page) * size
        let end = min(clampedTotal, start + size)
        if start < end { return start..<end }
        return 0..<min(clampedTotal, 1)
    }

    /// 槽位靠下（第 4 项及以后）时将气泡整体下移，使气泡尖角稳定贴合当前环心且不拉成巨型空框。
    static func panelTopOffset(forRingCenterY ringCenterY: Double, attached: Bool) -> Double {
        let anchor = attached ? (attachedEndPad + 18.0) : (floatingEndPad + 18.0)
        return max(0.0, ringCenterY - max(anchor, maxStaticPointerCentre))
    }

    /// 根据当前单页侧轨高度与下移后的详情气泡动态计算透明画布高度，避免多槽位时裁切。
    static func requiredCanvasHeight(railHeight: Double, panelTopOffset: Double, panelHeight: Double) -> Double {
        max(canvasHeight, ceil(max(railHeight, panelTopOffset + panelHeight) + 16.0))
    }

    /// 计算单应用或多应用 64px 竖向侧轨精确高度与每个应用的环心 Y 坐标（支持顶部固定网络槽位、双同心环、速率行、底部面板入口与自定义每页数量）。
    static func multiAppLayout(
        slots specs: [RailSlotSpec],
        attached: Bool,
        hasPager: Bool = false,
        hasTopPin: Bool = false,
        hasPanelButton: Bool = false
    ) -> MultiAppRailLayout {
        let items = specs.isEmpty ? [RailSlotSpec(hasSpeed: false, hasDualQuota: false)] : Array(specs.prefix(maxAppsPerPage))
        let endPad = attached ? attachedEndPad : floatingEndPad
        var cursor = endPad
        var topPin: RailSlotLayout? = nil
        var dividerY: Double? = nil
        if hasTopPin {
            topPin = RailSlotLayout(top: cursor, height: networkSlotHeight, ringCenterY: cursor + 18.0)
            dividerY = cursor + networkSlotHeight + topPinDividerGap / 2.0
            cursor += networkSlotHeight + topPinDividerGap
        }
        var slots: [RailSlotLayout] = []
        for (index, spec) in items.enumerated() {
            let h = slotHeight(for: spec)
            slots.append(RailSlotLayout(top: cursor, height: h, ringCenterY: cursor + 18.0))
            cursor += h
            if index + 1 < items.count { cursor += slotGap }
        }

        var pagerTopY: Double? = nil
        var bottomDividerY: Double? = nil
        var bottomPanelButtonTop: Double? = nil
        let total: Double

        if hasPanelButton {
            if hasPager {
                pagerTopY = cursor + 8.0
                cursor += pagerHeight
                bottomDividerY = cursor + 4.0
                bottomPanelButtonTop = cursor + 9.0
                cursor += 9.0 + panelButtonHeight
            } else {
                bottomDividerY = cursor + 10.0
                bottomPanelButtonTop = cursor + 15.0
                cursor += 15.0 + panelButtonHeight
            }
            let bottomPad = attached ? attachedEndPad : panelButtonBottomPad
            total = cursor + bottomPad
        } else {
            let bottomExtra = (!attached && !hasPager && items.last?.hasSpeed == true) ? bottomSpeedExtraPad : 0.0
            total = cursor + endPad + bottomExtra + (hasPager ? pagerHeight : 0.0)
            if hasPager {
                pagerTopY = total - 36.0
            }
        }
        return MultiAppRailLayout(
            railHeight: total,
            slots: slots,
            topPinSlot: topPin,
            topDividerY: dividerY,
            pagerTopY: pagerTopY,
            bottomDividerY: bottomDividerY,
            bottomPanelButtonTop: bottomPanelButtonTop
        )
    }

    static func multiAppLayout(
        hasSpeeds: [Bool],
        attached: Bool,
        hasPager: Bool = false,
        hasTopPin: Bool = false,
        hasPanelButton: Bool = false
    ) -> MultiAppRailLayout {
        multiAppLayout(
            slots: hasSpeeds.map { RailSlotSpec(hasSpeed: $0, hasDualQuota: false) },
            attached: attached,
            hasPager: hasPager,
            hasTopPin: hasTopPin,
            hasPanelButton: hasPanelButton
        )
    }

    static func railSize(
        mode: DockMode,
        attached: Bool,
        slots: [RailSlotSpec],
        hasPager: Bool = false,
        hasTopPin: Bool = false,
        hasPanelButton: Bool = false
    ) -> FloatingSize {
        if mode == .docked {
            return FloatingSize(width: sliverHitWidth, height: sliverHeight)
        }
        let layout = multiAppLayout(slots: slots, attached: attached, hasPager: hasPager, hasTopPin: hasTopPin, hasPanelButton: hasPanelButton)
        return FloatingSize(width: railWidth, height: layout.railHeight)
    }

    static func railSize(
        mode: DockMode,
        attached: Bool,
        hasSpeeds: [Bool] = [false],
        hasPager: Bool = false,
        hasTopPin: Bool = false,
        hasPanelButton: Bool = false
    ) -> FloatingSize {
        railSize(
            mode: mode,
            attached: attached,
            slots: hasSpeeds.map { RailSlotSpec(hasSpeed: $0, hasDualQuota: false) },
            hasPager: hasPager,
            hasTopPin: hasTopPin,
            hasPanelButton: hasPanelButton
        )
    }

    static func isTopPinHit(atYFromTop y: Double, layout: MultiAppRailLayout) -> Bool {
        guard let dividerY = layout.topDividerY else { return false }
        return y < dividerY
    }

    static func isBottomPanelButtonHit(atYFromTop y: Double, layout: MultiAppRailLayout) -> Bool {
        guard let divY = layout.bottomDividerY else { return false }
        return y >= divY
    }

    static func isPagerHit(atYFromTop y: Double, layout: MultiAppRailLayout) -> Bool {
        guard let pagerTop = layout.pagerTopY else { return false }
        let pagerBottom = layout.bottomDividerY ?? layout.railHeight
        return y >= (pagerTop - 4.0) && y < pagerBottom
    }

    static func slotIndex(atYFromTop y: Double, layout: MultiAppRailLayout) -> Int {
        guard !layout.slots.isEmpty else { return 0 }
        let slotsBottom = layout.pagerTopY ?? layout.bottomDividerY ?? layout.railHeight
        for (idx, slot) in layout.slots.enumerated() {
            let bottom = (idx + 1 < layout.slots.count)
                ? (slot.top + slot.height + slotGap / 2.0)
                : slotsBottom
            let top = idx == 0 ? (layout.topDividerY ?? 0.0) : (slot.top - slotGap / 2.0)
            if y >= top && y <= bottom { return idx }
        }
        return y < (layout.topDividerY ?? 0.0) ? 0 : (layout.slots.count - 1)
    }

    /// 拖拽重排目标索引：要求指针越过相邻槽位的垂直中线才触发换位，避免不同高度槽位（如 58pt 与 84pt）互换后在边界来回抖动。
    static func reorderTargetIndex(currentIndex: Int, yFromTop y: Double, layout: MultiAppRailLayout) -> Int {
        guard layout.slots.count > 1,
              currentIndex >= 0,
              currentIndex < layout.slots.count else { return currentIndex }
        if currentIndex > 0 {
            let prev = layout.slots[currentIndex - 1]
            if y < prev.top + prev.height * 0.5 {
                return currentIndex - 1
            }
        }
        if currentIndex + 1 < layout.slots.count {
            let next = layout.slots[currentIndex + 1]
            if y > next.top + next.height * 0.5 {
                return currentIndex + 1
            }
        }
        return currentIndex
    }

    /// 跨页拖拽边缘触发方向：拖过顶边返回 -1（翻上一页），拖入底部分页栏或超过底槽返回 +1（翻下一页）。
    static func reorderEdgeFlipDirection(yFromTop y: Double, layout: MultiAppRailLayout, currentPage: Int, pageCount: Int) -> Int {
        guard pageCount > 1 else { return 0 }
        let topThreshold = (layout.slots.first?.top ?? floatingEndPad) - 4.0
        if currentPage > 0 && y < topThreshold {
            return -1
        }
        let bottomThreshold = (layout.slots.last.map { $0.top + $0.height } ?? (layout.railHeight - pagerHeight)) + 4.0
        if currentPage + 1 < pageCount && y > bottomThreshold {
            return 1
        }
        return 0
    }

    /// 计算跨页拖拽的目标全局索引：向前翻页落到上一页末位，向后翻页落到下一页首位。
    static func crossPageTargetIndex(direction: Int, currentPage: Int, perPage: Int, totalApps: Int) -> Int? {
        guard totalApps > 1 else { return nil }
        let size = clampAppsPerPage(perPage)
        if direction < 0 && currentPage > 0 {
            return min(max(currentPage * size - 1, 0), totalApps - 1)
        }
        if direction > 0 {
            let nextStart = (currentPage + 1) * size
            return nextStart < totalApps ? nextStart : nil
        }
        return nil
    }

    /// 默认靠主屏右侧中下部浮动停放，展开时详情气泡向左延展。
    static func defaultRailOrigin(visibleFrame: FloatingRect, railHeight: Double = floatingRailHeight, railWidth: Double = railWidth) -> FloatingPoint {
        let x = visibleFrame.maxX - railWidth - defaultRightMargin
        let y = visibleFrame.minY + max(24.0, (visibleFrame.height - railHeight) * 0.42)
        return clampRailOrigin(FloatingPoint(x: x, y: y), railSize: FloatingSize(width: railWidth, height: railHeight), visibleFrame: visibleFrame)
    }

    /// 遵循 AGENTS.md：屏幕保护仅保留侧轨至少 16×24 可抓取区域，不把整个展开面板强行塞回屏内。
    static func clampRailOrigin(_ origin: FloatingPoint, railSize: FloatingSize, visibleFrame: FloatingRect) -> FloatingPoint {
        let minVisibleW = min(minGrabbableRailWidth, railSize.width)
        let minVisibleH = min(minGrabbableRailHeight, railSize.height)
        let minX = visibleFrame.minX - railSize.width + minVisibleW
        let maxX = visibleFrame.maxX - minVisibleW
        let minY = visibleFrame.minY - railSize.height + minVisibleH
        let maxY = visibleFrame.maxY - minVisibleH
        return FloatingPoint(
            x: min(max(origin.x, minX), maxX),
            y: min(max(origin.y, minY), maxY)
        )
    }

    /// 贴边位置：紧贴左屏或右屏边缘，纵向保持在可见区内。
    static func attachedRailOrigin(side: DockSide, railY: Double, railSize: FloatingSize, visibleFrame: FloatingRect) -> FloatingPoint {
        let x = (side == .left) ? visibleFrame.minX : (visibleFrame.maxX - railSize.width)
        let maxY = max(visibleFrame.minY, visibleFrame.maxY - railSize.height)
        let y = min(max(railY, visibleFrame.minY), maxY)
        return FloatingPoint(x: x, y: y)
    }

    /// 与 web/model.js dockingSide(threshold = 28) 一致。
    static func dockingSide(railOrigin: FloatingPoint, railWidth: Double = railWidth, visibleFrame: FloatingRect,
                            threshold: Double = dockingThreshold) -> DockSide? {
        if railOrigin.x - visibleFrame.minX <= threshold { return .left }
        if visibleFrame.maxX - (railOrigin.x + railWidth) <= threshold { return .right }
        return nil
    }

    static func preferredSide(forRailOrigin origin: FloatingPoint, railWidth: Double = railWidth, visibleFrame: FloatingRect) -> DockSide {
        let railCenterX = origin.x + railWidth / 2.0
        return railCenterX < visibleFrame.midX ? .left : .right
    }

    static func collapsedMode(attached: Bool, autoRetract: Bool) -> DockMode {
        (attached && autoRetract) ? .docked : .compact
    }

    static func initialAttached(style: FloatingRailStyle, savedAttached: Bool) -> Bool {
        style == .berth ? true : savedAttached
    }

    static func initialMode(pinned: Bool, attached: Bool, autoRetract: Bool) -> DockMode {
        if pinned { return .expanded }
        return collapsedMode(attached: attached, autoRetract: autoRetract)
    }

    /// 贴边弧翼拖动迟滞策略：已贴边时允许最多 72pt 横向手抖而不脱离屏幕边缘，仅大幅拖入屏中才临时转为胶囊；脱离后靠近边缘 28pt 内重新吸附。
    static func berthDragEdge(
        candidate: FloatingPoint,
        currentAttached: Bool,
        currentSide: DockSide,
        railWidth: Double = railWidth,
        visibleFrame: FloatingRect,
        attachThreshold: Double = dockingThreshold,
        detachThreshold: Double = berthDragDetachThreshold
    ) -> DockSide? {
        let distLeft = candidate.x - visibleFrame.minX
        let distRight = visibleFrame.maxX - (candidate.x + railWidth)
        if currentAttached {
            let opposite: DockSide = (currentSide == .left) ? .right : .left
            let distCurrent = (currentSide == .left) ? distLeft : distRight
            let distOpposite = (opposite == .left) ? distLeft : distRight
            if distOpposite <= attachThreshold && distOpposite < distCurrent {
                return opposite
            }
            if distCurrent <= detachThreshold {
                return currentSide
            }
            return nil
        }
        return dockingSide(railOrigin: candidate, railWidth: railWidth, visibleFrame: visibleFrame, threshold: attachThreshold)
    }

    static func dragEndAttachSide(
        style: FloatingRailStyle,
        autoDock: Bool,
        railOrigin: FloatingPoint,
        railWidth: Double = railWidth,
        visibleFrame: FloatingRect
    ) -> DockSide? {
        if style == .berth {
            return preferredSide(forRailOrigin: railOrigin, railWidth: railWidth, visibleFrame: visibleFrame)
        }
        return autoDock ? dockingSide(railOrigin: railOrigin, railWidth: railWidth, visibleFrame: visibleFrame) : nil
    }

    /// 切换贴边弧翼与悬浮胶囊时，对齐首槽位顶部屏幕坐标，避免图标视觉跳动。
    static func alignedOriginY(
        fromOriginY y: Double,
        fromHeight: Double,
        fromAttached: Bool,
        toHeight: Double,
        toAttached: Bool,
        scale: Double = defaultRailScale
    ) -> Double {
        let s = clampRailScale(scale)
        let oldEndPad = (fromAttached ? attachedEndPad : floatingEndPad) * s
        let newEndPad = (toAttached ? attachedEndPad : floatingEndPad) * s
        return y + (fromHeight - oldEndPad) - (toHeight - newEndPad)
    }

    /// 贴边窄条与完整侧轨之间切换时保持垂直中心不变。
    static func centeredOriginY(fromOriginY y: Double, fromHeight: Double, toHeight: Double) -> Double {
        y + (fromHeight - toHeight) / 2.0
    }

    /// 从贴边弧翼切回独立悬浮胶囊时的默认内移 X 坐标。
    static func detachedCapsuleX(side: DockSide, railWidth: Double = railWidth, visibleFrame: FloatingRect) -> Double {
        (side == .left) ? (visibleFrame.minX + defaultRightMargin) : (visibleFrame.maxX - railWidth - defaultRightMargin)
    }

    /// 稳定透明合成画布：侧轨位于画布顶部右侧（side == .right）或顶部左侧（side == .left），
    /// 展开或收起只改变画布内可见区域，侧轨屏幕坐标恒定不变。
    /// 注：AppKit 坐标系原点在左下角，因此画布顶边 = railOrigin.y + railSize.height。
    static func canvasOrigin(forRailOrigin railOrigin: FloatingPoint, railSize: FloatingSize, side: DockSide,
                             canvasWidth: Double = canvasWidth, canvasHeight: Double = canvasHeight) -> FloatingPoint {
        let x = (side == .right) ? (railOrigin.x + railSize.width - canvasWidth) : railOrigin.x
        let y = railOrigin.y + railSize.height - canvasHeight
        return FloatingPoint(x: x, y: y)
    }

    /// 侧轨在画布内（AppKit 左下角坐标系）的局部矩形，用于命中测试与透明区穿透。
    static func railFrameInCanvas(railSize: FloatingSize, side: DockSide,
                                  canvasWidth: Double = canvasWidth, canvasHeight: Double = canvasHeight) -> FloatingRect {
        let x = (side == .right) ? (canvasWidth - railSize.width) : 0.0
        let y = canvasHeight - railSize.height
        return FloatingRect(x: x, y: y, width: railSize.width, height: railSize.height)
    }

    /// 详情气泡在画布内（AppKit 左下角坐标系）的局部矩形。
    static func panelFrameInCanvas(panelHeight: Double, panelTopOffset: Double = 0.0, side: DockSide,
                                   canvasWidth: Double = canvasWidth, canvasHeight: Double = canvasHeight,
                                   scale: Double = defaultRailScale) -> FloatingRect {
        let s = clampRailScale(scale)
        let scaledPanelW = panelWidth * s
        let scaledTopOffset = panelTopOffset * s
        let scaledPanelH = panelHeight * s
        let minH = 120.0 * s
        let clampedH = min(max(scaledPanelH, minH), max(minH, canvasHeight - scaledTopOffset))
        let x = (side == .right) ? max(0.0, canvasWidth - Self.canvasWidth * s) : ((railWidth + railPanelGap) * s)
        let y = canvasHeight - scaledTopOffset - clampedH
        return FloatingRect(x: x, y: y, width: scaledPanelW, height: clampedH)
    }

    static func resolveRailOrigin(saved: FloatingPoint?, railSize: FloatingSize, screens: [FloatingRect],
                                  savedHeight: Double = 0, savedWidth: Double = 0,
                                  scale: Double = defaultRailScale) -> (origin: FloatingPoint, screen: FloatingRect)? {
        guard let primary = screens.first else { return nil }
        guard let saved, saved.x.isFinite, saved.y.isFinite else {
            return (defaultRailOrigin(visibleFrame: primary, railHeight: railSize.height, railWidth: railSize.width), primary)
        }
        // 启动时通常只有离线占位槽。先按保存时的尺寸选屏，再把新高度对齐到原顶边。
        // 贴边窄条与完整侧轨之间按中心展开。旧配置没有高度，仍直接使用原坐标。
        let s = clampRailScale(scale)
        let scaledSliverH = sliverHeight * s
        let height = savedHeight.isFinite && savedHeight > 0 ? savedHeight : railSize.height
        let isSavedSliver = abs(height - scaledSliverH) < 0.5 || abs(height - sliverHeight) < 0.5
        let isTargetSliver = abs(railSize.height - scaledSliverH) < 0.5 || abs(railSize.height - sliverHeight) < 0.5
        let width: Double
        if savedWidth.isFinite && savedWidth > 0 {
            width = savedWidth
        } else {
            width = isSavedSliver ? (sliverHitWidth * s) : railSize.width
        }
        let center = FloatingPoint(x: saved.x + width / 2, y: saved.y + height / 2)
        if let containing = screens.first(where: { $0.contains(center) }) {
            let anchor = (isSavedSliver || isTargetSliver) ? 0.5 : 1.0
            let adjusted = FloatingPoint(x: saved.x, y: saved.y + (height - railSize.height) * anchor)
            return (clampRailOrigin(adjusted, railSize: railSize, visibleFrame: containing), containing)
        }
        return (defaultRailOrigin(visibleFrame: primary, railHeight: railSize.height, railWidth: railSize.width), primary)
    }
}

#if canImport(CoreGraphics)
extension FloatingPoint {
    init(_ point: CGPoint) { self.init(x: Double(point.x), y: Double(point.y)) }
    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

extension FloatingSize {
    init(_ size: CGSize) { self.init(width: Double(size.width), height: Double(size.height)) }
    var cgSize: CGSize { CGSize(width: width, height: height) }
}

extension FloatingRect {
    init(_ rect: CGRect) {
        self.init(x: Double(rect.origin.x), y: Double(rect.origin.y),
                  width: Double(rect.size.width), height: Double(rect.size.height))
    }
    var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}
#endif
