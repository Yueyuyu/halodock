import AppKit
import SwiftUI

/// AppKit uses an unflipped canvas. Shape paths use top-left local coordinates.
/// Keep the hover grace corridor separate: it must never steal a desktop click.
struct FloatingInputRegion {
    let rail: CGRect
    let bubble: CGRect?
    let scale: CGFloat
    private let railPath: Path
    private let bubblePath: Path?

    init(rail: CGRect, side: DockSide, mode: DockMode, attached: Bool,
         bubble: CGRect?, pointerCentre: CGFloat, scale: CGFloat = 1.0) {
        let s = max(scale, 0.1)
        self.scale = s
        var visible = rail
        if mode == .docked {
            visible.size.width = CGFloat(FloatingPlacement.sliverWidth) * s
            if side == .right { visible.origin.x = rail.maxX - visible.width }
        }
        self.rail = visible
        let logicalRailBounds = CGRect(x: 0, y: 0, width: visible.width / s, height: visible.height / s)
        if mode == .docked || attached {
            railPath = DockBerthShape(side: side, openness: mode == .docked ? 0 : 1).path(in: logicalRailBounds)
        } else {
            railPath = Capsule(style: .circular).path(in: logicalRailBounds)
        }
        self.bubble = mode == .expanded ? bubble : nil
        bubblePath = self.bubble.map {
            UsageBubbleShape(side: side, pointerCentre: pointerCentre)
                .path(in: CGRect(x: 0, y: 0, width: $0.width / s, height: $0.height / s))
        }
    }

    func contains(_ p: CGPoint) -> Bool {
        if rail.contains(p),
           railPath.contains(CGPoint(x: (p.x - rail.minX) / scale, y: (rail.maxY - p.y) / scale)) {
            return true
        }
        guard let b = bubble, b.contains(p), let path = bubblePath else { return false }
        return path.contains(CGPoint(x: (p.x - b.minX) / scale, y: (b.maxY - p.y) / scale))
    }
}
