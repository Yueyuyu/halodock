import AppKit
import SwiftUI

/// AppKit uses an unflipped canvas. Shape paths use top-left local coordinates.
/// Keep the hover grace corridor separate: it must never steal a desktop click.
struct FloatingInputRegion {
    let rail: CGRect
    let bubble: CGRect?
    private let railPath: Path
    private let bubblePath: Path?

    init(rail: CGRect, side: DockSide, mode: DockMode, attached: Bool,
         bubble: CGRect?, pointerCentre: CGFloat) {
        var visible = rail
        if mode == .docked {
            visible.size.width = FloatingPlacement.sliverWidth
            if side == .right { visible.origin.x = rail.maxX - visible.width }
        }
        self.rail = visible
        let bounds = CGRect(origin: .zero, size: visible.size)
        if mode == .docked || attached {
            railPath = DockBerthShape(side: side, openness: mode == .docked ? 0 : 1).path(in: bounds)
        } else {
            railPath = Capsule(style: .circular).path(in: bounds)
        }
        self.bubble = mode == .expanded ? bubble : nil
        bubblePath = self.bubble.map {
            UsageBubbleShape(side: side, pointerCentre: pointerCentre)
                .path(in: CGRect(origin: .zero, size: $0.size))
        }
    }

    func contains(_ p: CGPoint) -> Bool {
        if rail.contains(p), railPath.contains(CGPoint(x: p.x - rail.minX, y: rail.maxY - p.y)) { return true }
        guard let b = bubble, b.contains(p), let path = bubblePath else { return false }
        return path.contains(CGPoint(x: p.x - b.minX, y: b.maxY - p.y))
    }
}
