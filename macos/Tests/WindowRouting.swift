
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
    // until the other apps and quotas load. Replaying this must not move the top.
    let positionSuite = "position." + UUID().uuidString
    let prefs = UserDefaults(suiteName: positionSuite)!
    defer { prefs.removePersistentDomain(forName: positionSuite) }
    prefs.set(FloatingDisplayMode.specificScreen.rawValue, forKey: "floatingDisplayMode")
    prefs.set(false, forKey: "floatingNetworkMonitor")
    prefs.set(true, forKey: "halodockMigratedFromPulseV1")
    let model = Dashboard(defaults: prefs)
    let initial = FloatingWindowController(dashboard: model, defaults: prefs)
    let shortHeight = initial.currentRailSize().height
    let fullHeight = shortHeight + 178
    let saved = FloatingPoint(x: safe.midX, y: safe.midY - fullHeight / 2)
    initial.railOrigin = saved
    initial.lastSyncedRailHeight = fullHeight
    initial.saveRailOrigin()
    for _ in 0..<3 {
        let next = FloatingWindowController(dashboard: model, defaults: prefs)
        next.restoreOrInitPosition()
        let top = next.railOrigin.y + shortHeight
        precondition(abs(top - (saved.y + fullHeight)) < 0.01, "rail shifted after restart")
        next.repositionForDisplayPolicyIfNeeded(force: true)
        precondition(abs(next.railOrigin.y + shortHeight - top) < 0.01 && next.railOrigin.x == saved.x)
        next.railOrigin = FloatingPoint(x: next.railOrigin.x, y: top - fullHeight)
        next.lastSyncedRailHeight = fullHeight
        next.saveRailOrigin()
    }
    print("PASS stable rail position after three cold starts")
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
    for side in [DockSide.left,.right] {
        for mode in [DockMode.compact,.expanded,.docked] {
            c.dockState.side=side; c.dockState.mode=mode; c.dockState.attached = mode == .docked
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
                preconditionFailure("Routing \(side) \(mode) at \(local) expected \(expected.windowNumber), got \(result), ignoresMouseEvents=\(panel.ignoresMouseEvents)")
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
            if mode == .compact {
                hit(CGPoint(x:rail.minX+1,y:rail.minY+1),false,"round corner")
                hit(CGPoint(x:side == .right ? 65 : 270,y:rail.midY),false,"unused bubble canvas")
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
            print("PASS",side,mode,panel.frame.size,rail)

        }
    }
    precondition(target.count == 6)
    print("PASS underlying button callbacks", target.count)
 }
}
@MainActor final class ActionCounter: NSObject {
    var count = 0
    @objc func bump() { count += 1 }
}
@main struct PanelProbe { @MainActor static func main(){FloatingWindowController.inspect()} }
