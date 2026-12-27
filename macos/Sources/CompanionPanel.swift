import AppKit
import SwiftUI

@MainActor
enum CompanionPanel {
    static let size = NSSize(width: 360, height: 524)

    static let icon: NSImage? = {
        guard let location = Bundle.main.url(forResource: "HaloDock", withExtension: "icns") else { return nil }
        return NSImage(contentsOf: location)
    }()

    static func statusIcon() -> NSImage? {
        let badge = icon?.copy() as? NSImage
        badge?.size = NSSize(width: 23, height: 23)
        return badge
    }

    static func make(_ model: Dashboard) -> NSPopover {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: CompanionPanelView(model: model, ui: PanelUIState()))
        popover.contentSize = size
        return popover
    }

    static func offscreenBitmap(_ model: Dashboard, expandedSpeedDetails: Bool = false) -> NSBitmapImageRep? {
        let ui = PanelUIState(showSpeedDetails: expandedSpeedDetails)
        let renderer = ImageRenderer(content: CompanionPanelView(model: model, ui: ui))
        renderer.proposedSize = ProposedViewSize(width: size.width, height: size.height)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image)
    }
}

@MainActor
private final class PanelUIState: ObservableObject {
    @Published var selectedApp: PulseAppID = .codex
    @Published var watchOnly = false
    @Published var showSpeedDetails: Bool

    init(showSpeedDetails: Bool = false) {
        self.showSpeedDetails = showSpeedDetails
    }
}

enum SpeedPalette {
    static let green = Color(nsColor: NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return dark
            ? NSColor(red: 0.44, green: 0.78, blue: 0.34, alpha: 1)
            : NSColor(red: 0.31, green: 0.56, blue: 0.24, alpha: 1)
    })
}

struct SpeedometerGlyph: View {
    let speed: Double?
    var size: CGFloat = 18
    var fixedTint: Color? = nil

    private var tint: Color {
        if let fixedTint { return fixedTint }
        return speed == nil ? .secondary : SpeedPalette.green
    }

    private var needleRadians: Double {
        let clamped = min(max(speed ?? 0, 0), 130)
        // 从左下约 155° 顺时针扫到右下约 400°；常见 60 tok/s 指向正上方，约 113 tok/s 指向右下方。
        let degrees = speed == nil ? 195.0 : 155.0 + (clamped / 130.0) * 245.0
        return degrees * .pi / 180.0
    }

    var body: some View {
        Canvas { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let outerRadius = side * 0.44
            let ringStroke = max(1.4, side * 0.115)
            let arcRadius = side * 0.27
            let arcStroke = max(1.2, side * 0.095)

            let outerRect = CGRect(x: center.x - outerRadius, y: center.y - outerRadius,
                                   width: outerRadius * 2, height: outerRadius * 2)
            context.stroke(Path(ellipseIn: outerRect), with: .color(tint),
                           style: StrokeStyle(lineWidth: ringStroke))

            var track = Path()
            track.addArc(center: center, radius: arcRadius,
                         startAngle: .degrees(148), endAngle: .degrees(392), clockwise: false)
            context.stroke(track, with: .color(tint.opacity(0.32)),
                           style: StrokeStyle(lineWidth: arcStroke, lineCap: .round))

            let needleLen = side * 0.27
            let angle = needleRadians
            var needle = Path()
            needle.move(to: center)
            needle.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * needleLen,
                                       y: center.y + CGFloat(sin(angle)) * needleLen))
            context.stroke(needle, with: .color(tint),
                           style: StrokeStyle(lineWidth: max(1.3, side * 0.105), lineCap: .round))

            let dotRadius = side * 0.095
            let dotRect = CGRect(x: center.x - dotRadius, y: center.y - dotRadius,
                                 width: dotRadius * 2, height: dotRadius * 2)
            context.fill(Path(ellipseIn: dotRect), with: .color(tint))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct SpeedSparkline: View {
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
                let y = height - 3 - normalized * max(1, height - 6)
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
                    .fill(LinearGradient(
                        colors: [SpeedPalette.green.opacity(0.22), SpeedPalette.green.opacity(0.02)],
                        startPoint: .top, endPoint: .bottom
                    ))

                    Path { path in
                        path.move(to: points[0])
                        for pt in points.dropFirst() { path.addLine(to: pt) }
                    }
                    .stroke(SpeedPalette.green, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                }
                if let last = points.last {
                    Circle().fill(SpeedPalette.green).frame(width: 5, height: 5).position(last)
                }
            }
        }
        .frame(height: 28)
    }
}

