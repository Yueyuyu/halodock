import AppKit
import SwiftUI

enum ControlCenterUsageTab: String, CaseIterable, Identifiable {
    case quota = "quota"
    case overview = "overview"
    case requests = "requests"
    case errors = "errors"
    case pricing = "pricing"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quota: return "额度"
        case .overview: return "概览"
        case .requests: return "请求事件"
        case .errors: return "错误事件"
        case .pricing: return "价格"
        }
    }
}

struct UsageBillingSectionView: View {
    @ObservedObject var model: Dashboard
    @ObservedObject var ui: ControlCenterUIState
    @Environment(\.controlCenterPalette) private var palette
    @Environment(\.controlCenterContentWidth) private var contentWidth

    private static let eventDateTimeFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "MM/dd HH:mm:ss"
        return fmt
    }()

    private var summaries: [AppUsageSummary] {
        model.allAppUsageSummaries(range: ui.usageTimeRange)
    }

    private var currentOverview: UsageOverviewMetrics {
        model.usageOverviewMetrics(appFilter: ui.usageAppFilter, range: ui.usageTimeRange)
    }

    private var rules: [ModelPriceRule] {
        model.usageBilling.pricingRules
    }

    var body: some View {
        let errCount = currentOverview.errorCount
        VStack(alignment: .leading, spacing: 14) {
            // 第一行：5 子页签单行固定（彻底避免竖排折行）+ 右侧重扫按钮
            topSubTabsRow(errorCount: errCount)

            // 第二行：左侧 AI 应用筛选条 + 右侧时间范围（仅在概览/请求/错误页签展示）
            filterAndRangeRow

            if let app = ui.usageAppFilter {
                capabilityBanner(for: app)
            }

            if model.focusProfile.hidesBillingAmounts && ui.usageSubTab != .quota {
                Label("演示隐私已隐藏项目、用量明细、价格与错误记录", systemImage: "eye.slash")
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
            switch ui.usageSubTab {
            case .quota:
                usageQuotaTab
            case .overview:
                usageOverviewTab
            case .requests:
                usageRequestsTab
            case .errors:
                usageErrorsTab
            case .pricing:
                usagePricingTab
            }
            }
        }
    }

    // MARK: - 顶部单行导航与筛选条

    private func topSubTabsRow(errorCount: Int) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 3) {
                ForEach(ControlCenterUsageTab.allCases) { tab in
                    let active = ui.usageSubTab == tab
                    Button {
                        ui.usageSubTab = tab
                    } label: {
                        HStack(spacing: 5) {
                            Text(verbatim: tab.title)
                                .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                            if tab == .errors && errorCount > 0 {
                                Text(verbatim: "\(errorCount)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(palette.red.opacity(0.18), in: Capsule())
                                    .foregroundStyle(palette.red)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            active ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(active ? palette.green.opacity(0.55) : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 8)

            Button {
                model.refreshUsageBilling(force: true)
            } label: {
                Label("重扫本地日志", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(ControlCenterGhostButtonStyle())
            .help("仅重新扫描本机纯数值遥测日志，不产生任何网络请求")
        }
    }

    private var filterAndRangeRow: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    appFilterChip(appID: nil, title: "全部 AI", badge: nil)
                    ForEach(model.appOrder) { id in
                        let snap = model.snapshot(for: id)
                        let badgeText: String? = snap.primaryRemaining.map { "\($0)%" }
                        appFilterChip(appID: id, title: id.displayName, badge: badgeText)
                    }
                }
                .padding(.vertical, 2)
            }

            if ui.usageSubTab != .quota && ui.usageSubTab != .pricing {
                HStack(spacing: 2) {
                    ForEach(UsageTimeRange.allCases) { range in
                        let active = ui.usageTimeRange == range
                        Button {
                            ui.usageTimeRange = range
                        } label: {
                            Text(verbatim: range.title)
                                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(
                                    active ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                )
                                .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private func appFilterChip(appID: PulseAppID?, title: String, badge: String?) -> some View {
        let selected = ui.usageAppFilter == appID
        return Button {
            ui.usageAppFilter = appID
            ui.usageRequestLimit = 60
        } label: {
            HStack(spacing: 6) {
                if let appID {
                    PulseLivingBrandMarkView(
                        appID: appID,
                        glyphSize: 13,
                        containerSize: 18,
                        mood: .idle,
                        speedTps: nil,
                        motionEnabled: false,
                        isWindowActive: false,
                        inkColor: palette.brandInk,
                        mutedColor: palette.inkMuted,
                        claudeTint: palette.claudeBrand,
                        accentGreen: palette.green,
                        accentAmber: palette.amber,
                        accentCyan: palette.cyan,
                        isLightSurface: palette.isLight
                    )
                } else {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selected ? palette.green : palette.inkSecondary)
                }
                Text(verbatim: title)
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                if let badge {
                    Text(verbatim: badge)
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(selected ? palette.green : palette.inkMuted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                selected ? (palette.isLight ? palette.cardBg : palette.cardElevatedBg) : palette.subtleFill,
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .stroke(selected ? palette.green.opacity(0.65) : palette.border, lineWidth: 1)
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(.plain)
    }

    private func capabilityBanner(for appID: PulseAppID) -> some View {
        let cap = appID.usageCapability
        return HStack(spacing: 10) {
            StatusPill(
                text: cap.badgeText,
                color: cap == .fullLocalAndQuota ? palette.green : (cap == .windowOnly ? palette.inkMuted : palette.accentBlue)
            )
            Text(verbatim: cap.shortNote)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    // MARK: - 子页签 1（默认）：额度（周限额 + 5 小时限额 + 窗口消耗 Token 与美元）

    private var usageQuotaTab: some View {
        let targetSummaries: [AppUsageSummary] = {
            if let app = ui.usageAppFilter {
                return summaries.filter { $0.id == app }
            }
            return summaries.filter { $0.id.canReadQuota }
        }()
        let unsupportedApps = ui.usageAppFilter == nil ? summaries.filter { !$0.id.canReadQuota } : []

        return LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(targetSummaries) { summary in
                quotaAppPanel(summary)
            }

            if !unsupportedApps.isEmpty {
                let unsupportedCols = contentWidth >= 680
                    ? Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 4)
                    : Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 2)
                VStack(alignment: .leading, spacing: 8) {
                    Text("仅识别窗口状态的应用（暂未接入只读额度接口）")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                    LazyVGrid(columns: unsupportedCols, spacing: 10) {
                        ForEach(unsupportedApps) { item in
                            let snap = model.snapshot(for: item.id)
                            HStack(spacing: 8) {
                                PulseLivingBrandMarkView(
                                    appID: item.id,
                                    glyphSize: 15,
                                    containerSize: 24,
                                    mood: snap.isOpen ? .idle : .offline,
                                    speedTps: nil,
                                    motionEnabled: false,
                                    isWindowActive: false,
                                    inkColor: palette.brandInk,
                                    mutedColor: palette.inkMuted,
                                    claudeTint: palette.claudeBrand,
                                    showBacking: palette.needsBrandBacking(for: item.id),
                                    backingFill: palette.brandBackingFill,
                                    backingStroke: palette.brandBackingStroke,
                                    accentGreen: palette.green,
                                    accentAmber: palette.amber,
                                    accentCyan: palette.cyan,
                                    isLightSurface: palette.isLight
                                )
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: item.id.displayName)
                                        .font(.system(size: 12, weight: .medium))
                                    Text(verbatim: snap.isOpen ? "运行中 · 未接入额度" : "未打开")
                                        .font(.system(size: 10))
                                        .foregroundStyle(palette.inkMuted)
                                }
                                Spacer()
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
    }

    private func quotaAppPanel(_ summary: AppUsageSummary) -> some View {
        let snap = model.snapshot(for: summary.id)
        let current = summary.windowAttributions.filter { row in
            if row.isUnthrottledCompanion { return !snap.windows.isEmpty && snap.resetting.isEmpty }
            return snap.windows.contains { "\(snap.id.rawValue):\($0.id)" == row.id && $0.reset == row.resetsAt && $0.remainingPercent == row.remainingPercent }
        }
        let grouped = groupAttributions(current)

        return VStack(alignment: .leading, spacing: 12) {
            // 订阅与来源顶栏（对齐 Powertools 订阅卡风格）
            HStack(spacing: 10) {
                PulseLivingBrandMarkView(
                    appID: summary.id,
                    glyphSize: 20,
                    containerSize: 32,
                    mood: snap.isOpen ? .idle : .offline,
                    speedTps: nil,
                    motionEnabled: false,
                    isWindowActive: false,
                    inkColor: palette.brandInk,
                    mutedColor: palette.inkMuted,
                    claudeTint: palette.claudeBrand,
                    accentGreen: palette.green,
                    accentAmber: palette.amber,
                    accentCyan: palette.cyan,
                    isLightSurface: palette.isLight
                )
                VStack(alignment: .leading, spacing: 2) {
                    FlowHStack(horizontalSpacing: 6, verticalSpacing: 4) {
                        Text(verbatim: summary.id.displayName)
                            .font(.system(size: 15, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        StatusPill(
                            text: snap.isOpen ? "运行中" : "未打开",
                            color: snap.isOpen ? palette.green : palette.inkMuted
                        )
                        StatusPill(text: summary.capability.badgeText, color: palette.accentBlue)
                    }
                    Text(verbatim: model.safeStatus("\(snap.sourceLabel)\(snap.notice.map { " · \($0)" } ?? "")"))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if !model.focusProfile.hidesAccountIdentifiers, let plan = summary.planLabel {
                    Text(verbatim: plan)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(palette.planBadgeBg, in: Capsule())
                        .foregroundStyle(palette.planBadgeFg)
                }
                QuotaRefreshButton(model: model, app: summary.id)
                    .buttonStyle(ControlCenterGhostButtonStyle())
            }

            QuotaActions(model: model, app: summary.id)
            if current.isEmpty && snap.resetting.isEmpty {
                HStack(spacing: 10) {
                    Text(verbatim: model.safeStatus(snap.notice ?? (snap.isOpen ? "当前未返回有效额度窗口（不代表剩余 100% 或已用尽）。" : "打开该应用并启用只读查询后，会自动展示 5 小时限额与周限额。")))
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    if summary.id == .antigravity && snap.readMode == .off {
                        Button("启用 agy CLI") { model.enableAntigravityCLI() }
                            .buttonStyle(ControlCenterAccentButtonStyle())
                    } else if summary.id.canAuthorize && !snap.hasStoredCredential && snap.readMode == .off {
                        Button("官方只读授权") { model.authorizeApp(summary.id) }
                            .buttonStyle(ControlCenterAccentButtonStyle())
                    }
                }
                .padding(12)
                .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ForEach(grouped, id: \.title) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        if let heading = section.title {
                            Text(verbatim: heading)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                        }
                        let quotaCols = contentWidth >= 620
                            ? [GridItem(.flexible(), spacing: 14, alignment: .top), GridItem(.flexible(), spacing: 14, alignment: .top)]
                            : [GridItem(.flexible(), spacing: 14, alignment: .top)]
                        LazyVGrid(columns: quotaCols, spacing: 12) {
                            ForEach(section.windows) { win in
                                quotaWindowCard(win)
                            }
                        }
                    }
                    .padding(12)
                    .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(palette.border, lineWidth: palette.isLight ? 1 : 0)
                    )
                }
            }

            if summary.quotaTrend.count >= 2 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("本地记录的主窗口剩余率变化 (%)")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                        Spacer()
                        Text(verbatim: "共 \(summary.quotaTrend.count) 个本地采样点")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkMuted)
                    }
                    SimpleSparkline(values: summary.quotaTrend, color: palette.green)
                        .frame(height: 28)
                }
                .padding(10)
                .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }

            if !summary.weeklyQuotaSeries.isEmpty {
                if model.focusProfile.hidesBillingAmounts {
                    HStack(spacing: 8) {
                        Image(systemName: "eye.slash")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                        Text("演示隐私已隐藏每日预估周额度金额与对比明细")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                        Spacer()
                    }
                    .padding(10)
                    .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                } else {
                    weeklyQuotaHistoryCard(summary)
                }
            } else if summary.hasLocalEvents && current.contains(where: { !$0.isUnthrottledCompanion && UsageBillingAggregator.isWeeklyWindow(durationSeconds: $0.durationSeconds) }) {
                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentBlue)
                    Text("每日预估周额度：本周期消耗满 1% 且 ≥ 3 次请求后将自动按日归档（最长保留 365 天），便于持续观察周额度是否被动态调整或削减。")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                }
                .padding(10)
                .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
        .padding(16)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 5, x: 0, y: 2)
    }

    private func groupAttributions(_ windows: [WindowUsageAttribution]) -> [(title: String?, windows: [WindowUsageAttribution])] {
        let hasGroups = windows.contains(where: { $0.modelGroupLabel != nil })
        guard hasGroups else { return [(nil, windows)] }
        var order: [String] = []
        var map: [String: [WindowUsageAttribution]] = [:]
        for w in windows {
            let key = formattedGroupTitle(w.modelGroupLabel ?? "其他模型")
            if map[key] == nil { order.append(key) }
            map[key, default: []].append(w)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    private func formattedGroupTitle(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower == "gemini" || lower == "gemini models" { return "Gemini 模型" }
        if lower.contains("claude") && lower.contains("gpt") { return "Claude 和 GPT 模型" }
        return raw
    }

    // MARK: - 每日预估周额度历史与削减/调整观察

    private func weeklyQuotaHistoryCard(_ summary: AppUsageSummary) -> some View {
        let seriesList = summary.weeklyQuotaSeries
        let selectedKey = ui.usageSelectedWeeklySeries[summary.id]
        let activeSeries = seriesList.first(where: { $0.id == selectedKey }) ?? seriesList[0]
        let showTokens = (ui.usageWeeklyQuotaMetric == "tokens")
        let isExpanded = ui.usageExpandedWeeklyHistoryApps.contains(summary.id)
        let selectedRefModelKey = ui.usageSelectedReferenceModels[activeSeries.id]
        let resolved = activeSeries.resolvedView(selectedReferenceModelKey: selectedRefModelKey)
        let recentPoints = Array(activeSeries.points.suffix(30))
        let rowsNewestFirst = Array(activeSeries.points.reversed())
        let visibleRows = isExpanded ? rowsNewestFirst : Array(rowsNewestFirst.prefix(5))

        let latestText: String = {
            if showTokens {
                return resolved.latestTokens.map { UsageBillingAggregator.formatTokenCount($0) } ?? "—"
            }
            return resolved.latestCostUSD.map { UsageBillingAggregator.formatUSD($0) } ?? "—"
        }()
        let baselineText: String = {
            if showTokens {
                return resolved.baselineTokens.map { UsageBillingAggregator.formatTokenCount($0) } ?? "—"
            }
            return resolved.baselineCostUSD.map { UsageBillingAggregator.formatUSD($0) } ?? "—"
        }()
        let vsBasePct = showTokens ? activeSeries.vsBaselineTokensPct : activeSeries.vsBaselineCostPct
        let vsPrevDayPct = showTokens ? activeSeries.vsPreviousDayTokensPct : activeSeries.vsPreviousDayCostPct
        let vsPrevCyclePct = showTokens ? activeSeries.vsPreviousCycleTokensPct : activeSeries.vsPreviousCycleCostPct
        let dateLabelStr = activeSeries.points.last?.record.dateLabel ?? "—"
        let latestMetricTitle: String = {
            if resolved.isMultiModelNormalized, let refName = resolved.referenceModelName {
                return "最新等效（\(dateLabelStr) · \(shortDominantModelTag(refName))）"
            }
            return "最新预估（\(dateLabelStr)）"
        }()
        let baselineMetricTitle: String = {
            if resolved.isMultiModelNormalized, let refName = resolved.referenceModelName {
                return "同模型基线（\(shortDominantModelTag(refName))）"
            }
            if activeSeries.baselineMatchedSameModel, let bName = activeSeries.baselineDominantModel {
                return "同模型基线（\(shortDominantModelTag(bName))）"
            }
            return "近期基线（中位数）"
        }()

        let availableRowWidth = max(320, contentWidth - 74)
        let useCompactHistoryRows = contentWidth < 620 || visibleRows.contains { pt in
            estimatedWeeklyHistoryRowSingleLineWidth(pt, resolved: resolved) > availableRowWidth
        }

        let metricSwitcher = HStack(spacing: 2) {
            weeklyMetricTabButton(title: "折合满额 ($)", metric: "cost")
            weeklyMetricTabButton(title: "满额 Token", metric: "tokens")
        }
        .padding(2)
        .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .fixedSize(horizontal: true, vertical: false)

        return VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentBlue)
                    Text("每日预估周额度记录")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    weeklyQuotaStatusPill(activeSeries)
                    Spacer(minLength: 8)
                    metricSwitcher
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.accentBlue)
                        Text("每日预估周额度记录")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 8)
                        metricSwitcher
                    }
                    weeklyQuotaStatusPill(activeSeries)
                }
            }

            if seriesList.count > 1 {
                FlowHStack(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(seriesList) { item in
                        let selected = item.id == activeSeries.id
                        Button {
                            ui.usageSelectedWeeklySeries[summary.id] = item.id
                        } label: {
                            Text(verbatim: "\(item.title)（\(item.points.count) 天）")
                                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(selected ? palette.cardBg : palette.subtleFill, in: Capsule())
                                .overlay(Capsule().stroke(selected ? palette.green.opacity(0.6) : palette.border, lineWidth: 1))
                                .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if activeSeries.isMultiModelPool {
                weeklyModelCapacityRulerBar(series: activeSeries, resolved: resolved, showTokens: showTokens)
            }

            let suppressDeltaColor = activeSeries.status == .modelMixShift || activeSeries.status == .lowConfidence || activeSeries.status == .unverifiedPricing
            FlowHStack(horizontalSpacing: 8, verticalSpacing: 8) {
                weeklyCompactMetric(
                    title: latestMetricTitle,
                    value: latestText,
                    valueColor: palette.inkPrimary
                )
                weeklyCompactMetric(
                    title: baselineMetricTitle,
                    value: baselineText,
                    valueColor: palette.inkSecondary
                )
                weeklyCompactMetric(
                    title: "较基线",
                    value: formatSignedPercent(vsBasePct),
                    valueColor: suppressDeltaColor ? palette.inkSecondary : deltaColor(vsBasePct)
                )
                weeklyCompactMetric(
                    title: "较前一日",
                    value: formatSignedPercent(vsPrevDayPct),
                    valueColor: suppressDeltaColor ? palette.inkSecondary : deltaColor(vsPrevDayPct)
                )
                if let vsCycle = vsPrevCyclePct {
                    weeklyCompactMetric(
                        title: "较上周期",
                        value: formatSignedPercent(vsCycle),
                        valueColor: suppressDeltaColor ? palette.inkSecondary : deltaColor(vsCycle)
                    )
                }
            }

            if let note = weeklyQuotaContextNote(activeSeries, resolved: resolved) {
                HStack(spacing: 6) {
                    Image(systemName: activeSeries.status == .modelMixShift || activeSeries.status == .unverifiedPricing ? "info.circle.fill" : "sparkles")
                        .font(.system(size: 10.5))
                        .foregroundStyle(activeSeries.status == .modelMixShift || activeSeries.status == .lowConfidence || activeSeries.status == .unverifiedPricing ? palette.amber : palette.accentBlue)
                    Text(verbatim: note)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(palette.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            weeklyQuotaBarChart(
                series: activeSeries,
                resolved: resolved,
                points: recentPoints,
                baselineValue: showTokens ? resolved.baselineTokens.map(Double.init) : resolved.baselineCostUSD,
                showTokens: showTokens
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("按日归档明细（共 \(activeSeries.points.count) 天 · 本地保留 365 天）")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkMuted)
                    Spacer()
                    if rowsNewestFirst.count > 5 {
                        Button(isExpanded ? "收起明细" : "展开全部 \(rowsNewestFirst.count) 天") {
                            if isExpanded {
                                ui.usageExpandedWeeklyHistoryApps.remove(summary.id)
                            } else {
                                ui.usageExpandedWeeklyHistoryApps.insert(summary.id)
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.green)
                    }
                }

                ForEach(visibleRows) { pt in
                    weeklyQuotaHistoryRow(pt, resolved: resolved, showTokens: showTokens, preferCompact: useCompactHistoryRows)
                }
            }
        }
        .padding(12)
        .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(activeSeries.status == .cut ? palette.red.opacity(0.45) : palette.border, lineWidth: 1)
        )
    }

    private func weeklyModelCapacityRulerBar(
        series: WeeklyQuotaSeriesSummary,
        resolved: ResolvedWeeklySeriesView,
        showTokens: Bool
    ) -> some View {
        let calModels = series.calibratedModels
        let uncalModels = series.modelCapacities.filter { !$0.isCalibrated && $0.observedQuotaBurn >= 0.01 }
        return FlowHStack(horizontalSpacing: 6, verticalSpacing: 5) {
            Text("单模型满周参考")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkMuted)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            ForEach(calModels) { cap in
                let isSelected = resolved.referenceModelKey?.lowercased() == cap.modelKey.lowercased()
                let valStr = showTokens
                    ? (UsageBillingAggregator.formatTokenCount(cap.estimatedFullTokens) + " tok")
                    : UsageBillingAggregator.formatUSD(cap.estimatedFullCostUSD)
                Button {
                    ui.usageSelectedReferenceModels[series.id] = cap.modelKey
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(isSelected ? palette.green : palette.inkMuted.opacity(0.45))
                            .frame(width: 5, height: 5)
                        Text(verbatim: "\(shortDominantModelTag(cap.modelName)) ≈ \(valStr)")
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(isSelected ? palette.cardBg : palette.subtleFill, in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(isSelected ? palette.green.opacity(0.65) : palette.border, lineWidth: 1)
                    )
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
                .help("若满周 100% 全用 \(cap.modelName)，预计可用约 \(UsageBillingAggregator.formatUSD(cap.estimatedFullCostUSD)) / \(UsageBillingAggregator.formatTokenCount(cap.estimatedFullTokens)) Token（点击切换图表折算标尺）")
            }

            ForEach(uncalModels.prefix(2)) { cap in
                Text(verbatim: "\(shortDominantModelTag(cap.modelName)) 积累中")
                    .font(.system(size: 10))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(palette.inkMuted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(palette.subtleFill, in: Capsule())
                    .help("\(cap.modelName) 当前累计消耗样本尚不足 5% 周额度，满 5% 后自动给出独立满周容量")
            }
        }
    }

    private func weeklyMetricTabButton(title: String, metric: String) -> some View {
        let active = ui.usageWeeklyQuotaMetric == metric
        return Button {
            ui.usageWeeklyQuotaMetric = metric
        } label: {
            Text(verbatim: title)
                .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(active ? palette.cardBg : Color.clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
        }
        .buttonStyle(.plain)
    }

    private func shortDominantModelTag(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        if lower.hasPrefix("gemini 4 ") {
            return String(trimmed.dropFirst("Gemini 4 ".count))
        }
        if lower.hasPrefix("gemini ") {
            return String(trimmed.dropFirst("Gemini ".count))
        }
        if lower.hasPrefix("claude ") {
            return String(trimmed.dropFirst("Claude ".count))
        }
        return trimmed
    }

    private func weeklyQuotaStatusPill(_ series: WeeklyQuotaSeriesSummary) -> some View {
        let deltaStr = formatSignedPercent(series.vsBaselineCostPct)
        switch series.status {
        case .cut:
            return StatusPill(text: "疑似削减 \(deltaStr)", color: palette.red)
        case .raised:
            return StatusPill(text: "疑似上调 \(deltaStr)", color: palette.green)
        case .stable:
            return StatusPill(text: "基本稳定 \(deltaStr)", color: palette.green)
        case .modelMixShift:
            let m = series.latestDominantModel.map { shortDominantModelTag($0) } ?? "新模型"
            return StatusPill(text: "模型切换 · 改用 \(m)", color: palette.amber)
        case .unverifiedPricing:
            return StatusPill(text: "含估算单价 · 暂不判定", color: palette.amber)
        case .lowConfidence:
            if let latest = series.points.last?.record, latest.isLowConfidence {
                if let err = latest.roundingUncertaintyPct {
                    return StatusPill(text: String(format: "低样本（已用 %.1f%% · ±%.0f%% 误差）", latest.usedPercent, err), color: palette.amber)
                }
                return StatusPill(text: String(format: "低样本（已用 %.1f%%）", latest.usedPercent), color: palette.amber)
            }
            return StatusPill(text: "尚缺高样本基线 · 暂不判定", color: palette.amber)
        case .collecting:
            return StatusPill(text: "已记录 \(series.points.count) 天 · 持续观察", color: palette.inkMuted)
        }
    }

    private func weeklyQuotaContextNote(_ series: WeeklyQuotaSeriesSummary, resolved: ResolvedWeeklySeriesView) -> String? {
        switch series.status {
        case .modelMixShift:
            let latestName = series.latestDominantModel ?? "当前模型"
            let shareStr = series.latestDominantModelShare.map { String(format: "（%.0f%%）", $0 * 100.0) } ?? ""
            return "当前切换至 \(latestName)\(shareStr)，该模型尚在积累独立扣额基线；共用池不同模型扣额权重不同，待该模型累计消耗满 5% 周额度并达高样本阈值后再判定增减。"
        case .unverifiedPricing:
            return "本周期包含尚未收录精确单价的模型，暂不判定额度削减或上调，可前往「模型单价」同步或校对。"
        case .lowConfidence:
            if let latest = series.points.last?.record, latest.isLowConfidence {
                if let err = latest.roundingUncertaintyPct {
                    return String(format: "当前周期仅用 %.1f%%（< 10%% 低样本阈值，整数取整误差约 ±%.1f%%），消耗满 10%% 后自动参与增减判定。", latest.usedPercent, err)
                }
                return String(format: "当前周期仅用 %.1f%%（或请求不足 10 次），低于 10%% 判定阈值，消耗满 10%% 后自动判定。", latest.usedPercent)
            }
            return "前期记录均未满 10% 高样本阈值，暂不判定削减或上调。"
        case .cut, .raised, .stable:
            if resolved.isMultiModelNormalized, let refName = resolved.referenceModelName {
                return "已按各模型实测扣额权重解算独立满额，并统一折算为 \(refName) 等效标尺（点击上方模型胶囊可切换标尺），消除混用与切换模型造成的假性波动。"
            }
            return nil
        case .collecting:
            return nil
        }
    }

    private func weeklyCompactMetric(title: String, value: String, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.system(size: 10))
                .foregroundStyle(palette.inkMuted)
                .lineLimit(1)
            Text(verbatim: value)
                .font(.system(size: 12.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private func weeklyQuotaBarChart(
        series: WeeklyQuotaSeriesSummary,
        resolved: ResolvedWeeklySeriesView,
        points: [DailyWeeklyQuotaPointSummary],
        baselineValue: Double?,
        showTokens: Bool
    ) -> some View {
        let values = points.map { pt -> Double in
            if showTokens {
                return Double(resolved.pointTokensByID[pt.id] ?? pt.record.estimatedFullTokens)
            }
            return resolved.pointCostByID[pt.id] ?? pt.record.estimatedFullCostUSD
        }
        let maxVal = max(1.0, max(values.max() ?? 1.0, baselineValue ?? 0.0) * 1.15)
        let chartBarMaxHeight: CGFloat = 76.0
        let hasCycleMarker = points.contains(where: \.isNewCycle)
        let baselineLabelPrefix: String = {
            if resolved.isMultiModelNormalized, let refName = resolved.referenceModelName {
                return "\(shortDominantModelTag(refName)) 等效基线"
            }
            if let baseM = series.baselineDominantModel, series.distinctModelCount > 1 {
                return "\(shortDominantModelTag(baseM)) 基线"
            }
            return "基线"
        }()

        return VStack(alignment: .leading, spacing: 6) {
            if baselineValue != nil || hasCycleMarker {
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    if let base = baselineValue, base > 0 {
                        HStack(spacing: 4) {
                            Path { p in
                                p.move(to: CGPoint(x: 0, y: 1))
                                p.addLine(to: CGPoint(x: 14, y: 1))
                            }
                            .stroke(palette.inkMuted.opacity(0.65), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                            .frame(width: 14, height: 2)
                            Text(verbatim: "\(baselineLabelPrefix) \(showTokens ? UsageBillingAggregator.formatTokenCount(Int(base.rounded())) : UsageBillingAggregator.formatUSD(base))")
                                .font(.system(size: 9.5, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(palette.inkMuted)
                        }
                    }
                    if hasCycleMarker {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(palette.cyan)
                                .frame(width: 5, height: 5)
                            Text("新周期")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(palette.inkMuted)
                        }
                    }
                }
            }

            ZStack(alignment: .bottomLeading) {
                if let base = baselineValue, base > 0 {
                    let baseH = CGFloat(min(1.0, max(0.05, base / maxVal))) * chartBarMaxHeight
                    GeometryReader { geo in
                        Path { p in
                            let y = max(4, geo.size.height - 15 - baseH)
                            p.move(to: CGPoint(x: 0, y: y))
                            p.addLine(to: CGPoint(x: geo.size.width, y: y))
                        }
                        .stroke(palette.inkMuted.opacity(0.38), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                    .allowsHitTesting(false)
                }

                HStack(alignment: .bottom, spacing: 6) {
                    let labelStride = points.count > 20 ? 4 : (points.count > 12 ? 2 : 1)
                    ForEach(Array(points.enumerated()), id: \.element.id) { idx, pt in
                        let dispTok = resolved.pointTokensByID[pt.id] ?? pt.record.estimatedFullTokens
                        let dispCost = resolved.pointCostByID[pt.id] ?? pt.record.estimatedFullCostUSD
                        let rawVal = showTokens ? Double(dispTok) : dispCost
                        let ratio = max(0.06, min(1.0, rawVal / maxVal))
                        let deltaBase = showTokens ? pt.deltaVsBaselineTokensPct : pt.deltaVsBaselineCostPct
                        let barColor: Color = {
                            if pt.record.isLowConfidence { return palette.amber.opacity(0.48) }
                            if pt.isModelMixMismatch || pt.record.hasFallbackPricing || series.status == .modelMixShift {
                                return palette.accentBlue.opacity(0.72)
                            }
                            if let d = deltaBase, d <= -15.0 { return palette.red.opacity(0.88) }
                            if let d = deltaBase, d >= 15.0 { return palette.green.opacity(0.88) }
                            return palette.accentBlue.opacity(0.84)
                        }()
                        let shortVal = showTokens
                            ? UsageBillingAggregator.formatTokenCount(dispTok)
                            : UsageBillingAggregator.formatUSD(dispCost)
                        let tip = weeklyPointTooltip(pt, resolved: resolved)
                        let showDateLabel = labelStride == 1 || idx == points.count - 1 || (idx % labelStride == 0 && points.count - 1 - idx >= labelStride)

                        VStack(spacing: 3) {
                            if pt.isNewCycle {
                                Circle()
                                    .fill(palette.cyan)
                                    .frame(width: 5, height: 5)
                            }
                            if points.count <= 10 {
                                Text(verbatim: shortVal)
                                    .font(.system(size: 9, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(barColor)
                                .frame(maxWidth: 30, minHeight: 5, maxHeight: CGFloat(ratio) * chartBarMaxHeight)
                                .frame(height: max(5, CGFloat(ratio) * chartBarMaxHeight))
                                .help(tip)
                            Text(verbatim: showDateLabel ? pt.record.dateLabel : " ")
                                .font(.system(size: 9))
                                .monospacedDigit()
                                .foregroundStyle(palette.inkMuted)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: chartBarMaxHeight + 32, alignment: .bottom)
            }
            .frame(height: chartBarMaxHeight + 32)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private func formatModelMixLabel(for rec: DailyWeeklyQuotaRecord) -> String? {
        let topSlices = rec.effectiveModelSlices.filter { $0.share >= 0.08 }.prefix(2)
        if topSlices.count >= 2 {
            return topSlices.map { s in
                String(format: "%@ %.0f%%", shortDominantModelTag(s.modelName), s.share * 100.0)
            }.joined(separator: " · ")
        }
        if let first = topSlices.first {
            return String(format: "%@ %.0f%%", shortDominantModelTag(first.modelName), first.share * 100.0)
        }
        if let dom = rec.dominantModel, !dom.isEmpty {
            let shareSuffix = rec.dominantModelShare.map { String(format: " %.0f%%", $0 * 100.0) } ?? ""
            return "\(shortDominantModelTag(dom))\(shareSuffix)"
        }
        return nil
    }

    private func estimatedPillWidth(_ text: String) -> CGFloat {
        text.unicodeScalars.reduce(CGFloat(14)) { acc, scalar in
            acc + (scalar.value >= 0x2E80 ? 10.4 : 6.1)
        }
    }

    private func estimatedWeeklyHistoryRowSingleLineWidth(
        _ pt: DailyWeeklyQuotaPointSummary,
        resolved: ResolvedWeeklySeriesView
    ) -> CGFloat {
        let rec = pt.record
        let dispCost = resolved.pointCostByID[pt.id] ?? rec.estimatedFullCostUSD
        let showRawMixHint = resolved.isMultiModelNormalized
            && rec.estimatedFullCostUSD > 0
            && abs(dispCost - rec.estimatedFullCostUSD) / rec.estimatedFullCostUSD >= 0.08
        let marginalShifted: Bool = {
            guard let mKey = pt.marginalModelKey, let dKey = rec.dominantModelKey else { return false }
            return mKey.lowercased() != dKey.lowercased() && (pt.marginalModelShare ?? 0) >= 0.55
        }()

        var pillTexts: [String] = []
        if let mixLabel = formatModelMixLabel(for: rec) { pillTexts.append(mixLabel) }
        if marginalShifted, let mName = pt.marginalModelName { pillTexts.append("当日 \(shortDominantModelTag(mName))") }
        if pt.isQuotaRefill { pillTexts.append("额度重置") }
        else if pt.isNewCycle { pillTexts.append("新周期") }
        if rec.isLowConfidence { pillTexts.append("低样本") }
        if rec.hasFallbackPricing { pillTexts.append("估算价") }
        if rec.sampleSource == "backfill" { pillTexts.append("回填") }

        let pillsWidth = pillTexts.reduce(CGFloat(0)) { $0 + estimatedPillWidth($1) }
            + CGFloat(max(0, pillTexts.count - 1)) * 4
        let rawHintWidth: CGFloat = showRawMixHint ? 64 : 0
        // date(74) + pills + primaryMetrics(54 + 70 + 48 + 12 + rawHint) + usedCount(102) + spacings/safety(32)
        return 74 + pillsWidth + rawHintWidth + 184 + 102 + 32
    }

    @ViewBuilder
    private func weeklyQuotaRowPills(
        _ pt: DailyWeeklyQuotaPointSummary,
        marginalShifted: Bool
    ) -> some View {
        let rec = pt.record
        if let mixLabel = formatModelMixLabel(for: rec) {
            StatusPill(text: mixLabel, color: pt.isModelMixMismatch ? palette.accentBlue : palette.inkMuted)
        }
        if marginalShifted, let mName = pt.marginalModelName {
            StatusPill(text: "当日 \(shortDominantModelTag(mName))", color: palette.accentBlue)
        }
        if pt.isQuotaRefill {
            StatusPill(text: "额度重置", color: palette.cyan)
        } else if pt.isNewCycle {
            StatusPill(text: "新周期", color: palette.cyan)
        }
        if rec.isLowConfidence {
            StatusPill(text: "低样本", color: palette.amber)
        }
        if rec.hasFallbackPricing {
            StatusPill(text: "估算价", color: palette.amber)
        }
        if rec.sampleSource == "backfill" {
            StatusPill(text: "回填", color: palette.inkMuted)
        }
    }

    private func weeklyQuotaHistoryRow(
        _ pt: DailyWeeklyQuotaPointSummary,
        resolved: ResolvedWeeklySeriesView,
        showTokens: Bool,
        preferCompact: Bool
    ) -> some View {
        let rec = pt.record
        let dispCost = resolved.pointCostByID[pt.id] ?? rec.estimatedFullCostUSD
        let dispTok = resolved.pointTokensByID[pt.id] ?? rec.estimatedFullTokens
        let delta = showTokens
            ? (pt.deltaVsBaselineTokensPct ?? pt.deltaVsPreviousTokensPct)
            : (pt.deltaVsBaselineCostPct ?? pt.deltaVsPreviousCostPct)
        let showRawMixHint = resolved.isMultiModelNormalized
            && rec.estimatedFullCostUSD > 0
            && abs(dispCost - rec.estimatedFullCostUSD) / rec.estimatedFullCostUSD >= 0.08
        let marginalShifted: Bool = {
            guard let mKey = pt.marginalModelKey, let dKey = rec.dominantModelKey else { return false }
            return mKey.lowercased() != dKey.lowercased() && (pt.marginalModelShare ?? 0) >= 0.55
        }()

        let dateLabel = Text(verbatim: rec.dateKey)
            .font(.system(size: 11, weight: .medium))
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(palette.inkSecondary)
            .frame(width: 74, alignment: .leading)
            .fixedSize(horizontal: true, vertical: false)

        let primaryMetrics = HStack(spacing: 6) {
            if showRawMixHint {
                Text(verbatim: "实推 \(UsageBillingAggregator.formatUSD(rec.estimatedFullCostUSD))")
                    .font(.system(size: 9.5))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkMuted)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Text(verbatim: UsageBillingAggregator.formatUSD(dispCost))
                .font(.system(size: 11.5, weight: showTokens ? .medium : .bold))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(showTokens ? palette.inkSecondary : palette.inkPrimary)
                .frame(minWidth: 54, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)

            Text(verbatim: UsageBillingAggregator.formatTokenCount(dispTok) + " tok")
                .font(.system(size: 11, weight: showTokens ? .bold : .regular))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(showTokens ? palette.inkPrimary : palette.inkMuted)
                .frame(minWidth: 70, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)

            Text(verbatim: formatSignedPercent(delta))
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle((pt.isModelMixMismatch || rec.isLowConfidence || rec.hasFallbackPricing) ? palette.inkSecondary : deltaColor(delta))
                .frame(minWidth: 50, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)
        }
        .fixedSize(horizontal: true, vertical: false)

        let usedCountLabel = Text(verbatim: String(format: "已用 %.1f%% · %d次", rec.usedPercent, rec.requestCount))
            .font(.system(size: 10))
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(palette.inkMuted)
            .frame(minWidth: 102, alignment: .trailing)
            .fixedSize(horizontal: true, vertical: false)

        let compactLayout = VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                dateLabel
                Spacer(minLength: 6)
                primaryMetrics
            }
            HStack(alignment: .center, spacing: 8) {
                FlowHStack(horizontalSpacing: 4, verticalSpacing: 4) {
                    weeklyQuotaRowPills(pt, marginalShifted: marginalShifted)
                }
                Spacer(minLength: 8)
                usedCountLabel
            }
        }

        return Group {
            if preferCompact {
                compactLayout
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        dateLabel
                        HStack(spacing: 4) {
                            weeklyQuotaRowPills(pt, marginalShifted: marginalShifted)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 6)
                        primaryMetrics
                        usedCountLabel
                    }
                    compactLayout
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .help(weeklyPointTooltip(pt, resolved: resolved))
    }

    private func weeklyPointTooltip(_ pt: DailyWeeklyQuotaPointSummary, resolved: ResolvedWeeklySeriesView) -> String {
        let rec = pt.record
        let dispCost = resolved.pointCostByID[pt.id] ?? rec.estimatedFullCostUSD
        let dispTok = resolved.pointTokensByID[pt.id] ?? rec.estimatedFullTokens
        var parts: [String] = ["\(rec.dateKey) · \(rec.windowLabel)"]
        if resolved.isMultiModelNormalized, let refName = resolved.referenceModelName {
            parts.append("按 \(refName) 等效折算满周：\(UsageBillingAggregator.formatUSD(dispCost)) / \(UsageBillingAggregator.formatTokenCount(dispTok)) Token")
            parts.append("本周期混合线性外推：\(UsageBillingAggregator.formatUSD(rec.estimatedFullCostUSD)) / \(UsageBillingAggregator.formatTokenCount(rec.estimatedFullTokens)) Token")
        } else {
            parts.append("预估满周额度：\(UsageBillingAggregator.formatUSD(rec.estimatedFullCostUSD)) / \(UsageBillingAggregator.formatTokenCount(rec.estimatedFullTokens)) Token")
        }
        parts.append(String(format: "当日观测：本周期已用 %.1f%%（%@ / %@，%d 次请求）", rec.usedPercent, UsageBillingAggregator.formatTokenCount(rec.usedTokens), UsageBillingAggregator.formatUSD(rec.usedCostUSD), rec.requestCount))
        if !rec.effectiveModelSlices.isEmpty {
            let breakdown = rec.effectiveModelSlices.prefix(4).map { s in
                String(format: "%@ %.0f%%（%@）", s.modelName, s.share * 100.0, UsageBillingAggregator.formatUSD(s.usedCostUSD))
            }.joined(separator: "、")
            parts.append("本周期累计模型构成：\(breakdown)")
        }
        if let mName = pt.marginalModelName, let mKey = pt.marginalModelKey,
           mKey.lowercased() != (rec.dominantModelKey ?? "").lowercased(),
           let mShare = pt.marginalModelShare {
            parts.append(String(format: "当日新增消耗主模型：%@（占当日新增 %.0f%%）", mName, mShare * 100.0))
        }
        if let dBase = pt.deltaVsBaselineCostPct {
            parts.append("较基线等效变化：\(formatSignedPercent(dBase))")
        }
        if let dPrev = pt.deltaVsPreviousCostPct {
            parts.append("较前一日等效变化：\(formatSignedPercent(dPrev))")
        }
        if let err = rec.roundingUncertaintyPct {
            parts.append(String(format: "取整误差带：整数百分比在 %.1f%% 已用处约有 ±%.1f%% 舍入波动", rec.usedPercent, err))
        }
        if let plan = rec.planLabel {
            parts.append("套餐：\(plan)")
        }
        if pt.isQuotaRefill {
            parts.append("标记：周期内额度重置/加满（重置日期未变，已按回满后新起点重新累计）")
        } else if pt.isNewCycle {
            parts.append("标记：新周周期首日记录")
        }
        if pt.isModelMixMismatch {
            parts.append("提示：包含尚未建立独立扣额基线的新模型，暂不参与跨模型增减判定")
        }
        if rec.isLowConfidence {
            parts.append("提示：样本偏小（已用 < 10% 或请求 < 10 次），误差可能偏大")
        }
        if rec.sampleSource == "backfill" {
            parts.append("来源：由已有本地额度历史与日志自动回填")
        }
        return parts.joined(separator: "\n")
    }

    private func formatSignedPercent(_ value: Double?) -> String {
        guard let value else { return "—" }
        if abs(value) < 0.05 { return "0.0%" }
        return String(format: "%+.1f%%", value)
    }

    private func deltaColor(_ value: Double?) -> Color {
        guard let value else { return palette.inkMuted }
        if value <= -15.0 { return palette.red }
        if value <= -5.0 { return palette.amber }
        if value >= 15.0 { return palette.green }
        return palette.inkSecondary
    }

    private func fallbackPricingPill(for win: WindowUsageAttribution) -> some View {
        Button {
            ui.usageSubTab = .pricing
        } label: {
            Text("含估算单价")
                .font(.system(size: 9.5, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(palette.amber.opacity(0.16), in: Capsule())
                .foregroundStyle(palette.amber)
        }
        .buttonStyle(.plain)
        .help("部分模型尚未收录精确单价（\(win.fallbackModels.joined(separator: "、"))），点击前往同步公开价目或调整单价")
    }

    private func quotaWindowCard(_ win: WindowUsageAttribution) -> some View {
        let barColor: Color = win.isUnthrottledCompanion
            ? palette.accentBlue.opacity(0.75)
            : (win.remainingPercent <= 5 ? palette.red : (win.remainingPercent <= 20 ? palette.amber : palette.accentBlue))
        let ratio = min(max(win.remainingPercent / 100.0, 0), 1)
        let isFullUnticking = !win.isUnthrottledCompanion && win.remainingPercent >= 99.95 && win.resetsAt == nil
        let usedPctText = String(format: "%.1f%%", win.usedFraction * 100.0)
        let useActiveModelProjection = win.hasMultiModelCalibration
        let displayFullTok = useActiveModelProjection ? (win.activeModelFullTokens ?? win.estimatedFullTokens) : win.estimatedFullTokens
        let displayFullUsd = useActiveModelProjection ? (win.activeModelFullCostUSD ?? win.estimatedFullCostUSD) : win.estimatedFullCostUSD
        let displayRemTok = useActiveModelProjection ? (win.activeModelRemainingTokens ?? win.estimatedRemainingTokens) : win.estimatedRemainingTokens
        let displayRemUsd = useActiveModelProjection ? (win.activeModelRemainingCostUSD ?? win.estimatedRemainingCostUSD) : win.estimatedRemainingCostUSD
        let activeTag = win.activeModelName.map { shortDominantModelTag($0) }
        let fullBadgeLabel = (useActiveModelProjection && activeTag != nil) ? "\(activeTag!) 满额" : "预估满额"

        let estimateTooltip: String = {
            if model.focusProfile.hidesBillingAmounts { return "演示隐私已隐藏用量与金额" }
            if let fullTok = displayFullTok, let fullUsd = displayFullUsd {
                var tip: String
                if useActiveModelProjection, let act = win.activeModelName {
                    tip = "本窗口存在多模型共用扣额，按当前活跃模型 \(act) 独立扣额权重折算 100% 满额：约 \(UsageBillingAggregator.formatTokenCount(fullTok)) Token / \(UsageBillingAggregator.formatUSD(fullUsd))"
                    if let remUsd = displayRemUsd, let remTok = displayRemTok {
                        tip += "；若继续使用 \(act)，当前剩余 \(String(format: "%.1f%%", win.remainingPercent)) 预计可用约 \(UsageBillingAggregator.formatTokenCount(remTok)) / \(UsageBillingAggregator.formatUSD(remUsd))"
                    }
                    if let rawFullUsd = win.estimatedFullCostUSD, let rawFullTok = win.estimatedFullTokens {
                        tip += "（本周期已用 \(usedPctText) 的混合均摊外推为 \(UsageBillingAggregator.formatTokenCount(rawFullTok)) / \(UsageBillingAggregator.formatUSD(rawFullUsd))）"
                    }
                } else {
                    tip = "按本周期已用 \(usedPctText)（\(UsageBillingAggregator.formatTokenCount(win.totalTokens)) / \(UsageBillingAggregator.formatUSD(win.estimatedCostUSD))）反推 100% 满额：约 \(UsageBillingAggregator.formatTokenCount(fullTok)) Token / \(UsageBillingAggregator.formatUSD(fullUsd))"
                    if let remUsd = displayRemUsd, let remTok = displayRemTok {
                        tip += "；按当前剩余约 \(UsageBillingAggregator.formatTokenCount(remTok)) / \(UsageBillingAggregator.formatUSD(remUsd))"
                    }
                }
                if win.hasFallbackPricing {
                    tip += "。注意：\(win.fallbackModels.joined(separator: "、")) 尚未收录精确单价，当前按同档位/兜底规则估算，可点「含估算单价」前往同步公开价目。"
                } else {
                    tip += "。"
                }
                return tip
            }
            return "按本周期已用反推 100% 满额（本周期消耗满 1% 且至少 3 次请求后显示）"
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(verbatim: win.windowLabel)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                if win.hasFallbackPricing && !model.focusProfile.hidesBillingAmounts {
                    fallbackPricingPill(for: win)
                }
                Spacer(minLength: 4)
                if win.isUnthrottledCompanion {
                    StatusPill(text: "Pro 无限流", color: palette.green)
                } else {
                    Text(verbatim: String(format: "%.1f%%", win.remainingPercent))
                        .font(.system(size: 15, weight: .bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(win.remainingPercent <= 5 ? palette.red : palette.inkPrimary)
                }
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.ringTrack)
                    Capsule()
                        .fill(barColor)
                        .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                }
            }
            .frame(height: 6)

            // 主行：显示按当前活跃模型校准的 100% 满额预估（单模型窗口保持原预估满额）与重置时间
            let fullEstimateLead = Group {
                if win.isUnthrottledCompanion {
                    Text("无 5h 满额上限")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(palette.inkMuted)
                } else if win.hasLocalTokenData {
                    if isFullUnticking {
                        Text("-   -")
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(palette.inkMuted)
                    } else if let fullTok = displayFullTok, let fullUsd = displayFullUsd {
                        HStack(spacing: 8) {
                            Text(verbatim: fullBadgeLabel)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(useActiveModelProjection ? palette.accentBlue : palette.inkMuted)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(useActiveModelProjection ? palette.accentBlue.opacity(0.12) : palette.subtleFill, in: Capsule())
                            Label(model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(fullTok)), systemImage: "cube")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(palette.inkPrimary)
                            Label(model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(fullUsd)), systemImage: "dollarsign.square")
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(win.hasFallbackPricing ? palette.amber : palette.inkPrimary)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .help(estimateTooltip)
                    } else {
                        HStack(spacing: 6) {
                            Text("预估满额")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(palette.inkMuted)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(palette.subtleFill, in: Capsule())
                            Text("—")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(palette.inkMuted)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .help(estimateTooltip)
                    }
                } else {
                    Text("仅额度快照 · 无本地 Token 日志")
                        .font(.system(size: 10.5))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(palette.inkMuted)
                }
            }

            let resetTrail = Group {
                if win.isUnthrottledCompanion {
                    Text("近 5h 窗口")
                        .font(.system(size: 10.5))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(palette.inkMuted)
                } else if let reset = win.resetsAt {
                    Text(verbatim: formatResetCompact(reset))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(palette.inkMuted)
                } else if isFullUnticking {
                    Text("满额未计时")
                        .font(.system(size: 10.5))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(palette.inkMuted)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    fullEstimateLead
                    Spacer(minLength: 4)
                    resetTrail
                }
                VStack(alignment: .leading, spacing: 3) {
                    fullEstimateLead
                    resetTrail
                }
            }

            // 辅行：透明列出本周期实际已用（与按当前活跃模型校准后的约剩可用）
            if !model.focusProfile.hidesBillingAmounts && win.hasLocalTokenData && !isFullUnticking {
                HStack(spacing: 6) {
                    let prefix = win.isUnthrottledCompanion ? "近 5h 已用" : "本周期已用"
                    if win.totalTokens > 0 {
                        let remPrefix = (useActiveModelProjection && activeTag != nil) ? "按 \(activeTag!) 约剩" : "约剩"
                        let remSuffix = displayRemUsd.map { " · \(remPrefix) \(model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD($0)))" } ?? ""
                        let usedTok = model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(win.totalTokens))
                        let usedUsd = model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(win.estimatedCostUSD))
                        Text(verbatim: "\(prefix) \(usedTok) · \(usedUsd)\(remSuffix)")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkMuted)
                            .lineLimit(1)
                    } else {
                        Text(verbatim: "\(prefix) 0")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer(minLength: 4)
                    if win.requestCount > 0 {
                        Text(verbatim: "\(win.requestCount) 次请求")
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(palette.inkMuted)
                    }
                }

                let calCaps = win.calibratedModelCapacities
                if calCaps.count >= 2 && !win.isUnthrottledCompanion {
                    let refItems = calCaps.prefix(3).map { cap in
                        "\(shortDominantModelTag(cap.modelName)) \(UsageBillingAggregator.formatUSD(cap.estimatedFullCostUSD))"
                    }.joined(separator: " · ")
                    Text(verbatim: "单模型满额参考：\(refItems)")
                        .font(.system(size: 9.8))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkMuted)
                        .lineLimit(1)
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    // MARK: - 子页签 2：概览（全部从后台预计算 O(1) 读取，零主线程遍历）

    private var usageOverviewTab: some View {
        let m = currentOverview
        let kpiCols = contentWidth >= 680
            ? Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 4)
            : Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2)
        let tileCols = contentWidth >= 740
            ? Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 3)
            : (contentWidth >= 480
                ? Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: 2)
                : [GridItem(.flexible(), spacing: 10, alignment: .top)])
        return VStack(alignment: .leading, spacing: 16) {
            LazyVGrid(columns: kpiCols, spacing: 12) {
                usageKPICard(
                    title: "总 Token（\(ui.usageTimeRange.title)）",
                    value: model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(m.totalTokens)),
                    detail: model.focusProfile.hidesBillingAmounts
                        ? "演示隐私模式已隐藏具体 Token 明细"
                        : "输入 \(UsageBillingAggregator.formatTokenCount(m.uncachedInputTokens)) · 缓存 \(UsageBillingAggregator.formatTokenCount(m.cachedInputTokens)) · 输出 \(UsageBillingAggregator.formatTokenCount(m.outputTokens))",
                    accent: palette.accentBlue,
                    symbol: "cube.box.fill"
                )
                usageKPICard(
                    title: "折合 API 费用",
                    value: model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(m.estimatedCostUSD)),
                    detail: model.focusProfile.hidesBillingAmounts
                        ? "演示隐私模式已隐藏金额估算"
                        : (m.cacheSavingsUSD > 0.005 ? "缓存已省约 \(UsageBillingAggregator.formatUSD(m.cacheSavingsUSD))" : "按自定义单价离线估算"),
                    accent: palette.green,
                    symbol: "dollarsign.circle.fill"
                )
                usageKPICard(
                    title: "请求步数与均速",
                    value: "\(m.requestCount)",
                    detail: m.averageSpeedTps.map { String(format: "平均 %.1f tok/s", $0) } ?? "等待更多步级采样",
                    accent: palette.cyan,
                    symbol: "bolt.horizontal.circle.fill"
                )
                usageKPICard(
                    title: "缓存命中与异常",
                    value: m.cacheHitPercent.map { "\($0)%" } ?? "—",
                    detail: m.errorCount == 0 ? "期间无记录错误/告警" : "错误/告警 \(m.errorCount) 条",
                    accent: m.errorCount == 0 ? palette.green : palette.amber,
                    symbol: "exclamationmark.triangle.fill"
                )
            }

            dailyBarChartCard(buckets: m.dailyBuckets)

            if ui.usageAppFilter == nil {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("各 AI 应用账单与额度一览")
                            .font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Text("点击卡片查看该应用完整额度、请求与错误")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                    }
                    LazyVGrid(columns: tileCols, spacing: 10) {
                        ForEach(summaries) { summary in
                            appSummaryTile(summary)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("按模型消耗与估算费用")
                        .font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Button("调整模型单价 →") {
                        ui.usageSubTab = .pricing
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.green)
                }

                if m.modelBreakdown.isEmpty {
                    ControlCenterEmptyCard(
                        symbol: "chart.bar.xaxis",
                        title: "当前范围暂无本地模型 Token 记录",
                        detail: ui.usageAppFilter.map { $0.usageCapability.shortNote } ?? "使用 Codex、Antigravity 或 Claude Code 产生对话后，纯数值用量会自动汇总到这里。"
                    )
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(m.modelBreakdown) { row in
                            HStack(spacing: 10) {
                                PulseLivingBrandMarkView(
                                    appID: row.appID,
                                    glyphSize: 15,
                                    containerSize: 24,
                                    mood: .idle,
                                    speedTps: nil,
                                    motionEnabled: false,
                                    isWindowActive: false,
                                    inkColor: palette.brandInk,
                                    mutedColor: palette.inkMuted,
                                    claudeTint: palette.claudeBrand,
                                    accentGreen: palette.green,
                                    accentAmber: palette.amber,
                                    accentCyan: palette.cyan,
                                    isLightSurface: palette.isLight
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    FlowHStack(horizontalSpacing: 6, verticalSpacing: 4) {
                                        Text(verbatim: row.modelName)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        StatusPill(text: row.appID.displayName, color: palette.inkSecondary)
                                        if row.matchKind.isFallback {
                                            StatusPill(
                                                text: "\(row.matchKind.badgeLabel ?? "估算") · \(row.matchedRuleName)",
                                                color: palette.amber
                                            )
                                        }
                                    }
                                    Text(verbatim: "\(row.requestCount) 次请求 · 输入 \(UsageBillingAggregator.formatTokenCount(row.uncachedInputTokens)) · 缓存 \(UsageBillingAggregator.formatTokenCount(row.cachedInputTokens)) · 输出 \(UsageBillingAggregator.formatTokenCount(row.outputTokens))\(row.cacheHitRatio.map { " · 命中 \(Int(($0 * 100).rounded()))%" } ?? "")")
                                        .font(.system(size: 11))
                                        .foregroundStyle(palette.inkMuted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(verbatim: model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(row.estimatedCostUSD)))
                                        .font(.system(size: 13.5, weight: .bold))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundStyle(palette.green)
                                    Text(verbatim: model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(row.totalTokens) + " tok") + (row.averageSpeedTps.map { String(format: " · %.1f/s", $0) } ?? ""))
                                        .font(.system(size: 10.5))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .fixedSize(horizontal: true, vertical: false)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(palette.border, lineWidth: 1)
                            )
                        }
                    }
                }
            }
        }
    }

    private func appSummaryTile(_ summary: AppUsageSummary) -> some View {
        let snap = model.snapshot(for: summary.id)
        return Button {
            ui.usageAppFilter = summary.id
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    PulseLivingBrandMarkView(
                        appID: summary.id,
                        glyphSize: 16,
                        containerSize: 26,
                        mood: snap.isOpen ? .idle : .offline,
                        speedTps: nil,
                        motionEnabled: false,
                        isWindowActive: false,
                        inkColor: palette.brandInk,
                        mutedColor: palette.inkMuted,
                        claudeTint: palette.claudeBrand,
                        accentGreen: palette.green,
                        accentAmber: palette.amber,
                        accentCyan: palette.cyan,
                        isLightSurface: palette.isLight
                    )
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: summary.id.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Text(verbatim: summary.planLabel ?? summary.capability.badgeText)
                            .font(.system(size: 10))
                            .foregroundStyle(palette.inkMuted)
                            .lineLimit(1)
                    }
                    Spacer()
                    if let rem = snap.primaryRemaining {
                        Text(verbatim: "\(rem)%")
                            .font(.system(size: 14, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(palette.quotaColor(rem))
                    }
                }

                HStack {
                    if summary.hasLocalEvents {
                        Text(verbatim: model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(summary.totalTokens) + " tok"))
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Text(verbatim: model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(summary.estimatedCostUSD)))
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(palette.green)
                    } else {
                        Text(verbatim: snap.quotaState == .ready ? "仅额度快照（\(snap.windows.count) 窗口）" : (summary.capability == .windowOnly ? "仅窗口识别" : "暂无本地日志"))
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                        Spacer()
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func dailyBarChartCard(buckets: [DailyUsageBucket]) -> some View {
        let maxTokens = max(1, buckets.map(\.totalTokens).max() ?? 1)
        let peakBucket = buckets.max(by: { $0.totalTokens < $1.totalTokens })

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("每日 Token 消耗趋势（近 \(max(1, buckets.count)) 天）")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if let peak = peakBucket, peak.totalTokens > 0 {
                    Text(verbatim: "峰值 \(peak.dateLabel)：\(model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(peak.totalTokens) + " tok"))（约 \(model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(peak.estimatedCostUSD)))）")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                }
            }

            HStack(alignment: .bottom, spacing: 6) {
                ForEach(buckets) { bucket in
                    let ratio = bucket.totalTokens > 0 ? max(0.06, Double(bucket.totalTokens) / Double(maxTokens)) : 0.02
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(bucket.totalTokens > 0 ? palette.green.opacity(0.85) : palette.subtleFill)
                            .frame(height: CGFloat(ratio * 74.0))
                            .help("\(bucket.dateLabel)：\(UsageBillingAggregator.formatTokenCount(bucket.totalTokens)) tok · \(UsageBillingAggregator.formatUSD(bucket.estimatedCostUSD)) · \(bucket.requestCount) 次请求")
                        Text(verbatim: buckets.count <= 14 ? bucket.dateLabel : (bucket.id.hasSuffix("1") || bucket.id.hasSuffix("5") || bucket.id.hasSuffix("0") ? bucket.dateLabel : ""))
                            .font(.system(size: 9))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 92, alignment: .bottom)
        }
        .padding(14)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
        .shadow(color: palette.cardShadow, radius: 5, x: 0, y: 2)
    }

    // MARK: - 子页签 3：请求事件（LazyVStack + 预计算费用，流畅不卡）

    private var usageRequestsTab: some View {
        let baseReqs = UsageBillingAggregator.filteredRequests(
            from: model.usageBilling,
            appFilter: ui.usageAppFilter,
            timeRange: ui.usageTimeRange
        )
        let q = ui.usageRequestQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let rows = baseReqs.filter { req in
            if ui.usageRequestStatusFilter == "error" && req.status == .success && req.retries == 0 { return false }
            if ui.usageRequestStatusFilter == "success" && req.status != .success { return false }
            if !q.isEmpty {
                let hay = "\(req.modelName) \(req.projectLabel ?? "") \(req.appID.displayName)".lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach([("all", "全部 (\(baseReqs.count))"), ("success", "成功"), ("error", "错误 / 重试")], id: \.0) { item in
                    let active = ui.usageRequestStatusFilter == item.0
                    Button {
                        ui.usageRequestStatusFilter = item.0
                    } label: {
                        Text(verbatim: item.1)
                            .font(.system(size: 12, weight: active ? .semibold : .regular))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(active ? palette.cardElevatedBg : palette.subtleFill, in: Capsule())
                            .overlay(Capsule().stroke(active ? palette.green.opacity(0.55) : palette.border, lineWidth: 1))
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                    TextField("搜索模型 / 项目…", text: $ui.usageRequestQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 170)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.border, lineWidth: 1))
            }

            if rows.isEmpty {
                ControlCenterEmptyCard(
                    symbol: "list.bullet.rectangle",
                    title: "暂无匹配的本地请求事件",
                    detail: ui.usageAppFilter.map { $0.usageCapability.shortNote } ?? "仅解析 Codex、Antigravity 与 Claude Code 本地纯数值日志，绝不读取对话正文。"
                )
            } else {
                LazyVStack(spacing: 6) {
                    ForEach(rows.prefix(ui.usageRequestLimit)) { req in
                        let cost = req.estimatedCostUSD(rules: rules)
                        HStack(spacing: 10) {
                            PulseLivingBrandMarkView(
                                appID: req.appID,
                                glyphSize: 14,
                                containerSize: 22,
                                mood: .idle,
                                speedTps: nil,
                                motionEnabled: false,
                                isWindowActive: false,
                                inkColor: palette.brandInk,
                                mutedColor: palette.inkMuted,
                                claudeTint: palette.claudeBrand,
                                accentGreen: palette.green,
                                accentAmber: palette.amber,
                                accentCyan: palette.cyan,
                                isLightSurface: palette.isLight
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(verbatim: req.modelName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    if !model.focusProfile.hidesBillingAmounts, let project = req.projectLabel {
                                        StatusPill(text: project, color: palette.accentBlue, allowsTruncation: true)
                                    }
                                    if req.status != .success {
                                        StatusPill(text: req.status.label, color: palette.red)
                                    }
                                    if req.retries > 0 {
                                        StatusPill(text: "重试 \(req.retries)", color: palette.amber)
                                    }
                                }
                                HStack(spacing: 8) {
                                    Text(verbatim: Self.eventDateTimeFormatter.string(from: req.timestamp))
                                    Text(verbatim: "输入 \(UsageBillingAggregator.formatTokenCount(req.uncachedInputTokens))")
                                    if req.cachedInputTokens > 0 {
                                        Text(verbatim: "缓存 \(UsageBillingAggregator.formatTokenCount(req.cachedInputTokens))")
                                    }
                                    Text(verbatim: "输出 \(UsageBillingAggregator.formatTokenCount(req.outputTokens))")
                                    if let tps = req.tokensPerSecond {
                                        Text(verbatim: String(format: "%.1f tok/s", tps))
                                            .foregroundStyle(palette.green)
                                    }
                                }
                                .font(.system(size: 10.5))
                                .monospacedDigit()
                                .foregroundStyle(palette.inkMuted)
                                .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(verbatim: model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(cost)))
                                    .font(.system(size: 12.5, weight: .bold))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .foregroundStyle(palette.green)
                                Text(verbatim: model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(req.totalTokens) + " tok"))
                                    .font(.system(size: 10.5))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                    }
                }

                if rows.count > ui.usageRequestLimit {
                    HStack {
                        Spacer()
                        Button("加载更多（已显示 \(ui.usageRequestLimit) / \(rows.count) 条）") {
                            ui.usageRequestLimit += 60
                        }
                        .buttonStyle(ControlCenterGhostButtonStyle())
                        Spacer()
                    }
                }
            }
        }
    }

    // MARK: - 子页签 4：错误事件

    private var usageErrorsTab: some View {
        let baseErrs = UsageBillingAggregator.filteredErrors(
            from: model.usageBilling,
            appFilter: ui.usageAppFilter,
            timeRange: ui.usageTimeRange
        )
        let rows = baseErrs.filter { err in
            if ui.usageErrorSeverityFilter == "error" { return err.severity == .error }
            if ui.usageErrorSeverityFilter == "warning" { return err.severity == .warning }
            return true
        }

        var counts: [String: Int] = [:]
        for e in baseErrs { counts[e.category, default: 0] += 1 }
        let topCategories = counts.sorted { $0.value > $1.value }.prefix(6)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach([("all", "全部 (\(baseErrs.count))"), ("error", "仅错误"), ("warning", "仅告警/重试")], id: \.0) { item in
                    let active = ui.usageErrorSeverityFilter == item.0
                    Button {
                        ui.usageErrorSeverityFilter = item.0
                    } label: {
                        Text(verbatim: item.1)
                            .font(.system(size: 12, weight: active ? .semibold : .regular))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(active ? palette.cardElevatedBg : palette.subtleFill, in: Capsule())
                            .overlay(Capsule().stroke(active ? palette.green.opacity(0.55) : palette.border, lineWidth: 1))
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 8)
                Text("仅提取脱敏错误分类与模块名，不含对话正文或凭据")
                    .font(.system(size: 11))
                    .lineLimit(1)
                    .foregroundStyle(palette.inkMuted)
            }

            if !topCategories.isEmpty {
                FlowHStack(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(Array(topCategories), id: \.key) { cat, cnt in
                        StatusPill(text: "\(cat) · \(cnt)", color: palette.amber)
                    }
                }
            }

            if rows.isEmpty {
                ControlCenterEmptyCard(
                    symbol: "checkmark.seal",
                    title: "当前范围无异常错误事件",
                    detail: "当 Codex 出现任务中止、限流/HTTP 重试或 Antigravity 出现模型生成报错时，会在此脱敏展示。"
                )
            } else {
                LazyVStack(spacing: 6) {
                    ForEach(rows.prefix(120)) { err in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(err.severity == .error ? palette.red : palette.amber)
                                .frame(width: 7, height: 7)
                            VStack(alignment: .leading, spacing: 2) {
                                FlowHStack(horizontalSpacing: 6, verticalSpacing: 4) {
                                    Text(verbatim: err.category)
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                    StatusPill(text: err.appID.displayName, color: palette.accentBlue)
                                    StatusPill(text: err.source, color: palette.inkSecondary)
                                    if let modelName = err.modelName {
                                        Text(verbatim: modelName)
                                            .font(.system(size: 11))
                                            .lineLimit(1)
                                            .foregroundStyle(palette.inkSecondary)
                                    }
                                }
                                Text(verbatim: err.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkMuted)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            Text(verbatim: Self.eventDateTimeFormatter.string(from: err.timestamp))
                                .font(.system(size: 10.5))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(palette.inkMuted)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(palette.border, lineWidth: 1)
                        )
                    }
                }
            }
        }
    }

    // MARK: - 子页签 5：价格表

    private var usagePricingTab: some View {
        let q = ui.usagePricingSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filteredRules = rules.filter { r in
            guard !q.isEmpty else { return true }
            return r.id.lowercased().contains(q)
                || r.displayName.lowercased().contains(q)
                || r.provider.lowercased().contains(q)
        }
        let uncatalogued = model.usageBilling.uncataloguedModels
        let isSyncing = model.pricingSyncState == .syncing

        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(palette.accentBlue)
                    Text("价格单位为 USD / 百万 Token（输出含思考 Token，自动叠加 >272K 长上下文与 Fast 阶梯）。全部折合费用为本地离线估算，仅供参考，不代表厂商官方账单。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Button {
                        model.syncPublicPricingCatalog(manual: true)
                    } label: {
                        Label(isSyncing ? "同步中…" : "同步公开价目", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                    .disabled(isSyncing)
                    .help("向 HaloDock 公开目录与 OpenRouter 公开接口发起纯只读 GET，不上传任何本地日志或账号信息")

                    Button(ui.usageShowAddPriceForm ? "收起新增" : "新增自定义模型") {
                        ui.usageShowAddPriceForm.toggle()
                    }
                    .buttonStyle(ControlCenterAccentButtonStyle())

                    Button("恢复默认价目") {
                        ui.usageEditingRuleID = nil
                        model.resetPricingRules()
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                }

                HStack(spacing: 10) {
                    Toggle(
                        "发现未收录新模型时自动静默同步公开价目（24 小时冷却，仅只读 GET）",
                        isOn: Binding(
                            get: { model.pricingAutoSyncEnabled },
                            set: { model.setPricingAutoSyncEnabled($0) }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkSecondary)

                    Spacer()

                    pricingSyncStatusLabel
                }
            }
            .padding(12)
            .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.border, lineWidth: 1))

            if !uncatalogued.isEmpty {
                uncataloguedModelsCard(uncatalogued, isSyncing: isSyncing)
            }

            if ui.usageShowAddPriceForm {
                addCustomPriceCard
            }

            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkMuted)
                    TextField("搜索模型或厂商（OpenAI / Google / Anthropic）…", text: $ui.usagePricingSearch)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .frame(width: 280)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(palette.border, lineWidth: 1))
                Spacer()
                Text("共 \(filteredRules.count) 条单价规则")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
            }

            LazyVStack(spacing: 6) {
                ForEach(filteredRules) { rule in
                    pricingRuleRow(rule)
                }
            }
        }
    }

    @ViewBuilder
    private var pricingSyncStatusLabel: some View {
        switch model.pricingSyncState {
        case .syncing:
            Text("正在同步公开价目…")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentBlue)
        case .failed(let msg):
            Text(verbatim: "同步未完成：\(msg)")
                .font(.system(size: 11))
                .foregroundStyle(palette.amber)
                .lineLimit(1)
        case .synced(let count, let sources, let at):
            Text(verbatim: "已同步 \(count) 条（\(sources.joined(separator: " + ")) · \(Self.eventDateTimeFormatter.string(from: at))）")
                .font(.system(size: 11))
                .foregroundStyle(palette.green)
                .lineLimit(1)
        case .idle:
            if let syncedAt = model.usageBilling.remoteSyncedAt, model.usageBilling.remoteRuleCount > 0 {
                Text(verbatim: "已缓存公开目录 \(model.usageBilling.remoteRuleCount) 条 · \(Self.eventDateTimeFormatter.string(from: syncedAt))")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
                    .lineLimit(1)
            } else {
                Text("当前使用内置价目表（含最新旗舰与同档位自动降级）")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
                    .lineLimit(1)
            }
        }
    }

    private func uncataloguedModelsCard(_ items: [UncataloguedModelInfo], isSyncing: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(palette.amber)
                Text("检测到 \(items.count) 个尚未收录精确单价的新模型（当前已按同档位最新规则估算）")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Button(isSyncing ? "同步中…" : "一键同步公开价目") {
                    model.syncPublicPricingCatalog(manual: true)
                }
                .buttonStyle(ControlCenterAccentButtonStyle())
                .disabled(isSyncing)
            }

            ForEach(items) { item in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        FlowHStack(horizontalSpacing: 6, verticalSpacing: 4) {
                            Text(verbatim: item.rawModelName)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .lineLimit(1)
                            StatusPill(text: item.appID.displayName, color: palette.inkSecondary)
                            StatusPill(
                                text: "\(item.matchKind.badgeLabel ?? "估算") → \(item.fallbackRule.displayName)",
                                color: palette.amber
                            )
                        }
                        Text(verbatim: "\(item.requestCount) 次请求 · \(UsageBillingAggregator.formatTokenCount(item.totalTokens)) tok · 暂按 $\(String(format: "%.3g", item.fallbackRule.inputPerMillion)) / $\(String(format: "%.3g", item.fallbackRule.cachedInputPerMillion)) / $\(String(format: "%.3g", item.fallbackRule.outputPerMillion))")
                            .font(.system(size: 10.5))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkMuted)
                    }
                    Spacer()
                    Button("快速建规") {
                        ui.usageNewModelID = item.id
                        ui.usageNewDisplayName = item.rawModelName
                        ui.usageNewProvider = item.inferredProvider
                        ui.usageNewInputText = String(format: "%.3g", item.fallbackRule.inputPerMillion)
                        ui.usageNewCachedText = String(format: "%.3g", item.fallbackRule.cachedInputPerMillion)
                        ui.usageNewCacheWriteText = String(format: "%.3g", item.fallbackRule.cacheWritePerMillion)
                        ui.usageNewOutputText = String(format: "%.3g", item.fallbackRule.outputPerMillion)
                        ui.usageShowAddPriceForm = true
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(12)
        .background(palette.amber.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.amber.opacity(0.45), lineWidth: 1))
    }

    private var addCustomPriceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("添加自定义模型匹配规则（按模型名前缀匹配）")
                .font(.system(size: 12.5, weight: .semibold))
            HStack(spacing: 8) {
                compactField("匹配前缀 (如 gpt-6.4-astra)", text: $ui.usageNewModelID)
                compactField("展示名称", text: $ui.usageNewDisplayName)
                compactField("厂商", text: $ui.usageNewProvider)
            }
            HStack(spacing: 8) {
                compactField("输入 $/1M", text: $ui.usageNewInputText)
                compactField("缓存读 $/1M", text: $ui.usageNewCachedText)
                compactField("缓存写 $/1M", text: $ui.usageNewCacheWriteText)
                compactField("输出 $/1M", text: $ui.usageNewOutputText)
                Button("保存规则") {
                    model.addCustomPricingRule(
                        id: ui.usageNewModelID,
                        displayName: ui.usageNewDisplayName,
                        provider: ui.usageNewProvider,
                        input: Double(ui.usageNewInputText) ?? 2.0,
                        cached: Double(ui.usageNewCachedText) ?? 0.2,
                        cacheWrite: Double(ui.usageNewCacheWriteText) ?? 0,
                        output: Double(ui.usageNewOutputText) ?? 10.0
                    )
                    ui.usageNewModelID = ""
                    ui.usageNewDisplayName = ""
                    ui.usageShowAddPriceForm = false
                }
                .buttonStyle(ControlCenterAccentButtonStyle())
                .disabled(ui.usageNewModelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(12)
        .background(palette.cardElevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(palette.green.opacity(0.45), lineWidth: 1))
    }

    private func pricingRuleRow(_ rule: ModelPriceRule) -> some View {
        let isEditing = ui.usageEditingRuleID == rule.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    FlowHStack(horizontalSpacing: 6, verticalSpacing: 4) {
                        Text(verbatim: rule.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                        StatusPill(text: rule.provider, color: palette.accentBlue)
                        if rule.isCustom {
                            StatusPill(text: "自定义", color: palette.green)
                        } else if rule.isUserOverride {
                            StatusPill(text: "已手改", color: palette.amber)
                        } else if rule.source == .remote {
                            StatusPill(text: "公开同步", color: palette.cyan)
                        }
                    }
                    let longCtxNote: String = {
                        guard let th = rule.longContextThreshold, th > 0 else { return "" }
                        let inM = String(format: "%.2g", rule.longContextInputMultiplier ?? 1.0)
                        let outM = String(format: "%.2g", rule.longContextOutputMultiplier ?? 1.0)
                        return " · >\(th / 1000)K 上下文 \(inM)×/\(outM)×"
                    }()
                    Text(verbatim: "匹配键：\(rule.id)\(longCtxNote)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer()
                HStack(spacing: 14) {
                    priceColumn("输入", rule.inputPerMillion)
                    priceColumn("缓存读", rule.cachedInputPerMillion)
                    if rule.cacheWritePerMillion > 0 {
                        priceColumn("缓存写", rule.cacheWritePerMillion)
                    }
                    priceColumn("输出", rule.outputPerMillion)
                }
                Button(isEditing ? "取消" : "编辑") {
                    if isEditing {
                        ui.usageEditingRuleID = nil
                    } else {
                        ui.usageEditingRuleID = rule.id
                        ui.usageEditInputText = String(format: "%.3g", rule.inputPerMillion)
                        ui.usageEditCachedText = String(format: "%.3g", rule.cachedInputPerMillion)
                        ui.usageEditCacheWriteText = String(format: "%.3g", rule.cacheWritePerMillion)
                        ui.usageEditOutputText = String(format: "%.3g", rule.outputPerMillion)
                    }
                }
                .buttonStyle(ControlCenterGhostButtonStyle())

                if rule.isCustom && rule.id != "default" {
                    Button("删除") {
                        model.deleteCustomPricingRule(id: rule.id)
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                } else if rule.isUserOverride {
                    Button("还原") {
                        model.revertPricingRuleOverride(id: rule.id)
                    }
                    .buttonStyle(ControlCenterGhostButtonStyle())
                }
            }

            if isEditing {
                HStack(spacing: 8) {
                    compactField("输入 $/1M", text: $ui.usageEditInputText)
                    compactField("缓存读 $/1M", text: $ui.usageEditCachedText)
                    compactField("缓存写 $/1M", text: $ui.usageEditCacheWriteText)
                    compactField("输出 $/1M", text: $ui.usageEditOutputText)
                    Button("应用并重算") {
                        var updated = rule
                        updated.inputPerMillion = max(0, Double(ui.usageEditInputText) ?? rule.inputPerMillion)
                        updated.cachedInputPerMillion = max(0, Double(ui.usageEditCachedText) ?? rule.cachedInputPerMillion)
                        updated.cacheWritePerMillion = max(0, Double(ui.usageEditCacheWriteText) ?? rule.cacheWritePerMillion)
                        updated.outputPerMillion = max(0, Double(ui.usageEditOutputText) ?? rule.outputPerMillion)
                        model.updatePricingRule(updated)
                        ui.usageEditingRuleID = nil
                    }
                    .buttonStyle(ControlCenterAccentButtonStyle())
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(palette.border, lineWidth: 1))
    }

    private func priceColumn(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text(verbatim: title)
                .font(.system(size: 10))
                .foregroundStyle(palette.inkMuted)
            Text(verbatim: String(format: "$%.3g", value))
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
        }
        .frame(minWidth: 52, alignment: .trailing)
    }

    private func compactField(_ placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: placeholder)
                .font(.system(size: 10))
                .foregroundStyle(palette.inkMuted)
            TextField("", text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(palette.borderStrong, lineWidth: 1))
        }
    }

    private func usageKPICard(title: String, value: String, detail: String, accent: Color, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(verbatim: title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: symbol)
                    .font(.system(size: 12))
                    .foregroundStyle(accent)
            }
            Text(verbatim: value)
                .font(.system(size: 20, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: detail)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkMuted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(palette.border, lineWidth: 1))
        .shadow(color: palette.cardShadow, radius: 4, x: 0, y: 1)
    }
}
