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
                    HStack(spacing: 6) {
                        Text(verbatim: summary.id.displayName)
                            .font(.system(size: 15, weight: .semibold))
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
                Spacer()
                if !model.focusProfile.hidesAccountIdentifiers, let plan = summary.planLabel {
                    Text(verbatim: plan)
                        .font(.system(size: 11.5, weight: .semibold))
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
                        let quotaCols = contentWidth >= 560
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
        let estimateTooltip: String = {
            if model.focusProfile.hidesBillingAmounts { return "演示隐私已隐藏用量与金额" }
            if let fullTok = win.estimatedFullTokens, let fullUsd = win.estimatedFullCostUSD {
                var tip = "按本周期已用 \(usedPctText)（\(UsageBillingAggregator.formatTokenCount(win.totalTokens)) / \(UsageBillingAggregator.formatUSD(win.estimatedCostUSD))）反推 100% 满额：约 \(UsageBillingAggregator.formatTokenCount(fullTok)) Token / \(UsageBillingAggregator.formatUSD(fullUsd))"
                if let remUsd = win.estimatedRemainingCostUSD, let remTok = win.estimatedRemainingTokens {
                    tip += "；按当前剩余约 \(UsageBillingAggregator.formatTokenCount(remTok)) / \(UsageBillingAggregator.formatUSD(remUsd))"
                }
                if win.hasFallbackPricing {
                    tip += "。注意：\(win.fallbackModels.joined(separator: "、")) 尚未收录精确单价，当前按同档位/兜底规则估算，可点「含估算单价」前往同步公开价目。"
                } else {
                    tip += "（仅按本机日志反推；若同期有网页端/生图等共享额度消耗，满额估值会略偏低）。"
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

            // 主行：与 Powertools 一致，显示「按本周期消耗反推的 100% 满额预估」与重置时间
            HStack(spacing: 8) {
                if win.isUnthrottledCompanion {
                    Text("无 5h 满额上限")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkMuted)
                } else if win.hasLocalTokenData {
                    if isFullUnticking {
                        Text("-   -")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkMuted)
                    } else if let fullTok = win.estimatedFullTokens, let fullUsd = win.estimatedFullCostUSD {
                        HStack(spacing: 8) {
                            Text("预估满额")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(palette.inkMuted)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(palette.subtleFill, in: Capsule())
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
                        .help(estimateTooltip)
                    }
                } else {
                    Text("仅额度快照 · 无本地 Token 日志")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkMuted)
                }
                Spacer(minLength: 4)
                if win.isUnthrottledCompanion {
                    Text("近 5h 窗口")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkMuted)
                } else if let reset = win.resetsAt {
                    Text(verbatim: formatResetCompact(reset))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(palette.inkMuted)
                } else if isFullUnticking {
                    Text("满额未计时")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkMuted)
                }
            }

            // 辅行：透明列出本周期实际已用（与约剩折合），避免满额预估与实耗混淆
            if !model.focusProfile.hidesBillingAmounts && win.hasLocalTokenData && !isFullUnticking {
                HStack(spacing: 6) {
                    let prefix = win.isUnthrottledCompanion ? "近 5h 已用" : "本周期已用"
                    if win.totalTokens > 0 {
                        let remSuffix = win.estimatedRemainingCostUSD.map { " · 约剩 \(model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD($0)))" } ?? ""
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
                            .foregroundStyle(palette.inkMuted)
                    }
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
                                    HStack(spacing: 6) {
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
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(verbatim: model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(row.estimatedCostUSD)))
                                        .font(.system(size: 13.5, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(palette.green)
                                    Text(verbatim: model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(row.totalTokens) + " tok") + (row.averageSpeedTps.map { String(format: " · %.1f/s", $0) } ?? ""))
                                        .font(.system(size: 10.5))
                                        .monospacedDigit()
                                        .foregroundStyle(palette.inkSecondary)
                                }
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
                                        StatusPill(text: project, color: palette.accentBlue)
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
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(verbatim: model.focusProfile.maskedCurrency(UsageBillingAggregator.formatUSD(cost)))
                                    .font(.system(size: 12.5, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.green)
                                Text(verbatim: model.focusProfile.maskedTokens(UsageBillingAggregator.formatTokenCount(req.totalTokens) + " tok"))
                                    .font(.system(size: 10.5))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkSecondary)
                            }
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
                Spacer()
                Text("仅提取脱敏错误分类与模块名，不含对话正文或凭据")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkMuted)
            }

            if !topCategories.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(topCategories), id: \.key) { cat, cnt in
                        StatusPill(text: "\(cat) · \(cnt)", color: palette.amber)
                    }
                    Spacer()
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
                                HStack(spacing: 6) {
                                    Text(verbatim: err.category)
                                        .font(.system(size: 12, weight: .semibold))
                                    StatusPill(text: err.appID.displayName, color: palette.accentBlue)
                                    StatusPill(text: err.source, color: palette.inkSecondary)
                                    if let modelName = err.modelName {
                                        Text(verbatim: modelName)
                                            .font(.system(size: 11))
                                            .foregroundStyle(palette.inkSecondary)
                                    }
                                }
                                Text(verbatim: err.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkMuted)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Text(verbatim: Self.eventDateTimeFormatter.string(from: err.timestamp))
                                .font(.system(size: 10.5))
                                .monospacedDigit()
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
                        HStack(spacing: 6) {
                            Text(verbatim: item.rawModelName)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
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
                    HStack(spacing: 6) {
                        Text(verbatim: rule.displayName)
                            .font(.system(size: 12.5, weight: .semibold))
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