@MainActor
private struct CompanionPanelView: View {
    @ObservedObject var model: Dashboard
    @ObservedObject var ui: PanelUIState

    private var visibleApps: [PulseAppID] { model.visibleApps }
    private var activeApp: PulseAppID {
        visibleApps.contains(ui.selectedApp) ? ui.selectedApp : (visibleApps.first ?? .codex)
    }
    private var highlightedThread: CompanionThread? { model.feed.highlightedTelemetryThread }
    private var activeTelemetry: ThreadTelemetry? { model.telemetry(for: activeApp) }
    private var telemetryTitle: String? {
        guard activeApp == .codex, !model.focusProfile.hidesTaskTitles else { return nil }
        return highlightedThread?.title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let mark = CompanionPanel.icon {
                    Image(nsImage: mark).resizable().frame(width: 38, height: 38).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("HaloDock").font(.headline)
                    HStack(spacing: 5) {
                        Circle().fill(model.connected ? Color.green : Color.secondary).frame(width: 6, height: 6)
                        Text(verbatim: model.safeStatus(model.status)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button { model.openControlCenter() } label: { Image(systemName: "macwindow") }
                    .buttonStyle(.borderless).help("打开 HaloDock 控制中心").accessibilityLabel("打开 HaloDock 控制中心")
                Button { model.tick(force: true) } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).disabled(model.paused).help("立即刷新").accessibilityLabel("立即刷新")
                Menu {
                    Button("打开 HaloDock 控制中心") { model.openControlCenter() }
                    Divider()
                    Button(model.floatingVisible ? "隐藏桌面浮窗" : "显示桌面浮窗", action: model.toggleFloatingVisible)
                    Menu("浮窗样式（\(model.floatingRailStyle.title(language: model.appLanguage))）") {
                        ForEach(FloatingRailStyle.allCases) { style in
                            Button {
                                model.setFloatingRailStyle(style)
                            } label: {
                                if style == model.floatingRailStyle {
                                    Label(style.title(language: model.appLanguage), systemImage: "checkmark")
                                } else {
                                    Text(style.title(language: model.appLanguage))
                                }
                            }
                        }
                    }
                    Menu("浮窗大小（\(FloatingPlacement.railScalePercent(model.floatingRailScale))%）") {
                        ForEach([0.75, 0.80, 0.90, 1.00, 1.15, 1.30, 1.50], id: \.self) { preset in
                            let pct = FloatingPlacement.railScalePercent(preset)
                            let currentPct = FloatingPlacement.railScalePercent(model.floatingRailScale)
                            Button {
                                model.setFloatingRailScale(preset)
                            } label: {
                                let label = pct == 100 ? "100%（标准）" : "\(pct)%"
                                if pct == currentPct {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    }
                    Button(model.floatingDockAutoRetract ? "关闭贴边自动收回" : "开启贴边自动收回", action: model.toggleFloatingDockAutoRetract)
                    Button(model.floatingNetworkMonitor ? "关闭网络连通性监测" : "开启网络连通性监测", action: model.toggleFloatingNetworkMonitor)
                    if model.floatingRailStyle == .capsule {
                        Button(model.floatingAutoDock ? "关闭拖边自动贴边" : "开启拖边自动贴边", action: model.toggleFloatingAutoDock)
                    }
                    Button(model.floatingLivingMotion ? "关闭图标动效" : "开启图标动效", action: model.toggleFloatingLivingMotion)
                    Menu("每页数量（\(model.floatingAppsPerPage) 个）") {
                        ForEach(FloatingPlacement.minAppsPerPage...FloatingPlacement.maxAppsPerPage, id: \.self) { count in
                            Button {
                                model.setFloatingAppsPerPage(count)
                            } label: {
                                let label = count == FloatingPlacement.maxAppsPerPage ? "\(count) 个（全部同页）" : "\(count) 个"
                                if count == model.floatingAppsPerPage {
                                    Label(label, systemImage: "checkmark")
                                } else {
                                    Text(label)
                                }
                            }
                        }
                    }
                    Button(model.floatingAlwaysOnTop ? "取消浮窗置顶" : "浮窗始终置顶", action: model.toggleFloatingAlwaysOnTop)
                    Button("重置浮窗位置", action: model.requestResetFloatingPosition)
                    Divider()
                    Button(model.paused ? "恢复 Codex 读取" : "暂停 Codex 读取", action: model.togglePause)
                    Button(model.alerts ? "关闭任务通知" : "启用系统任务通知…", action: model.toggleAlerts)
                    Button(model.loginStatus == .enabled ? "关闭登录时启动" :
                           (model.loginStatus == .requiresApproval ? "打开系统登录项设置…" : "登录时启动"), action: model.toggleLogin)
                    Divider()
                    Text("已支持 Codex、Cursor、Claude、Grok Bot、Antigravity 等 9 款应用")
                    Button("退出 HaloDock") { NSApp.terminate(nil) }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize().help("设置与退出").accessibilityLabel("设置与退出")
            }

            if visibleApps.count > 1 {
                Picker("应用切换", selection: Binding(
                    get: { activeApp },
                    set: { ui.selectedApp = $0 }
                )) {
                    ForEach(visibleApps) { app in
                        Text(verbatim: app.displayName).tag(app)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            if activeApp == .codex {
                codexPanelBody
            } else {
                extraAppPanelBody(for: activeApp)
            }
            Divider()
            Text(verbatim: model.safeStatus(model.note ?? "仅只读查看，点击任务返回 Codex"))
                .font(.caption).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(width: CompanionPanel.size.width, height: CompanionPanel.size.height, alignment: .topLeading)
    }

    @ViewBuilder
    private var codexPanelBody: some View {
        let codexSnap = model.snapshot(for: .codex)
        VStack(alignment: .leading, spacing: 8) {
            if let notice = codexSnap.resetNotice { Text(notice).font(.caption) }
            if codexSnap.quotaState == .ready && !codexSnap.windows.isEmpty {
                if !codexSnap.resetting.contains("周") && !codexSnap.windows.contains(where: { $0.shortTag == "周" }) {
                    Text("周额度未知").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(codexSnap.windows) { win in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: win.label).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(verbatim: win.percentText).font(.title3.weight(.semibold)).monospacedDigit()
                        }
                        ProgressView(value: win.remainingPercent, total: 100)
                            .tint(PulseTokens.color(for: PulseQuotaTone.from(remaining: win.statusPercent)))
                        if let reset = win.reset {
                            Text("重置：" + reset.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("未提供重置时间").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("周剩余额度").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("不可用").font(.callout).foregroundStyle(.secondary)
                }
                Text(model.connected ? "未取得有效的额度窗口；请确认 Codex 已登录。" : "连接已登录的 Codex 后显示额度与重置时间。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        if model.showSpeed { speedTelemetryCard }

        Picker("任务视图", selection: $ui.watchOnly) {
            Text("最近任务").tag(false)
            Text(verbatim: "已关注 \(model.favorites.ids.count)/\(Favorites.limit)").tag(true)
        }.pickerStyle(.segmented).labelsHidden()

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 3) {
                if ui.watchOnly {
                    if model.favorites.ids.isEmpty { placeholder("还没有关注的任务", "在最近任务右侧点星标，最多保留 \(Favorites.limit) 项。") }
                    ForEach(model.favorites.ids, id: \.self) { id in taskRow(id, model.feed[id]) }
                } else if let rows = model.feed.rows {
                    if rows.isEmpty { placeholder("没有最近任务", "Codex 尚未返回未归档的对话。") }
                    ForEach(rows) { task in taskRow(task.id, task) }
                } else {
                    placeholder("任务列表暂不可用", model.connected ? "等待读取结果，或使用右上角刷新。" : model.safeStatus(model.status))
                }
            }.padding(.vertical, 2)
        }.frame(maxHeight: .infinity)
    }

    private func extraAppPanelBody(for app: PulseAppID) -> some View {
        let snap = model.snapshot(for: app)
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let notice = snap.resetNotice { Text(notice).font(.caption) }
                if snap.quotaState == .ready && !snap.windows.isEmpty {
                    ForEach(snap.windows) { win in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: win.label).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(verbatim: win.percentText).font(.title3.weight(.semibold)).monospacedDigit()
                            }
                            ProgressView(value: win.remainingPercent, total: 100)
                                .tint(PulseTokens.color(for: PulseQuotaTone.from(remaining: win.statusPercent)))
                            if let reset = win.reset {
                                Text("重置：" + reset.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(verbatim: app == .grokBot ? "Grok Bot 周剩余" : "Antigravity 模型组额度")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("不可用").font(.callout).foregroundStyle(.secondary)
                        }
                        Text(verbatim: model.safeStatus(snap.notice ?? "暂无可用额度数据"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if app == .antigravity {
                    if model.showSpeed { speedTelemetryCard }
                }

                HStack(spacing: 10) {
                    if app == .antigravity {
                        if snap.readMode == .off {
                            Button("允许官方 CLI 查询") { model.enableAntigravityCLI() }
                        } else {
                            QuotaRefreshButton(model: model, app: .antigravity)
                            Button("停止读取") { model.disconnectApp(.antigravity) }
                        }
                    } else if app.canAuthorize {
                        if snap.quotaState == .authorizing {
                            Button("取消登录") { model.cancelAppAuthorization(app) }
                        } else if snap.readMode == .off || snap.quotaState == .signedOut || !snap.hasStoredCredential {
                            Button("使用官方网页登录") { model.authorizeApp(app) }
                        } else {
                            QuotaRefreshButton(model: model, app: app)
                            Button("停止读取") { model.disconnectApp(app) }
                        }
                    }
                }

                if snap.quotaState == .ready, let notice = snap.notice, !notice.isEmpty {
                    Text(verbatim: model.safeStatus(notice)).font(.caption).foregroundStyle(.secondary)
                }
                Text("来源：\(model.safeStatus(snap.sourceLabel)) | 任务列表与通知目前仅支持 Codex。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var speedTelemetryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.16)) { ui.showSpeedDetails.toggle() }
            } label: {
                HStack(spacing: 8) {
                    SpeedometerGlyph(speed: activeTelemetry?.tokensPerSecond, size: 19, fixedTint: model.isLive(activeApp) ? SpeedPalette.green : .secondary)
                    if let telemetry = activeTelemetry {
                        Text(verbatim: model.speedLabel(activeApp, telemetry))
                            .font(.system(size: 15, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(model.isLive(activeApp) ? SpeedPalette.green : Color.secondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    } else {
                        Text("输出速率不可用")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.isLive(activeApp), let ratio = activeTelemetry?.contextUsageRatio {
                        let percent = Int((ratio * 100).rounded())
                        Text(verbatim: "上下文 \(percent)%")
                            .font(.caption2.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(ratio >= 0.85 ? Color.orange : Color.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background((ratio >= 0.85 ? Color.orange : Color.secondary).opacity(0.12), in: Capsule())
                    }
                    Image(systemName: ui.showSpeedDetails ? "chevron.up" : "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(activeTelemetry.map { Self.telemetryTooltip($0, title: telemetryTitle, rate: model.speedLabel(activeApp, $0)) } ?? "点击展开输出速率、上下文占比与缓存命中说明")
            .accessibilityLabel("输出速率与上下文详情")

            if ui.showSpeedDetails {
                Divider()
                if let telemetry = activeTelemetry {
                    HStack(spacing: 12) {
                        metricCell("本步输出", "\(Self.formatTokens(telemetry.lastOutputTokens)) (\(Self.formatDuration(telemetry.lastStepDuration)))")
                        metricCell("近期均值", Self.formatSpeed(telemetry.averageTokensPerSecond ?? telemetry.tokensPerSecond))
                        metricCell("峰值速率", Self.formatSpeed(telemetry.peakTokensPerSecond ?? telemetry.tokensPerSecond))
                    }

                    if telemetry.recentSpeeds.count >= 2 {
                        SpeedSparkline(values: telemetry.recentSpeeds)
                            .padding(.top, 2)
                    }

                    if let ratio = telemetry.contextUsageRatio,
                       let used = telemetry.contextUsedTokens,
                       let window = telemetry.contextWindowTokens {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("上下文占用").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Text(verbatim: "\(Self.formatTokens(used)) / \(Self.formatTokens(window)) (\(Int((ratio * 100).rounded()))%)")
                                    .font(.caption.weight(.medium)).monospacedDigit()
                            }
                            ProgressView(value: ratio, total: 1.0)
                                .tint(ratio >= 0.85 ? .orange : SpeedPalette.green)
                        }
                    }

                    if let cacheRatio = telemetry.cacheHitRatio,
                       let cached = telemetry.cachedInputTokens,
                       let denom = telemetry.totalInputTokens ?? telemetry.contextUsedTokens {
                        HStack {
                            Text("缓存命中").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text(verbatim: "\(Self.formatPercent(cacheRatio)) (\(Self.formatTokens(cached)) / \(Self.formatTokens(denom)))")
                                .font(.caption.weight(.medium)).monospacedDigit()
                        }
                    }

                    if let sourceTitle = telemetryTitle {
                        Text(verbatim: "来源对话：\(sourceTitle)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else if activeApp == .antigravity {
                        Text("来源：最近一次本地对话数值统计（只读）")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(model.connected
                         ? "最近对话还没有已完成的模型输出记录；完成一次回复后将自动显示单步 tok/s、上下文占比与缓存命中率。"
                         : "连接已登录的 Codex 后，只读解析本地会话元数据展示 tok/s 与上下文状态。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func metricCell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: label).font(.caption2).foregroundStyle(.secondary)
            Text(verbatim: value).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func placeholder(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: title).font(.callout.weight(.medium))
            Text(verbatim: detail).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
    }

    private func taskRow(_ id: UUID, _ task: CompanionThread?) -> some View {
        let title = model.focusProfile.maskedTaskTitle(task?.title ?? CompanionThread.fallbackTitle(id))
        let saved = model.favorites.ids.contains(id)
        return HStack(spacing: 8) {
            Button { model.open(id) } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: title).lineLimit(1).truncationMode(.tail).font(.callout)
                        Text(verbatim: task?.state.rawValue ?? "暂不可用").font(.caption)
                            .foregroundStyle(task?.state == .attention ? Color.orange : Color.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if model.showSpeed, let telemetry = task?.telemetry, telemetry.isLive(running: task?.state == .running, now: model.now) {
                        HStack(spacing: 4) {
                            SpeedometerGlyph(speed: telemetry.tokensPerSecond, size: 13)
                            Text(verbatim: Self.formatSpeed(telemetry.tokensPerSecond))
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(SpeedPalette.green)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(SpeedPalette.green.opacity(0.10), in: Capsule())
                        .help(Self.telemetryTooltip(telemetry, title: nil))
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help("在 Codex 中打开对话")
            Button { model.toggleFavorite(id) } label: {
                Image(systemName: saved ? "star.fill" : "star").foregroundStyle(saved ? Color.orange : Color.secondary)
                    .frame(width: 26, height: 24)
            }.buttonStyle(.plain).help(saved ? "取消关注" : "关注任务").accessibilityLabel(saved ? "取消关注" : "关注任务")
        }.padding(.vertical, 3)
    }

    private static func formatSpeed(_ value: Double) -> String {
        String(format: "%.1f tok/s", value)
    }

    private static func formatDuration(_ seconds: TimeInterval) -> String {
        String(format: "%.1fs", seconds)
    }

    private static func formatPercent(_ ratio: Double) -> String {
        String(format: "%.1f%%", ratio * 100)
    }

    private static func formatTokens(_ count: Int) -> String {
        if count >= 1_000_000 {
            return String(format: "%.2fM", Double(count) / 1_000_000)
        }
        if count >= 1_000 {
            return String(format: "%.1fK", Double(count) / 1_000)
        }
        return String(count)
    }

    private static func telemetryTooltip(_ telemetry: ThreadTelemetry, title: String?, rate: String? = nil) -> String {
        var parts = [
            rate ?? "最新速率 \(formatSpeed(telemetry.tokensPerSecond))",
            "本步 \(formatTokens(telemetry.lastOutputTokens)) tok (\(formatDuration(telemetry.lastStepDuration)))"
        ]
        if let ratio = telemetry.contextUsageRatio,
           let used = telemetry.contextUsedTokens,
           let window = telemetry.contextWindowTokens {
            parts.append("上下文 \(Int((ratio * 100).rounded()))% (\(formatTokens(used))/\(formatTokens(window)))")
        }
        if let cacheRatio = telemetry.cacheHitRatio {
            parts.append("缓存命中 \(formatPercent(cacheRatio))")
        }
        if let title, !title.isEmpty {
            parts.append("来源 \(title)")
        }
        return parts.joined(separator: " | ")
    }
}
