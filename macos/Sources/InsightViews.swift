import SwiftUI
import AppKit

struct AttentionList: View {
    @ObservedObject var model: Dashboard
    var compact = false

    var body: some View {
        let rows = model.queue
        if !rows.isEmpty || !model.attention.snoozed.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("待处理 \(rows.count)", systemImage: "clock.badge.exclamationmark").font(.headline)
                    Spacer()
                    if rows.count > 1 { Button("下一项") { model.jumpToPriorityTaskOrOpenTasks() } }
                    if !model.attention.snoozed.isEmpty { Button("恢复提醒") { model.resumeQueue() } }
                }
                ForEach(Array(rows.prefix(compact ? 2 : rows.count)), id: \.id) { row in
                    HStack {
                        Button { model.open(row.id) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.focusProfile.maskedTaskTitle(row.title)).lineLimit(1)
                                Text((model.favorites.ids.contains(row.id) ? "★ " : "") + model.age(row.activity))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.buttonStyle(.plain)
                        Spacer()
                        if compact {
                            let starred = model.favorites.ids.contains(row.id)
                            Button { model.toggleFavorite(row.id) } label: {
                                Image(systemName: starred ? "star.fill" : "star")
                            }
                            .disabled(!starred && model.favorites.ids.count >= Favorites.limit)
                            .accessibilityLabel(starred ? "取消关注" : "关注任务")
                        }
                        Button("稍后") { model.snooze(row) }.help("10 分钟后仍需确认时重新列入队列")
                    }
                }
            }.controlSize(.small).padding(.bottom, 8)
        }
    }
}

struct QuotaRefreshButton: View {
    @ObservedObject var model: Dashboard
    let app: PulseAppID

    var body: some View {
        if let action = model.snapshot(for: app).refreshAction(paused: model.paused, at: max(model.now, Date())) {
            if action.enabled {
                Button(action.title) { model.refreshApp(app) }.fixedSize()
            } else {
                Text(action.title).font(.caption).monospacedDigit().fixedSize()
            }
        }
    }
}

struct QuotaActions: View {
    @ObservedObject var model: Dashboard
    let app: PulseAppID
    var inBubble = false
    var showRefresh = false
    var body: some View {
        let snap = model.snapshot(for: app)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    let date = model.lastSuccess[app] ?? snap.updatedAt
                    let time = date.map { $0.formatted(date: Calendar.current.isDateInToday($0) ? .omitted : .abbreviated, time: .shortened) }
                    if inBubble {
                        Text(model.safeStatus(snap.sourceLabel) + (time.map { " · 上次成功 " + $0 } ?? ""))
                            .monospacedDigit().fixedSize(horizontal: false, vertical: true)
                    } else if let time {
                        Text("上次成功 " + time).monospacedDigit()
                    }
                }
                Spacer()
                if showRefresh { QuotaRefreshButton(model: model, app: app) }
            }
            if let message = snap.resetNotice {
                Text(message).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
            }
            if let window = model.bottleneck(app) {
                if app == .codex && !snap.resetting.contains("周") && !snap.windows.contains(where: { $0.shortTag == "周" }) {
                    Text("周额度未知")
                }
                if window.remainingPercent > 0 && !model.focusProfile.isMinimalFocus,
                   let estimate = QuotaForecast.estimate(model.usageBilling.quotaHistory, app: app, window: window, now: model.now) {
                    Text(estimate).fixedSize(horizontal: false, vertical: true)
                }
                if !inBubble {
                    ForEach(snap.windows.filter { $0.remainingPercent == 0 && $0.group == window.group }) { win in
                        if !model.watches.contains(where: { $0.id == win.watchID(app) }) {
                            Button("\(win.shortTag)额度恢复时提醒我") { model.watch(app, win) }
                        }
                    }
                }
            }
            ForEach(model.watches.filter { $0.app == app.rawValue }) { watch in
                HStack {
                    Text(watch.label + ((watch.due ?? .distantPast) <= model.now ? " · 等待确认" : " · 已订阅"))
                    Spacer()
                    Button("取消") { model.unwatch(watch.id) }
                }
            }
        }.font(.caption).controlSize(.small).padding(.vertical, 5)
    }
}

