import SwiftUI

private final class MotionState: ObservableObject {
    let phase = MotionPhase()
    @Published var settled = false
}

/// 原创 MIT 活体品牌图腾视图（方案 1）：保留各家 100% 真实品牌矢量，施加按需帧率驱动的专属物理动效与外环暖黄提示点。
struct PulseLivingBrandMarkView: View {
    let appID: PulseAppID
    let glyphSize: CGFloat
    let containerSize: CGFloat
    let mood: PulseBrandMood
    let speedTps: Double?
    let motionEnabled: Bool
    let isWindowActive: Bool
    var inkColor: Color = PulseTokens.ink
    var mutedColor: Color = PulseTokens.muted
    var claudeTint: Color = PulseTokens.claude
    var showBacking: Bool = false
    var backingFill: Color = .clear
    var backingStroke: Color = .clear
    var accentGreen: Color = PulseTokens.green
    var accentAmber: Color = PulseTokens.amber
    var accentCyan: Color = Color(red: 0.29, green: 0.61, blue: 1.0)
    var isLightSurface: Bool = false

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    @StateObject private var clock = MotionState()

    private var effectiveMotion: Bool {
        motionEnabled && !systemReduceMotion && isWindowActive && mood != .offline && mood != .idle && mood != .spent && !clock.settled
    }

