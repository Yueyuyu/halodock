import Foundation

struct NetworkRecoveryStepItem: Identifiable, Equatable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
}

struct NetworkRecoveryPlan: Equatable {
    let switchToAutomaticLocation: Bool
    let targetServices: [String]
    let wifiDevice: String?
    let shellScript: String

    var stepItems: [NetworkRecoveryStepItem] {
        var items: [NetworkRecoveryStepItem] = []
        if switchToAutomaticLocation {
            items.append(NetworkRecoveryStepItem(
                id: "location",
                symbol: "location.circle",
                title: "切回默认网络位置",
                detail: "恢复至系统保底位置 Automatic"
            ))
        }
        let serviceList = targetServices.isEmpty ? "Wi-Fi" : targetServices.joined(separator: "、")
        items.append(NetworkRecoveryStepItem(
            id: "proxy",
            symbol: "shield.slash",
            title: "关闭残留系统代理",
            detail: "\(serviceList) · HTTP / HTTPS / SOCKS / PAC"
        ))
        items.append(NetworkRecoveryStepItem(
            id: "dns",
            symbol: "globe",
            title: "恢复路由器自动 DNS",
            detail: "清空 \(serviceList) 手动 DNS 配置"
        ))
        if let wifiDevice {
            items.append(NetworkRecoveryStepItem(
                id: "wifi",
                symbol: "wifi",
                title: "刷新缓存并重连网卡",
                detail: "清理系统 DNS 缓存并软重启 \(wifiDevice)"
            ))
        } else {
            items.append(NetworkRecoveryStepItem(
                id: "cache",
                symbol: "arrow.triangle.2.circlepath",
                title: "刷新系统 DNS 缓存",
                detail: "清理本地解析缓存并重新生效"
            ))
        }
        return items
    }

    var summaryLines: [String] {
        stepItems.enumerated().map { idx, item in
            "\(idx + 1). \(item.title)（\(item.detail)）"
        }
    }
}

/// 纯 Foundation 离线复位计划解析与安全命令构造器（跨平台可单测，严格白名单校验与单引号转义）。
enum NetworkRecoveryPlanner {
    private static let ignoredServiceSubstrings = [
        "thunderbolt bridge", "雷雳网桥", "bluetooth", "蓝牙", "firewire", "iphone usb"
    ]