struct DailyUsageView: View {
    @ObservedObject var model: Dashboard
    var body: some View {
        let totals = model.usageOverviewMetrics(appFilter: nil, range: .today)
        let projects = model.usageBilling.todayProjects
        let done = model.feed.rows?.filter { $0.state == .completed && Calendar.current.isDateInToday($0.activity) }.count
        DisclosureGroup("今日 AI 使用日报") {
            VStack(alignment: .leading, spacing: 9) {
                if model.focusProfile.hidesBillingAmounts {
                    Text("演示隐私已隐藏用量和项目明细")
                } else {
                    Text("\(totals.requestCount) 次请求  ·  \(UsageBillingAggregator.formatTokenCount(totals.totalTokens)) tok  ·  估算 \(UsageBillingAggregator.formatUSD(totals.estimatedCostUSD))")
                    Text("当前列表今日完成 \(done.map(String.init) ?? "—") 项  ·  平均速率 \(totals.averageSpeedTps.map { String(format: "%.1f tok/s", $0) } ?? "—")")
                    Divider()
                    Text("项目花费 · 按本机日志中的目录名合计，同名合并").font(.caption).foregroundStyle(.secondary)
                    if projects.isEmpty { Text("暂无今日请求记录") }
                    ForEach(projects) { row in
                        HStack {
                            Text(row.id).lineLimit(1)
                            Spacer()
                            Text("\(row.requests) 次 · \(UsageBillingAggregator.formatTokenCount(row.tokens)) tok")
                            Text(UsageBillingAggregator.formatUSD(row.amount)).frame(minWidth: 75, alignment: .trailing)
                        }
                    }
                }
            }.monospacedDigit().padding(.top, 10).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(14).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct NetworkSpeedView: View {
    @ObservedObject var model: Dashboard
    var body: some View {
        DisclosureGroup("网络质量与输出速率 · 本次运行") {
            VStack(alignment: .leading, spacing: 6) {
                Text("同一采样时刻的直连、代理和活跃任务速率。缺失值显示为 —。").font(.caption).foregroundStyle(.secondary)
                if model.linkReadings.isEmpty { Text("开启网络监测后等待采样") }
                ForEach(model.linkReadings) { sample in
                    HStack {
                        Text(sample.id.formatted(date: .omitted, time: .standard))
                        Spacer()
                        Text("直连 " + latency(sample.direct))
                        Text("代理 " + latency(sample.proxy))
                        if !model.focusProfile.hidesBillingAmounts {
                            Text((sample.app?.displayName ?? "") + (sample.speed.map { String(format: " %.1f tok/s", $0) } ?? "—"))
                                .frame(minWidth: 145, alignment: .trailing)
                        }
                    }
                }
            }.padding(.top, 10).monospacedDigit()
        }
    }
    private func latency(_ ms: Double?) -> String { ms.map { String(format: "%.0f ms", $0) } ?? "—" }
}

struct RailPreferencesView: View {
    @ObservedObject var model: Dashboard
    private func setting(_ key: WritableKeyPath<RailPreferences, Bool>) -> Binding<Bool> {
        Binding(get: { model.rail[keyPath: key] }, set: { value in model.changeRail { $0[keyPath: key] = value } })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("浮窗显示内容").font(.headline)
            HStack {
                Toggle("额度", isOn: setting(\.quota))
                Toggle("速率", isOn: setting(\.speed))
                Toggle("任务", isOn: setting(\.tasks))
                Toggle("网络", isOn: setting(\.network))
            }
            Text("网络需开启监测。极简专注仅保留瓶颈和待处理提示。").font(.caption).foregroundStyle(.secondary)
            HStack {
                Text("自动专注")
                Menu("添加应用") {
                    ForEach(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }, id: \.processIdentifier) { app in
                        Button(app.localizedName ?? "应用") {
                            if let id = app.bundleIdentifier, !model.rail.focusApps.contains(id) { model.changeRail { $0.focusApps.append(id) } }
                        }
                    }
                }.fixedSize()
            }
            Text("标准视图下切到指定应用时进入极简专注，离开后恢复。演示隐私优先。").font(.caption).foregroundStyle(.secondary)
            ForEach(model.rail.focusApps, id: \.self) { id in
                HStack {
                    Text(model.safeStatus(id))
                    Spacer()
                    Button("移除") { model.changeRail { $0.focusApps.removeAll { $0 == id } } }
                }
            }
        }.controlSize(.small)
    }
}