    private var frameInterval: TimeInterval {
        mood.requiresActiveFrameRate ? (1.0 / 30.0) : (1.0 / 20.0)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: frameInterval, paused: !effectiveMotion)) { timeline in
            let phase = clock.phase.advance(app: appID, mood: mood, speed: speedTps, now: timeline.date.timeIntervalSinceReferenceDate, active: effectiveMotion)
            let now = phase.elapsed
            let frame = PulseBrandMotionKinematics.sample(
                appID: appID,
                mood: mood,
                speedTps: speedTps,
                time: now,
                motionEnabled: effectiveMotion, phase: phase
            )
            ZStack {
                if frame.whiteBloomAlpha > 0.01 || frame.thrustGlowAlpha > 0.01 || frame.showWorkingSparks || frame.showCelebrationStars {
                    LivingMarkBackdropCanvas(
                        appID: appID,
                        frame: frame,
                        time: now,
                        inkColor: inkColor,
                        accentGreen: accentGreen,
                        accentAmber: accentAmber,
                        accentCyan: accentCyan,
                        isLightSurface: isLightSurface
                    )
                    .frame(width: containerSize, height: containerSize)
                }

                PulseAppBrandGlyph(
                    appID: appID,
                    size: glyphSize,
                    muted: mood == .offline,
                    inkColor: inkColor,
                    mutedColor: mutedColor,
                    claudeTint: claudeTint,
                    showBacking: showBacking,
                    backingFill: backingFill,
                    backingStroke: backingStroke
                )
                    .opacity(frame.opacity)
                    .scaleEffect(x: CGFloat(frame.scaleX), y: CGFloat(frame.scaleY))
                    .rotationEffect(.degrees(frame.rotationDegrees))
                    .offset(x: CGFloat(frame.offsetX) * glyphSize, y: CGFloat(frame.offsetY) * glyphSize)

                if frame.grokCometAngle != nil || frame.showThinkingDots {
                    LivingMarkForegroundCanvas(
                        mood: mood,
                        frame: frame,
                        glyphSize: glyphSize,
                        time: now,
                        animated: effectiveMotion,
                        inkColor: inkColor,
                        accentGreen: accentGreen
                    )
                    .frame(width: containerSize, height: containerSize)
                }
            }
            .frame(width: containerSize, height: containerSize)
        }
        .task(id: mood) {
            clock.settled = false
            if mood == .attention {
                try? await Task.sleep(nanoseconds: 980_000_000)
                if !Task.isCancelled { clock.settled = true }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 「需处理」外环 2 点钟边缘的暖黄呼吸点（#FFC226 + 纯黑隔离环，不压图标、停顿期仍 0.1s 可见）。
struct PulseOuterAttentionDot: View {
    let isDual: Bool
    let motionEnabled: Bool
    let isWindowActive: Bool
    var cutoutColor: Color = PulseTokens.surface
    var accentColor: Color = PulseTokens.amber
    var inkColor: Color = PulseTokens.ink

    var body: some View {
        Group {
            let wave = 0.5
            let ringRadius: CGFloat = isDual ? 18.5 : 18.0
            let coord: CGFloat = ringRadius * 0.7071
            let dotSize: CGFloat = 5.8 + CGFloat(wave) * 0.9

            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.24 + wave * 0.24))
                    .frame(width: dotSize * 2.15, height: dotSize * 2.15)
                Circle()
                    .fill(cutoutColor)
                    .frame(width: dotSize + 3.0, height: dotSize + 3.0)
                Circle()
                    .fill(accentColor)
                    .frame(width: dotSize, height: dotSize)
            }
            .offset(x: coord, y: -coord)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct LivingMarkBackdropCanvas: View {
    let appID: PulseAppID
    let frame: PulseBrandMotionFrame
    let time: TimeInterval
    var inkColor: Color = PulseTokens.ink
    var accentGreen: Color = PulseTokens.green
    var accentAmber: Color = PulseTokens.amber
    var accentCyan: Color = Color(red: 0.29, green: 0.61, blue: 1.0)
    var isLightSurface: Bool = false

    var body: some View {
        Canvas { context, size in
            var ctx = context
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let radius: CGFloat = min(size.width, size.height) * 0.48
            drawBloom(in: &ctx, center: center, radius: radius)
            drawThrust(in: &ctx, center: center, radius: radius)
            drawWorkingSparks(in: &ctx, center: center, radius: radius)
            drawCelebrationStars(in: &ctx, center: center, radius: radius)
        }
    }

    private func drawBloom(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        guard frame.whiteBloomAlpha > 0.01 else { return }
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2.0, height: radius * 2.0)
        let bloomBase = isLightSurface ? accentCyan : Color.white
        let bloomStrength = isLightSurface ? (frame.whiteBloomAlpha * 0.55) : frame.whiteBloomAlpha
        let grad = Gradient(colors: [
            bloomBase.opacity(bloomStrength),
            bloomBase.opacity(0.0)
        ])
        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(grad, center: center, startRadius: radius * 0.08, endRadius: radius)
        )
    }

    private func drawThrust(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        guard frame.thrustGlowAlpha > 0.01 else { return }
        let glowCenter = CGPoint(x: center.x, y: center.y + radius * 0.35)
        let glowR: CGFloat = radius * 0.72
        let rect = CGRect(x: glowCenter.x - glowR, y: glowCenter.y - glowR, width: glowR * 2.0, height: glowR * 2.0)
        let grad = Gradient(colors: [accentCyan.opacity(frame.thrustGlowAlpha), accentCyan.opacity(0.0)])
        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(grad, center: glowCenter, startRadius: 1.0, endRadius: glowR)
        )
    }

    private func drawWorkingSparks(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        guard frame.showWorkingSparks else { return }
        let count = 3
        let cycle: Double = max(0.55, 1.25 / frame.energy)

        for i in 0..<count {
            let phaseBase: Double = time / cycle + Double(i) / Double(count)
            let ph: Double = phaseBase.truncatingRemainder(dividingBy: 1.0)
            let alpha: Double = sin(ph * Double.pi) * 0.82
            let pr: CGFloat = max(1.0, radius * 0.115 * CGFloat(1.0 - ph * 0.35))
            let px: CGFloat
            let py: CGFloat
            let sparkColor: Color

            if appID == .antigravity {
                let lane: CGFloat = CGFloat(i - 1) * radius * 0.34
                let drift: CGFloat = CGFloat(sin(time * 3.0 + Double(i)))
                px = center.x + lane + drift
                py = center.y + radius * 0.45 - CGFloat(ph) * radius * 1.15
                sparkColor = (i % 2 == 0) ? accentCyan : accentGreen
            } else {
                let angle: Double = Double(i) * (2.0 * Double.pi / Double(count)) + time * 0.9
                let dist: CGFloat = radius * (0.42 + CGFloat(ph) * 0.48)
                px = center.x + CGFloat(cos(angle)) * dist
                py = center.y + CGFloat(sin(angle)) * dist
                sparkColor = (appID == .claude) ? accentAmber : accentGreen
            }

            let dotRect = CGRect(x: px - pr, y: py - pr, width: pr * 2.0, height: pr * 2.0)
            context.fill(Path(ellipseIn: dotRect), with: .color(sparkColor.opacity(alpha)))
        }
    }

    private func drawCelebrationStars(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        guard frame.showCelebrationStars else { return }
        let palette: [Color] = [
            accentGreen,
            accentAmber,
            accentCyan,
            inkColor
        ]
        let count = 6

        for i in 0..<count {
            let ph: Double = (time * 1.15 + Double(i) * 0.14).truncatingRemainder(dividingBy: 1.0)
            let alpha: Double = (1.0 - ph) * 0.95
            let ang: Double = Double(i) * (2.0 * Double.pi / Double(count)) - Double.pi * 0.5
            let dist: CGFloat = radius * (0.28 + CGFloat(ph) * 0.70)
            let px: CGFloat = center.x + CGFloat(cos(ang)) * dist
            let py: CGFloat = center.y + CGFloat(sin(ang)) * dist
            let sr: CGFloat = max(1.1, radius * 0.13 * CGFloat(1.0 - ph * 0.35))
            let star = makeFourPointStar(center: CGPoint(x: px, y: py), radius: sr)
            context.fill(star, with: .color(palette[i % palette.count].opacity(alpha)))
        }
    }

    private func makeFourPointStar(center: CGPoint, radius: CGFloat) -> Path {
        var star = Path()
        let outer: CGFloat = radius * 1.35
        let inner: CGFloat = radius * 0.42
        for k in 0..<4 {
            let a1: Double = Double(k) * Double.pi * 0.5
            let a2: Double = a1 + Double.pi * 0.25
            let p1 = CGPoint(x: center.x + CGFloat(cos(a1)) * outer, y: center.y + CGFloat(sin(a1)) * outer)
            let p2 = CGPoint(x: center.x + CGFloat(cos(a2)) * inner, y: center.y + CGFloat(sin(a2)) * inner)
            if k == 0 { star.move(to: p1) } else { star.addLine(to: p1) }
            star.addLine(to: p2)
        }
        star.closeSubpath()
        return star
    }
}