    static func parseNetworkServices(from output: String) -> [String] {
        var services: [String] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("An asterisk") || line.hasPrefix("*") { continue }
            let lower = line.lowercased()
            if ignoredServiceSubstrings.contains(where: { lower.contains($0) }) { continue }
            guard isSafeServiceName(line) else { continue }
            if !services.contains(line) { services.append(line) }
        }
        return services
    }

    static func parseWiFiDevice(from hardwarePortsOutput: String) -> String? {
        let lines = hardwarePortsOutput.components(separatedBy: .newlines)
        var inWiFiBlock = false
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("Hardware Port:") {
                let portName = line.dropFirst("Hardware Port:".count).trimmingCharacters(in: .whitespaces).lowercased()
                inWiFiBlock = (portName == "wi-fi" || portName == "airport")
            } else if inWiFiBlock && line.hasPrefix("Device:") {
                let dev = line.dropFirst("Device:".count).trimmingCharacters(in: .whitespaces)
                if isSafeBSDInterfaceName(dev) { return dev }
                inWiFiBlock = false
            } else if line.isEmpty {
                inWiFiBlock = false
            }
        }
        return nil
    }

    static func parseLocations(from output: String) -> [String] {
        output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func isSafeServiceName(_ name: String) -> Bool {
        guard !name.isEmpty, name.count <= 80 else { return false }
        return !name.contains("\n") && !name.contains("\r") && !name.contains("\0")
    }

    static func isSafeBSDInterfaceName(_ name: String) -> Bool {
        guard name.hasPrefix("en"), name.count >= 3, name.count <= 6 else { return false }
        return name.dropFirst(2).allSatisfy(\.isNumber)
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func appleScriptEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    static func buildPlan(
        services: [String],
        locations: [String],
        currentLocation: String?,
        wifiDevice: String?
    ) -> NetworkRecoveryPlan {
        let safeServices = services.filter(isSafeServiceName)
        let effectiveServices = safeServices.isEmpty ? ["Wi-Fi"] : safeServices
        let hasAutomatic = locations.contains("Automatic")
        let shouldSwitchLocation = hasAutomatic && (currentLocation?.trimmingCharacters(in: .whitespacesAndNewlines) != "Automatic")
        let safeWiFi = wifiDevice.flatMap { isSafeBSDInterfaceName($0) ? $0 : nil }

        var cmds: [String] = []
        if shouldSwitchLocation {
            cmds.append("/usr/sbin/networksetup -switchtolocation 'Automatic' || true")
        }
        for svc in effectiveServices {
            let q = shellQuote(svc)
            cmds.append("/usr/sbin/networksetup -setwebproxystate \(q) off || true")
            cmds.append("/usr/sbin/networksetup -setsecurewebproxystate \(q) off || true")
            cmds.append("/usr/sbin/networksetup -setsocksfirewallproxystate \(q) off || true")
            cmds.append("/usr/sbin/networksetup -setautoproxystate \(q) off || true")
            cmds.append("/usr/sbin/networksetup -setdnsservers \(q) Empty || true")
        }
        cmds.append("/usr/bin/dscacheutil -flushcache || true")
        cmds.append("/usr/bin/killall -HUP mDNSResponder || true")
        if let dev = safeWiFi {
            let qDev = shellQuote(dev)
            cmds.append("/usr/sbin/networksetup -setairportpower \(qDev) off && /bin/sleep 1 && /usr/sbin/networksetup -setairportpower \(qDev) on || true")
        }

        return NetworkRecoveryPlan(
            switchToAutomaticLocation: shouldSwitchLocation,
            targetServices: effectiveServices,
            wifiDevice: safeWiFi,
            shellScript: cmds.joined(separator: "; ")
        )
    }
}

enum NetworkRecoveryOutcome: Equatable {
    case succeeded(String)
    case cancelled
    case failed(String)
}

#if canImport(AppKit) && canImport(SwiftUI)
import AppKit
import SwiftUI

private final class RecoveryDialogWindow: NSWindow {
    var onEscape: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

private final class RecoveryFirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
}

struct NetworkRecoveryModalView: View {
    let plan: NetworkRecoveryPlan
    let onCancel: () -> Void
    let onConfirm: () -> Void

    private static let surfaceBg = Color(red: 14.0 / 255.0, green: 15.0 / 255.0, blue: 18.0 / 255.0)
    private static let cardBg = Color.white.opacity(0.055)
    private static let borderStroke = Color.white.opacity(0.11)
    private static let accentGreen = Color(red: 0, green: 0.90, blue: 0.55)
    private static let accentAmber = Color(red: 1, green: 0.76, blue: 0.15)
    private static let accentRed = Color(red: 0.92, green: 0.27, blue: 0.24)
    private static let mutedInk = Color(red: 160.0 / 255.0, green: 164.0 / 255.0, blue: 174.0 / 255.0)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Self.accentAmber.opacity(0.22), Self.accentRed.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(Self.accentAmber.opacity(0.35), lineWidth: 1)
                        )
                    Image(systemName: "arrow.counterclockwise.circle.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Self.accentAmber)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text("确认离线复位网络")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("纯离线执行 · 无需联网或 AI 介入")
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(Self.mutedInk)
                }

                Spacer(minLength: 8)

                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Self.mutedInk)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("取消（Esc）")
            }

            // Steps card
            VStack(alignment: .leading, spacing: 10) {
                Text("将依次执行以下恢复步骤")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Self.mutedInk)

                VStack(alignment: .leading, spacing: 9) {
                    ForEach(plan.stepItems) { item in
                        HStack(alignment: .center, spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.07))
                                Image(systemName: item.symbol)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                            .frame(width: 26, height: 26)

                            VStack(alignment: .leading, spacing: 1.5) {
                                Text(verbatim: item.title)
                                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(.white)
                                Text(verbatim: item.detail)
                                    .font(.system(size: 11, design: .rounded))
                                    .foregroundStyle(Self.mutedInk)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Self.cardBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 1)
                    )
            )

            // Safety guarantee strip
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Self.accentGreen)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("不删已保存的 Wi-Fi 密码，也不修改代理软件配置")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                    Text("点「确认复位网络」后会弹出 macOS 触控 ID / 管理员密码框授权")
                        .font(.system(size: 10.5, design: .rounded))
                        .foregroundStyle(Self.mutedInk)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Self.accentGreen.opacity(0.09))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Self.accentGreen.opacity(0.24), lineWidth: 1)
                    )
            )

            // Footer buttons
            HStack(spacing: 10) {
                Button(action: onCancel) {
                    Text("取消")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(0.09))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)

                Button(action: onConfirm) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("确认复位网络")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Self.accentRed)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)
        }
        .padding(18)
        .frame(width: 384)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Self.surfaceBg)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Self.borderStroke, lineWidth: 1)
                )
        )
        .preferredColorScheme(.dark)
    }
}

enum NetworkRecoveryRunner {
    private static let queue = DispatchQueue(label: "io.github.yueyuyu.halodock.net-recovery", qos: .userInitiated)
    @MainActor private static var activeWindow: RecoveryDialogWindow?
    @MainActor private static var activeKeyMonitor: Any?
    @MainActor private static var activeCompletion: ((NetworkRecoveryOutcome) -> Void)?
    @MainActor private static var activePlan: NetworkRecoveryPlan?

