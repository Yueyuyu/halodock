
extension FloatingWindowController {
 @MainActor static func inspect() {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.prohibited)
    let suite = "probe."+UUID().uuidString
    let defaults = UserDefaults(suiteName:suite)!
    defer { defaults.removePersistentDomain(forName:suite) }
    let m = Dashboard(defaults:defaults)
    let c = FloatingWindowController(dashboard:m,defaults:defaults)
    c.ensurePanel()
    let panel=c.panel!
    let sidecar = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let sentinel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let target = ActionCounter()
    let button = NSButton(title: "Probe", target: target, action: #selector(ActionCounter.bump))
    sidecar.contentView = button
    panel.isFloatingPanel = false
    for w in [sidecar, sentinel, panel] { w.level = .normal; w.hasShadow = false; w.isReleasedWhenClosed = false }
    sentinel.isOpaque = false
    sentinel.backgroundColor = .clear
    c.railOrigin = FloatingPoint(x: 500, y: 420)
    defer { for w in [sidecar, sentinel, panel] { w.orderOut(nil) } }
    let safe = NSScreen.screens[0].visibleFrame
    // A full rail is saved at quit. At launch only the offline slot may exist
    // until the other apps and quotas load. Replaying this must not move the top
    // in either floating capsule or edge-attached berth style.
    for style in FloatingRailStyle.allCases {
        let positionSuite = "position.\(style.rawValue)." + UUID().uuidString
        let prefs = UserDefaults(suiteName: positionSuite)!
        defer { prefs.removePersistentDomain(forName: positionSuite) }
        prefs.set(FloatingDisplayMode.specificScreen.rawValue, forKey: "floatingDisplayMode")
        prefs.set(false, forKey: "floatingNetworkMonitor")
        prefs.set(style.rawValue, forKey: "floatingRailStyle")
        prefs.set(false, forKey: "floatingDockAutoRetract")
        prefs.set(true, forKey: "halodockMigratedFromPulseV1")
        let model = Dashboard(defaults: prefs)
        let initial = FloatingWindowController(dashboard: model, defaults: prefs)
        precondition(initial.dockState.attached == (style == .berth), "initial attached matches style")
        precondition(initial.dockState.mode == .compact, "initial mode stays visible when auto-retract is off")
        let shortHeight = initial.currentRailSize().height
        let fullHeight = shortHeight + 178
        let expectedX = style == .berth ? Double(safe.maxX) - FloatingPlacement.railWidth : Double(safe.midX)
        let saved = FloatingPoint(x: expectedX, y: Double(safe.midY) - fullHeight / 2)
        initial.railOrigin = saved
        initial.lastSyncedRailHeight = fullHeight
        initial.saveRailOrigin()
        for _ in 0..<3 {
            let next = FloatingWindowController(dashboard: model, defaults: prefs)
            next.restoreOrInitPosition()
            let top = next.railOrigin.y + shortHeight
            precondition(abs(top - (saved.y + fullHeight)) < 0.01, "rail shifted after restart (\(style.rawValue))")
            next.repositionForDisplayPolicyIfNeeded(force: true)
            precondition(abs(next.railOrigin.y + shortHeight - top) < 0.01 && abs(next.railOrigin.x - expectedX) < 0.01, "rail shifted after display policy (\(style.rawValue))")
            next.railOrigin = FloatingPoint(x: next.railOrigin.x, y: top - fullHeight)
            next.lastSyncedRailHeight = fullHeight
            next.saveRailOrigin()
        }
    }
    print("PASS stable rail position after three cold starts (berth + capsule)")

    // Verify live style switching (berth <-> capsule) and auto-retract toggle behavior.
    do {
        let toggleSuite = "styleToggle." + UUID().uuidString
        let togglePrefs = UserDefaults(suiteName: toggleSuite)!
        defer { togglePrefs.removePersistentDomain(forName: toggleSuite) }
        togglePrefs.set(true, forKey: "halodockMigratedFromPulseV1")
        let tm = Dashboard(defaults: togglePrefs)
        let tc = FloatingWindowController(dashboard: tm, defaults: togglePrefs)
        tm.onFloatingSettingsChange = { [weak tc] in tc?.applyVisibilityAndLevel() }
        tc.ensurePanel()
        tc.restoreOrInitPosition()
        precondition(tm.floatingRailStyle == .berth && tc.dockState.attached && tc.dockState.mode == .compact, "default berth starts attached & visible")
        // Expand then collapse with auto-retract OFF -> stays attached berth (.compact)
        tc.expandTemporarily()
        precondition(tc.dockState.mode == .expanded && tc.dockState.attached)
        tc.collapsePanel()
        precondition(tc.dockState.mode == .compact && tc.dockState.attached, "auto-retract off keeps berth open after collapse")
        // Turn auto-retract ON while idle in .compact -> retracts immediately to .docked sliver
        tm.setFloatingDockAutoRetract(true)
        precondition(tc.dockState.mode == .docked && tc.dockState.attached, "auto-retract on retracts idle berth to sliver")
        // Expand from sliver then collapse -> retracts back to .docked sliver
        tc.expandTemporarily()
        precondition(tc.dockState.mode == .expanded && tc.dockState.attached)
        tc.collapsePanel()
        precondition(tc.dockState.mode == .docked && tc.dockState.attached, "auto-retract on retracts after collapse")
        // Turn auto-retract OFF while retracted -> emerges immediately into attached berth (.compact)
        tm.setFloatingDockAutoRetract(false)
        precondition(tc.dockState.mode == .compact && tc.dockState.attached, "auto-retract off expands sliver to berth")
        // Switch style to capsule -> detaches inward from screen edge
        tm.setFloatingRailStyle(.capsule)
        precondition(!tc.dockState.attached && tc.dockState.mode == .compact, "switching to capsule detaches rail")
        // Switch back to berth -> attaches flush to edge
        tm.setFloatingRailStyle(.berth)
        precondition(tc.dockState.attached && tc.dockState.mode == .compact, "switching back to berth attaches flush to edge")

        // Verify panel.frame NEVER shifts or resizes during hover expand / slot switching / collapse
        let now = Date()
        tm.apply(.connected)
        tm.apply(.quota(WeeklyQuota(remaining: 32, reset: now.addingTimeInterval(3600))))
        let agSnap = AppQuotaSnapshot(
            id: .antigravity, isOpen: true, quotaState: .ready, readMode: .auto,
            windows: [
                QuotaWindow(id: "ag-5h", label: "5 小时", remaining: 97, remainingPercent: 97.9, reset: now.addingTimeInterval(3600), group: "Gemini", shortTag: "5h"),
                QuotaWindow(id: "ag-wk", label: "周额度", remaining: 98, remainingPercent: 98.3, reset: now.addingTimeInterval(86400 * 5), group: "Gemini", shortTag: "周")
            ],
            sourceLabel: "官方 agy CLI", notice: nil, hasStoredCredential: true, updatedAt: now
        )
        tm.applyExtraSnapshots([.antigravity: agSnap], codexOpen: true)
        tc.handleModelLayoutChange()
        let baseFrame = tc.panel!.frame
        tc.applyHoverTarget(.network)
        tc.expandTemporarily()
        precondition(tc.panel!.frame == baseFrame, "panel frame shifted on network expand: \(baseFrame) -> \(tc.panel!.frame)")
        tc.applyHoverTarget(.app(.codex))
        tc.syncWindowFrame()
        precondition(tc.panel!.frame == baseFrame, "panel frame shifted on codex switch: \(baseFrame) -> \(tc.panel!.frame)")
        tc.applyHoverTarget(.app(.antigravity))
        tc.dockState.measuredPanelHeight = 521
        tc.syncWindowFrame()
        precondition(tc.panel!.frame == baseFrame, "panel frame shifted on antigravity lower-slot switch: \(baseFrame) -> \(tc.panel!.frame)")
        tc.collapsePanel()
        precondition(tc.panel!.frame == baseFrame, "panel frame shifted on collapse: \(baseFrame) -> \(tc.panel!.frame)")

        // Verify vertical drag along edge with ±40pt horizontal hand drift stays smoothly attached without morphing
        let dragOriginBefore = tc.railOrigin
        tc.handleDragStart()
        tc.handleDragMove(dx: -40, dy: 45)
        precondition(tc.dockState.attached && tc.dockState.side == .right && abs(tc.railOrigin.x - dragOriginBefore.x) < 0.01, "vertical drag up with 40pt drift stayed attached on right")
        let upY = tc.railOrigin.y
        tc.handleDragMove(dx: -35, dy: -60)
        precondition(tc.dockState.attached && tc.dockState.side == .right && abs(tc.railOrigin.x - dragOriginBefore.x) < 0.01 && tc.railOrigin.y < upY, "vertical drag down with 35pt drift stayed attached and moved smoothly down")
        tc.handleDragEnd(dx: -35, dy: -60)
        precondition(tc.dockState.attached && tc.dockState.mode == .compact, "drag end stays attached berth when auto-retract is off")

        // Verify live rail scaling (0.80 / 1.30 / 1.00) keeps berth flush to screen edge and updates window size cleanly
        for targetScale in [0.80, 1.30, 1.00] {
            tm.setFloatingRailScale(targetScale)
            let expectedW = FloatingPlacement.scaledCanvasWidth(scale: targetScale)
            let expectedRailW = FloatingPlacement.railWidth * targetScale
            precondition(abs(Double(tc.panel!.frame.width) - expectedW) < 0.6, "scaled window width mismatch at \(targetScale): \(tc.panel!.frame.width) vs \(expectedW)")
            precondition(abs(tc.railOrigin.x + expectedRailW - Double(safe.maxX)) < 1.0, "scaled right berth stays flush to right screen edge at \(targetScale)")
            let scaledBaseFrame = tc.panel!.frame
            tc.expandTemporarily()
            precondition(tc.panel!.frame == scaledBaseFrame, "scaled panel frame must not shift on expand at \(targetScale): \(scaledBaseFrame) -> \(tc.panel!.frame)")
            tc.collapsePanel()
            precondition(tc.panel!.frame == scaledBaseFrame, "scaled panel frame must not shift on collapse at \(targetScale): \(scaledBaseFrame) -> \(tc.panel!.frame)")
        }

        tc.panel?.orderOut(nil)
        print("PASS live rail style, scaling, zero-jitter canvas & edge-drag hysteresis")
    }
    let point = NSPoint(x:safe.midX,y:safe.midY)
    let frame = NSRect(x:point.x-36,y:point.y-16,width:72,height:32)
    sentinel.setFrame(safe, display: false)
    sidecar.isOpaque = true
    sidecar.backgroundColor = .windowBackgroundColor
    sidecar.setFrame(frame, display: true)
    sentinel.order(.below, relativeTo: 0)
    panel.order(.below, relativeTo: sentinel.windowNumber)
    sidecar.order(.below, relativeTo: panel.windowNumber)
    RunLoop.main.run(until: Date().addingTimeInterval(0.18))
    let cases: [(DockMode, Bool)] = [
        (.compact, false),
        (.expanded, false),
        (.compact, true),
        (.expanded, true),
        (.docked, true),
    ]
    for side in [DockSide.left,.right] {
        for (mode, attached) in cases {
            c.dockState.side=side; c.dockState.mode=mode; c.dockState.attached = attached
            c.syncWindowFrame()
            let rail=c.inputRegion!.rail
            let blank = CGPoint(x: rail.midX, y: rail.minY-36)
            // The three background test panels stay below the user's windows.
            // Locate the button with WindowServer, then dispatch only to our own NSButton.
            func checkReceiver(at local: NSPoint, expected: NSWindow) {
                let deadline = Date().addingTimeInterval(0.35)
                let shouldIgnore = expected === sidecar
                var result = -1
                repeat {
                    panel.setFrameOrigin(NSPoint(x: point.x-local.x, y: point.y-local.y))
                    c.routePointer(point)
                    RunLoop.main.run(until: Date().addingTimeInterval(0.016))
                    result = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: sentinel.windowNumber)
                    // A SwiftUI layout callback may refresh routing with the real pointer
                    // while the run loop drains. Wait for the requested target, never infer
                    // the expected receiver from that transient ignoresMouseEvents value.
                    if panel.ignoresMouseEvents == shouldIgnore && result == expected.windowNumber &&
                       abs(panel.convertPoint(fromScreen: point).x - local.x) <= 1 &&
                       abs(panel.convertPoint(fromScreen: point).y - local.y) <= 1 { return }
                } while Date() < deadline
                preconditionFailure("Routing \(side) \(mode) attached=\(attached) at \(local) expected \(expected.windowNumber), got \(result), ignoresMouseEvents=\(panel.ignoresMouseEvents)")
            }
            checkReceiver(at: CGPoint(x: rail.midX, y: rail.midY), expected: panel)
            checkReceiver(at: blank, expected: sidecar)
            button.performClick(nil)
            func hit(_ p: CGPoint, _ expected: Bool, _ name: String) {
                c.routePointer(panel.convertPoint(toScreen:p))
                precondition(panel.ignoresMouseEvents == !expected,"failed: "+name)
            }
            let center=CGPoint(x:rail.midX,y:rail.midY)
            hit(CGPoint(x:150,y:10),false,"transparent")
            hit(center,true,"rail")
            if mode == .compact && !attached {
                hit(CGPoint(x:rail.minX+1,y:rail.minY+1),false,"round corner")
                hit(CGPoint(x:side == .right ? 65 : 270,y:rail.midY),false,"unused bubble canvas")
            } else if mode == .compact && attached {
                let outerCornerX = side == .right ? rail.minX + 2 : rail.maxX - 2
                hit(CGPoint(x: outerCornerX, y: rail.maxY - 2), false, "berth top flare cutout")
                hit(CGPoint(x: outerCornerX, y: rail.minY + 2), false, "berth bottom flare cutout")
                hit(CGPoint(x: side == .right ? 65 : 270, y: rail.midY), false, "unused bubble canvas (berth)")
            } else if mode == .docked {
                precondition(rail.width == CGFloat(FloatingPlacement.sliverWidth))
                hit(CGPoint(x:side == .right ? rail.minX-2 : rail.maxX+2,y:rail.midY),false,"invisible sliver margin")
            }
            hit(CGPoint(x:rail.midX,y:rail.minY-18),false,"below")
            if let b=c.inputRegion?.bubble {
                hit(CGPoint(x:b.midX,y:b.midY),true,"bubble")
                hit(CGPoint(x:side == .right ? b.maxX+4 : b.minX-4,y:b.midY),false,"corridor")
            }
            c.isAutoHidden=true;hit(center,false,"hidden")
            c.isAutoHidden=false
            c.isDragging=true;hit(.zero,true,"drag")
            c.isDragging=false;hit(.zero,false,"release")
            print("PASS",side,mode,"attached=\(attached)",panel.frame.size,rail)

        }
    }
    precondition(target.count == 10)
    print("PASS underlying button callbacks", target.count)

