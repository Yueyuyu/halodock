import SwiftUI

/// 原创 MIT 活体品牌图腾视图（方案 1）：保留各家 100% 真实品牌矢量，施加按需帧率驱动的专属物理动效与外环暖黄提示点。
struct PulseLivingBrandMarkView: View {
    let appID: PulseAppID
    let glyphSize: CGFloat
    let containerSize: CGFloat
    let mood: PulseBrandMood
    let speedTps: Double?
    let motionEnabled: Bool
    let isWindowActive: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private var effectiveMotion: Bool {
        motionEnabled && !systemReduceMotion && isWindowActive && mood != .offline
    }

    private var frameInterval: TimeInterval {
        mood.requiresActiveFrameRate ? (1.0 / 30.0) : (1.0 / 20.0)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: frameInterval, paused: !effectiveMotion)) { timeline in
            let now = effectiveMotion ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let frame = PulseBrandMotionKinematics.sample(
                appID: appID,
                mood: mood,
                speedTps: speedTps,
                time: now,
                motionEnabled: effectiveMotion
            )
            ZStack {
                // 柔和背光与专属微粒子层（纯原生 Canvas，零第三方素材）
                if frame.whiteBloomAlpha > 0.01 || frame.thrustGlowAlpha > 0.01 || frame.showWorkingSparks || frame.showCelebrationStars {
                    LivingMarkBackdropCanvas(
                        appID: appID,
                        mood: mood,
                        frame: frame,
                        time: now
                    )
                    .frame(width: containerSize, height: containerSize)
                }

                // 真实品牌矢量本体（零染色、保持 100% 一眼辨识度）
                PulseAppBrandGlyph(appID: appID, size: glyphSize, muted: mood == .offline)
                    .opacity(frame.opacity)
                    .scaleEffect(x: frame.scaleX, y: frame.scaleY)
                    .rotationEffect(.degrees(frame.rotationDegrees))
                    .offset(x: frame.offsetX * glyphSize, y: frame.offsetY * glyphSize)

                // 前景微元素：Grok 斜轨彗星 / 思考三白点
                if frame.grokCometAngle != nil || frame.showThinkingDots {
                    LivingMarkForegroundCanvas(
                        mood: mood,
                        frame: frame,
                        glyphSize: glyphSize,
                        time: now,
                        animated: effectiveMotion
                    )
                    .frame(width: containerSize, height: containerSize)
                }
            }
            .frame(width: containerSize, height: containerSize)
        }
        .accessibilityHidden(true)
    }
}