    static func discoverCurrentPlan() -> NetworkRecoveryPlan {
        let servicesOut = runReadOnly("/usr/sbin/networksetup", ["-listallnetworkservices"]) ?? ""
        let portsOut = runReadOnly("/usr/sbin/networksetup", ["-listallhardwareports"]) ?? ""
        let locationsOut = runReadOnly("/usr/sbin/networksetup", ["-listlocations"]) ?? ""
        let currentLoc = runReadOnly("/usr/sbin/networksetup", ["-getcurrentlocation"])

        return NetworkRecoveryPlanner.buildPlan(
            services: NetworkRecoveryPlanner.parseNetworkServices(from: servicesOut),
            locations: NetworkRecoveryPlanner.parseLocations(from: locationsOut),
            currentLocation: currentLoc,
            wifiDevice: NetworkRecoveryPlanner.parseWiFiDevice(from: portsOut)
        )
    }

    @MainActor
    static func modalPreviewBitmap(plan: NetworkRecoveryPlan) -> NSBitmapImageRep? {
        let view = NetworkRecoveryModalView(plan: plan, onCancel: {}, onConfirm: {})
        let host = RecoveryFirstMouseHostingView(rootView: view)
        let fitting = host.fittingSize
        let rect = NSRect(origin: .zero, size: fitting)
        host.frame = rect
        let win = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = NSAppearance(named: .darkAqua)
        win.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        guard let bmp = host.bitmapImageRepForCachingDisplay(in: rect) else { return nil }
        host.cacheDisplay(in: rect, to: bmp)
        return bmp
    }

    @MainActor
    static func dismissActiveDialog(confirmed: Bool) {
        if let monitor = activeKeyMonitor {
            NSEvent.removeMonitor(monitor)
            activeKeyMonitor = nil
        }
        let win = activeWindow
        activeWindow = nil
        win?.orderOut(nil)

        let completion = activeCompletion
        let plan = activePlan
        activeCompletion = nil
        activePlan = nil

        guard let completion else { return }
        guard confirmed, let plan else {
            completion(.cancelled)
            return
        }

        queue.async {
            let outcome = executePrivileged(script: plan.shellScript)
            DispatchQueue.main.async {
                completion(outcome)
            }
        }
    }

    @MainActor
    static func confirmAndRun(completion: @escaping (NetworkRecoveryOutcome) -> Void) {
        // 如果已有确认框打开，直接前置而不重复创建。
        if let existing = activeWindow {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            completion(.cancelled)
            return
        }

        // 脱离浮窗 SwiftUI 按钮手势事务，在下一个主循环 tick 非阻塞展示原生窗口。
        DispatchQueue.main.async {
            let plan = discoverCurrentPlan()
            activePlan = plan
            activeCompletion = completion

            let view = NetworkRecoveryModalView(
                plan: plan,
                onCancel: { dismissActiveDialog(confirmed: false) },
                onConfirm: { dismissActiveDialog(confirmed: true) }
            )
            let host = RecoveryFirstMouseHostingView(rootView: view)
            let size = host.fittingSize
            let window = RecoveryDialogWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.appearance = NSAppearance(named: .darkAqua)
            window.hasShadow = true
            window.isMovableByWindowBackground = false
            window.level = .statusBar
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.contentView = host
            window.onEscape = { dismissActiveDialog(confirmed: false) }
            host.frame = NSRect(origin: .zero, size: size)

            let mouse = NSEvent.mouseLocation
            let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
            if let vf = screen?.visibleFrame {
                let origin = NSPoint(
                    x: vf.midX - size.width / 2.0,
                    y: vf.midY - size.height / 2.0
                )
                window.setFrameOrigin(origin)
            } else {
                window.center()
            }

            activeWindow = window
            activeKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                if event.keyCode == 53 { // Esc
                    dismissActiveDialog(confirmed: false)
                    return nil
                }
                return event
            }

            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    private static func executePrivileged(script: String) -> NetworkRecoveryOutcome {
        let escaped = NetworkRecoveryPlanner.appleScriptEscape(script)
        let appleScript = "do shell script \"\(escaped)\" with administrator privileges"

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", appleScript]
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
            proc.waitUntilExit()
        } catch {
            return .failed("无法启动系统授权：\(error.localizedDescription)")
        }

        if proc.terminationStatus == 0 {
            return .succeeded("已离线复位网络，正在重新检测…")
        }
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if errText.contains("-128") || errText.localizedCaseInsensitiveContains("User canceled") || errText.contains("用户已取消") {
            return .cancelled
        }
        return .failed(errText.isEmpty ? "复位未完成（退出码 \(proc.terminationStatus)）" : "复位失败：\(errText)")
    }

    private static func runReadOnly(_ path: String, _ arguments: [String]) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = arguments
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
#endif