    // Verify WindowServer routing & transparent pass-through at 80% and 130% scales
    let scaledSuite = "scaledRouting." + UUID().uuidString
    let scaledDefaults = UserDefaults(suiteName: scaledSuite)!
    defer { scaledDefaults.removePersistentDomain(forName: scaledSuite) }
    scaledDefaults.set(true, forKey: "halodockMigratedFromPulseV1")
    let sm = Dashboard(defaults: scaledDefaults)
    let sc = FloatingWindowController(dashboard: sm, defaults: scaledDefaults)
    sm.onFloatingSettingsChange = { [weak sc] in sc?.applyVisibilityAndLevel() }
    sc.ensurePanel()
    let spanel = sc.panel!
    spanel.isFloatingPanel = false
    spanel.level = .normal
    spanel.hasShadow = false
    spanel.isReleasedWhenClosed = false
    defer { spanel.orderOut(nil) }
    spanel.order(.below, relativeTo: sentinel.windowNumber)
    sidecar.order(.below, relativeTo: spanel.windowNumber)
    for testScale in [0.80, 1.30] {
        sm.setFloatingRailScale(testScale)
        for side in [DockSide.left, .right] {
            for (mode, attached) in [(DockMode.compact, true), (.expanded, true), (.docked, true), (.compact, false)] {
                sc.dockState.side = side
                sc.dockState.mode = mode
                sc.dockState.attached = attached
                sc.syncWindowFrame(forceAtomicLayout: true)
                let rail = sc.inputRegion!.rail
                let center = CGPoint(x: rail.midX, y: rail.midY)
                func hitScaled(_ p: CGPoint, _ expected: Bool, _ name: String) {
                    sc.routePointer(spanel.convertPoint(toScreen: p))
                    precondition(spanel.ignoresMouseEvents == !expected, "scaled(\(testScale)) failed: " + name)
                }
                hitScaled(center, true, "rail center")
                hitScaled(CGPoint(x: rail.midX, y: rail.minY - 18), false, "below rail")
                if mode == .compact && attached {
                    let outerX = side == .right ? rail.minX + 2 : rail.maxX - 2
                    hitScaled(CGPoint(x: outerX, y: rail.maxY - 2), false, "berth top flare cutout")
                }
                if mode == .docked {
                    precondition(abs(rail.width - CGFloat(FloatingPlacement.sliverWidth * testScale)) < 0.5, "scaled sliver width")
                }
                if let b = sc.inputRegion?.bubble {
                    hitScaled(CGPoint(x: b.midX, y: b.midY), true, "scaled bubble")
                    hitScaled(CGPoint(x: side == .right ? b.maxX + 3 : b.minX - 3, y: b.midY), false, "scaled corridor")
                }
            }
        }
        print("PASS scaled routing", testScale, spanel.frame.size)
    }
 }
}
@MainActor final class ActionCounter: NSObject {
    var count = 0
    @objc func bump() { count += 1 }
}
@main struct PanelProbe { @MainActor static func main(){FloatingWindowController.inspect()} }