/// 「需处理」外环 2 点钟边缘的暖黄呼吸点（#FFC226 + 纯黑隔离环，不压图标、停顿期仍 0.1s 可见）。
struct PulseOuterAttentionDot: View {
    let isDual: Bool
    let motionEnabled: Bool
    let isWindowActive: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    private var animated: Bool {
        motionEnabled && !systemReduceMotion && isWindowActive
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !animated)) { timeline in
            let t = animated ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let wave = animated ? (0.5 - 0.5 * cos(t * 3.1)) : 0.5
            let ringRadius: CGFloat = isDual ? 18.5 : 18.0
            let coord = ringRadius * 0.7071 // 2 点钟 (-45°)
            let dotSize: CGFloat = 5.8 + CGFloat(wave) * 0.9

            ZStack {
                Circle()
                    .fill(PulseTokens.amber.opacity(0.24 + wave * 0.24))
                    .frame(width: dotSize * 2.15, height: dotSize * 2.15)
                Circle()
                    .fill(PulseTokens.surface)
                    .frame(width: dotSize + 3.0, height: dotSize + 3.0)
                Circle()
                    .fill(PulseTokens.amber)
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
    let mood: PulseBrandMood
    let frame: PulseBrandMotionFrame
    let time: TimeInterval

    var body: some View {
        Canvas { context, size in
            let cx = size.width / 2
            let cy = size.height / 2
            let r = min(size.width, size.height) * 0.48

            // A 方案轻跃瞬间极淡纯白柔晕
            if frame.whiteBloomAlpha > 0.01 {
                let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                let grad = Gradient(colors: [
                    Color.white.opacity(frame.whiteBloomAlpha),
                    Color.white.opacity(0)
                ])
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(grad, center: CGPoint(x: cx, y: cy), startRadius: r * 0.08, endRadius: r)
                )
            }

            // Antigravity 工作态底部反重力微蓝推进光
            if frame.thrustGlowAlpha > 0.01 {
                let center = CGPoint(x: cx, y: cy + r * 0.35)
                let glowR = r * 0.72
                let rect = CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)
                let grad = Gradient(colors: [
                    Color(red: 0.29, green: 0.61, blue: 1.0).opacity(frame.thrustGlowAlpha),
                    Color(red: 0.29, green: 0.61, blue: 1.0).opacity(0)
                ])
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(grad, center: center, startRadius: 1, endRadius: glowR)
                )
            }

            // 工作态高速输出微星点（速率越高越活跃）
            if frame.showWorkingSparks {
                let count = 3
                let cycle = max(0.55, 1.25 / frame.energy)
                for i in 0..<count {
                    let ph = (time / cycle + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1.0)
                    let alpha = sin(ph * .pi) * 0.82
                    let pr = max(1.0, r * 0.115 * (1.0 - ph * 0.35))
                    let px: CGFloat
                    let py: CGFloat
                    let sparkColor: Color
                    if appID == .antigravity {
                        let lane = CGFloat(i - 1) * r * 0.34
                        px = cx + lane + CGFloat(sin(time * 3 + Double(i))) * 1.0
                        py = cy + r * 0.45 - CGFloat(ph) * r * 1.15
                        sparkColor = (i % 2 == 0) ? Color(red: 0.29, green: 0.61, blue: 1.0) : PulseTokens.green
                    } else {
                        let angle = Double(i) * (2.0 * .pi / Double(count)) + time * 0.9
                        let dist = r * (0.42 + CGFloat(ph) * 0.48)
                        px = cx + CGFloat(cos(angle)) * dist
                        py = cy + CGFloat(sin(angle)) * dist
                        sparkColor = (appID == .claude) ? Color(red: 1.0, green: 0.72, blue: 0.44) : PulseTokens.green
                    }
                    let dotRect = CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2)
                    context.fill(Path(ellipseIn: dotRect), with: .color(sparkColor.opacity(alpha)))
                }
            }

            // 完成庆祝瞬态彩星绽放
            if frame.showCelebrationStars {
                let palette: [Color] = [PulseTokens.green, Color(red: 1.0, green: 0.89, blue: 0.37), Color(red: 0.35, green: 0.66, blue: 1.0), .white]
                let count = 6
                for i in 0..<count {
                    let ph = (time * 1.15 + Double(i) * 0.14).truncatingRemainder(dividingBy: 1.0)
                    let alpha = (1.0 - ph) * 0.95
                    let ang = Double(i) * (2.0 * .pi / Double(count)) - .pi / 2.0
                    let dist = r * (0.28 + CGFloat(ph) * 0.70)
                    let px = cx + CGFloat(cos(ang)) * dist
                    let py = cy + CGFloat(sin(ang)) * dist
                    let sr = max(1.1, r * 0.13 * (1.0 - ph * 0.35))
                    var star = Path()
                    for k in 0..<4 {
                        let a = Double(k) * .pi / 2.0
                        let p1 = CGPoint(x: px + CGFloat(cos(a)) * sr * 1.35, y: py + CGFloat(sin(a)) * sr * 1.35)
                        let p2 = CGPoint(x: px + CGFloat(cos(a + .pi / 4.0)) * sr * 0.42, y: py + CGFloat(sin(a + .pi / 4.0)) * sr * 0.42)
                        if k == 0 { star.move(to: p1) } else { star.addLine(to: p1) }
                        star.addLine(to: p2)
                    }
                    star.closeSubpath()
                    context.fill(star, with: .color(palette[i % palette.count].opacity(alpha)))
                }
            }
        }
    }
}

private struct LivingMarkForegroundCanvas: View {
    let mood: PulseBrandMood
    let frame: PulseBrandMotionFrame
    let glyphSize: CGFloat
    let time: TimeInterval
    let animated: Bool

    var body: some View {
        Canvas { context, size in
            let cx = size.width / 2
            let cy = size.height / 2
            let r = glyphSize * 0.56

            // Grok 黑洞斜环轨道彗星
            if let ang = frame.grokCometAngle {
                let rx = r * 0.95
                let ry = r * 0.66
                let lx = CGFloat(cos(ang)) * rx
                let ly = CGFloat(sin(ang)) * ry
                // 沿 -35° 旋转对齐 Grok 斜切星环
                let tilt = -0.61
                let ct = CGFloat(cos(tilt)), st = CGFloat(sin(tilt))
                let px = cx + lx * ct - ly * st
                let py = cy + lx * st + ly * ct
                let cometColor: Color = (mood == .working || mood == .celebrating) ? PulseTokens.green : .white
                let alpha: Double = (mood == .idle) ? 0.48 : 0.96
                let dotR = max(1.15, glyphSize * 0.085)
                let rect = CGRect(x: px - dotR, y: py - dotR, width: dotR * 2, height: dotR * 2)
                context.fill(Path(ellipseIn: rect), with: .color(cometColor.opacity(alpha)))
            }

            // 思考中 / 加载中：右上 3 颗清爽纯白流淌圆点
            if frame.showThinkingDots {
                for i in 0..<3 {
                    let alpha: Double
                    if animated {
                        let raw = (time * 2.2 - Double(i) * 0.35).truncatingRemainder(dividingBy: 1.4)
                        let ph = raw < 0 ? raw + 1.4 : raw
                        alpha = 0.28 + (ph < 0.7 ? (ph / 0.7) : max(0.0, 1.0 - (ph - 0.7) / 0.7)) * 0.72
                    } else {
                        alpha = 0.72
                    }
                    let px = cx + r * (0.34 + CGFloat(i) * 0.25)
                    let py = cy - r * (0.76 + CGFloat(i) * 0.12)
                    let dotR = max(1.0, glyphSize * (0.068 + CGFloat(i) * 0.012))
                    let rect = CGRect(x: px - dotR, y: py - dotR, width: dotR * 2, height: dotR * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(Color.white.opacity(alpha)))
                }
            }
        }
    }
}