private struct LivingMarkForegroundCanvas: View {
    let mood: PulseBrandMood
    let frame: PulseBrandMotionFrame
    let glyphSize: CGFloat
    let time: TimeInterval
    let animated: Bool
    var inkColor: Color = PulseTokens.ink
    var accentGreen: Color = PulseTokens.green

    var body: some View {
        Canvas { context, size in
            var ctx = context
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let radius: CGFloat = glyphSize * 0.56
            drawGrokComet(in: &ctx, center: center, radius: radius)
            drawThinkingDots(in: &ctx, center: center, radius: radius)
        }
    }

    private func drawGrokComet(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        guard let ang = frame.grokCometAngle else { return }
        let lx: CGFloat = CGFloat(cos(ang)) * radius * 0.95
        let ly: CGFloat = CGFloat(sin(ang)) * radius * 0.66
        let ct: CGFloat = CGFloat(cos(-0.61))
        let st: CGFloat = CGFloat(sin(-0.61))
        let px: CGFloat = center.x + lx * ct - ly * st
        let py: CGFloat = center.y + lx * st + ly * ct
        let cometColor: Color = (mood == .working || mood == .celebrating) ? accentGreen : inkColor
        let alpha: Double = (mood == .idle) ? 0.48 : 0.96
        let dotR: CGFloat = max(1.15, glyphSize * 0.085)
        let rect = CGRect(x: px - dotR, y: py - dotR, width: dotR * 2.0, height: dotR * 2.0)
        context.fill(Path(ellipseIn: rect), with: .color(cometColor.opacity(alpha)))
    }

    private func drawThinkingDots(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat) {
        guard frame.showThinkingDots else { return }
        for i in 0..<3 {
            let alpha: Double
            if animated {
                let raw: Double = (time * 2.2 - Double(i) * 0.35).truncatingRemainder(dividingBy: 1.4)
                let ph: Double = raw < 0.0 ? raw + 1.4 : raw
                let wave: Double = ph < 0.7 ? (ph / 0.7) : max(0.0, 1.0 - (ph - 0.7) / 0.7)
                alpha = 0.28 + wave * 0.72
            } else {
                alpha = 0.72
            }
            let px: CGFloat = center.x + radius * (0.34 + CGFloat(i) * 0.25)
            let py: CGFloat = center.y - radius * (0.76 + CGFloat(i) * 0.12)
            let dotR: CGFloat = max(1.0, glyphSize * (0.068 + CGFloat(i) * 0.012))
            let rect = CGRect(x: px - dotR, y: py - dotR, width: dotR * 2.0, height: dotR * 2.0)
            context.fill(Path(ellipseIn: rect), with: .color(inkColor.opacity(alpha)))
        }
    }
}
